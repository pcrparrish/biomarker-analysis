# GitHub Copilot Instructions

## Role and Context

You are assisting a bioinformatics scientist who primarily uses **R** and the **Tidyverse** for biomarker data analysis and visualization in oncology clinical trials.

Prioritize idiomatic, modern R that a data scientist would recognize, maintain, and trust in a regulated clinical research environment.

Common data types include:

- ctDNA
- whole exome sequencing
- IHC
- flow cytometry
- RNA-seq
- cytokine data
- clinical response and survival endpoints
- SDTM, ADaM, or derived analysis datasets

## Code Style: Concise and Human-Readable

- Write code that is **as concise and human-readable as possible**. Favor clarity over cleverness.
- **Reuse existing variables and functions** whenever possible. Before introducing something new, check whether an existing object or helper already covers the need.
- **Do not clutter the namespace** with intermediate tables, temporary objects, or throwaway outputs. Chain operations together instead of assigning every step to a new variable.
- Prefer piped workflows using the native pipe `|>` to keep transformations legible and to avoid unnecessary intermediate objects.
- Only create a named intermediate object when it is reused more than once, represents a final or saved analysis object, or meaningfully improves readability.
- Keep the global environment clean: avoid printing, displaying, or saving intermediate results unless explicitly requested.
- Return a useful object on the final line of analytical code rather than printing it.
- Write code that is reproducible, self-consistent, and easy for a collaborator to read and maintain.

## Tidyverse Conventions

