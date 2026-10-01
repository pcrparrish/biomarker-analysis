# Title:    synthetic_data.R
# Purpose:  Generate 100% SYNTHETIC biomarker data for the SYNLUNG101 demo, a
#           fictional oncology study of the investigational oral small-molecule
#           KRAS G12C inhibitor "SYN-101" in advanced NSCLC. Provides a shared
#           clinical-cohort generator plus per-assay generators (ctDNA, WES,
#           WTS, soluble, flow, IHC) that all condition on the same latent
#           response, so injected signals are coherent across assays.
#
# NONE OF THIS DATA IS REAL. No real patients, no proprietary information, and
# no association with any actual clinical trial. Each assay is returned in a
# standard, tool-agnostic layout: tidy long tables for clinical, ctDNA, soluble,
# flow and IHC data; a MAF-like variant table plus copy-number and sample tables
# for WES; and gene-by-sample count / TPM matrices for WTS. Deterministic
# response/resistance signals are injected so the demo outputs contain
# non-degenerate, significant hits.

library(tidyverse)

# =============================================================================
# Study constants
# =============================================================================
STUDY_ID <- "SYNLUNG101"
DRUG_NAME <- "SYN-101"        # fictional oral small-molecule KRAS G12C inhibitor
COMPARATOR <- "Docetaxel"     # standard-of-care comparator

# =============================================================================
# Shared display helpers (mirrors the reference ngs_helpers.R)
# =============================================================================

# Boxplot sample-size annotation (N= per group), placed just above each group's
# maximum value. Add top headroom via the plot's y-scale so it isn't clipped.
add_count_label <- function(p, y = NULL, vjust = -0.8, size = 3.2) {
  fn <- if (is.null(y)) {
    function(x) data.frame(y = max(x, na.rm = TRUE),
                           label = paste0("N=", sum(!is.na(x))))
  } else {
    function(x) data.frame(y = y, label = paste0("N=", sum(!is.na(x))))
  }
  p + ggplot2::stat_summary(fun.data = fn, geom = "text", vjust = vjust,
                            size = size, color = "black")
}

# Format continuous numbers to `digits` significant figures for display; leave
# whole numbers (counts / N) exact. Uses "g" formatting so very small values
# (e.g. tiny p-values / FDRs) render in scientific notation.
fmt_sig <- function(x, digits = 3) {
  x <- suppressWarnings(as.numeric(x))
  dplyr::if_else(is.na(x), NA_character_,
                 dplyr::if_else(x == round(x), as.character(x),
                                formatC(signif(x, digits), format = "g",
                                        digits = digits)))
}

# =============================================================================
# NSCLC gene panels
# =============================================================================
# Canonical NSCLC driver / co-mutation genes profiled by the fictional panel.
nsclc_drivers <- c("KRAS", "EGFR", "TP53", "STK11", "KEAP1", "BRAF", "MET",
                   "ERBB2", "PIK3CA", "NF1", "RB1", "CDKN2A", "SMARCA4",
                   "ARID1A", "NRAS", "MAP2K1", "PTEN", "RBM10", "KMT2D",
                   "ALK", "ROS1", "RET")

# Approximate baseline prevalence in NSCLC adenocarcinoma (synthetic, rounded).
driver_prevalence <- c(
  KRAS = 0.32, TP53 = 0.50, EGFR = 0.14, STK11 = 0.17, KEAP1 = 0.20,
  BRAF = 0.07, MET = 0.05, ERBB2 = 0.03, PIK3CA = 0.08, NF1 = 0.10,
  RB1 = 0.07, CDKN2A = 0.11, SMARCA4 = 0.08, ARID1A = 0.08, NRAS = 0.02,
  MAP2K1 = 0.02, PTEN = 0.05, RBM10 = 0.09, KMT2D = 0.07,
  ALK = 0.04, ROS1 = 0.02, RET = 0.02
)

# ctDNA resistance genes that can emerge on treatment (bypass / RAS-MAPK
# reactivation to the KRAS G12C inhibitor).
resistance_genes <- c("KRAS_amp", "MET", "NRAS", "MAP2K1", "EGFR", "PIK3CA")

