# ==============================================================================
# Round 2 (added 2026-11-26) — covariate-adjusted rank-transfer model
# ==============================================================================
# Reviewer 1.3b asked for expression level and gene length to be controlled.
# The primary response is the partial-correlation analysis; this script adds a
# model sensitivity analysis on the 727 genes with complete covariates:
#   full model without covariates
#   full model + mean baseline expression + CDS length + GC content
#   covariates only
# under LOCO and gene-blocked folds.
# ==============================================================================

suppressPackageStartupMessages({
  library(dplyr)
  library(tidyr)
  library(purrr)
  library(readr)
  library(stringr)
  library(tidymodels)
  library(here)
})

set.seed(2026)
msg <- function(...) cat(format(Sys.time(), "%H:%M:%S"), "-", ..., "\n")

score_tbl_round2 <- readRDS(here("Modelling", "Models", "score_table_v2.rds"))
df_all_round2 <- score_tbl_round2 %>%
  filter(treatment != "Pooled") %>%
  mutate(status_original = as.character(status_original))

# ------------------------------------------------------------------------------
# Covariates: mean human expression, CDS length and CDS GC content
# ------------------------------------------------------------------------------
msg("building covariates")
expr_cov <- readRDS(here("tables", "Functional analysis",
                         "all_human_mouse_dge_btm_process_genes.rds")) %>%
  filter(organism == "Human") %>%
  distinct(symbol, condition, ave_expr) %>%
  group_by(symbol) %>%
  summarise(mean_ave_expr = mean(ave_expr, na.rm = TRUE), .groups = "drop") %>%
  rename(hgnc_symbol = symbol)

cds_seq <- readRDS(here("tables", "Gene and Protein sequences", "human_cds_clean.rds"))
cds_map <- readRDS(here("tables", "Gene and Protein sequences",
                        "human_mouse_cds_distance.rds")) %>%
  select(hgnc_symbol, human_ensembl)

seq_cov <- cds_map %>%
  inner_join(cds_seq, by = c("human_ensembl" = "ensembl_gene_id")) %>%
  mutate(cds_length = nchar(human_cds),
         gc_content = str_count(human_cds, "[GC]") / cds_length * 100) %>%
  select(hgnc_symbol, cds_length, gc_content) %>%
  distinct(hgnc_symbol, .keep_all = TRUE)

covariates <- expr_cov %>%
  inner_join(seq_cov, by = "hgnc_symbol") %>%
  filter(cds_length > 0,
         !is.na(mean_ave_expr), !is.na(cds_length), !is.na(gc_content))

df_cov <- df_all_round2 %>%
  inner_join(covariates, by = "hgnc_symbol") %>%
  filter(!is.na(rank_human))

cat("covariate genes:", n_distinct(df_cov$hgnc_symbol),
    "| rows:", nrow(df_cov), "\n")

# ------------------------------------------------------------------------------
# Recipe and fit function (same as 6_Statistical_Modelling.Rmd)
# ------------------------------------------------------------------------------
round2_recipe <- function(d, target) {
  recipe(as.formula(paste(target, "~ .")), data = d) %>%
    update_role(any_of(c("hgnc_symbol", "treatment", "pathogen", "timepoint_comparison")),
                new_role = "id") %>%
    step_dummy(all_nominal_predictors()) %>%
    step_zv(all_predictors()) %>%
    step_normalize(all_numeric_predictors())
}

round2_fit <- function(df, selection, target, tag = "",
                       group_var = "pathogen", v = 4, seed_use = 2026) {
  d <- df %>%
    select(all_of(selection), all_of(target)) %>%
    drop_na(all_of(target)) %>%
    distinct()
  rec <- round2_recipe(d, target)

  n_pred <- prep(rec, training = d) %>%
    bake(new_data = NULL) %>%
    select(-all_of(target),
           -any_of(c("hgnc_symbol", "treatment", "pathogen", "timepoint_comparison"))) %>%
    ncol()
  mtry_use <- max(1, min(8, n_pred))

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

  set.seed(seed_use)
  folds <- group_vfold_cv(d, group = !!sym(group_var), v = v)

  imap_dfr(wfs, function(wf, nm) {
    set.seed(seed_use)
    cv <- fit_resamples(wf, resamples = folds,
                        control = control_resamples(save_pred = TRUE))
    m <- collect_metrics(cv)
    tibble(model = nm,
           rmse = m$mean[m$.metric == "rmse"],
           rsq = m$mean[m$.metric == "rsq"])
  }) %>%
    mutate(feature_set = tag, n_rows = nrow(d), .before = 1)
}

