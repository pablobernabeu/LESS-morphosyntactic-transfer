# =============================================================================
# paper_1_transfer/scripts/05b_backfill_fit_settings.R
# Phase 2b -- Record the sampler settings of ERP fits whose records predate them
# =============================================================================
#
# WHY
# ---
# The reported ERP fits were sampled on 2 October 2026, the day before 03_fit_brms_erp.R
# began to read the sampler settings from the fitted object (.les_p1_fit_settings()). Their
# rows of results/_pooled_fit_metadata.csv therefore lack the chains, the seed, adapt_delta,
# max_treedepth, the sampling start and the formula, and all but one lack the iterations,
# whereas every accuracy row carries them. The Method states the settings, and the
# manuscript's sampler_settings_guard() compares them with every record that holds them, so
# without this step the guard cannot check the ERP fits at all.
#
# WHAT IT DOES
# ------------
# For every ERP row of the pooled table that lacks one of the settings below, it reads the
# cached fit, results/<model_tag>.rds, applies the helper step 03 applies at fit time
# (.les_p1_fit_settings(), taken from 03 itself, so the two cannot drift) and fills the
# empty cells of
#   chains, iter_warmup, iter_sampling, seed, adapt_delta, max_treedepth,
#   sampling_started_utc, formula
# It refits nothing and adds or removes no row or column. A cell that already holds a value
# is kept, and a fit that disagrees with it is reported in the log. The toolchain versions
# the fit carries are compared with the recorded ones and reported, never written, since
# every ERP record already holds the versions loaded when it was fitted. Before writing,
# the script checks that the table written back unchanged reproduces the file byte for
# byte, and it stops without writing otherwise, so no cell it does not fill can change.
#
# The same cells are filled in the fit's own record, results/<model_tag>_fitmeta.rds, so
# that a later pooling by step 05 carries them instead of dropping them again.
#
# A fit that cannot be used is named in the log and its row left as it is: a missing
# (archived) or unreadable cache, an object that is not a brmsfit, settings that cannot be
# read or data whose row count differs from the record's n_obs, which means the cache
# holds another fit than the one the record describes. The run does not fail on them.
#
# USAGE (on the cluster, where the fits are, through hpc/05b_backfill_fit_settings.slurm)
#   Rscript paper_1_transfer/scripts/05b_backfill_fit_settings.R
# Run it while no fitting or summary job of Paper 1 is running, then pull the one table it
# changes:
#   LES_PULL_APPLY=1 bash _shared/hpc/pull_results.sh paper_1_transfer _pooled_fit_metadata.csv
# =============================================================================

suppressPackageStartupMessages({
  source(here::here("_shared", "R", "00_paths.R"))
  source(here::here("_shared", "R", "03_data_manifest.R"))   # les_assert_readonly_data()
})

# The columns filled, with the class each has in a record that 03 or 04 wrote through
# .les_p1_fit_settings(), so that a filled cell is written as the accuracy rows' cells are.
.LES_P1_SETTINGS_COLS <- c(chains = "integer", iter_warmup = "integer",
                           iter_sampling = "integer", seed = "character",
                           adapt_delta = "numeric", max_treedepth = "numeric",
                           sampling_started_utc = "character", formula = "character")
# Compared with the fit's own and reported, never written.
.LES_P1_VERSION_COLS <- c("brms_version", "cmdstanr_version", "cmdstan_version")

# .les_p1_fit_settings() as step 03 defines it, found by parsing 03 and evaluating that one
# definition, so that none of 03's dependencies is sourced and no fit can start. `path` is
# the script. Returns the function.
.les_p1_load_fit_settings <- function(path = here::here("paper_1_transfer", "scripts",
                                                        "03_fit_brms_erp.R")) {
  for (e in parse(path, keep.source = FALSE)) {
    if (is.call(e) && identical(e[[1]], as.name("<-")) &&
        identical(e[[2]], as.name(".les_p1_fit_settings"))) {
      return(eval(e[[3]], globalenv()))
    }
  }
  stop("[backfill] .les_p1_fit_settings() is not defined in ", path, call. = FALSE)
}

# `x` coerced to `class`, one of the values of .LES_P1_SETTINGS_COLS.
.les_p1_as <- function(x, class) {
  switch(class, integer = as.integer(x), numeric = as.numeric(x), as.character(x))
}