# =============================================================================
# Shared synthetic clinical cohort (ADSL / ADRS / ADTTE)
# =============================================================================
# Deterministic in `seed`, so every notebook that calls make_nsclc_cohort(seed)
# gets the identical cohort. Response is a latent variable driven by arm and the
# KRAS G12C / STK11 / KEAP1 genotype; survival endpoints are conditioned on it.
make_nsclc_cohort <- function(n = 140, seed = 101) {
  set.seed(seed)
  subjid <- sprintf("%s-%04d", STUDY_ID, seq_len(n))

  armcd <- sample(c("A", "B"), n, replace = TRUE)

  # KRAS genotype: G12C (targetable), other KRAS, or wild-type.
  kras_state <- sample(c("G12C", "other", "WT"), n, replace = TRUE,
                       prob = c(0.13, 0.19, 0.68))
  # STK11 / KEAP1 co-mutate preferentially with KRAS (synthetic bump).
  kras_any <- kras_state != "WT"
  stk11_mut <- runif(n) < if_else(kras_any, 0.30, 0.10)
  keap1_mut <- runif(n) < if_else(kras_any, 0.34, 0.12)

  # Latent response probability: SYN-101 works in KRAS G12C tumors; STK11/KEAP1
  # co-mutation confers resistance; docetaxel arm has a modest generic ORR.
  p_resp <- 0.10 +
    if_else(armcd == "A" & kras_state == "G12C", 0.55, 0) +
    if_else(armcd == "A" & kras_state == "other", 0.05, 0) +
    if_else(armcd == "B", 0.06, 0) -
    if_else(stk11_mut, 0.14, 0) -
    if_else(keap1_mut, 0.12, 0)
  p_resp <- pmin(pmax(p_resp, 0.02), 0.9)
  responder <- runif(n) < p_resp

  bor <- if_else(
    responder,
    sample(c("CR", "PR"), n, replace = TRUE, prob = c(0.1, 0.9)),
    sample(c("SD", "PD", "NE"), n, replace = TRUE, prob = c(0.45, 0.45, 0.10))
  )

  # Endpoints: responders have longer PFS / OS.
  pfs_scale <- if_else(responder, 9, 3.2)
  os_scale <- if_else(responder, 20, 9)
  pfs_time <- round(rexp(n, rate = 1 / pfs_scale) + 0.7, 1)
  os_time <- round(rexp(n, rate = 1 / os_scale) + 1.5, 1)

  adsl <- tibble(
    STUDYID = STUDY_ID,
    SUBJID = subjid,
    USUBJID = paste(STUDY_ID, subjid, sep = "-"),
    SITEID = sprintf("%03d", sample(101:130, n, replace = TRUE)),
    ARMCD = armcd,
    ARM = if_else(armcd == "A", DRUG_NAME, COMPARATOR),
    TRT01A = if_else(armcd == "A", paste0(DRUG_NAME, " 200 mg QD"),
                     paste0(COMPARATOR, " 75 mg/m2 Q3W")),
    AGE = round(rnorm(n, 65, 9)),
    SEX = sample(c("M", "F"), n, replace = TRUE, prob = c(0.55, 0.45)),
    RACE = sample(c("WHITE", "ASIAN", "BLACK OR AFRICAN AMERICAN", "OTHER"),
                  n, replace = TRUE, prob = c(0.68, 0.18, 0.09, 0.05)),
    histology = sample(c("Adenocarcinoma", "Squamous"), n, replace = TRUE,
                       prob = c(0.78, 0.22)),
    smoking = sample(c("Former", "Current", "Never"), n, replace = TRUE,
                     prob = c(0.55, 0.30, 0.15)),
    pdl1_tps = round(pmin(pmax(rnorm(n, 35, 30), 0), 100)),
    kras_state = kras_state,
    kras_g12c = if_else(kras_state == "G12C", "Mutant", "Wild-type"),
    stk11_mut = if_else(stk11_mut, "Mutant", "Wild-type"),
    keap1_mut = if_else(keap1_mut, "Mutant", "Wild-type"),
    TRTSDT = as.Date("2025-01-01") + sample(0:180, n, replace = TRUE),
    responder = responder,
    BOR = bor,
    response = case_when(bor %in% c("CR", "PR") ~ "Responder",
                         bor == "NE" ~ "NE",
                         TRUE ~ "Non-responder"),
    ITTFL = "Y", SAFFL = "Y", BIOMFL = "Y"
  )

  adrs <- adsl |>
    transmute(STUDYID, USUBJID, SUBJID,
              PARAMCD = "BOR",
              PARAM = "Best Overall Response (RECIST 1.1, BICR)",
              AVISIT = "End of Treatment",
              AVALC = BOR, responder)

  adtte <- bind_rows(
    adsl |> transmute(STUDYID, USUBJID, SUBJID, PARAMCD = "PFS",
                      PARAM = "Progression-Free Survival",
                      AVAL = pfs_time,
                      CNSR = if_else(responder,
                                     sample(0:1, n(), TRUE, c(0.55, 0.45)),
                                     sample(0:1, n(), TRUE, c(0.8, 0.2)))),
    adsl |> transmute(STUDYID, USUBJID, SUBJID, PARAMCD = "OS",
                      PARAM = "Overall Survival",
                      AVAL = os_time,
                      CNSR = if_else(responder,
                                     sample(0:1, n(), TRUE, c(0.4, 0.6)),
                                     sample(0:1, n(), TRUE, c(0.65, 0.35))))
  ) |>
    left_join(distinct(adsl, USUBJID, ARM), join_by(USUBJID)) |>
    dplyr::rename(TRTP = ARM)

  list(adsl = adsl, adrs = adrs, adtte = adtte)
}

