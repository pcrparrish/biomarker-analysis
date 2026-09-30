# Title:    common.R
# Authors:  Phoebe Parrish, some code/functions modified from Chris Hale, 
#           Jason Berndt, and Jin Yao
# Purpose:  source common functions that are useful for TM-BI analysis

#################
# General Setup #
#################

# global flag to indicate if code is being run on RSP or my local Mac
rsp_flag <- ifelse(grepl("macOS", osVersion), FALSE, TRUE)

# base directory for the study
project_base <- here::here()
data_dir <- file.path(project_base, "data")

# All rendered reports and any saved artifacts are written under the repo-local
# outputs/ folder -- never a shared network / BI WIP drive.
outputs_dir <- file.path(project_base, "outputs")

# Pin a single global ggplot2 theme so figures look consistent across notebooks
# and across repos. Adjust here (not per-notebook) to restyle all figures.
# Mirrors the AnalyzeIt look: left-aligned, unbolded title/subtitle flush with
# the panel, and a grey left-aligned caption.
ggplot2::theme_set(
  ggplot2::theme_bw(base_size = 12) +
    ggplot2::theme(
      plot.title.position = "panel",
      plot.title = ggplot2::element_text(hjust = 0, face = "plain", size = 12),
      plot.subtitle = ggplot2::element_text(hjust = 0, face = "plain",
                                            size = 12 * 0.9),
      plot.caption = ggplot2::element_text(color = "darkgrey",
                                           size = 12 * 0.7, hjust = 0),
      axis.title = ggplot2::element_text(size = 12, face = "plain"),
      legend.title = ggplot2::element_text(size = 12, face = "plain")
    )
)


###################################
# Caching slow-to-read data files #
###################################

# read_cached(): read a dataset via `read_fn(source_path)`, caching the
# result to an RDS file for fast reload on subsequent runs.
# - On RSP (rsp_flag == TRUE): always read from source_path and (re)save
#   the RDS cache, since source reads on RSP are assumed to be fast.
# - Locally (rsp_flag == FALSE): use the cached RDS if present, otherwise
#   read from source_path and save it as a cache for next time.
# Useful for datasets read over a slow network mount (e.g. cdars SMB share)
# or otherwise slow to parse (e.g. large delimited files, SAS datasets).
read_cached <- function(read_fn, source_path, cache_path) {
  if (rsp_flag || !file.exists(cache_path)) {
    x <- read_fn(source_path)
    if (!rsp_flag) {
      dir.create(dirname(cache_path), recursive = TRUE, showWarnings = FALSE)
      saveRDS(x, cache_path)
      message("Cached to: ", cache_path)
    }
  } else {
    x <- readRDS(cache_path)
    message("Loaded from cache: ", cache_path)
  }
  x
}


##############################################
# Adding git commit hash and date to outputs #
##############################################

# TODO: consider renaming from outdir to out_dir for consistency
create_outdir <- function() {
  if (!exists('src_files')) {
    stop("A named list of source files called 'src_files' is required.")
  }
  if (!'current_filename' %in% names(src_files)) {
    stop("'src_files' must contain 'current_filename'.")
  }
  if (!grepl("^notebooks\\/.+", src_files$current_filename)) {
    stop("src_files$current_file_name should start with 'notebooks/'")
  } else {
    message(paste0(
      "\nWatching these files:\n",
      paste(unlist(src_files), collapse = "\n")
    ))
  }

  date_stamp <- gsub("-", "", Sys.Date())
  git_hash <- system("git rev-parse --short HEAD", intern = TRUE)

  tracked <- sapply(here::here(unlist(src_files)), function(x) {
    length(system(paste("git ls-files", x, sep = " "), intern = TRUE)) > 0
  })
  committed = sapply(here::here(unlist(src_files)), function(x) {
    length(system(
      paste("git diff --name-only", x, sep = " "),
      intern = TRUE
    )) ==
      0
  })

  if (interactive()) {
    msg <- "\nThis is an interactive session. Output will be written to the 'uncommitted' folder."
  } else if (any(!tracked)) {
    msg <- paste0(
      "\nThe following files are not tracked by git:\n",
      paste(names(tracked)[!tracked], sep = "\n"),
      "\nOutput will be written to the 'uncommitted' folder."
    )
  } else if (any(!committed)) {
    msg <- paste0(
      "\nThe following files have uncommitted changes:\n",
      paste(names(committed)[!committed], sep = "\n"),
      "\nOutput will be written to the 'uncommitted' folder."
    )
  }

  if (exists('msg')) {
    message(msg)
    outdir_base = "uncommitted"
    git_hash = paste("uncommitted", git_hash, sep = ".")
  } else {
    outdir_base = paste(date_stamp, git_hash, sep = '.') # Add date_stamp to folder name
  }
  # Use the notebook's stem (basename) so outputs land in a single subfolder
  # per analyte (outputs/flow/, outputs/ctdna/, ...) rather than a nested path.
  outdir_root <- tools::file_path_sans_ext(basename(src_files$current_filename))

  # Always write under the repo-local outputs/ folder (never a network drive).
  outdir <- file.path(outputs_dir, outdir_root, outdir_base)
  if (!dir.exists(outdir)) {
    dir.create(outdir, recursive = TRUE)
  }
  return(list(
    "date_stamp" = date_stamp,
    "git_hash" = git_hash,
    "outdir" = outdir
  ))
}

