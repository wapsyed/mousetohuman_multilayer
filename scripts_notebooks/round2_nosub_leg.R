# ==============================================================================
# Round 2 (added 2026-11-17) â€” shared-LEG fractions before vs after downsampling
# ==============================================================================
# This script rebuilds the GSEA/LEG analysis on the *non-downsampled* human DEG
# tables and compares the shared-LEG fractions with the downsampled/median
# analysis used in the manuscript. The only input that changes is the human DEG
# statistics; mouse and DMD control rows are kept from the original matched
# object.
#
# Outputs (tables/Functional analysis/):
#   all_human_mouse_dge_limma_degs_matched_control_nosub.rds
#   all_human_mouse_gsea_btm_results_nosub.rds
#   all_human_mouse_gsea_btm_results_matched_nosub.rds
#   all_human_mouse_gsea_btm_results_core_joined_nosub.rds
#   all_human_mouse_gsea_btm_results_core_summary_nosub.rds
#   all_human_mouse_gsea_btm_legs_nosub.rds
#   round2_shared_leg_before_after.csv
#   round2_shared_leg_before_after_pooled.csv
# ==============================================================================

suppressPackageStartupMessages({
  library(dplyr)
  library(tidyr)
  library(purrr)
  library(readr)
  library(stringr)
  library(tibble)
  library(forcats)
  library(here)
  library(clusterProfiler)
  library(janitor)
  library(ggplot2)
})

set.seed(2026)
msg <- function(...) cat(format(Sys.time(), "%H:%M:%S"), "-", ..., "\n")

# ------------------------------------------------------------------------------
# 0. Helper copied from scripts_notebooks/required.R
# ------------------------------------------------------------------------------
autoGSEA <- function(df, TERM2GENE, geneset_name) {
  gsea_results <- list()
  conditions <- df$condition %>% unique() %>% as.character()
  for (condition_i in conditions) {
    degs_condition <- df %>%
      filter(condition == condition_i) %>%
      select(genes, rank) %>%
      distinct() %>%
      arrange(desc(rank)) %>%
      deframe()
    auto_gsea <- tryCatch({
      GSEA(
        geneList = degs_condition,
        TERM2GENE = TERM2GENE,
        minGSSize = 1,
        maxGSSize = 1000,
        pvalueCutoff = 1,
        pAdjustMethod = "BH"
      ) %>%
        as.data.frame() %>%
        arrange(qvalue) %>%
        mutate(
          condition = condition_i,
          gsea_enrichment = geneset_name
        )
    }, error = function(e) NULL)
    if (!is.null(auto_gsea)) {
      key <- paste(condition_i, geneset_name, sep = "_")
      gsea_results[[key]] <- auto_gsea
    }
  }
  return(list(gsea = bind_rows(gsea_results)))
}

immune_order <- c(
  "SIGNAL TRANSDUCTION", "CELL CYCLE", "ECM AND MIGRATION",
  "ENERGY METABOLISM", "INNATE RESPONSE", "NEUTROPHILS", "NK CELLS",
  "IFN", "MONOCYTES", "PLATELETS", "B CELLS", "T CELLS"
)

# ------------------------------------------------------------------------------
# 1. Build the non-downsampled matched-control object
# ------------------------------------------------------------------------------
msg("loading matched-control object (downsampled/median human statistics)")
comb <- readRDS(here("tables", "Differential gene expression",
                     "all_human_mouse_dge_limma_degs_matched_control.rds"))

msg("loading non-downsampled human DEG tables")
ns_files <- c("influenza", "hepatitisb", "saureus", "ecoli", "burn", "trauma")
ns <- map_dfr(ns_files, function(p) {
  x <- readRDS(here("tables", "Differential gene expression",
                    paste0(p, "_human_dge_limma_degs.rds")))
  # Influenza uses symbol/mean/lower/upper; the other conditions already use
  # human_symbol/mean_l2fc/ci_lower/ci_upper.
  if ("symbol" %in% names(x)) {
    x <- x %>% rename(human_symbol = symbol, mean_l2fc = mean,
                      ci_lower = lower, ci_upper = upper)
  }
  x %>%
    select(condition, human_symbol, mean_l2fc, ci_lower, ci_upper,
           ave_expr, t, p_value, adj_p_val, b) %>%
    mutate(source_table = p)
}) %>%
  distinct(condition, human_symbol, .keep_all = TRUE)

