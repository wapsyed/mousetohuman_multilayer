# 2026-GENE-151 — Round 2 report

**Date:** 17 November 2026  
**Manuscript:** *From mice to humans: a multi-omic predictive framework for translational immunology*  
**Journal:** Genes and Immunity  
**Pipeline:** `mousetohuman_multilayer`  
**Analysis branch:** `main` (commits listed at the end)

---

## 1. Executive summary

This round closed the two critical statistical gaps identified by Referee 1 and aligned the TF definition requested by Referee 2.

| Item | Result |
|---|---|
| Cumulative ablation, RF rank R² | **0.001 → 0.059 → 0.111 → 0.190 → 0.206 → 0.236** |
| Gene-identity control, condition-blocked | **R² = 0.277** (rho = 0.526) |
| Full model, gene-blocked | **R² = 0.060** (RF); 0.070 (LM/lasso) |
| Control, gene-blocked | **R² = 0.002** |
| Shared LEGs, pooled count ratio | **63.3%** of mouse LEGs (95% CI 59.3–69.2); **43.4%** of total LEGs (39.8–49.4) |
| Shared LEGs, module mean | **70.4%** (the published 70.5% is this estimator, not a median) |
| Before vs after downsampling | **61.7% → 63.3%** (mouse); **42.7% → 43.4%** (total); **65.6% → 70.4%** (module mean) |
| Downsampling intervals, 16 conditions | Median 95% CI width **0.51–1.10 log2 units**; **0–5,121** robust genes |
| TF definition | `n_tf_total` = **distinct human TFs** in ChEA3, not binding events |

The central conclusion is unchanged in direction but restated in scope: the annotation layers **predict** human rank and direction, but the gene-identity control matches the full model and transfer to unseen genes is small. This is Ending B.

---

## 2. Key modelling figure

![Key modelling results](Figures/Report_Round2_KeyResults.png)

**Figure 1.** (a) Cumulative out-of-fold R² for human rank transfer, random forest, condition-blocked folds. (b) Full model, gene-identity control and gene-blocked full model on the same R² scale. The control (0.277) exceeds the full model (0.236), and holding out whole genes collapses performance to 0.060.

![Reconciled Fig 7b-d](Modelling/Figures/Fig7bcd_reconciled.png)

**Figure 2.** Reconciled Fig. 7b–d from the saved pooled out-of-fold metrics: (b) shared-LEG classification ROC-AUC in both framings, (c) directional concordance ROC-AUC, and (d) human rank transfer R². Dashed lines mark chance (ROC-AUC 0.5). The composite Fig. 7 still needs this strip inserted in place of panels b–d.

---

## 3. Cumulative layer ablation

Random forest, leave-one-condition-out folds, RNG reset before each workflow (`set.seed(2026)`).

| Feature set | Rank transfer R² | Direction ROC-AUC | Direction PR-AUC | Shared-LEG ROC-AUC | Shared PR-AUC |
|---|---:|---:|---:|---:|---:|
| DGE baseline | 0.001 | 0.511 | 0.730 | 0.460 | 0.856 |
| + sequence | 0.059 | 0.793 | 0.880 | 0.456 | 0.862 |
| + TF | 0.111 | 0.824 | 0.908 | 0.532 | 0.875 |
| + CRE | 0.190 | 0.840 | 0.923 | 0.540 | 0.872 |
| + CTCF | 0.206 | 0.839 | 0.924 | 0.574 | 0.894 |
| + BTM | **0.236** | **0.848** | **0.927** | **0.580** | **0.901** |

The earlier 0.14 → 0.33 series came from an unseeded run and is **not reproducible** under the current code. The final +BTM estimate (0.236) matches the 0.234 reported for the full model, removing the previous inconsistency.

---

## 4. Gene-blocked cross-validation and gene-identity control

| Task | Model | Metric | Value |
|---|---|---|---:|
| Rank transfer | Linear (LM) | R² | 0.070 |
| Rank transfer | Lasso | R² | 0.070 |
| Rank transfer | Random Forest | R² | 0.060 |
| Shared-LEG | Logistic regression | ROC-AUC | 0.572 |
| Shared-LEG | Lasso | ROC-AUC | 0.598 |
| Shared-LEG | Random Forest | ROC-AUC | 0.511 |