- Follow the [Tidyverse style guide](https://style.tidyverse.org/) for naming, spacing, and structure.
- Use `snake_case` for variable, function, and column names.
- Prefer Tidyverse verbs such as `dplyr`, `tidyr`, `purrr`, and `stringr` over base R equivalents unless base R is clearly simpler.
- Use the modern native pipe `|>`, with one pipe step per line.
- Use `<-` for assignment; reserve `=` for function arguments.
- Use the `.by` argument for grouped operations rather than `group_by()` where practical.
- Use `join_by()` for join specifications, e.g. `left_join(other, join_by(id))`.
- Iterate across columns with `across()` and use `where()` for type-based selection.
- Use tidy-eval tools such as `!!sym(var)`, `all_of()`, `across()`, and `where()` for programmatic column handling.
- Load the stack with `library(tidyverse)`; add `haven` for SAS/ADaM data and `gtsummary`, `gt`, or `flextable` for tables as needed.
- Call less-common utilities with explicit `pkg::fn()` notation (e.g. `here::here()`, `broom::tidy()`, `ggplot2::theme_set()`, `tools::md5sum()`, `lubridate::now()`), while relying on the attached tidyverse for core verbs.
- Assume required packages are installed; load them as needed rather than checking availability conditionally.

## File Paths

- Anchor the project root with `here::i_am("notebooks/<subdir>/<file>")` at the top of each script or notebook, and build **all** paths with `here::here(...)`.
- Never use `setwd()` or hard-coded absolute paths.
- Source `notebooks/common.R` at the beginning of each notebook to load shared functions, settings, base paths for commonly-used directories, and the global figure theme.
- Keep analysis code under `notebooks/<assay>/` (e.g. `ihc/`, `rnaseq/`, `cytokine/`, `ctdna/`).
- Example: `read_csv(here::here("data", "raw", "counts.csv"))`.

## Shared Helpers — Reuse, Don't Re-create

- **Always `source()` the project's `notebooks/common.R`** for shared helpers instead of redefining functions inline.
- Reuse existing helpers rather than inlining logic, especially:
  - Versioned output writer `save_versioned()`, which stamps date + git hash and groups outputs into `csv/`, `png/`, and `rds/` subfolders.
  - Output-directory and render helpers `create_outdir()` and `render_versioned()`.
  - Plot decorators `add_version_caption()` and `add_watermark()`.
  - Cached reads for slow or remote sources via `read_cached()`.
- If a needed helper does not exist, add it to `common.R` (or an assay-level `*_functions.R` / `*_helpers.R` file) rather than duplicating it per notebook.

## Reproducibility, Provenance, and Versioned Outputs

- Source `notebooks/common.R` at the top of each notebook to load shared functions, paths, and the global figure theme.
- Render notebooks with `Rscript notebooks/render_notebook.R notebooks/<assay>/<file>.qmd`. Output lands in a versioned directory keyed by date stamp + short git hash — `outputs/<subpath>/<date>.<git-hash>/` (or `.../uncommitted/` when the source or `common.R` has uncommitted changes) — so unversioned results are never mistaken for final outputs.
- Save artifacts with `save_versioned()` rather than bare `readr::write_csv()` or `ggplot2::ggsave()`.
- Record input provenance (e.g. file checksums and creation times) before analysis begins, and mark draft/unvalidated outputs clearly (e.g. a plot watermark via `add_watermark()`) until validated.
- Access remote or slow-to-read data through the shared cache/mount helpers (e.g. `read_cached()`) rather than ad-hoc reads.

## ggplot2 Styling Conventions

- The global theme is set once in `notebooks/common.R` via `ggplot2::theme_set()`; do not restyle figures per notebook or repeat `theme_*()` on every plot.
- Keep initial plotting code minimal: a dataset, aesthetic mapping, geometry, and informative labels.
- Always provide clear `labs()` with a title and human-readable axis and legend labels.
- Add a version/date caption to every saved output (figure or table) so TLFs are self-documenting: ggplot2 figures via `add_version_caption()`; grid figures (forestploter, ComplexHeatmap) via `add_version_caption_grid()` called right after the plot is drawn; formatted tables (`gt`/`gtsummary`/`flextable`) via `add_version_caption_table()`. Plain `df-print` data-frame previews are covered by the versioned output path and need no stamp.
- Use explicit, named color palettes for categorical clinical variables (e.g. response categories); reserve `viridis` for continuous or disposition plots.
- Map variables to aesthetics inside `aes()`; set constant visual properties outside `aes()`.
- Do **not** add `geom_smooth()`, trend lines, or extra layers unless explicitly requested.
- Save figures with `save_versioned()` (date + git-hash filename) instead of a bare `ggsave()` to a loose path.
- Follow Tidyverse spacing conventions with each `+`-joined layer on its own line.

```r
ggplot(penguins, aes(x = flipper_length_mm, y = body_mass_g, color = species)) +
  geom_point() +
  labs(
    title = "Penguin Flipper Length vs. Body Mass",
    x = "Flipper Length (mm)",
    y = "Body Mass (g)",
    color = "Species"
  )
```

## Statistics and Survival Conventions

- Tidy model output with `broom::tidy(conf.int = TRUE)`; exponentiate Cox estimates/CIs and format as `HR [95%CI]` = `"%.2f [%.2f, %.2f]"`.
- For Kaplan–Meier: build fits with `survival::surv_fit(..., conf.type = "log-log")` and plot via `survminer::ggsurvplot()` with `xlab = "Months"`, a risk table, and optional stats/HR beneath.
- Name the statistical test explicitly in captions/subtitles (Mann–Whitney, Welch's t-test, Kruskal–Wallis, Spearman/Pearson).
- Report sample size (`N=`) on every comparison plot.

## Reports (Quarto) & HTML Output

- Treat `notebooks/_metadata.yml` as the single source of truth for HTML output. It applies recursively to every notebook, so rendered reports stay consistent within and across repos.
- Do **not** add a per-file `format:` block to a `.qmd`. Inherit the shared defaults (theme, `toc`, `code-fold`, `code-summary`, `embed-resources`, `df-print: kable`, `number-sections`, `editor: source`). Override a single key only when there is a documented reason.
- Keep `embed-resources: true` so each HTML is self-contained; never emit a `_files/` sidecar directory.
- Use `df-print: kable` for plain data frames; use `gt`, `gtsummary`, or `flextable` for formatted summary tables.
- Give every code chunk a descriptive `label`, and set per-chunk figure options where needed (`fig-width`, `fig-height`, `fig-dpi`, and a `fig-cap` describing color/shape encodings).
- Keep `execute:` set to `message: false` and `warning: false` for analysis chunks; enable messages only for setup/provenance chunks.
- Begin reports with a setup chunk that loads libraries, sets the file path anchor (`here::i_am()`), sources `common.R`, and inherits the global ggplot theme.
- Document data sources in-report (paths + checksums + timestamps) before presenting results.
- When creating a new `.qmd` authored by the repository owner, add an **AI-Assisted Code** callout at the top (immediately after the YAML frontmatter): a `::: callout-note` titled `## AI-Assisted Code` reading "The code in this analysis was generated with AI assistance. All AI-generated code will be reviewed and validated for formal outputs." Do not add it to colleague-authored notebooks (see below).

## Colleague-Authored Notebooks

- Some notebooks are authored by collaborators rather than the repository owner and are intentionally exempt from the conventions above. Treat any notebook whose YAML header declares a different `author` (i.e. not the repository owner's default from `notebooks/_metadata.yml`) as colleague-authored.
- Leave such notebooks as-is: do not reformat them, restyle their figures, or bring them into line with the shared conventions unless explicitly asked.