cat("non-downsampled human rows:", nrow(ns), "\n")
cat("conditions:", paste(sort(unique(ns$condition)), collapse = " | "), "\n")

human_ns <- ns %>%
  select(condition, human_symbol,
         mean_l2fc_ns = mean_l2fc,
         ci_lower_ns = ci_lower,
         ci_upper_ns = ci_upper,
         ave_expr_ns = ave_expr,
         t_ns = t,
         p_value_ns = p_value,
         adj_p_val_ns = adj_p_val,
         b_ns = b)

comb_nosub <- comb %>%
  left_join(human_ns, by = c("condition", "human_symbol")) %>%
  mutate(
    mean_l2fc   = if_else(organism == "Human" & !is.na(mean_l2fc_ns), mean_l2fc_ns, mean_l2fc),
    ci_lower    = if_else(organism == "Human" & !is.na(ci_lower_ns), ci_lower_ns, ci_lower),
    ci_upper    = if_else(organism == "Human" & !is.na(ci_upper_ns), ci_upper_ns, ci_upper),
    ave_expr    = if_else(organism == "Human" & !is.na(ave_expr_ns), ave_expr_ns, ave_expr),
    t           = if_else(organism == "Human" & !is.na(t_ns), t_ns, t),
    p_value     = if_else(organism == "Human" & !is.na(p_value_ns), p_value_ns, p_value),
    adj_p_val   = if_else(organism == "Human" & !is.na(adj_p_val_ns), adj_p_val_ns, adj_p_val),
    b           = if_else(organism == "Human" & !is.na(b_ns), b_ns, b),
    sd_sampling_stability = if_else(organism == "Human", NA_real_, sd_sampling_stability),
    pct_iterations_significant = if_else(organism == "Human", NA_real_, pct_iterations_significant)
  ) %>%
  select(-ends_with("_ns"))

n_human <- sum(comb_nosub$organism == "Human")
n_replaced <- comb_nosub %>%
  filter(organism == "Human") %>%
  count(replaced = !is.na(mean_l2fc), name = "n")
cat("human rows:", n_human, "\n")
print(n_replaced)

saveRDS(comb_nosub, here("tables", "Differential gene expression",
                         "all_human_mouse_dge_limma_degs_matched_control_nosub.rds"))

# ------------------------------------------------------------------------------
# 2. all_degs and BTM-level summaries (3.2 lines 38-186)
# ------------------------------------------------------------------------------
msg("building all_degs and BTM-level summaries")
all_degs <- comb_nosub %>%
  filter(organism != "DMD") %>%
  bind_rows(
    comb_nosub %>%
      filter(organism == "DMD", pathogen == "Burn", timepoint == "Day 1") %>%
      mutate(timepoint = "Day 28", pathogen = "DMD", organism = "Mouse",
             treatment = "Control", condition = "DMD_Day 28")
  ) %>%
  select(organism:human_symbol, mean_l2fc:sd, n) %>%
  distinct()

btm_annotation_genes <- read_csv(here("tables", "Gene sets", "btm_annotation_genes.csv"),
                                 show_col_types = FALSE)

dge_btm_process_genes <- all_degs %>%
  rename(symbol = human_symbol) %>%
  ungroup() %>%
  inner_join(btm_annotation_genes, by = "symbol") %>%
  filter(organism %in% c("Human", "Mouse"))

timepoint_map <- dge_btm_process_genes %>%
  filter(pathogen != "DMD") %>%
  select(pathogen, organism, timepoint) %>%
  distinct() %>%
  pivot_wider(names_from = organism, values_from = timepoint, values_fn = list)