# =============================================================================
# WES: baseline tumor variants, copy number, TMB, MSI (tidy tables)
# =============================================================================
# Returns a list of tidy tables:
#   $variants  one row per called variant (MAF-like)
#   $cnv       one row per copy-number alteration
#   $sample    one row per subject (TMB, MSI)
# Response signal is carried through the shared cohort: KRAS G12C tumors are
# response-enriched; STK11 / KEAP1 mutant tumors are resistance-enriched. The
# cohort's genotype is placed deterministically; remaining genes are drawn at
# their baseline prevalence.
make_synthetic_wes <- function(cohort, seed = 401) {
  set.seed(seed)
  adsl <- cohort$adsl

  impact_pool <- c("HIGH", "MODERATE", "LOW")
  mut_types <- c("Missense", "Nonsense", "Frameshift", "Splice site",
                 "In-frame indel")

  # Genes drawn at their background prevalence (excluding the three story genes
  # that are placed from the cohort genotype).
  bg_genes <- base::setdiff(names(driver_prevalence), c("KRAS", "STK11", "KEAP1"))

  bg_calls <- tidyr::expand_grid(SUBJID = adsl$SUBJID, gene = bg_genes) |>
    left_join(select(adsl, SUBJID, responder), join_by(SUBJID)) |>
    mutate(
      p = driver_prevalence[gene],
      # Mild resistance signal: NF1 / KEAP1-pathway hits enriched in non-responders.
      p = if_else(gene %in% c("NF1") & !responder, pmin(p * 1.6, 0.6), p),
      mutated = runif(n()) < p
    ) |>
    filter(mutated) |>
    select(SUBJID, gene)

  # Story genes placed from the cohort genotype.
  kras_calls <- adsl |>
    filter(kras_state != "WT") |>
    transmute(SUBJID, gene = "KRAS", kras_state)
  stk11_calls <- adsl |> filter(stk11_mut == "Mutant") |>
    transmute(SUBJID, gene = "STK11", kras_state = NA_character_)
  keap1_calls <- adsl |> filter(keap1_mut == "Mutant") |>
    transmute(SUBJID, gene = "KEAP1", kras_state = NA_character_)

  variants <- bind_rows(
    mutate(bg_calls, kras_state = NA_character_),
    kras_calls, stk11_calls, keap1_calls
  ) |>
    mutate(
      protein_change = case_when(
        gene == "KRAS" & kras_state == "G12C" ~ "p.G12C",
        gene == "KRAS" ~ sample(c("p.G12V", "p.G12D", "p.G13D", "p.Q61H"),
                                n(), replace = TRUE),
        gene == "STK11" ~ sample(c("p.Q37*", "p.W332*", "p.D194fs"),
                                 n(), replace = TRUE),
        gene == "KEAP1" ~ sample(c("p.R320Q", "p.G333C", "p.R470C"),
                                 n(), replace = TRUE),
        gene == "EGFR" ~ sample(c("p.L858R", "p.E746_A750del", "p.T790M"),
                                n(), replace = TRUE),
        gene == "BRAF" ~ sample(c("p.V600E", "p.G469A"), n(), replace = TRUE),
        TRUE ~ sprintf("p.%s%d%s",
                       sample(c("R", "E", "L", "G", "P", "H"), n(), TRUE),
                       sample(50:900, n(), TRUE),
                       sample(c("*", "fs", "H", "Q", "K"), n(), TRUE))
      ),
      somatic_status = sample(c("somatic", "germline", "somatic putative CHIP"),
                              n(), replace = TRUE, prob = c(0.84, 0.08, 0.08)),
      impact = case_when(
        gene %in% c("KRAS", "EGFR", "BRAF") ~ "HIGH",
        str_detect(protein_change, "\\*|fs") ~ "HIGH",
        TRUE ~ sample(impact_pool, n(), replace = TRUE, prob = c(0.3, 0.5, 0.2))
      ),
      mutation_type = case_when(
        str_detect(protein_change, "\\*") ~ "Nonsense",
        str_detect(protein_change, "fs") ~ "Frameshift",
        str_detect(protein_change, "del") ~ "In-frame indel",
        TRUE ~ sample(mut_types, n(), replace = TRUE)
      ),
      variant_type = if_else(mutation_type == "In-frame indel", "INDEL", "SNV"),
      vaf = round(runif(n(), 5, 75), 1)
    ) |>
    select(SUBJID, gene, protein_change, mutation_type, variant_type,
           impact, vaf, somatic_status) |>
    arrange(SUBJID, gene)

  # Copy-number alterations (amplification / deletion), incl. MET amp enriched
  # in non-responders as a resistance correlate.
  cnv <- tidyr::expand_grid(
      SUBJID = adsl$SUBJID, gene = c("MET", "MYC", "CDKN2A", "EGFR", "KRAS")
    ) |>
    left_join(select(adsl, SUBJID, responder), join_by(SUBJID)) |>
    mutate(p_cn = if_else(gene == "MET" & !responder, 0.14, 0.06),
           hit = runif(n()) < p_cn) |>
    filter(hit) |>
    mutate(
      copy_type = if_else(gene == "CDKN2A", "LOSS", "GAIN"),
      copy_number = if_else(copy_type == "GAIN",
                            sample(4:20, n(), replace = TRUE),
                            sample(0:1, n(), replace = TRUE))
    ) |>
    select(SUBJID, gene, copy_type, copy_number) |>
    arrange(SUBJID, gene)

  # Sample-level TMB (higher in smokers) and MSI, one row per subject.
  sample <- adsl |>
    transmute(
      SUBJID,
      tmb = round(rgamma(n(), shape = 2,
                         scale = if_else(smoking == "Never", 2, 4)), 1),
      msi = sample(c("MSS", "MSI-H"), n(), replace = TRUE, prob = c(0.97, 0.03))
    )

  list(variants = variants, cnv = cnv, sample = sample)
}

