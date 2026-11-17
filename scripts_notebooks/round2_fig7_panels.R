# ==============================================================================
# Round 2 (added 2026-11-17) â€” reconciled Fig. 7 panels b-d
# ==============================================================================
# All values come from the saved out-of-fold metrics RDS objects, so the panels
# and the text use exactly the same aggregation (pooled out-of-fold predictions).
# ==============================================================================
suppressPackageStartupMessages({
  library(dplyr)
  library(tidyr)
  library(ggplot2)
  library(patchwork)
  library(forcats)
  library(here)
})

shared <- readRDS(here("Modelling", "Models", "metrics_shared.rds")) %>%
  mutate(framing = recode(framing,
                          A_predictive = "Predictive (A)", B_explanatory = "Explanatory (B)"),
         framing = factor(framing, levels = c("Predictive (A)", "Explanatory (B)")),
         feature_set = factor(feature_set,
                              levels = c("DGE Baseline", "Full + BTM")))

direction <- readRDS(here("Modelling", "Models", "metrics_direction.rds")) %>%
  mutate(feature_set = factor(feature_set, levels = c("Direction only", "Direction + layers")))

rank <- readRDS(here("Modelling", "Models", "metrics_rank.rds")) %>%
  mutate(feature_set = factor(feature_set, levels = c("Mouse only", "Mouse + layers")))

pal <- c("Random Forest" = "#4DBBD5FF",
         "Logistic Regression" = "gray70",
         "Lasso" = "#669bbc",
         "Neural Network" = "#D0D8FB",
         "Linear (LM)" = "gray70")

p_b <- ggplot(shared, aes(x = feature_set, y = roc_auc, fill = model)) +
  geom_col(position = position_dodge(width = 0.78), width = 0.68,
           colour = "black", linewidth = 0.25) +
  geom_text(aes(label = sprintf("%.2f", roc_auc)),
            position = position_dodge(width = 0.78), angle = 90, hjust = -0.1, size = 2.2) +
  geom_hline(yintercept = 0.5, linetype = 2, colour = "grey35") +
  facet_wrap(~framing) +
  scale_fill_manual(values = pal) +
  scale_y_continuous(limits = c(0, 0.75), expand = expansion(mult = c(0, 0.08))) +
  labs(x = NULL, y = "ROC-AUC", title = "b  Shared-LEG classification", fill = NULL) +
  theme_classic(base_size = 9) +
  theme(legend.position = "bottom",
        plot.title = element_text(face = "bold"))

p_c <- ggplot(direction, aes(x = feature_set, y = roc_auc, fill = model)) +
  geom_col(position = position_dodge(width = 0.78), width = 0.68,
           colour = "black", linewidth = 0.25) +
  geom_text(aes(label = sprintf("%.2f", roc_auc)),
            position = position_dodge(width = 0.78), angle = 90, hjust = -0.1, size = 2.2) +
  geom_hline(yintercept = 0.5, linetype = 2, colour = "grey35") +
  scale_fill_manual(values = pal) +
  scale_y_continuous(limits = c(0, 1), expand = expansion(mult = c(0, 0.08))) +
  labs(x = NULL, y = "ROC-AUC", title = "c  Directional concordance", fill = NULL) +
  theme_classic(base_size = 9) +
  theme(legend.position = "bottom",
        plot.title = element_text(face = "bold"))

p_d <- ggplot(rank, aes(x = feature_set, y = rsq, fill = model)) +
  geom_col(position = position_dodge(width = 0.78), width = 0.68,
           colour = "black", linewidth = 0.25) +
  geom_text(aes(label = sprintf("%.3f", rsq)),
            position = position_dodge(width = 0.78), angle = 90, hjust = -0.1, size = 2.2) +
  scale_fill_manual(values = pal) +
  scale_y_continuous(limits = c(0, 0.28), expand = expansion(mult = c(0, 0.08))) +
  labs(x = NULL, y = "RÂ²", title = "d  Human rank transfer", fill = NULL) +
  theme_classic(base_size = 9) +
  theme(legend.position = "bottom",
        plot.title = element_text(face = "bold"))

fig <- (p_b | p_c | p_d) + plot_layout(guides = "collect") &
  theme(legend.position = "bottom")

ggsave(here("Modelling", "Figures", "Fig7bcd_reconciled.png"),
       fig, width = 12, height = 4.2, dpi = 300, bg = "white")
ggsave(here("Modelling", "Figures", "Fig7bcd_reconciled.pdf"),
       fig, width = 12, height = 4.2, bg = "white")
message("Wrote Fig7bcd_reconciled")

