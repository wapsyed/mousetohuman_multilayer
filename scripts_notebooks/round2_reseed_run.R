# Round 2 ablation - re-seeded reproduction run
# Mirrors the Round 2 section of 6_Statistical_Modelling.Rmd.
# Writes *_reseed.csv so the existing tables are not overwritten until checked.

suppressPackageStartupMessages({
  library(dplyr); library(tidyr); library(purrr); library(readr)
  library(tidymodels); library(here)
})
setwd("C:/Users/wasim_8hspvj9/Documents/GitHub/mousetohuman_multilayer")
set.seed(2026)

t_start <- Sys.time()
msg <- function(...) cat(format(Sys.time(), "%H:%M:%S"), "-", ..., "\n")

score_tbl_round2 <- readRDS(here("Modelling", "Models", "score_table_v2.rds"))
df_all_round2 <- score_tbl_round2 %>%
  filter(treatment != "Pooled") %>%
  mutate(status_original = as.character(status_original))

btm_gene_set_round2 <- df_all_round2 %>%
  filter(status_original %in% c("Shared", "Mouse only"),
         !is.na(process), process != "Not-BTM") %>%
  distinct(hgnc_symbol) %>%
  pull(hgnc_symbol)

df_shared_round2 <- df_all_round2 %>%
  filter(status_original %in% c("Shared", "Mouse only"),
         hgnc_symbol %in% btm_gene_set_round2) %>%
  group_by(treatment, pathogen, timepoint_comparison, hgnc_symbol) %>%
  mutate(shared = factor(any(status_original == "Shared"), levels = c(FALSE, TRUE))) %>%
  ungroup() %>%
  distinct(treatment, pathogen, timepoint_comparison, hgnc_symbol, .keep_all = TRUE)

msg("modelling rows:", nrow(df_all_round2), "| shared rows:", nrow(df_shared_round2),
    "| shared prevalence:", round(mean(df_shared_round2$shared == TRUE), 3))

feat_base_round2 <- c("treatment", "pathogen", "timepoint_comparison", "hgnc_symbol")
feat_noise_round2 <- c("inverse_se_mouse")
feat_seq_round2 <- c("dist_k80", "identity_human2mouse")
feat_tfs_round2 <- c("n_tf_total", "pct_tf_shared")
feat_cre_counts_round2 <- c("n_total_cres_gene", "n_type_PLS", "n_type_pELS", "n_type_dELS")
feat_cre_match_round2 <- c("pct_match_type_PLS", "pct_match_type_pELS", "pct_match_type_dELS")
feat_cre_round2 <- c(feat_cre_counts_round2, feat_cre_match_round2)
feat_ctcf_round2 <- c("pct_match_ctcf_PLS_CTCF-bound",
                      "pct_match_ctcf_pELS_CTCF-bound",
                      "pct_match_ctcf_dELS_CTCF-bound")
feat_btms_round2 <- c("Not-BTM", "INNATE RESPONSE", "B CELLS", "T CELLS", "PLATELETS",
                      "ECM AND MIGRATION", "ENERGY METABOLISM", "MONOCYTES", "CELL CYCLE",
                      "IFN", "SIGNAL TRANSDUCTION", "NK CELLS", "NEUTROPHILS")

layers_cumulative_round2 <- list(
  "+ sequence" = feat_seq_round2,
  "+ TF"       = feat_tfs_round2,
  "+ CRE"      = feat_cre_round2,
  "+ CTCF"     = feat_ctcf_round2,
  "+ BTM"      = feat_btms_round2
)

build_cumulative_sets <- function(baseline) {
  out <- list("DGE baseline" = baseline)
  chosen <- baseline
  for (nm in names(layers_cumulative_round2)) {
    chosen <- c(chosen, layers_cumulative_round2[[nm]])
    out[[nm]] <- chosen
  }
  out
}

sets_rank_round2 <- build_cumulative_sets(c(feat_base_round2, "rank_mouse"))
sets_direction_round2 <- build_cumulative_sets(c(feat_base_round2, "sign_mouse"))
sets_shared_round2 <- build_cumulative_sets(c(feat_base_round2, feat_noise_round2,
                                              "mean_log2fc_mouse", "rank_mouse_btm"))