# =============================================================================
# WTS: baseline tumor expression as gene-by-sample count and TPM matrices
# =============================================================================
# Returns a list of two numeric matrices (genes in rows, subjects in columns):
#   $counts  raw gene expression counts (integer)
#   $tpm     transcripts per million
# Gene universe = MSigDB Hallmark symbols (so GSEA / ssGSEA are meaningful) plus
# named NSCLC genes. Signal: HALLMARK_KRAS_SIGNALING_UP and
# HALLMARK_EPITHELIAL_MESENCHYMAL_TRANSITION programs are up in non-responders;
# a curated MAPK-output / EMT / proliferation panel is up in non-responders.
make_synthetic_wts <- function(cohort, seed = 501) {
  set.seed(seed)
  adsl <- cohort$adsl

  hallmark <- msigdbr::msigdbr(species = "Homo sapiens", collection = "H")
  named_genes <- c("KRAS", "DUSP6", "SPRY4", "ETV4", "ETV5", "PHLDA1", "EPHA2",
                   "MKI67", "VIM", "FN1", "ZEB1", "SNAI2", "CDH2", "AXL",
                   "MET", "EGFR", "STK11", "KEAP1", "NFE2L2", "NQO1", "GCLC",
                   "TP63", "NKX2-1", "NAPSA")
  genes <- base::union(unique(hallmark$gene_symbol), named_genes)

  up_sets <- c("HALLMARK_KRAS_SIGNALING_UP",
               "HALLMARK_EPITHELIAL_MESENCHYMAL_TRANSITION")
  up_genes <- hallmark |> filter(gs_name %in% up_sets) |>
    pull(gene_symbol) |> unique()

  # Curated marker panel with a stronger per-gene signal.
  signal <- c(DUSP6 = 1.7, SPRY4 = 1.6, ETV4 = 1.6, ETV5 = 1.5, PHLDA1 = 1.5,
              MKI67 = 1.4, VIM = 1.6, FN1 = 1.5, ZEB1 = 1.5, AXL = 1.6)

  gene_base <- tibble(
    gene = genes,
    log2_mean = rnorm(length(genes), 6, 2),
    dispersion = runif(length(genes), 0.1, 0.5)
  )

  counts <- tidyr::expand_grid(SUBJID = adsl$SUBJID, gene = genes) |>
    left_join(gene_base, join_by(gene)) |>
    left_join(select(adsl, SUBJID, responder), join_by(SUBJID)) |>
    mutate(
      fold = case_when(
        gene %in% names(signal) & !responder ~ signal[gene],
        gene %in% up_genes & !responder ~ 1.25,
        TRUE ~ 1
      ),
      fold = replace_na(fold, 1),
      mu = 2^log2_mean * fold,
      raw = rnbinom(n(), mu = mu, size = 1 / dispersion),
      raw = replace_na(raw, 0L)
    ) |>
    mutate(tpm = round(1e6 * raw / sum(raw), 3), .by = SUBJID)

  count_mat <- counts |>
    select(gene, SUBJID, raw) |>
    pivot_wider(names_from = SUBJID, values_from = raw) |>
    tibble::column_to_rownames("gene") |>
    as.matrix()
  storage.mode(count_mat) <- "integer"

  tpm_mat <- counts |>
    select(gene, SUBJID, tpm) |>
    pivot_wider(names_from = SUBJID, values_from = tpm) |>
    tibble::column_to_rownames("gene") |>
    as.matrix()

  list(counts = count_mat, tpm = tpm_mat)
}

