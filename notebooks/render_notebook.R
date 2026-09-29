#!/usr/bin/env Rscript
# Universal versioned renderer. Renders any notebooks/**/*.qmd into its
# outputs/<subpath>/<date>.<hash>/ folder via render_versioned() in common.R.
#
# Usage (run non-interactively, so the output is tagged with the git hash rather
# than "uncommitted"):
#   Rscript notebooks/render_notebook.R notebooks/ngs/ctdna.qmd

here::i_am("notebooks/render_notebook.R")
source(here::here("notebooks", "common.R"))

args <- commandArgs(trailingOnly = TRUE)
if (length(args) != 1) {
  stop("Usage: Rscript notebooks/render_notebook.R <path/to/notebook.qmd>")
}

render_versioned(args[[1]])