feat_base <- c("treatment", "pathogen", "timepoint_comparison", "hgnc_symbol")
feat_seq <- c("dist_k80", "identity_human2mouse")
feat_tfs <- c("n_tf_total", "pct_tf_shared")
feat_cre <- c("n_total_cres_gene", "n_type_PLS", "n_type_pELS", "n_type_dELS",
              "pct_match_type_PLS", "pct_match_type_pELS", "pct_match_type_dELS")
feat_ctcf <- c("pct_match_ctcf_PLS_CTCF-bound",
               "pct_match_ctcf_pELS_CTCF-bound",
               "pct_match_ctcf_dELS_CTCF-bound")
feat_btm <- c("Not-BTM", "INNATE RESPONSE", "B CELLS", "T CELLS", "PLATELETS",
              "ECM AND MIGRATION", "ENERGY METABOLISM", "MONOCYTES", "CELL CYCLE",
              "IFN", "SIGNAL TRANSDUCTION", "NK CELLS", "NEUTROPHILS")
full_layers <- c(feat_base, "rank_mouse", feat_seq, feat_tfs, feat_cre, feat_ctcf, feat_btm)
covariates_use <- c("mean_ave_expr", "cds_length", "gc_content")

# ------------------------------------------------------------------------------
# Models
# ------------------------------------------------------------------------------
msg("fitting LOCO models")
loco <- bind_rows(
  round2_fit(df_cov, full_layers, "rank_human",
             tag = "Full model, no covariates", group_var = "pathogen", v = 4) %>%
    mutate(folds = "LOCO"),
  round2_fit(df_cov, c(full_layers, covariates_use), "rank_human",
             tag = "Full model + covariates", group_var = "pathogen", v = 4) %>%
    mutate(folds = "LOCO"),
  round2_fit(df_cov, c(feat_base, covariates_use), "rank_human",
             tag = "Covariates only", group_var = "pathogen", v = 4) %>%
    mutate(folds = "LOCO")
)

msg("fitting gene-blocked models")
gene_blocked <- bind_rows(
  round2_fit(df_cov, full_layers, "rank_human",
             tag = "Full model, no covariates", group_var = "hgnc_symbol", v = 10) %>%
    mutate(folds = "gene-blocked"),
  round2_fit(df_cov, c(full_layers, covariates_use), "rank_human",
             tag = "Full model + covariates", group_var = "hgnc_symbol", v = 10) %>%
    mutate(folds = "gene-blocked"),
  round2_fit(df_cov, c(feat_base, covariates_use), "rank_human",
             tag = "Covariates only", group_var = "hgnc_symbol", v = 10) %>%
    mutate(folds = "gene-blocked")
)

out <- bind_rows(loco, gene_blocked) %>%
  select(folds, feature_set, model, n_rows, rmse, rsq) %>%
  arrange(folds, feature_set, model)

write_csv(out, here("Modelling", "Tables", "round2_covariate_model.csv"))

# Delta R2 relative to the full model without covariates, per model and fold scheme
delta <- out %>%
  select(folds, model, feature_set, rsq) %>%
  pivot_wider(names_from = feature_set, values_from = rsq) %>%
  mutate(delta_rsq = `Full model + covariates` - `Full model, no covariates`,
         delta_cov_only = `Covariates only` - `Full model, no covariates`) %>%
  arrange(folds, model)

write_csv(delta, here("Modelling", "Tables", "round2_covariate_model_delta.csv"))

msg("done")
print(as.data.frame(out), row.names = FALSE)
print(as.data.frame(delta), row.names = FALSE)