# =============================================================================
# ctDNA: longitudinal burden + variant tables (tidy)
# =============================================================================
# Fully synthetic ctDNA over Baseline / Week 6 / Week 12 / EOT. Responders clear
# burden and lose driver mutations; non-responders rise and ACQUIRE resistance
# alterations (KRAS amplification, MET, NRAS, MAP2K1 emerging on treatment).
make_synthetic_ctdna <- function(cohort, seed = 701) {
  set.seed(seed)
  adsl <- cohort$adsl
  n <- nrow(adsl)
  tp_levels <- c("Baseline", "Week 6", "Week 12", "EOT")

  base <- adsl |>
    transmute(SUBJID, ARM, response, responder, kras_state, stk11_mut, keap1_mut,
              tf0 = pmax(0.05, rlnorm(n, log(6), 0.8)),
              vaf0 = pmax(0.05, rlnorm(n, log(5), 0.8)))

  burden <- tidyr::expand_grid(SUBJID = adsl$SUBJID, timepoint = tp_levels) |>
    left_join(base, join_by(SUBJID)) |>
    mutate(
      timepoint = factor(timepoint, levels = tp_levels),
      tp_idx = as.integer(timepoint) - 1L,
      trend = if_else(responder, 0.45, 1.35)^tp_idx,
      tf_score = round(pmax(0, tf0 * trend * exp(rnorm(n(), 0, 0.15))), 2),
      max_vaf = round(pmax(0, vaf0 * trend * exp(rnorm(n(), 0, 0.15))), 2),
      tf_detect = if_else(tf_score >= 0.5, "Detected", "Not Detected")
    ) |>
    select(SUBJID, timepoint, ARM, response, responder,
           tf_score, max_vaf, tf_detect)

  # Baseline driver mutations mirror the cohort genotype plus a few common genes.
  ctdna_genes <- c("KRAS", "TP53", "EGFR", "STK11", "KEAP1", "BRAF", "PIK3CA")
  base_mut <- adsl |>
    transmute(SUBJID,
              KRAS = kras_state != "WT",
              STK11 = stk11_mut == "Mutant",
              KEAP1 = keap1_mut == "Mutant",
              TP53 = runif(n) < 0.50,
              EGFR = runif(n) < 0.14,
              BRAF = runif(n) < 0.07,
              PIK3CA = runif(n) < 0.08) |>
    pivot_longer(-SUBJID, names_to = "gene", values_to = "base_mut")

  variants <- tidyr::expand_grid(SUBJID = adsl$SUBJID, gene = ctdna_genes,
                                 timepoint = tp_levels) |>
    left_join(select(base, SUBJID, responder), join_by(SUBJID)) |>
    left_join(base_mut, join_by(SUBJID, gene)) |>
    mutate(timepoint = factor(timepoint, levels = tp_levels),
           tp_idx = as.integer(timepoint) - 1L) |>
    mutate(
      p_clear = if_else(responder, 0.30 * tp_idx, 0),
      mutated = case_when(
        base_mut & runif(n()) < p_clear ~ FALSE,
        TRUE ~ base_mut
      ),
      .by = c(SUBJID, gene)
    ) |>
    left_join(select(adsl, SUBJID, ARM, response), join_by(SUBJID)) |>
    select(SUBJID, timepoint, ARM, response, gene, mutated)

  # Emergent resistance alterations: appear only on treatment, mostly in
  # non-responders, growing with time.
  resist <- tidyr::expand_grid(SUBJID = adsl$SUBJID, gene = resistance_genes,
                               timepoint = tp_levels) |>
    left_join(select(base, SUBJID, responder), join_by(SUBJID)) |>
    mutate(timepoint = factor(timepoint, levels = tp_levels),
           tp_idx = as.integer(timepoint) - 1L,
           p_emerge = if_else(!responder, 0.10 * tp_idx, 0.01 * tp_idx),
           emerged = runif(n()) < p_emerge) |>
    left_join(select(adsl, SUBJID, ARM, response), join_by(SUBJID)) |>
    select(SUBJID, timepoint, ARM, response, gene, emerged)

  list(burden = burden, variants = variants, resistance = resist)
}

