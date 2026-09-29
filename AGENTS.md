# Agent Instructions

## Highest-Priority Agent Behavior

These rules override lower-level style preferences.

### Edit Discipline

- Before editing any file, inspect the current file contents.
- Make the smallest targeted change that satisfies the request.
- Do not rewrite whole files unless explicitly asked.
- Do not revert, delete, overwrite, or reorganize existing user or agent changes unless explicitly asked.
- Preserve existing object names, helper functions, paths, analysis structure, comments, and output conventions whenever possible.
- If modifying multiple files, identify the intended files before making broad changes.
- After editing, re-read the modified file and verify that the requested change is actually present.
- At the end of every response, summarize:
  - files changed
  - what changed
  - whether code was run
  - any assumptions or follow-up needed

## Writing Style and Language

- Use American English spelling, grammar, and style in all prose, code comments,
  titles, figure captions, and Markdown (e.g., "color", "tumor", "modeled",
  "normalized", "hematopoiesis", "summarize", "program", "behavior", "center").
- Do not use British spellings (e.g., "colour", "tumour", "modelled",
  "normalise", "haematopoiesis", "programme").
- This applies to narrative text and comments only; do not change data values,
  column names, variable names, factor levels, or dataset labels to alter spelling.

## Terminal Command Style

- Minimize how often the user must approve terminal commands.
- Prefer the built-in search/read/list tools over shell commands for finding and
  reading files; those run without terminal approval.
- When a terminal command is needed, run one simple, single-purpose command at a
  time. Avoid chaining with `;`, `&&`, or `|`, and avoid `for` loops and command
  substitution `$(...)` unless necessary: VS Code cannot auto-approve complex
  shell syntax, so each such command requires a manual approval.
- Rely on the terminal's persistent working directory instead of prefixing
  commands with `cd`; change directory once, not in every command.

## R Workspace Hygiene

- Keep the R workspace clean.
- Do not create throwaway intermediate objects.
- Do not create exploratory tables, temporary data frames, debug objects, or one-use variables unless explicitly requested.
- Prefer a single readable Tidyverse pipeline over multiple assigned intermediates.
- Only assign a new object when:
  - it is reused more than once,
  - it materially improves readability,
  - it is a final analysis object,
  - it is an output object that will be saved, or
  - the user explicitly asks for it.
- If an intermediate step is needed only once, keep it inside the pipeline.
- Do not print, `View()`, `glimpse()`, `head()`, `count()`, or display intermediate outputs unless the user asks for diagnostic output.
- Remove exploratory code before finalizing edits.

## Clinical and Biomarker Analysis Safety

- Do not change clinical interpretation, endpoint definitions, response categories, biomarker cutpoints, censoring logic, sample inclusion rules, or statistical model specifications unless explicitly asked.
- Do not fabricate assay variables, clinical metadata, data paths, helper functions, or study-specific assumptions.
- If assumptions are required, state them rather than silently coding around missing information.
- Preserve subject identifiers, study identifiers, specimen IDs, visit/timepoint variables, assay labels, and provenance columns unless explicitly instructed otherwise.

## Quarto and Output Consistency

- Treat `notebooks/_metadata.yml` as the single source of truth for HTML output. When creating or editing a `.qmd`, do not add a per-file `format:` block that overrides the shared defaults unless explicitly asked.
- Preserve the toggle pattern (`.content-visible when-meta=...` plus `#| eval: !expr <toggle>`) and the standard `callout-note` / `callout-important` blocks used in the notebooks.
- Set the global ggplot2 theme once in `notebooks/common.R`; do not restyle figures per notebook.
- Prefer existing `common.R` helpers (`create_outdir`, `render_versioned`, `save_versioned`, `add_version_caption`, `add_version_caption_grid`, `add_version_caption_table`, `add_watermark`, `read_cached`) over new equivalents, and render via `notebooks/render_notebook.R` so outputs stay versioned.
- Stamp every saved TLF with the version/date caption: ggplot2 figures via `add_version_caption()`; grid figures (forestploter, ComplexHeatmap) via `add_version_caption_grid()` after drawing; formatted tables (`gt`/`gtsummary`/`flextable`) via `add_version_caption_table()`. Plain `df-print` data-frame previews rely on the versioned output path.
- Colleague-authored notebooks — any whose YAML header declares a different `author` than the repository owner's default in `notebooks/_metadata.yml` — are exempt; leave them as-is unless explicitly asked to change them.

## Project Context

This repository contains R/Tidyverse biomarker analyses for oncology clinical trial data.

Common data types include:

- ctDNA
- whole exome sequencing
- IHC
- flow cytometry
- RNA-seq
- cytokine data
- clinical response and survival endpoints
- SDTM, ADaM, or derived analysis datasets

Follow `.github/copilot-instructions.md` for detailed R, Tidyverse, Quarto, ggplot2, file path, helper, provenance, and output conventions.

## Short Review Checklist

Before finishing any code or report edit, check that:

- [ ] Changes are minimal and do not revert prior work.
- [ ] No unnecessary intermediate R objects were added.
- [ ] No leftover `View()`, `head()`, `glimpse()`, `count()`, debug prints, or exploratory diagnostics remain.
- [ ] No `setwd()` or hard-coded absolute paths were added.
- [ ] Existing helpers, palettes, path conventions, and output writers were reused where applicable.
- [ ] Every saved TLF carries the version caption (`add_version_caption` / `add_version_caption_grid` / `add_version_caption_table`).
- [ ] Clinical endpoint, censoring, cutpoint, inclusion, and model logic were preserved unless explicitly requested.
- [ ] Modified files were re-read or otherwise verified before responding.
