# ==============================================================================
# Round 2 (added 2026-11-17) — report figure: key modelling results
# ==============================================================================
suppressPackageStartupMessages({
  library(dplyr)
  library(readr)
  library(ggplot2)
  library(patchwork)
  library(here)
})

ablation <- read_csv(here("Modelling", "Tables", "round2_ablation_cumulative.csv"),
                     show_col_types = FALSE) %>%
  filter(model == "Random Forest", task == "Rank transfer") %>%
  mutate(feature_set = factor(feature_set,
                              levels = c("DGE baseline", "+ sequence", "+ TF",
                                         "+ CRE", "+ CTCF", "+ BTM")))

control <- read_csv(here("Modelling", "Tables", "round2_control_model.csv"),
                    show_col_types = FALSE)
gene_blocked <- read_csv(here("Modelling", "Tables", "round2_gene_blocked_cv.csv"),
                         show_col_types = FALSE) %>%
  filter(task == "Rank transfer", model == "Random Forest")

p_ablation <- ggplot(ablation, aes(x = feature_set, y = rsq)) +
  geom_col(width = 0.68, fill = "#0f8b8d", colour = "black", linewidth = 0.25) +
  geom_text(aes(label = sprintf("%.3f", rsq)), vjust = -0.35, size = 3) +
  scale_y_continuous(limits = c(0, 0.30), expand = expansion(mult = c(0, 0.08))) +
  labs(x = NULL, y = "Out-of-fold R²", title = "a  Cumulative annotation layers") +
  theme_classic(base_size = 10) +
  theme(axis.text.x = element_text(angle = 25, hjust = 1),
        plot.title = element_text(face = "bold"))

comp <- tibble(
  model = factor(c("Full model\n(same genes)", "Gene-identity\ncontrol",
                   "Full model\n(new genes)"),
                 levels = c("Full model\n(same genes)", "Gene-identity\ncontrol",
                            "Full model\n(new genes)")),
  value = c(ablation$rsq[ablation$feature_set == "+ BTM"],
            control$rsq[control$folds == "LOCO (condition-blocked)"],
            gene_blocked$rsq[1]),
  fill = c("full", "control", "blocked")
)

p_compare <- ggplot(comp, aes(x = model, y = value, fill = fill)) +
  geom_col(width = 0.62, colour = "black", linewidth = 0.25) +
  geom_text(aes(label = sprintf("%.3f", value)), vjust = -0.35, size = 3) +
  scale_fill_manual(values = c(full = "#0f8b8d", control = "#e07a2f",
                               blocked = "grey70"), guide = "none") +
  scale_y_continuous(limits = c(0, 0.34), expand = expansion(mult = c(0, 0.08))) +
  labs(x = NULL, y = "Out-of-fold R²", title = "b  Same genes vs. new genes") +
  theme_classic(base_size = 10) +
  theme(axis.text.x = element_text(size = 8),
        plot.title = element_text(face = "bold"))

fig <- p_ablation | p_compare
ggsave(here("Figures", "Report_Round2_KeyResults.png"), fig,
       width = 8.5, height = 3.8, dpi = 300, bg = "white")
ggsave(here("Figures", "Report_Round2_KeyResults.pdf"), fig,
       width = 8.5, height = 3.8, bg = "white")
message("Wrote Report_Round2_KeyResults")