# =============================================================================
# ctDNA-vs-WES concordance (per-gene PPA / NPA / OPA with 95% CI)
# =============================================================================
# Baseline ctDNA driver calls paired with a correlated synthetic WES call set
# (WES treated as the orthogonal reference), so the concordance TLF is
# non-degenerate. Both derive from the same cohort genotype plus assay noise.
ctdna_wes_concordance <- function(cohort, seed = 801,
                                  key_genes = c("KRAS", "TP53", "EGFR",
                                                "STK11", "KEAP1", "BRAF")) {
  set.seed(seed)
  adsl <- cohort$adsl
  n <- nrow(adsl)

  truth <- adsl |>
    transmute(SUBJID,
              KRAS = kras_state != "WT",
              STK11 = stk11_mut == "Mutant",
              KEAP1 = keap1_mut == "Mutant",
              TP53 = runif(n) < 0.50,
              EGFR = runif(n) < 0.14,
              BRAF = runif(n) < 0.07) |>
    pivot_longer(-SUBJID, names_to = "gene", values_to = "truth")

  ci <- function(x, m) if (m == 0) c(NA, NA) else stats::binom.test(x, m)$conf.int

  truth |>
    filter(gene %in% key_genes) |>
    mutate(
      # Detection sensitivity: ctDNA shed-dependent (~0.85), WES ~0.90.
      ctdna_mut = if_else(truth, runif(n()) < 0.85, runif(n()) < 0.05),
      wes_mut   = if_else(truth, runif(n()) < 0.90, runif(n()) < 0.04)
    ) |>
    summarise(
      n = n(),
      a = sum(wes_mut & ctdna_mut), b = sum(wes_mut & !ctdna_mut),
      c = sum(!wes_mut & ctdna_mut), d = sum(!wes_mut & !ctdna_mut),
      .by = gene
    ) |>
    mutate(
      ppa = 100 * a / (a + b), npa = 100 * d / (c + d), opa = 100 * (a + d) / n,
      ppa_ci = purrr::map2(a, a + b, ci), npa_ci = purrr::map2(d, c + d, ci),
      opa_ci = purrr::map2(a + d, n, ci),
      ppa_lo = 100 * purrr::map_dbl(ppa_ci, 1), ppa_hi = 100 * purrr::map_dbl(ppa_ci, 2),
      npa_lo = 100 * purrr::map_dbl(npa_ci, 1), npa_hi = 100 * purrr::map_dbl(npa_ci, 2),
      opa_lo = 100 * purrr::map_dbl(opa_ci, 1), opa_hi = 100 * purrr::map_dbl(opa_ci, 2)
    ) |>
    select(gene, ppa, ppa_lo, ppa_hi, npa, npa_lo, npa_hi, opa, opa_lo, opa_hi) |>
    arrange(desc(opa))
}

