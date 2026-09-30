# biomarker-analysis

A self-contained demonstration of oncology biomarker analyses and outputs, built
entirely on **synthetic data**. Nothing here derives from a real clinical trial
or contains proprietary or patient information.

## Fictional study: SYNLUNG101

- **Indication:** advanced / metastatic non-small cell lung cancer (NSCLC)
- **Investigational agent:** **SYN-101**, a fictional oral small-molecule
  KRAS G12C inhibitor
- **Comparator:** docetaxel (standard of care), randomized 1:1
- **Biomarker hypothesis (injected signal):** KRAS G12C-mutant tumors respond to
  SYN-101; STK11 / KEAP1 co-mutation confers resistance; RAS-MAPK / bypass
  alterations (KRAS amplification, MET, NRAS, MAP2K1) emerge in ctDNA on
  treatment; EMT and KRAS-signaling transcriptional programs are elevated in
  non-responders; tumor-burden analytes fall and immune activation rises in
  responders.

All data are generated deterministically by
[notebooks/synthetic_data.R](notebooks/synthetic_data.R), which produces a shared
clinical cohort (ADSL / ADRS / ADTTE) plus per-assay generators. Every assay
conditions on the same latent response, so the injected signals are coherent
across modalities.

## Notebooks

| Assay | Notebook | Highlights |
|-------|----------|------------|
| ctDNA | [notebooks/ngs/ctdna.qmd](notebooks/ngs/ctdna.qmd) | Longitudinal tumor fraction, molecular response, detection heatmap, PFS by molecular response, emerging resistance, ctDNA–WES concordance |
| WES | [notebooks/ngs/wes.qmd](notebooks/ngs/wes.qmd) | Driver prevalence, oncoprint, TMB/MSI, STK11/KEAP1 co-mutation, Firth logistic forest, PFS by KRAS G12C / STK11 |
| WTS (RNA-seq) | [notebooks/ngs/wts.qmd](notebooks/ngs/wts.qmd) | DESeq2 volcano + heatmap, Hallmark GSEA (fgsea), ssGSEA signature scores, PFS by signature |
| Soluble | [notebooks/soluble/soluble.qmd](notebooks/soluble/soluble.qmd) | Longitudinal serum analytes, change from baseline, paired Wilcoxon, association with response |
| Flow | [notebooks/flow/flow.qmd](notebooks/flow/flow.qmd) | Immune population trajectories, change from baseline, paired Wilcoxon, subject-level change heatmap |

Each assay is returned in a standard, tool-agnostic layout: tidy long tables for
clinical, ctDNA, soluble, and flow data; a MAF-like variant table plus
copy-number and sample tables for WES; and gene-by-sample count / TPM matrices
for WTS.

## Outputs

All outputs are **contained within each rendered HTML** — no PNG, CSV, or other
sidecar files are written. Render a notebook into its versioned output folder
(`outputs/<subpath>/<date>.<git-hash>/`, or `.../uncommitted/`):

```sh
Rscript notebooks/render_notebook.R notebooks/ngs/ctdna.qmd
```

## Requirements

R 4.5+ with the tidyverse plus `DESeq2`, `fgsea`, `msigdbr`, `GSVA`,
`ComplexHeatmap`, `survminer`, `logistf`, `gt`, and `gtsummary`. Rendering uses
Quarto.