dge_btm_process_genes_wide <- dge_btm_process_genes %>%
  filter(pathogen != "DMD") %>%
  select(symbol, mean_l2fc, adj_p_val, t, se, n_participants = n,
         pathogen, organism, timepoint, process, group) %>%
  distinct() %>%
  left_join(timepoint_map, by = "pathogen") %>%
  mutate(opposite_timepoint = if_else(organism == "Human", Mouse, Human)) %>%
  unnest(opposite_timepoint) %>%
  mutate(
    timepoint_human = if_else(organism == "Human", timepoint, opposite_timepoint),
    timepoint_mouse = if_else(organism == "Mouse", timepoint, opposite_timepoint),
    timepoint_comparison = stringr::str_c(timepoint_human, "-", timepoint_mouse)
  ) %>%
  select(-Human, -Mouse, -opposite_timepoint, -timepoint_human, -timepoint_mouse, -timepoint) %>%
  pivot_wider(
    names_from = organism,
    values_from = c(mean_l2fc, adj_p_val, t, se, n_participants),
    values_fn = median
  ) %>%
  mutate(group = fct_relevel(group, immune_order)) %>%
  drop_na(mean_l2fc_Human, mean_l2fc_Mouse) %>%
  inner_join(
    dge_btm_process_genes %>%
      ungroup() %>%
      filter(pathogen == "DMD") %>%
      mutate(organism = "Control") %>%
      select(symbol, mean_l2fc, adj_p_val, t, se, n_participants = n,
             organism, process, group) %>%
      distinct() %>%
      group_by(organism, process) %>%
      pivot_wider(names_from = organism,
                  values_from = c(mean_l2fc, adj_p_val, t, se, n_participants),
                  values_fn = median) %>%
      ungroup() %>%
      mutate(group = fct_relevel(group, immune_order)),
    by = join_by(symbol, process, group)
  )

saveRDS(dge_btm_process_genes_wide,
        here("tables", "Functional analysis",
             "all_human_mouse_dge_btm_process_genes_wide_nosub.rds"))

dge_btm_mean_process <- dge_btm_process_genes %>%
  group_by(organism, pathogen, timepoint, process) %>%
  summarise(mean_log2fc = mean(mean_l2fc, na.rm = TRUE),
            median_log2fc = median(mean_l2fc, na.rm = TRUE),
            sd_log2fc = sd(mean_l2fc, na.rm = TRUE),
            var_log2fc = var(mean_l2fc, na.rm = TRUE),
            n_genes = n(),
            n_participants = dplyr::first(n),
            group = dplyr::first(group),
            subgroup = dplyr::first(subgroup),
            .groups = "drop") %>%
  distinct() %>%
  mutate(condition = paste0(organism, "_", pathogen, "_", timepoint))

# The module-level one-sample t-test p-values are not used by the LEG
# comparison (the LEG analysis uses the GSEA p-values), so rstatix is not
# required here. Keep the columns for schema compatibility.
dge_btm_mean_process <- dge_btm_mean_process %>%
  mutate(p = NA_real_, p_adjust = NA_real_) %>%
  clean_names()

# ------------------------------------------------------------------------------
# 3. GSEA on the non-downsampled human input (3.2 lines 194-323)
# ------------------------------------------------------------------------------
msg("running BTM GSEA on non-downsampled human input")
term2gene <- btm_annotation_genes %>%
  select(process, genes = symbol)

df_genes2GSEA <- all_degs %>%
  distinct() %>%
  select(organism, pathogen, timepoint,
         genes = human_symbol, log2fold_change = mean_l2fc, adj_p_val) %>%
  filter(!is.na(genes), !is.na(log2fold_change)) %>%
  mutate(condition = paste0(organism, "_", pathogen, "_", timepoint),
         log2fold_change_logp = log2fold_change * -log(adj_p_val)) %>%
  select(condition, genes, rank = log2fold_change_logp)

gsea_output <- autoGSEA(df = df_genes2GSEA, TERM2GENE = term2gene,
                        geneset_name = "BTMs")

gsea_results <- gsea_output$gsea %>%
  as.data.frame() %>%
  clean_names() %>%
  rename(process = id) %>%
  filter(!is.na(process)) %>%
  rownames_to_column("del") %>%
  select(-del, -description) %>%
  full_join(
    dge_btm_mean_process %>% rename(p_adjust_mean = p_adjust),
    by = join_by("condition", "process")
  )

saveRDS(gsea_results, here("tables", "Functional analysis",
                           "all_human_mouse_gsea_btm_results_nosub.rds"))

msg("building matched GSEA table")
gsea_results_human <- gsea_results %>%
  filter(organism == "Human", pathogen != "DMD") %>%
  select(-organism) %>%
  distinct() %>%
  rename_with(.fn = ~ stringr::str_c(.x, "_Human"),
              cols = c(enrichment_score:condition, timepoint, mean_log2fc:p_adjust_mean)) %>%
  rename(process = process_Human, gsea_enrichment = gsea_enrichment_Human,
         pathogen = pathogen_Human, group = group_Human, subgroup = subgroup_Human)