round2_recipe <- function(d, target, classification = FALSE) {
  base <- recipe(as.formula(paste(target, "~ .")), data = d) %>%
    update_role(any_of(c("hgnc_symbol", "treatment", "pathogen", "timepoint_comparison")),
                new_role = "id") %>%
    step_dummy(all_nominal_predictors())
  if (classification) {
    base <- base %>%
      step_nzv(all_predictors()) %>%
      step_corr(all_numeric_predictors(), threshold = 0.9)
  } else {
    base <- base %>% step_zv(all_predictors())
  }
  base %>% step_normalize(all_numeric_predictors())
}

round2_fit <- function(df, selection, target, tag = "",
                       classification = FALSE,
                       group_var = "pathogen", v = 4, seed_use = 2026) {
  d <- df %>%
    select(all_of(selection), all_of(target)) %>%
    drop_na(all_of(target)) %>%
    distinct()
  rec <- round2_recipe(d, target, classification)
  n_pred <- prep(rec, training = d) %>%
    bake(new_data = NULL) %>%
    select(-all_of(target),
           -any_of(c("hgnc_symbol", "treatment", "pathogen", "timepoint_comparison"))) %>%
    ncol()
  mtry_use <- max(1, min(8, n_pred))
  if (classification) {
    d <- d %>% mutate(!!target := factor(.data[[target]], levels = c(FALSE, TRUE)))
    wfs <- list(
      "Logistic Regression" = workflow() %>% add_recipe(rec) %>%
        add_model(logistic_reg() %>% set_engine("glm")),
      "Random Forest" = workflow() %>% add_recipe(rec) %>%
        add_model(rand_forest(trees = 500, mtry = mtry_use, min_n = 5) %>%
                    set_engine("ranger", importance = "impurity", num.threads = 1) %>%
                    set_mode("classification"))
    )
    if (n_pred >= 2) {
      wfs[["Lasso"]] <- workflow() %>% add_recipe(rec) %>%
        add_model(logistic_reg(penalty = 0.01, mixture = 1) %>% set_engine("glmnet"))
    }
  } else {
    wfs <- list(
      "Linear (LM)" = workflow() %>% add_recipe(rec) %>%
        add_model(linear_reg() %>% set_engine("lm") %>% set_mode("regression")),
      "Random Forest" = workflow() %>% add_recipe(rec) %>%
        add_model(rand_forest(trees = 500, mtry = mtry_use, min_n = 5) %>%
                    set_engine("ranger", importance = "impurity", num.threads = 1) %>%
                    set_mode("regression"))
    )
    if (n_pred >= 2) {
      wfs[["Lasso"]] <- workflow() %>% add_recipe(rec) %>%
        add_model(linear_reg(penalty = 0.01, mixture = 1) %>%
                    set_engine("glmnet") %>% set_mode("regression"))
    }
  }
  set.seed(seed_use)
  folds <- group_vfold_cv(d, group = !!sym(group_var), v = v)
  imap_dfr(wfs, function(wf, nm) {
    set.seed(seed_use)
    cv <- fit_resamples(wf, resamples = folds,
                        control = control_resamples(save_pred = TRUE))
    if (classification) {
      p <- collect_predictions(cv)
      tibble(model = nm,
             roc_auc = roc_auc(p, truth = !!sym(target), .pred_TRUE,
                               event_level = "second")$.estimate,
             pr_auc = pr_auc(p, truth = !!sym(target), .pred_TRUE,
                             event_level = "second")$.estimate,
             prevalence = mean(p[[target]] == TRUE))
    } else {
      m <- collect_metrics(cv)
      tibble(model = nm,
             rmse = m$mean[m$.metric == "rmse"],
             rsq = m$mean[m$.metric == "rsq"])
    }
  }) %>%
    mutate(feature_set = tag, n_rows = nrow(d), .before = 1)
}

msg("starting rank-transfer ablation")
ablation_rank <- imap_dfr(sets_rank_round2, function(sel, nm) {
  msg("  rank:", nm)
  round2_fit(df_all_round2, sel, "rank_human", tag = nm, classification = FALSE)
})

msg("starting directional-concordance ablation")
ablation_direction <- imap_dfr(sets_direction_round2, function(sel, nm) {
  msg("  direction:", nm)
  round2_fit(df_all_round2, sel, "sign_concordant", tag = nm, classification = TRUE)
})

