# ==============================================================================
# Round 2 (added 2026-11-17) â€” supplementary figures
# ==============================================================================
# Figure S8: shared-LEG fractions before vs after downsampling.
# Figure S9: downsampling interval width and number of robust genes, all
#            conditions.
# ==============================================================================

suppressPackageStartupMessages({
  library(dplyr)
  library(tidyr)
  library(readr)
  library(ggplot2)
  library(patchwork)
  library(forcats)
  library(here)
})

before_after <- read_csv(here("tables", "Functional analysis",
                              "round2_shared_leg_before_after.csv"),
                         show_col_types = FALSE)
pooled <- read_csv(here("tables", "Functional analysis",
                        "round2_shared_leg_before_after_pooled.csv"),
                   show_col_types = FALSE)

# Add the pooled row to the per-condition table
pooled_row <- tibble(
  treatment = "Pooled", pathogen = "", timepoint_comparison = "",
  before_mouse = pooled$before_mouse, after_mouse = pooled$after_mouse,
  before_total = pooled$before_total, after_total = pooled$after_total,
  before_module_mean = pooled$before_module_mean,
  after_module_mean = pooled$after_module_mean
)

plot_df <- bind_rows(before_after, pooled_row) %>%
  mutate(
    condition = case_when(treatment == "Pooled" ~ "Pooled", TRUE ~ pathogen), condition = fct_relevel(condition, "E. coli", "S. aureus", "Burn", "Trauma", "Pooled")
  )

make_panel <- function(data, before_col, after_col, ylab, title, scale = 100) {
  long <- data %>%
    select(condition, before = all_of(before_col), after = all_of(after_col)) %>%
    pivot_longer(c(before, after), names_to = "time", values_to = "value") %>%
    mutate(time = factor(time, levels = c("before", "after"),
                         labels = c("Before downsampling", "After downsampling")))

  ggplot(long, aes(x = condition, y = value * scale, fill = time)) +
    geom_col(position = position_dodge(width = 0.75), width = 0.68,
             colour = "black", linewidth = 0.25) +
    geom_text(aes(label = sprintf("%.1f", value * scale)),
              position = position_dodge(width = 0.75),
              vjust = -0.35, size = 2.9) +
    scale_fill_manual(values = c("Before downsampling" = "grey75",
                                 "After downsampling" = "#0f8b8d")) +
    scale_y_continuous(expand = expansion(mult = c(0, 0.12))) +
    labs(x = NULL, y = ylab, title = title, fill = NULL) +
    theme_classic(base_size = 9) +
    theme(legend.position = "top",
          plot.title = element_text(face = "bold", size = 10),
          axis.text.x = element_text(size = 8))
}

p_mouse <- make_panel(plot_df, "before_mouse", "after_mouse",
                      "Shared / mouse LEGs (%)",
                      "a  Shared / mouse LEGs", 100)
p_total <- make_panel(plot_df, "before_total", "after_total",
                      "Shared / total LEGs (%)",
                      "b  Shared / total LEGs", 100)
p_module <- make_panel(plot_df, "before_module_mean", "after_module_mean",
                       "Module mean (%)",
                       "c  Module mean", 1)

fig_s8 <- (p_mouse | p_total | p_module) +
  plot_layout(guides = "collect") &
  theme(legend.position = "top")

ggsave(here("Figures", "Supp_SharedLEG_before_after.png"),
       fig_s8, width = 10.5, height = 4.2, dpi = 300, bg = "white")
ggsave(here("Figures", "Supp_SharedLEG_before_after.pdf"),
       fig_s8, width = 10.5, height = 4.2, bg = "white")

# ------------------------------------------------------------------------------
# Figure S9: downsampling intervals and robust gene counts
# ------------------------------------------------------------------------------
ci <- read_csv(here("tables", "Differential gene expression",
                    "round2_downsampling_ci_all_conditions.csv"),
               show_col_types = FALSE) %>%
  mutate(
    family = case_when(
      source_table %in% c("influenza", "hepatitisb") ~ "Vaccination",
      source_table %in% c("saureus", "ecoli") ~ "Infection",
      source_table %in% c("burn", "trauma") ~ "Injury",
      TRUE ~ "Other"
    ),
    condition = fct_reorder(condition, median_ci_width)
  )

p_ci <- ggplot(ci, aes(x = condition, y = median_ci_width, fill = family)) +
  geom_col(width = 0.7, colour = "black", linewidth = 0.25) +
  geom_text(aes(label = sprintf("%.2f", median_ci_width)),
            hjust = -0.15, size = 2.8) +
  coord_flip() +
  scale_fill_manual(values = c("Vaccination" = "#b9dbf4",
                               "Infection" = "#317ec2",
                               "Injury" = "#155289")) +
  scale_y_continuous(expand = expansion(mult = c(0, 0.15))) +
  labs(x = NULL, y = "Median 95% interval width (log2 units)",
       title = "a  Interval width", fill = NULL) +
  theme_classic(base_size = 9) +
  theme(legend.position = "top",
        plot.title = element_text(face = "bold", size = 10))

ci2 <- ci %>% mutate(condition = fct_reorder(condition, n_robust))
p_robust <- ggplot(ci2, aes(x = condition, y = n_robust, fill = family)) +
  geom_col(width = 0.7, colour = "black", linewidth = 0.25) +
  geom_text(aes(label = format(n_robust, big.mark = ",")),
            hjust = -0.15, size = 2.8) +
  coord_flip() +
  scale_fill_manual(values = c("Vaccination" = "#b9dbf4",
                               "Infection" = "#317ec2",
                               "Injury" = "#155289")) +
  scale_y_continuous(expand = expansion(mult = c(0, 0.15))) +
  labs(x = NULL, y = "Genes significant in at least 90% of iterations",
       title = "b  Robust genes", fill = NULL) +
  theme_classic(base_size = 9) +
  theme(legend.position = "top",
        plot.title = element_text(face = "bold", size = 10))

fig_s9 <- (p_ci | p_robust) + plot_layout(guides = "collect") &
  theme(legend.position = "top")

ggsave(here("Figures", "Supp_Downsampling_CI_all_conditions.png"),
       fig_s9, width = 10, height = 5.2, dpi = 300, bg = "white")
ggsave(here("Figures", "Supp_Downsampling_CI_all_conditions.pdf"),
       fig_s9, width = 10, height = 5.2, bg = "white")

message("Wrote Supp_SharedLEG_before_after and Supp_Downsampling_CI_all_conditions")