| Folds | Predictor | R² | Spearman rho | n |
|---|---|---:|---:|---:|
| Condition-blocked (LOCO) | Mean human rank of the gene in training folds | **0.277** | 0.526 | 8,521 |
| Gene-blocked | Global training mean (no gene identity) | **0.002** | −0.045 | 8,521 |

The control model uses only each gene's mean human rank in the training folds. Under condition-blocked folds it matches and slightly exceeds the full model; under gene-blocked folds it reduces to the global mean. This is the decisive result behind the rewritten conclusion.

---

## 5. Shared-LEG denominators and the origin of 70.5%

The published 67.5–79% (70.5% pooled) is the **unweighted mean of the per-module shared/mouse percentages** (each BTM module weighs the same). The pooled count ratio weights each LEG equally.

| Estimator | Per-condition range | Pooled | Unit weighted equally |
|---|---|---:|---|
| Module mean, shared / mouse LEGs | 66.8–79.9% | **70.4%** | each BTM module |
| Pooled count ratio, shared / mouse LEGs | 57.1–72.2% | **63.3%** | each LEG |
| Pooled count ratio, shared / total LEGs | 34.5–48.3% | **43.4%** | each LEG |

The earlier manuscript called 70.5% a "median"; it is a mean (the median is 71.4% pooled). Manuscript v5 now uses "module-level mean" and reports 63.3%, 43.4% and 70.4% together.

---

## 6. Before vs after downsampling

The non-downsampled analysis uses the six `*_human_dge_limma_degs.rds` tables in place of the `*_human_dge_subsampled_degs.rds` tables, keeps the mouse and DMD control rows unchanged, and reruns the BTM GSEA and LEG extraction. Both analyses are restricted to the same four matched infection/injury conditions and use the same estimators.

![Shared LEG before after](Figures/Supp_SharedLEG_before_after.png)

**Figure 3.** Shared-LEG fractions before (grey) and after (teal) downsampling for (a) the mouse-LEG denominator, (b) the total-LEG denominator and (c) the unweighted module mean.

| Condition | Shared/mouse before | Shared/mouse after | Shared/total before | Shared/total after | Module mean before | Module mean after |
|---|---:|---:|---:|---:|---:|---:|
| Infection, E. coli | 59.0% | 57.1% | 43.7% | 42.0% | 66.6% | 66.8% |
| Infection, S. aureus | 62.0% | 64.7% | 45.2% | 48.3% | 62.0% | 68.9% |
| Injury, burn | 60.3% | 64.5% | 45.0% | 46.0% | 65.3% | 72.5% |
| Injury, trauma | 70.8% | 72.2% | 33.3% | 34.5% | 76.4% | 79.9% |
| **Pooled** | **61.7%** | **63.3%** | **42.7%** | **43.4%** | **65.6%** | **70.4%** |

Downsampling inflates the pooled shared/mouse fraction by **1.6 percentage points**, the shared/total fraction by **0.7 points** and the module mean by **4.8 points**. The qualitative conclusion is unchanged.

---

## 7. Downsampling intervals for all conditions

The original Round 2 block summarised only FLUAD. The same median ± 1.96 SD summary was computed for all 16 condition-specific analyses.

![Downsampling intervals](Figures/Supp_Downsampling_CI_all_conditions.png)

**Figure 4.** (a) Median 95% interval width of the downsampled log2 fold change. (b) Number of genes significant in at least 90% of the 200 iterations. Colours indicate vaccination (blue), infection (orange) and injury (teal).