gsea_results_mouse <- gsea_results %>%
  filter(organism == "Mouse", pathogen != "DMD") %>%
  select(-organism) %>%
  distinct() %>%
  rename_with(.fn = ~ stringr::str_c(.x, "_Mouse"),
              cols = c(enrichment_score:condition, timepoint, mean_log2fc:p_adjust_mean)) %>%
  rename(process = process_Mouse, gsea_enrichment = gsea_enrichment_Mouse,
         pathogen = pathogen_Mouse, group = group_Mouse, subgroup = subgroup_Mouse)

gsea_results_control <- gsea_results %>%
  filter(organism == "Mouse", pathogen == "DMD") %>%
  mutate(organism = "Control", pathogen = "Control") %>%
  select(-organism, -timepoint, -pathogen) %>%
  distinct() %>%
  rename_with(.fn = ~ stringr::str_c(.x, "_Control"),
              cols = c(enrichment_score:condition, timepoint, mean_log2fc:p_adjust_mean)) %>%
  rename(process = process_Control, gsea_enrichment = gsea_enrichment_Control,
         group = group_Control, subgroup = subgroup_Control)

dge_btm_gsea_mean_wide <- gsea_results_human %>%
  full_join(gsea_results_mouse,
            by = join_by(process, gsea_enrichment, pathogen, group, subgroup)) %>%
  full_join(gsea_results_control,
            by = join_by(process, gsea_enrichment, group, subgroup)) %>%
  drop_na(timepoint_Human, timepoint_Mouse) %>%
  mutate(timepoint_comparison = paste0(timepoint_Human, "-", timepoint_Mouse),
         mean_log2fc_diff = mean_log2fc_Human - mean_log2fc_Mouse,
         weight_human_gsea_fdr = -log10(pmax(p_adjust_Human, 1e-10)),
         weight_mouse_gsea_fdr = -log10(pmax(p_adjust_Mouse, 1e-10)),
         weight_control_gsea_fdr = -log10(pmax(p_adjust_Control, 1e-10)),
         weight_joint_gsea_fdr = sqrt(weight_human_gsea_fdr * weight_mouse_gsea_fdr),
         weight_joint_gsea_fdr_ctrl = sqrt(weight_human_gsea_fdr * weight_control_gsea_fdr),
         se_sq_Human = var_log2fc_Human / n_genes_Human,
         se_sq_Mouse = var_log2fc_Mouse / n_genes_Mouse,
         se_sq_Control = var_log2fc_Control / n_genes_Control,
         var_combined = se_sq_Human + se_sq_Mouse,
         var_combined_ctrl = se_sq_Human + se_sq_Control,
         weight_var_inverse = 1 / var_combined,
         weight_var_inverse_ctrl = 1 / var_combined_ctrl)

saveRDS(dge_btm_gsea_mean_wide,
        here("tables", "Functional analysis",
             "all_human_mouse_dge_btm_gsea_mean_wide_nosub.rds"))

gsea_btm_results_all_matched <- dge_btm_gsea_mean_wide %>%
  tidyr::pivot_longer(
    cols = dplyr::ends_with(c("_Human", "_Mouse", "_Control")),
    names_to = c(".value", "organism"),
    names_sep = "_(?=[^_]+$)"
  )

saveRDS(gsea_btm_results_all_matched,
        here("tables", "Functional analysis",
             "all_human_mouse_gsea_btm_results_matched_nosub.rds"))

# ------------------------------------------------------------------------------
# 4. LEG extraction (3.3 lines 1512-1623)
# ------------------------------------------------------------------------------
msg("extracting LEGs from non-downsampled GSEA")
gsea_btm_results_core <- gsea_btm_results_all_matched %>%
  filter(p_adjust <= 0.25) %>%
  separate_rows(core_enrichment, sep = "/")