# Whether a recorded value and the fit's agree: as numbers when both read as numbers,
# otherwise as strings.
.les_p1_same <- function(a, b) {
  na <- suppressWarnings(as.numeric(a)); nb <- suppressWarnings(as.numeric(b))
  if (!is.na(na) && !is.na(nb)) return(isTRUE(all.equal(na, nb)))
  identical(as.character(a), as.character(b))
}

# The lines utils::write.csv() writes for `d` without row names, as step 05 writes the
# pooled table.
.les_p1_csv_lines <- function(d) {
  con <- textConnection("out", "w", local = TRUE)
  utils::write.csv(d, con, row.names = FALSE)
  close(con)
  out
}

# Writes through a temporary file in the target's folder and a rename, so that a reader
# never sees a half-written file, as les_write_provenance() does. `write_to` takes the
# temporary path.
.les_p1_write_atomic <- function(path, write_to) {
  if (exists("les_assert_readonly_data")) les_assert_readonly_data(path)
  tmp <- tempfile(pattern = paste0(".", basename(path), "_"), tmpdir = dirname(path))
  write_to(tmp)
  if (!file.rename(tmp, path)) {
    ok <- file.copy(tmp, path, overwrite = TRUE)
    unlink(tmp)
    if (!ok) stop("[backfill] could not write ", path, call. = FALSE)
  }
  invisible(path)
}

# Fills one pooled row from a fit's settings. `row` is a one-row data frame and `s` the list
# .les_p1_fit_settings() returns. Returns the row, the names of the cells filled and notes on
# recorded values that the fit contradicts.
.les_p1_fill_row <- function(row, s) {
  filled <- character(); notes <- character()
  for (col in names(.LES_P1_SETTINGS_COLS)) {
    v <- s[[col]]
    if (is.null(v) || length(v) != 1L || is.na(v)) next
    v <- .les_p1_as(v, .LES_P1_SETTINGS_COLS[[col]])
    if (is.na(row[[col]])) {
      row[[col]] <- v
      filled <- c(filled, col)
    } else if (!.les_p1_same(row[[col]], v)) {
      notes <- c(notes, sprintf("%s recorded %s, fit %s (kept)", col, row[[col]], v))
    }
  }
  for (col in intersect(.LES_P1_VERSION_COLS, names(row))) {
    v <- s[[col]]
    if (!is.null(v) && length(v) == 1L && !is.na(v) && !is.na(row[[col]]) &&
        !identical(as.character(row[[col]]), as.character(v))) {
      notes <- c(notes, sprintf("%s recorded %s, fit %s (kept)", col, row[[col]], v))
    }
  }
  list(row = row, filled = filled, notes = notes)
}

# Fills the same cells in a fit's own record, results/<model_tag>_fitmeta.rds, adding a
# field the record lacks and replacing one that is NA, never one that holds a value.
# Returns the names of the fields written, character(0) when there were none or the record
# is missing.
.les_p1_fill_fitmeta <- function(path, s) {
  if (!file.exists(path)) return(character())
  rec <- readRDS(path)
  add <- character()
  for (col in names(.LES_P1_SETTINGS_COLS)) {
    v <- s[[col]]
    if (is.null(v) || length(v) != 1L || is.na(v)) next
    if (!col %in% names(rec) || is.na(rec[[col]][1])) {
      rec[[col]] <- .les_p1_as(v, .LES_P1_SETTINGS_COLS[[col]])
      add <- c(add, col)
    }
  }
  if (length(add)) .les_p1_write_atomic(path, function(p) saveRDS(rec, p))
  add
}

# The settings of the cached fit behind one record, or the reason it cannot be used.
# `fit_path` is results/<model_tag>.rds, `n_obs` the record's row count and `fit_settings`
# the helper. Returns list(settings, why), one of them NULL. The fit is dropped on return.
.les_p1_read_settings <- function(fit_path, n_obs, fit_settings) {
  if (!file.exists(fit_path)) return(list(settings = NULL, why = "no cached fit"))
  fit <- tryCatch(readRDS(fit_path), error = function(e) e)
  if (inherits(fit, "error")) {
    return(list(settings = NULL, why = paste("unreadable:", conditionMessage(fit))))
  }
  if (!inherits(fit, "brmsfit")) return(list(settings = NULL, why = "not a brmsfit"))
  if (!isTRUE(NROW(fit$data) == n_obs)) {
    return(list(settings = NULL, why = sprintf("its data hold %d rows and the record %s",
                                               NROW(fit$data), format(n_obs))))
  }
  s <- tryCatch(fit_settings(fit), error = function(e) e)
  if (inherits(s, "error")) {
    return(list(settings = NULL, why = paste("settings unreadable:", conditionMessage(s))))
  }
  list(settings = s, why = NULL)
}