| Condition | Genes | Median 95% CI width (log2) | Robust genes |
|---|---:|---:|---:|
| Burn_D1 | 14,054 | 1.09 | 2,582 |
| Burn_D3 | 14,054 | 1.07 | 3,745 |
| Burn_D7 | 14,054 | 1.09 | 4,294 |
| Burn_Early | 14,054 | 1.05 | 3,247 |
| Ecoli_24h | 8,614 | 0.83 | 2,603 |
| EngerixB_Day1 | 10,597 | 0.51 | 0 |
| EngerixB_Day3 | 10,597 | 0.51 | 0 |
| EngerixB_Day7 | 10,597 | 0.66 | 296 |
| FLUADD Day 1 | 10,132 | 0.81 | 424 |
| FLUADD Day 3 | 10,132 | 0.80 | 0 |
| FLUADD Day 7 | 10,132 | 0.84 | 0 |
| Saureus_Day1 | 8,997 | 1.10 | 2,190 |
| Trauma_D1 | 13,702 | 0.79 | 4,727 |
| Trauma_D3 | 13,702 | 0.84 | 4,542 |
| Trauma_D7 | 13,702 | 0.84 | 4,480 |
| Trauma_Early | 13,702 | 0.86 | 5,121 |

---

## 8. Partial correlations

Covariates: mean baseline expression (limma AveExpr), CDS length and CDS GC content. n = 727 genes with complete covariates.

| Feature | rho raw | Partial rho | 95% CI | p |
|---|---:|---:|---|---:|
| Protein identity | −0.019 | −0.021 | −0.086 to 0.046 | 0.579 |
| Kimura distance | 0.051 | 0.051 | −0.015 to 0.123 | 0.174 |
| Total TFs | −0.038 | −0.042 | −0.111 to 0.026 | 0.264 |
| Shared TFs | −0.030 | −0.040 | −0.110 to 0.030 | 0.280 |
| PLS | 0.026 | 0.021 | −0.054 to 0.096 | 0.572 |
| pELS | 0.004 | −0.010 | −0.086 to 0.064 | 0.798 |
| dELS | 0.030 | 0.023 | −0.050 to 0.095 | 0.533 |

No association survives adjustment; every interval includes zero.

---

## 9. Prevalence and lift

| Task | Prevalence | PR-AUC | Lift |
|---|---:|---:|---:|
| Directional concordance | 0.692 | 0.927 | 1.34 |
| Shared-LEG classification | 0.862 | 0.901 | 1.05 |

Shared-LEG PR-AUC is only 5% above the no-skill baseline, confirming that 0.915 "reads as strong" but is not.

---

## 10. TF definition

`n_tf_total` is the number of **distinct human transcription factors** annotated to the gene in the **ChEA3** ChIP-seq-derived TF–target matrix (human-specific + shared TFs). It is **not** a count of binding events. `pct_tf_shared` is the percentage of those distinct human TFs also annotated to the mouse orthologue.

This definition is now consistent in `CODEBOOK.md`, `METHODOLOGY.md`, the manuscript Methods, the response letter (R2-1) and the figure legends.

---

## 11. Manuscript and response changes

- **Manuscript v5:** before/after sentence in the shared-LEG paragraph; all-condition CI range in the downsampling paragraph; Methods now define the 95% interval (median ± 1.96 SD) and describe the non-downsampled GSEA/LEG comparison; ChEA3 distinct-TF definition; new Supplementary Fig. S8 and S9 captions; Supplementary Table 2 and 3 captions; references added.
- **METHODOLOGY.md:** updated with the interval definition, the before/after comparison and the two denominator definitions.
- **Clean manuscript v5:** same content with the red colour removed (`09-11-26_..._Clean_v5.docx`).
- **Response letter:** cleaned to **9 pages, 0 `NOTE TO AUTHORS` blocks and 0 placeholders**; R1-1 is **ADDRESSED**; the before/after values and the all-condition CI range are reported; R2-1 names ChEA3 and distinct TFs; the citation audit is summarised in Supplementary Table 8.
- **Supplementary Tables 4–8:** cumulative ablation, gene-blocked/control, partial correlations, prevalence/lift and citation audit.
- **Fig. 7b–d:** reconciled panel generated from the saved metrics (`Fig7bcd_reconciled.png`), with pooled out-of-fold values and chance lines. The composite Fig. 7 still needs this strip inserted in place of panels b–d.
- **Supplementary Fig. S7:** the source figure is not in the repository; the label correction is a manual replacement in the supplement.
- **Analysis Results report:** new section with the before/after table and the all-condition CI table.