# Render any notebooks/**/*.qmd into its versioned output folder. Sets the global
# `src_files` that create_outdir() relies on, renders the .qmd to a self-contained
# HTML next to the source, then moves it into outputs/<subpath>/<date>.<hash>/ and
# cleans up. Run via Rscript (non-interactive) for a git-hash tag; an interactive
# session tags "uncommitted".
render_versioned <- function(qmd) {
  qmd_abs <- if (startsWith(qmd, "/")) qmd else here::here(qmd)
  qmd_rel <- sub(paste0("^", here::here(), "/?"), "", qmd_abs)
  if (!grepl("^notebooks/.+\\.qmd$", qmd_rel)) {
    stop("`qmd` must be a notebooks/ path ending in .qmd: ", qmd_rel)
  }

  # create_outdir() reads a global `src_files`; set it (restoring any prior one).
  old <- mget("src_files", envir = globalenv(), ifnotfound = list(NULL))$src_files
  on.exit(
    if (is.null(old)) suppressWarnings(rm("src_files", envir = globalenv()))
    else assign("src_files", old, envir = globalenv()),
    add = TRUE
  )
  assign(
    "src_files",
    list(current_filename = qmd_rel, common = file.path("notebooks", "common.R")),
    envir = globalenv()
  )
  out_dir <- create_outdir()

  rendered  <- sub("\\.qmd$", ".html", qmd_abs)
  stem      <- tools::file_path_sans_ext(basename(qmd_abs))
  dest_html <- file.path(
    out_dir$outdir,
    paste(stem, out_dir$date_stamp, out_dir$git_hash, "html", sep = ".")
  )

  quarto::quarto_render(input = qmd_abs, output_format = "html")
  if (!file.exists(rendered)) {
    stop("Render did not produce: ", rendered)
  }
  if (!file.copy(rendered, dest_html, overwrite = TRUE)) {
    stop("Failed to copy rendered HTML to: ", dest_html)
  }
  file.remove(rendered)

  # embed-resources makes the HTML self-contained; drop any supporting-files dir.
  files_dir <- sub("\\.qmd$", "_files", qmd_abs)
  if (dir.exists(files_dir)) {
    unlink(files_dir, recursive = TRUE)
  }

  message("Rendered report written to: ", dest_html)
  invisible(dest_html)
}

# Standard version label (date stamp + short git hash) stamped onto every TLF.
version_label <- function() {
  paste(unlist(out_dir)[-3], collapse = ".")
}

add_version_caption <- function(p, label = version_label()) {
  p +
    labs(caption = label) +
    theme(
      plot.caption = element_text(
        color = "darkgrey",
        size = 8,
        hjust = 0
      )
    )
}

# Add the version label as a caption beneath a survminer::ggsurvplot() object.
# Anchors to the risk table (the bottom component) when present so the stamp
# sits below the "Number at risk" table like a ggplot2 caption; falls back to the
# survival curve when no risk table is drawn.
add_version_caption_surv <- function(sp, label = version_label()) {
  cap_theme <- ggplot2::theme(
    plot.caption = ggplot2::element_text(color = "darkgrey", size = 10, hjust = 0)
  )
  if (!is.null(sp$table)) {
    sp$table <- sp$table + ggplot2::labs(caption = label) + cap_theme
  } else {
    sp$plot <- sp$plot + ggplot2::labs(caption = label) + cap_theme
  }
  sp
}