msg("starting shared-LEG ablation")
ablation_shared <- imap_dfr(sets_shared_round2, function(sel, nm) {
  msg("  shared:", nm)
  round2_fit(df_shared_round2, sel, "shared", tag = nm, classification = TRUE)
})

ablation <- bind_rows(
  ablation_rank %>% mutate(task = "Rank transfer"),
  ablation_direction %>% mutate(task = "Directional concordance"),
  ablation_shared %>% mutate(task = "Shared-LEG classification")
)
write_csv(ablation, here("Modelling", "Tables", "round2_ablation_cumulative_reseed.csv"))
msg("wrote ablation reseed table")

msg("starting gene-blocked CV")
gb_rank <- round2_fit(df_all_round2, sets_rank_round2[["+ BTM"]], "rank_human",
                      tag = "All layers", classification = FALSE,
                      group_var = "hgnc_symbol", v = 10)
gb_shared <- round2_fit(df_shared_round2, sets_shared_round2[["+ BTM"]], "shared",
                        tag = "All layers", classification = TRUE,
                        group_var = "hgnc_symbol", v = 10)
gene_blocked <- bind_rows(
  gb_rank %>% mutate(task = "Rank transfer"),
  gb_shared %>% mutate(task = "Shared-LEG classification")
)
write_csv(gene_blocked, here("Modelling", "Tables", "round2_gene_blocked_cv_reseed.csv"))

control_loco <- function(df, seed_use = 2026) {
  d <- df %>%
    select(treatment, pathogen, timepoint_comparison, hgnc_symbol, rank_human) %>%
    drop_na(rank_human) %>% distinct()
  set.seed(seed_use)
  folds <- group_vfold_cv(d, group = pathogen, v = 4)
  preds <- map_dfr(folds$splits, function(s) {
    tr <- analysis(s); te <- assessment(s)
    gene_mean <- tr %>% group_by(hgnc_symbol) %>%
      summarise(ctrl_rank = mean(rank_human, na.rm = TRUE), .groups = "drop")
    te %>% left_join(gene_mean, by = "hgnc_symbol") %>% mutate(pred_ctrl = ctrl_rank)
  })
  tibble(n = nrow(preds), rsq = rsq_vec(preds$rank_human, preds$pred_ctrl),
         rho = cor(preds$rank_human, preds$pred_ctrl, method = "spearman", use = "complete.obs"))
}
control_gene_blocked <- function(df, seed_use = 2026) {
  d <- df %>%
    select(treatment, pathogen, timepoint_comparison, hgnc_symbol, rank_human) %>%
    drop_na(rank_human) %>% distinct()
  set.seed(seed_use)
  folds <- group_vfold_cv(d, group = hgnc_symbol, v = 10)
  preds <- map_dfr(folds$splits, function(s) {
    tr <- analysis(s); te <- assessment(s)
    global_mean <- mean(tr$rank_human, na.rm = TRUE)
    te %>% mutate(pred_ctrl = global_mean)
  })
  tibble(n = nrow(preds), rsq = rsq_vec(preds$rank_human, preds$pred_ctrl),
         rho = cor(preds$rank_human, preds$pred_ctrl, method = "spearman", use = "complete.obs"))
}
control <- bind_rows(
  control_loco(df_all_round2) %>% mutate(folds = "LOCO (condition-blocked)"),
  control_gene_blocked(df_all_round2) %>% mutate(folds = "gene-blocked")
)
write_csv(control, here("Modelling", "Tables", "round2_control_model.csv"))

prevalence <- ablation %>% filter(!is.na(pr_auc)) %>%
  mutate(no_skill = prevalence, lift = pr_auc / prevalence) %>%
  select(task, feature_set, model, roc_auc, pr_auc, prevalence, no_skill, lift)
write_csv(prevalence, here("Modelling", "Tables", "round2_prevalence_reseed.csv"))

msg("done; elapsed minutes:", round(as.numeric(difftime(Sys.time(), t_start, units = "mins")), 1))
print(ablation %>% filter(model == "Random Forest") %>%
        select(task, feature_set, rsq, roc_auc, pr_auc, prevalence))
print(gene_blocked)
print(control)
