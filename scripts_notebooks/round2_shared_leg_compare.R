# ==============================================================================
# Round 2 (added 2026-11-17) — shared-LEG before/after comparison
# ==============================================================================
# Reads the LEG tables produced by round2_nosub_leg.R and the original
# downsampled tables, restricts both to the four matched infection/injury
# conditions used in the manuscript, and writes the corrected comparison.
# The module mean uses the same core_summary estimator as the manuscript's
# 70.5% (Shared rows, n_mouse_total > 0), not the per-module table average.
# ==============================================================================

suppressPackageStartupMessages({
  library(dplyr)
  library(tibble)
  library(readr)
  library(here)
})

conditions_keep <- tibble(
  treatment = c("Infection", "Infection", "Injury", "Injury"),
  pathogen = c("E. coli", "S. aureus", "Burn", "Trauma"),
  timepoint_comparison = c("24h-12h", "24h-12h", "Early hours-Day 7", "Day 7-Day 3")
)

# Pooled count ratios: each LEG weighs equally
fraction_table <- function(legs) {
  modules <- legs %>%
    inner_join(conditions_keep, by = c("treatment", "pathogen", "timepoint_comparison")) %>%
    distinct(treatment, pathogen, timepoint_comparison, process, status, n) %>%
    group_by(treatment, pathogen, timepoint_comparison, process) %>%
    summarise(shared = sum(n[status == "Shared"]),
              mouse_only = sum(n[status == "Mouse only"]),
              human_only = sum(n[status == "Human only"]),
              .groups = "drop")

  cond <- modules %>%
    group_by(treatment, pathogen, timepoint_comparison) %>%
    summarise(shared = sum(shared), mouse_only = sum(mouse_only),
              human_only = sum(human_only), .groups = "drop") %>%
    mutate(frac_mouse = shared / (shared + mouse_only),
           frac_total = shared / (shared + mouse_only + human_only)) %>%
    select(treatment, pathogen, timepoint_comparison,
           shared, mouse_only, human_only, frac_mouse, frac_total)

  pooled <- modules %>%
    summarise(shared = sum(shared), mouse_only = sum(mouse_only),
              human_only = sum(human_only)) %>%
    mutate(frac_mouse = shared / (shared + mouse_only),
           frac_total = shared / (shared + mouse_only + human_only))

  list(cond = cond, pooled = pooled)
}

# Module mean: same estimator as the manuscript (core_summary Shared rows)
module_mean <- function(core_summary_file) {
  x <- readRDS(here("tables", "Functional analysis", core_summary_file)) %>%
    filter(status == "Shared", n_mouse_total > 0) %>%
    inner_join(conditions_keep, by = c("treatment", "pathogen", "timepoint_comparison"))

  by_condition <- x %>%
    group_by(treatment, pathogen, timepoint_comparison) %>%
    summarise(module_mean = mean(percent_mouse), n_modules = n(), .groups = "drop")

  pooled <- tibble(
    treatment = "Pooled", pathogen = "", timepoint_comparison = "",
    module_mean = mean(x$percent_mouse), n_modules = nrow(x)
  )

  bind_rows(by_condition, pooled)
}

after_legs  <- readRDS(here("tables", "Functional analysis", "all_human_mouse_gsea_btm_legs.rds"))
before_legs <- readRDS(here("tables", "Functional analysis", "all_human_mouse_gsea_btm_legs_nosub.rds"))
after  <- fraction_table(after_legs)
before <- fraction_table(before_legs)

after_mm  <- module_mean("all_human_mouse_gsea_btm_results_core_summary.rds")
before_mm <- module_mean("all_human_mouse_gsea_btm_results_core_summary_nosub.rds")

before_after <- before$cond %>%
  rename(before_shared = shared, before_mouse_only = mouse_only,
         before_human_only = human_only,
         before_mouse = frac_mouse, before_total = frac_total) %>%
  inner_join(
    after$cond %>%
      rename(after_shared = shared, after_mouse_only = mouse_only,
             after_human_only = human_only,
             after_mouse = frac_mouse, after_total = frac_total),
    by = c("treatment", "pathogen", "timepoint_comparison")
  ) %>%
  left_join(before_mm %>% select(treatment, pathogen, timepoint_comparison,
                                 before_module_mean = module_mean),
            by = c("treatment", "pathogen", "timepoint_comparison")) %>%
  left_join(after_mm %>% select(treatment, pathogen, timepoint_comparison,
                                after_module_mean = module_mean),
            by = c("treatment", "pathogen", "timepoint_comparison")) %>%
  mutate(delta_mouse = after_mouse - before_mouse,
         delta_total = after_total - before_total,
         delta_module_mean = after_module_mean - before_module_mean)

pooled_before_after <- bind_cols(
  before$pooled %>%
    rename(before_shared = shared, before_mouse_only = mouse_only,
           before_human_only = human_only,
           before_mouse = frac_mouse, before_total = frac_total),
  after$pooled %>%
    rename(after_shared = shared, after_mouse_only = mouse_only,
           after_human_only = human_only,
           after_mouse = frac_mouse, after_total = frac_total)
) %>%
  mutate(
    before_module_mean = before_mm$module_mean[before_mm$treatment == "Pooled"],
    after_module_mean  = after_mm$module_mean[after_mm$treatment == "Pooled"],
    delta_mouse = after_mouse - before_mouse,
    delta_total = after_total - before_total,
    delta_module_mean = after_module_mean - before_module_mean
  )

write_csv(before_after, here("tables", "Functional analysis",
                             "round2_shared_leg_before_after.csv"))
write_csv(pooled_before_after, here("tables", "Functional analysis",
                                    "round2_shared_leg_before_after_pooled.csv"))

print(as.data.frame(before_after), row.names = FALSE)
print(as.data.frame(pooled_before_after), row.names = FALSE)