# Stamp the version label onto the current grid device (forestploter,
# ComplexHeatmap, or any grid graphic). Call immediately after the plot is drawn.
# The caption sits in the device's bottom-left margin (below any axis labels or
# titles, so it is never clipped) and is horizontally aligned to the plot body.
# For a ComplexHeatmap the heatmap body viewport supplies the left edge and is
# auto-detected by default; callers that already know their own left edge (e.g.
# forestploter panels) pass `x` directly to skip auto-detection.
add_version_caption_grid <- function(label = version_label(), fontsize = 8,
                                     x = NULL, y = NULL) {
  user_x <- !is.null(x)
  user_y <- !is.null(y)

  body_x <- NULL
  if (!user_x) {
    # Auto-detect the ComplexHeatmap body's left edge (device coordinates) so
    # the caption aligns horizontally under the heatmap grid.
    body_x <- tryCatch({
      bn <- grep("_heatmap_body_1_1$", ComplexHeatmap::list_components(), value = TRUE)[1]
      grid::seekViewport(bn)
      dl <- grid::deviceLoc(grid::unit(0, "npc"), grid::unit(0, "npc"))
      grid::unit(grid::convertX(dl$x, "in", valueOnly = TRUE), "in")
    }, error = function(e) NULL)
  }

  grid::upViewport(0)  # navigate to the device root viewport

  # Horizontal: explicit x, else the heatmap body's left edge, else left margin.
  cap_x <- if (user_x) x else if (!is.null(body_x)) body_x else grid::unit(2, "mm")
  # Vertical: sit in the bottom device margin (below axis labels / titles).
  cap_y <- if (user_y) y else grid::unit(2, "mm")

  grid::grid.text(
    label,
    x = cap_x,
    y = cap_y,
    just = c("left", "bottom"),
    gp = grid::gpar(col = "darkgrey", fontsize = fontsize)
  )
  invisible(label)
}

# Add the version label as a source note / footer on a formatted table (gt,
# gtsummary, or flextable). Plain data frames are returned unchanged -- their
# provenance comes from the versioned output path.
add_version_caption_table <- function(x, label = version_label()) {
  if (inherits(x, "gt_tbl")) {
    gt::tab_source_note(x, gt::md(paste0("*", label, "*")))
  } else if (inherits(x, "gtsummary")) {
    gt::tab_source_note(gtsummary::as_gt(x), gt::md(paste0("*", label, "*")))
  } else if (inherits(x, "flextable")) {
    flextable::add_footer_lines(x, label)
  } else {
    x
  }
}

# saves a versioned file to the versioned output dir
# TODO: update this function (can reference Chris's common.R code from S70);
#       consider making versions for png and tsv outputs
save_versioned <- function(x, name, type = "csv", overwrite = FALSE, ...) {
  output_name = paste(name, outdir$date_stamp, outdir$git_hash, type, sep = ".")

  # Group outputs by format in a <type>/ subfolder (csv/, png/, rds/) so the
  # versioned folder base holds only the rendered HTML.
  type_dir <- file.path(outdir$outdir, type)
  dir.create(type_dir, recursive = TRUE, showWarnings = FALSE)
  output_name <- file.path(type_dir, output_name)

  if (file.exists(output_name)) {
    if (overwrite) {
      ans <- 1
    } else if (!interactive()) {
      ans <- 2
    } else {
      msg <- paste0(
        output_name,
        " already exists.\n",
        "Do you wish to overwrite: "
      )
      ans <- menu(c("Yes", "No"), title = msg)
    }
  } else {
    ans <- 1
  }

  if (ans == 2) {
    warning("File not saved.")
  } else {
    message(paste0("Saving:\n", output_name))
    if (type == 'csv') {
      readr::write_csv(x, output_name, ...)
    } else if (type == 'tsv') {
      readr::write_tsv(x, output_name, ...)
    } else if (type == 'rds') {
      saveRDS(x, file = output_name, compress = T, ...)
    } else if (type == 'png') {
      # `x` may be a plottable object (ggplot/Heatmap) or a zero-arg function that
      # draws grid/base graphics onto the device (ComplexHeatmap draw() + caption,
      # forestploter, etc.), so grid figures share the versioned png/ path. Close
      # the device even if drawing errors so a later plot isn't left orphaned.
      png(output_name, pointsize = 10, ...)
      tryCatch(if (is.function(x)) x() else print(x),
               finally = grDevices::dev.off())
    }
  }
  # Return the path invisibly so a bare save_versioned() call in a knitr chunk
  # doesn't auto-print the path into the rendered output.
  invisible(output_name)
}

# make pretty for knitr
save.invis <- function(...) {
  invisible(save_versioned(...))
}


############################
# Other plotting functions #
############################

add_watermark <- function(p, label = "DRAFT") {
  label <- paste0(
    rep(paste0(rep(label, 50), collapse = " "), 50),
    collapse = "\n"
  )
  p +
    annotate(
      "text",
      label = label,
      x = -Inf,
      y = Inf,
      angle = -45,
      hjust = 0.5,
      vjust = .5,
      fontface = "bold",
      size = 10,
      alpha = .05
    )
}