gsea_btm_results_core_joined_nosub <- gsea_btm_results_core %>%
  filter(organism == "Human") %>%
  select(pathogen, process, timepoint_comparison,
         gene = core_enrichment,
         set_size_human = set_size,
         p_adjust_human_gsea = p_adjust,
         nes_human = nes) %>%
  mutate(human_core = TRUE) %>%
  full_join(
    gsea_btm_results_core %>%
      filter(organism == "Mouse") %>%
      select(pathogen, process, timepoint_comparison,
             gene = core_enrichment,
             set_size_mouse = set_size,
             p_adjust_mouse_gsea = p_adjust,
             nes_mouse = nes) %>%
      mutate(mouse_core = TRUE),
    by = c("pathogen", "process", "timepoint_comparison", "gene")
  ) %>%
  mutate(
    status = case_when(
      human_core == TRUE & mouse_core == TRUE ~ "Shared",
      human_core == TRUE & is.na(mouse_core) ~ "Human only",
      mouse_core == TRUE & is.na(human_core) ~ "Mouse only",
      TRUE ~ "Not core"
    )
  ) %>%
  arrange(pathogen, timepoint_comparison, process, status) %>%
  inner_join(btm_annotation_genes %>% select(process, group), by = "process") %>%
  distinct()

saveRDS(gsea_btm_results_core_joined_nosub,
        here("tables", "Functional analysis",
             "all_human_mouse_gsea_btm_results_core_joined_nosub.rds"))

# legs_perc (core summary) â€” same code as 3.3
matching_genes <- dge_btm_process_genes_wide %>%
  select(pathogen, human_symbol = symbol) %>%
  distinct()

legs_perc_nosub <- gsea_btm_results_core_joined_nosub %>%
  inner_join(matching_genes, by = join_by(pathogen, gene == human_symbol)) %>%
  distinct() %>%
  group_by(pathogen, timepoint_comparison, process, status) %>%
  summarise(n = n(), .groups = "drop_last", group = dplyr::first(group)) %>%
  mutate(
    percent = (n / sum(n)) * 100,
    ntotal = sum(n),
    percent = round(percent, 0),
    n_mouse_total = sum(n[status %in% c("Mouse only", "Shared")]),
    percent_mouse = dplyr::case_when(
      status %in% c("Mouse only", "Shared") & n_mouse_total > 0 ~ (n / n_mouse_total) * 100,
      TRUE ~ NA_real_
    ),
    percent_mouse = round(percent_mouse, 0)
  ) %>%
  ungroup() %>%
  mutate(
    treatment = dplyr::case_when(
      pathogen %in% c("HepB", "Influenza") ~ "Vaccination",
      pathogen %in% c("S. aureus", "E. coli") ~ "Infection",
      pathogen %in% c("Burn", "Trauma") ~ "Injury",
      TRUE ~ pathogen
    ),
    treatment = fct_relevel(treatment, "Vaccination", "Infection", "Injury")
  ) %>%
  arrange(timepoint_comparison)

saveRDS(legs_perc_nosub,
        here("tables", "Functional analysis",
             "all_human_mouse_gsea_btm_results_core_summary_nosub.rds"))

# df_legs (the table used by the Round 2 denominator analysis)
df_legs <- dge_btm_process_genes_wide %>%
  full_join(
    gsea_btm_results_core_joined_nosub,
    by = join_by(group, process, pathogen, timepoint_comparison, symbol == gene)
  ) %>%
  drop_na(status) %>%
  drop_na(mean_l2fc_Mouse, mean_l2fc_Human) %>%
  inner_join(
    legs_perc_nosub %>% rename(n_status_perc = percent_mouse),
    by = join_by(pathogen, group, process, timepoint_comparison, status)
  ) %>%
  inner_join(
    dge_btm_gsea_mean_wide %>%
      ungroup() %>%
      select(process, group, pathogen, timepoint_comparison, starts_with("nes_")),
    by = join_by(pathogen, group, process, timepoint_comparison)
  ) %>%
  mutate(
    across(starts_with("nes_"), ~ round(.x, 2)),
    status = if_else(is.na(status), "Not core", status)
  ) %>%
  distinct()

# Keep the same universe as the manuscript: modules with at least one Shared LEG
df_legs <- df_legs %>%
  filter(status == "Shared") %>%
  select(pathogen, timepoint_comparison, process, group) %>%
  distinct() %>%
  inner_join(df_legs, by = join_by(pathogen, timepoint_comparison, process, group))

saveRDS(df_legs, here("tables", "Functional analysis",
                      "all_human_mouse_gsea_btm_legs_nosub.rds"))

# ------------------------------------------------------------------------------
# 5. Before/after fractions
# The comparison script restricts both tables to the four matched
# infection/injury conditions and uses the core_summary module mean, which
# is the estimator behind the manuscript's 70.5%. It writes the final CSVs.
source(here('scripts_notebooks', 'round2_shared_leg_compare.R'))