---

## 12. Status of the remaining items

| Item | Status |
|---|---|
| Response letter placeholders and `NOTE TO AUTHORS` | **Done** — 0 remaining; clean response is 9 pages |
| Citation audit (R1-M3) | **Done** at the level of Supplementary Table 8; Brubaker 2019 and Watanabe 2004 are present in the reference list |
| Fig. 7b reconciliation | **Done** — `Fig7bcd_reconciled.png` uses the saved pooled metrics; insert the strip into the composite |
| Fig. 7a and Supplementary Fig. S7 | **Manual** — the composite Fig. 7 and the S7 source are assembled outside the repository; replace the S7 task labels in the supplement |
| Fold-level spread for the ablation | **Not run** — optional; the reviewer asked for point estimates, not intervals |
| `sessionInfo()` and release tag | **Done** — `Round2_sessionInfo.txt`, tag `v2.0.0-round2` |
| `renv::snapshot()` | **Not run** — `renv` is not available in the active R library; the existing `renv.lock` remains the pinned reference |
| Site rebuild | **Not run** — Python is not available in the active environment |

---

## 13. Files and commits

**Key outputs**

| File | Content |
|---|---|
| `Modelling/Tables/round2_ablation_cumulative.csv` | Seeded cumulative ablation |
| `Modelling/Tables/round2_gene_blocked_cv.csv` | Gene-blocked CV |
| `Modelling/Tables/round2_control_model.csv` | Gene-identity control |
| `Modelling/Tables/round2_partial_correlations.csv` | Partial correlations |
| `Modelling/Tables/round2_prevalence.csv` | Prevalence and lift |
| `tables/Functional analysis/round2_shared_leg_denominators*.csv` | Both denominators |
| `tables/Functional analysis/round2_shared_leg_before_after.csv` | Before/after per condition |
| `tables/Functional analysis/round2_shared_leg_before_after_pooled.csv` | Before/after pooled |
| `tables/Differential gene expression/round2_downsampling_ci_all_conditions.csv` | 16-condition intervals |
| `Figures/Report_Round2_KeyResults.png` | Key modelling figure |
| `Figures/Supp_SharedLEG_before_after.png` | Supplementary Fig. S8 |
| `Figures/Supp_Downsampling_CI_all_conditions.png` | Supplementary Fig. S9 |
| `Modelling/Figures/Fig7bcd_reconciled.png` | Reconciled Fig. 7b–d strip |
| `Article_MiceToHumans/Round 2/Supplementary_Tables_4_8.docx` | Supplementary Tables 4–8 |
| `Article_MiceToHumans/Round 2/08-11-26_..._Response...docx` | Clean response letter, 9 pages, 0 notes/placeholders |

**Scripts**

- `scripts_notebooks/6_Statistical_Modelling.Rmd` — seeded ablation, gene-blocked CV, control, partial correlations.
- `scripts_notebooks/round2_reseed_run.R` — standalone seeded ablation/gene-blocked/control runner.
- `scripts_notebooks/round2_nosub_leg.R` — non-downsampled GSEA/LEG pipeline.
- `scripts_notebooks/round2_shared_leg_compare.R` — before/after comparison.
- `scripts_notebooks/2_Differential_Gene_Expression.Rmd` — all-condition downsampling CIs.
- `scripts_notebooks/3.2_Compute_GSEA.Rmd` — non-downsampled GSEA input section.
- `scripts_notebooks/3.3_Functional_Analyses.Rmd` — before/after section and figure references.

**Commits and tag**

- `9844980` — pipeline: non-downsampled shared-LEG comparison and all-condition CIs.
- `3cbd91d` — manuscript, response letter and analysis report.
- `a5964b3` — supplementary figures and mobile report.
- `7e6394c` — supplementary figures S8–S9, tables 2–3 and report PDF.
- `a8f51e7` — methodology and report update.
- `c6c28fc` — sessionInfo and tag **v2.0.0-round2**.
- `6e31791` — clean response letter, citation audit tables and reconciled Fig. 7b–d.

---

*Report generated on 17 November 2026 from the committed working tree.*
