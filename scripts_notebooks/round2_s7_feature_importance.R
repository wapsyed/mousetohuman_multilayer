suppressPackageStartupMessages({
  library(dplyr); library(ggplot2); library(forcats)
  library(tibble); library(jsonlite); library(patchwork); library(grid)
})

base <- "C:/Users/wasim_8hspvj9/Documents/GitHub/mousetohuman_multilayer"
models <- file.path(base, "Modelling", "Models")
out_png <- file.path(base, "Figures", "Round 2", "Supplementary_Fig_S7_feature_importance.png")

# ---- feature dictionary (from 6_Statistical_Modelling.Rmd) ----
dict <- tibble(
  orig = c("inverse_se_mouse", "mean_log2fc_mouse", "abs_rank_log2fc_mouse",
           "rank_mouse", "rank_mouse_btm", "dual_rank", "sign_mouse",
           "dist_k80", "identity_human2mouse", "n_tf_total", "pct_tf_shared",
           "n_total_cres_gene", "n_type_PLS", "n_type_pELS", "n_type_dELS",
           "pct_match_type_PLS", "pct_match_type_pELS", "pct_match_type_dELS",
           "pct_match_ctcf_PLS_CTCF-bound", "pct_match_ctcf_pELS_CTCF-bound",
           "pct_match_ctcf_dELS_CTCF-bound",
           "Not-BTM", "INNATE RESPONSE", "B CELLS", "T CELLS", "PLATELETS",
           "ECM AND MIGRATION", "ENERGY METABOLISM", "MONOCYTES", "CELL CYCLE",
           "IFN", "SIGNAL TRANSDUCTION", "NK CELLS", "NEUTROPHILS"),
  label = c("1/SE", "Log2FC (Mouse)", "|Absolute rank (mouse)|",
            "|Absolute rank (mouse)|", "|Absolute rank (mouse) BTM|",
            "Dual absolute rank", "Sign (Mouse)",
            "Kimura", "%Protein identity", "nTotal TFs", "%Shared TFs",
            "nTotal cCREs", "PLS nCREs", "pELS nCREs", "dELS nCREs",
            "PLS %Match", "pELS %Match", "dELS %Match",
            "PLS CTCF", "pELS CTCF", "dELS CTCF",
            "Not-BTM", "INNATE RESPONSE", "B CELLS", "T CELLS", "PLATELETS",
            "ECM AND MIGRATION", "ENERGY METABOLISM", "MONOCYTES", "CELL CYCLE",
            "IFN", "SIGNAL TRANSDUCTION", "NK CELLS", "NEUTROPHILS")
)
lab <- setNames(dict$label, dict$orig)
clean_feat <- function(x) {
  out <- unname(lab[as.character(x)])
  ifelse(is.na(out), as.character(x), out)
}

theme_wasim <- function() {
  theme_minimal(base_size = 10, base_family = "sans") +
    theme(
      axis.text = element_text(size = 9, colour = "black"),
      axis.title.x = element_text(colour = "black", face = "bold", size = 10),
      axis.line.x = element_line(linewidth = 0.5, colour = "black"),
      axis.line.y = element_line(linewidth = 0.5, colour = "black"),
      axis.ticks = element_line(linewidth = 0.5, colour = "black"),
      panel.grid = element_blank(),
      panel.border = element_blank(),
      plot.title = element_text(size = 10.5, face = "bold", hjust = 0, margin = margin(l = 24)),
      plot.tag = element_text(size = 14, face = "bold"),
      plot.tag.position = c(0, 1)
    )
}

# ---- data ----
coefs_rank <- readRDS(file.path(models, "coefs_rank.rds")) %>%
  filter(feature_set == "Mouse + layers", framing == "transfer")
coefs_dir <- readRDS(file.path(models, "coefs_direction.rds")) %>%
  filter(feature_set == "Direction + layers", framing == "transfer")
coefs_lasso <- readRDS(file.path(models, "coefs_lasso_shared.rds")) %>%
  filter(feature_set == "Full + BTM", framing == "A_predictive")

imp <- as_tibble(bind_rows(fromJSON(file.path(base, "docs", "article-data", "fig7-importance.json"))))
imp_rank <- imp %>% filter(task == "Human rank transfer", feature_set == "Mouse + layers", framing == "transfer")
imp_dir  <- imp %>% filter(task == "Directional concordance", feature_set == "Direction + layers", framing == "transfer")

# ---- panels ----
forest <- function(df, title, xlab) {
  df %>%
    filter(!is.na(estimate), !is.na(conf.low), !is.na(conf.high)) %>%
    mutate(feature = make.unique(clean_feat(feature_name_original))) %>%
    ggplot(aes(x = estimate, y = fct_reorder(feature, estimate))) +
    geom_vline(xintercept = 0, linetype = "dashed", colour = "gray50") +
    geom_errorbar(aes(xmin = conf.low, xmax = conf.high), orientation = "y", width = 0.2, alpha = 0.6) +
    geom_point(size = 2, pch = 21, fill = "#4DBBD5FF", colour = "black") +
    theme_wasim() +
    labs(x = xlab, y = "", title = title)
}

bars <- function(df, title) {
  df %>%
    filter(!is.na(importance)) %>%
    mutate(feature = make.unique(clean_feat(feature_name_original))) %>%
    ggplot(aes(x = importance, y = fct_reorder(feature, importance))) +
    geom_col(fill = "#4cc9f0", colour = "black", linewidth = 0.3) +
    theme_wasim() +
    labs(x = "Gini importance", y = "", title = title)
}

lolli <- function(df, title) {
  df %>%
    filter(!is.na(estimate)) %>%
    mutate(feature = make.unique(clean_feat(feature_name_original))) %>%
    ggplot(aes(x = estimate, y = fct_reorder(feature, estimate))) +
    geom_vline(xintercept = 0, linetype = "dashed", colour = "gray50") +
    geom_point(size = 2, pch = 21, fill = "#4DBBD5FF", colour = "black") +
    theme_wasim() +
    labs(x = "Lasso coefficient", y = "", title = title)
}

a <- forest(coefs_rank, "Human rank transfer\neffect size (LM)", "Std. effect size")
b <- bars(imp_rank, "Human rank transfer\nGini importance")
c <- forest(coefs_dir, "Directional concordance\nlog-odds", "Log-odds")
d <- bars(imp_dir, "Directional concordance\nGini importance")
e <- lolli(coefs_lasso, "Shared-LEG classification\nlasso coefficients")

fig <- (a | b) / (c | d) / e +
  plot_layout(heights = c(1.35, 0.95, 1.1)) +
  plot_annotation(title = "Figure S7",
                  tag_levels = "a",
                  theme = theme(plot.title = element_text(size = 16, face = "bold")))

ggsave(out_png, fig, width = 9.5, height = 11.02, dpi = 300, bg = "white")
cat("saved:", out_png, "\n")
cat("rows a/b/c/d/e:", nrow(coefs_rank), nrow(imp_rank), nrow(coefs_dir), nrow(imp_dir), nrow(coefs_lasso), "\n")