# =============================================================================
# Soluble analytes: longitudinal serum protein / cytokine concentrations
# =============================================================================
# Signal: tumor-burden markers (CEA, CYFRA 21-1) and IL-8 decline on treatment
# in responders; HGF and IL-6 rise in non-responders (inflammation / bypass).
make_synthetic_soluble <- function(cohort, seed = 601) {
  set.seed(seed)
  adsl <- cohort$adsl

  visits <- tibble(
    visit = c("C1D1", "C1D15", "C2D1", "C3D1", "EOT"),
    day = c(0, 14, 21, 42, 84)
  )

  analytes <- tribble(
    ~analyte,       ~unit,    ~base_log,  ~lloq,  ~direction,
    "CEA",          "ng/mL",   log(8),    0.5,    "down_resp",
    "CYFRA 21-1",   "ng/mL",   log(3.5),  0.3,    "down_resp",
    "IL-8",         "pg/mL",   log(25),   1.0,    "down_resp",
    "HGF",          "pg/mL",   log(800),  20,     "up_nonresp",
    "IL-6",         "pg/mL",   log(6),    0.5,    "up_nonresp",
    "VEGF",         "pg/mL",   log(120),  5,      "flat",
    "CXCL10",       "pg/mL",   log(180),  5,      "flat"
  )

  base <- adsl |>
    select(SUBJID, ARM, response, responder) |>
    tidyr::expand_grid(analytes) |>
    mutate(subj_offset = rnorm(n(), 0, 0.4))

  base |>
    tidyr::expand_grid(visits) |>
    mutate(
      tp_idx = match(visit, c("C1D1", "C1D15", "C2D1", "C3D1", "EOT")) - 1L,
      log_fold = case_when(
        direction == "down_resp" & responder ~ -0.28 * tp_idx,
        direction == "up_nonresp" & !responder ~ 0.25 * tp_idx,
        TRUE ~ 0
      ),
      conc = exp(base_log + subj_offset + log_fold + rnorm(n(), 0, 0.18)),
      conc = pmax(conc, lloq),
      concentration = round(conc, 2),
      visit = factor(visit, levels = c("C1D1", "C1D15", "C2D1", "C3D1", "EOT"))
    ) |>
    select(SUBJID, ARM, response, responder, analyte, unit, lloq,
           visit, day, concentration)
}