# Fills the missing settings of the ERP rows of <results_dir>/_pooled_fit_metadata.csv from
# the cached fits beside it (see the header). `fit_settings` is .les_p1_fit_settings().
# Writes the table only when a cell was filled. Returns, invisibly, the table and the
# model tags filled, left as they were and noted.
les_p1_backfill_fit_settings <- function(results_dir, fit_settings) {
  path <- file.path(results_dir, "_pooled_fit_metadata.csv")
  if (!file.exists(path)) stop("[backfill] ", path, " is missing. Run step 05 first.", call. = FALSE)
  meta <- utils::read.csv(path, stringsAsFactors = FALSE)
  need <- c("model_tag", "n_obs", names(.LES_P1_SETTINGS_COLS))
  if (length(miss <- setdiff(need, names(meta)))) {
    stop("[backfill] ", basename(path), " lacks the column(s) ", paste(miss, collapse = ", "),
         ". Pool it with the current step 05 first.", call. = FALSE)
  }
  for (col in names(.LES_P1_SETTINGS_COLS)) {
    meta[[col]] <- .les_p1_as(meta[[col]], .LES_P1_SETTINGS_COLS[[col]])
  }
  if (!identical(.les_p1_csv_lines(meta), sub("\r$", "", readLines(path, warn = FALSE)))) {
    stop("[backfill] ", basename(path), " does not read back as step 05 wrote it, so ",
         "rewriting it could change cells this step does not fill. Nothing was written.",
         call. = FALSE)
  }

  cols <- names(.LES_P1_SETTINGS_COLS)
  todo <- which(startsWith(meta$model_tag, "erp_") & rowSums(is.na(meta[cols])) > 0L)
  filled <- character(); skipped <- character(); noted <- character(); n_cells <- 0L
  for (i in todo) {
    tag <- meta$model_tag[i]
    r <- .les_p1_read_settings(file.path(results_dir, paste0(tag, ".rds")), meta$n_obs[i],
                               fit_settings)
    gc(verbose = FALSE)
    if (is.null(r$settings)) {
      message("[backfill] ", tag, ": left as it is (", r$why, ")")
      skipped <- c(skipped, tag)
      next
    }
    f <- .les_p1_fill_row(meta[i, , drop = FALSE], r$settings)
    if (length(f$notes)) {
      message("[backfill] ", tag, ": ", paste(f$notes, collapse = "; "))
      noted <- c(noted, tag)
    }
    if (length(f$filled)) {
      meta[i, ] <- f$row
      filled <- c(filled, tag)
      n_cells <- n_cells + length(f$filled)
    }
    .les_p1_fill_fitmeta(file.path(results_dir, paste0(tag, "_fitmeta.rds")), r$settings)
  }

  if (length(filled)) {
    lines <- .les_p1_csv_lines(meta)
    .les_p1_write_atomic(path, function(p) {
      con <- file(p, "wb")   # LF line ends on every platform, as git stores the file
      on.exit(close(con))
      writeLines(lines, con)
    })
  }
  message("[backfill] ", length(todo), " ERP record(s) lacked a setting: filled ", n_cells,
          " cell(s) in ", length(filled), ", left ", length(skipped), " as they were",
          if (length(skipped)) paste0(" (", paste(skipped, collapse = ", "), ")") else "",
          ", and noted a disagreement in ", length(noted), ".",
          if (!length(filled)) " The table was not rewritten." else "")
  invisible(list(meta = meta, filled = filled, skipped = skipped, noted = noted))
}

.run <- function() {
  les_p1_backfill_fit_settings(paper1_results(), fit_settings = .les_p1_load_fit_settings())
}

if (sys.nframe() == 0L) .run()