# =============================================================================
# Flow cytometry: peripheral immune populations over time
# =============================================================================
# Signal: proliferating CD8 (Ki67+ CD8) and total CD8 increase on treatment in
# responders (immune activation); regulatory T cells (Treg) decline.
make_synthetic_flow <- function(cohort, seed = 651) {
  set.seed(seed)
  adsl <- cohort$adsl

  visits <- tibble(
    visit = c("C1D1", "C1D15", "C2D1", "C3D1"),
    day = c(0, 14, 21, 42)
  )

  # measure: "pct" = % of parent, "abs" = absolute count (cells/uL).
  pops <- tribble(
    ~population,              ~parent,        ~measure, ~base,   ~direction,
    "CD8+ T cells",           "% Lymphocytes", "pct",   22,      "up_resp",
    "Ki67+ CD8+ T cells",     "% CD8",         "pct",   4,       "up_resp",
    "PD-1+ CD8+ T cells",     "% CD8",         "pct",   18,      "flat",
    "CD4+ T cells",           "% Lymphocytes", "pct",   38,      "flat",
    "Regulatory T cells",     "% CD4",         "pct",   7,       "down_resp",
    "NK cells",               "% Lymphocytes", "pct",   12,      "flat",
    "Monocytic MDSC",         "% CD45",        "pct",   3,       "up_nonresp",
    "CD8+ T cells (abs)",     "cells/uL",      "abs",   300,     "up_resp"
  )

  base <- adsl |>
    select(SUBJID, ARM, response, responder) |>
    tidyr::expand_grid(pops) |>
    mutate(subj_offset = rnorm(n(), 0, 0.25))

  base |>
    tidyr::expand_grid(visits) |>
    mutate(
      tp_idx = match(visit, c("C1D1", "C1D15", "C2D1", "C3D1")) - 1L,
      log_fold = case_when(
        direction == "up_resp" & responder ~ 0.22 * tp_idx,
        direction == "down_resp" & responder ~ -0.20 * tp_idx,
        direction == "up_nonresp" & !responder ~ 0.20 * tp_idx,
        TRUE ~ 0
      ),
      val = base * exp(subj_offset + log_fold + rnorm(n(), 0, 0.15)),
      value = if_else(measure == "pct", round(pmin(val, 100), 2), round(val, 1)),
      visit = factor(visit, levels = c("C1D1", "C1D15", "C2D1", "C3D1"))
    ) |>
    select(SUBJID, ARM, response, responder, population, parent, measure,
           visit, day, value)
}

# =============================================================================
# IHC: tumor protein expression by immunohistochemistry (tidy long table)
# =============================================================================
# Two biologically motivated markers for the KRAS G12C story:
#   * PD-L1 TPS (tumor proportion score, %): baseline immune-context marker,
#     reused from the shared cohort's pdl1_tps so it stays coherent with ADSL.
#   * phospho-ERK (pERK) H-score (0-300): MAPK-pathway output. Higher at
#     baseline in KRAS-mutant tumors, and it falls on treatment (C3D1) in
#     SYN-101 responders as a pharmacodynamic marker of KRAS-MAPK inhibition.
# Returned as one tidy long table: one row per subject / marker / visit.
make_synthetic_ihc <- function(cohort, seed = 551) {
  set.seed(seed)
  adsl <- cohort$adsl
  n <- nrow(adsl)

  pdl1 <- adsl |>
    transmute(SUBJID, ARM, response, responder,
              marker = "PD-L1 TPS", unit = "% tumor cells",
              visit = "Baseline", score = as.numeric(pdl1_tps))

  perk <- adsl |>
    transmute(SUBJID, ARM, response, responder, kras_state,
              h0 = pmin(300, pmax(0, rnorm(n,
                         if_else(kras_state != "WT", 185, 120), 38)))) |>
    tidyr::expand_grid(visit = c("Baseline", "C3D1")) |>
    mutate(
      # Fraction of baseline pERK retained on treatment: strong drop in SYN-101
      # responders, partial in SYN-101 non-responders, minimal on docetaxel.
      retained = case_when(
        visit == "Baseline"                      ~ 1,
        ARM == DRUG_NAME & responder             ~ 0.42,
        ARM == DRUG_NAME                         ~ 0.80,
        TRUE                                     ~ 0.95
      ),
      score = round(pmin(300, pmax(0,
                h0 * retained * exp(rnorm(n(), 0, 0.08))))),
      marker = "pERK H-score", unit = "H-score"
    ) |>
    select(SUBJID, ARM, response, responder, marker, unit, visit, score)

  bind_rows(pdl1, perk) |>
    arrange(SUBJID, marker, visit)
}

