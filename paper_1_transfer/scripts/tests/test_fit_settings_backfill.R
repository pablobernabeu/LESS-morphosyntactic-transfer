# =============================================================================
# paper_1_transfer/scripts/tests/test_fit_settings_backfill.R
# -----------------------------------------------------------------------------
# Checks the two halves of the record of the ERP fits' sampler settings (ISSUES.md R1-09):
#   * 05b_backfill_fit_settings.R, run on a synthetic results folder with mocked fits, fills
#     only the empty settings cells of the ERP rows, leaves every other line of the pooled
#     table byte for byte as it was, keeps a recorded value the fit contradicts and reports
#     it, passes over a missing, unreadable or mismatched fit and names it, fills the same
#     fields in each fit's _fitmeta.rds, does not rewrite the table when there is nothing
#     to fill and refuses a table that would not read back as step 05 wrote it.
#   * The manuscript's sampler_settings_guard(), given the committed metadata and synthetic
#     records, is silent when the records agree with the Method or lack the settings, and
#     names each fit that contradicts it.
#   * The Method's typed settings match the constants the guard uses and
#     _shared/R/01_bayesian_settings.R.
#
# The functions are taken from the scripts and the manuscript themselves (the script is
# parsed and the manuscript extracted with knitr::purl()), and only the named definitions
# are evaluated, so no fit is read and nothing is rendered. The fits are mocked with the
# slots .les_p1_fit_settings() reads, in rstan's stanfit class where rstan is installed.
#
# Run from the project root:
#   Rscript --vanilla paper_1_transfer/scripts/tests/test_fit_settings_backfill.R
# =============================================================================

suppressPackageStartupMessages(library(here))

ok <- function(cond, msg) {
  if (!isTRUE(cond)) stop("FAIL: ", msg, call. = FALSE)
  cat("PASS:", msg, "\n")
}
has <- function(x, pattern) grepl(pattern, x, fixed = TRUE)

# Evaluates the top-level assignments of `names` in `file` into the global environment and
# returns the names found.
take <- function(file, names) {
  got <- character()
  for (e in parse(file, keep.source = FALSE)) {
    if (is.call(e) && identical(e[[1]], as.name("<-")) && is.name(e[[2]]) &&
        as.character(e[[2]]) %in% names) {
      eval(e, globalenv())
      got <- c(got, as.character(e[[2]]))
    }
  }
  got
}

# --- The step and the helper it applies --------------------------------------
script <- here::here("paper_1_transfer", "scripts", "05b_backfill_fit_settings.R")
want <- c(".LES_P1_SETTINGS_COLS", ".LES_P1_VERSION_COLS", ".les_p1_load_fit_settings",
          ".les_p1_as", ".les_p1_same", ".les_p1_csv_lines", ".les_p1_write_atomic",
          ".les_p1_fill_row", ".les_p1_fill_fitmeta", ".les_p1_read_settings",
          "les_p1_backfill_fit_settings")
got <- take(script, want)
ok(setequal(got, want), paste("every definition is in the backfill script; missing:",
                              paste(setdiff(want, got), collapse = ", ")))

fit_settings <- .les_p1_load_fit_settings()
ok(is.function(fit_settings), ".les_p1_fit_settings() is taken from 03_fit_brms_erp.R")
acc_env <- new.env()
for (e in parse(here::here("paper_1_transfer", "scripts", "04_fit_brms_accuracy.R"),
                keep.source = FALSE)) {
  if (is.call(e) && identical(e[[1]], as.name("<-")) &&
      identical(e[[2]], as.name(".les_p1_fit_settings"))) eval(e, acc_env)
}
ok(identical(deparse(body(fit_settings)), deparse(body(acc_env$.les_p1_fit_settings))),
   "03 and 04 define the same .les_p1_fit_settings(), so the ERP and accuracy records agree")

# --- Mocked fits ---------------------------------------------------------------
# A brmsfit with the fields .les_p1_fit_settings() reads: the stanfit's sim and stan_args
# (one entry per chain, as brms fills them from CmdStan's output, with the start time's
# spaces removed), the versions, the formula and the data.
if (requireNamespace("rstan", quietly = TRUE)) {
  new_stanfit <- function(sim, stan_args) methods::new("stanfit", sim = sim, stan_args = stan_args)
  fit_class <- "rstan's stanfit"
} else {
  methods::setClass("mock_stanfit", representation(sim = "list", stan_args = "list"))
  new_stanfit <- function(sim, stan_args) methods::new("mock_stanfit", sim = sim, stan_args = stan_args)
  fit_class <- "a stand-in S4 class"
}
FORMULA <- z_amplitude ~ z_baseline_predictor + z_recoded_grammaticality * z_recoded_session +
  (1 + z_recoded_grammaticality * z_recoded_session | participant_lab_ID)
mock_fit <- function(n_obs, chains = 4L, warmup = 2000, sampling = 8000, seed = 20260607,
                     control = list(adapt_delta = 0.95, max_treedepth = 12),
                     start = "2026-10-0215:00:00UTC", brms = "2.23.0") {
  args <- list(seed = as.character(seed), control = control, start_datetime = start)
  args <- args[!vapply(args, is.null, logical(1))]
  structure(list(
    fit = new_stanfit(sim = list(iter = warmup + sampling, warmup = warmup, chains = chains),
                      stan_args = replicate(chains, args, simplify = FALSE)),
    version = list(brms = package_version(brms), cmdstanr = package_version("0.9.0"),
                   cmdstan = "2.39.0"),
    formula = list(formula = FORMULA),
    data = data.frame(z_amplitude = seq_len(n_obs))), class = "brmsfit")
}
FORMULA_TXT <- paste(deparse(FORMULA, width.cutoff = 500L), collapse = " ")

s <- fit_settings(mock_fit(10L))
ok(identical(s$chains, 4L) && identical(s$iter_warmup, 2000L) && identical(s$iter_sampling, 8000L) &&
     identical(s$seed, "20260607") && identical(s$adapt_delta, 0.95) && identical(s$max_treedepth, 12),
   paste("the mocked fit, built on", fit_class, "reads as 4 chains, 2000 + 8000, seed, 0.95, 12"))
ok(identical(s$sampling_started_utc, "2026-10-02 15:00:00 UTC") && identical(s$formula, FORMULA_TXT),
   "its sampling start and formula read as the accuracy records carry them")

# --- A synthetic results folder ------------------------------------------------
# The pooled table step 05 would write: one accuracy row with every setting, and ERP rows
# that lack them in the ways the committed table does, beside fits that can and cannot be
# used.
rec <- function(tag, n_obs, model = sub("_(itemslope|weakprior|retfree|exclreproc)+.*$", "", tag),
                chains = NA_integer_, iter_warmup = NA_integer_, iter_sampling = NA_integer_,
                seed = NA_character_, adapt_delta = NA_real_, max_treedepth = NA_real_,
                started = NA_character_, formula = NA_character_) {
  erp <- startsWith(tag, "erp_")
  data.frame(model = model, n_obs = as.integer(n_obs), n_participants = 56L,
             exclusion_applicable = erp, misfiltered_rows = if (erp) 0L else NA_integer_,
             exclusion_applied = TRUE, exclude_reprocessed = grepl("exclreproc", tag),
             invalid_export_rows = if (erp) 0L else NA_integer_,
             reprocessed_rows = if (erp) 12L else NA_integer_,
             erp_model_version = if (erp) "trial_level_2026-09-17" else NA_character_,
             deviation_rows = 0L, prior_set = "informative", structure = "maximal",
             r_version = "4.5.1", brms_version = "2.23.0", cmdstanr_version = "0.9.0",
             cmdstan_version = "2.39.0", fitted_utc = "2026-10-02 16:00:53 UTC",
             chains = chains, iter_warmup = iter_warmup, iter_sampling = iter_sampling,
             seed = seed, adapt_delta = adapt_delta, max_treedepth = max_treedepth,
             sampling_started_utc = started, formula = formula, prior_variant = "informative",
             retention_free = grepl("retfree", tag), model_tag = tag, stringsAsFactors = FALSE)
}
full <- list(chains = 4L, iter_warmup = 2000L, iter_sampling = 8000L, seed = "20260607",
             adapt_delta = 0.95, max_treedepth = 12, started = "2026-10-21 22:03:34 UTC",
             formula = "correct ~ z_recoded_grammaticality + (1 | participant_lab_ID)")
T_ACC  <- "accuracy_gender_agreement"
T_OK   <- "erp_gender_agreement_400_900_midline_itemslope"              # filled in full
T_LONG <- "erp_gender_agreement_200_500_lateral_weakprior"              # iterations recorded
T_NONE <- "erp_gender_agreement_300_600_lateral_retfree"                # no cached fit
T_ROWS <- "erp_gender_agreement_300_600_lateral_exclreproc_itemslope"   # another fit's data
T_OBJ  <- "erp_differential_object_marking_200_500_lateral"             # not a brmsfit
T_BAD  <- "erp_differential_object_marking_200_500_midline"             # unreadable file
T_DIS  <- "erp_verb_object_number_agreement_200_500_lateral"            # fit contradicts it
T_PART <- "erp_verb_object_number_agreement_200_500_midline"            # fit lacks fields
T_DONE <- "erp_verb_object_number_agreement_300_600_lateral"            # complete already
rows <- list(do.call(rec, c(list(T_ACC, 13536), full)),
             rec(T_OK, 9008), rec(T_LONG, 12908, iter_warmup = 4000L, iter_sampling = 16000L),
             rec(T_NONE, 9008), rec(T_ROWS, 5575), rec(T_OBJ, 5632), rec(T_BAD, 5632),
             rec(T_DIS, 5632, iter_warmup = 2000L), rec(T_PART, 5632),
             do.call(rec, c(list(T_DONE, 5632), full)))
pooled <- do.call(rbind, rows)

make_folder <- function() {
  dir <- tempfile("backfill_")
  dir.create(dir)
  utils::write.csv(pooled, file.path(dir, "_pooled_fit_metadata.csv"), row.names = FALSE)
  saveRDS(mock_fit(9008), file.path(dir, paste0(T_OK, ".rds")))
  saveRDS(mock_fit(12908, warmup = 4000, sampling = 16000), file.path(dir, paste0(T_LONG, ".rds")))
  saveRDS(mock_fit(100), file.path(dir, paste0(T_ROWS, ".rds")))
  saveRDS(data.frame(x = 1), file.path(dir, paste0(T_OBJ, ".rds")))
  writeBin(as.raw(c(0x1f, 0x8b, 0x00, 0x01)), file.path(dir, paste0(T_BAD, ".rds")))
  saveRDS(mock_fit(5632, warmup = 4000, sampling = 16000, brms = "2.22.0"),
          file.path(dir, paste0(T_DIS, ".rds")))
  saveRDS(mock_fit(5632, control = NULL, start = NULL), file.path(dir, paste0(T_PART, ".rds")))
  # The fits' own records, as les_p1_write_fit_meta() wrote them before the settings existed.
  base_meta <- function(tag) pooled[pooled$model_tag == tag, 1:18]
  for (tag in c(T_OK, T_PART)) saveRDS(base_meta(tag), file.path(dir, paste0(tag, "_fitmeta.rds")))
  long <- base_meta(T_LONG); long$iter_warmup <- 4000L; long$iter_sampling <- 16000L
  saveRDS(long, file.path(dir, paste0(T_LONG, "_fitmeta.rds")))
  dis <- base_meta(T_DIS); dis$iter_warmup <- 2000L
  saveRDS(dis, file.path(dir, paste0(T_DIS, "_fitmeta.rds")))
  dir
}
# Runs the step on a folder and collects its log. The unreadable file's warning from
# readRDS() is muffled here. On the cluster it goes to the job log beside the step's own line.
run <- function(dir) {
  msgs <- character()
  res <- withCallingHandlers(les_p1_backfill_fit_settings(dir, fit_settings),
                             message = function(m) {
                               msgs <<- c(msgs, conditionMessage(m))
                               invokeRestart("muffleMessage")
                             },
                             warning = function(w) invokeRestart("muffleWarning"))
  list(res = res, msgs = msgs)
}

dir <- make_folder()
csv <- file.path(dir, "_pooled_fit_metadata.csv")
before <- readLines(csv)
out <- run(dir)
after <- readLines(csv)
ok(length(after) == length(before) && identical(after[1], before[1]),
   "the table keeps its header and its number of rows")
line_of <- function(lines, tag) lines[grepl(paste0(",\"", tag, "\"$"), lines)]
for (tag in c(T_ACC, T_NONE, T_ROWS, T_OBJ, T_BAD, T_DONE)) {
  ok(identical(line_of(after, tag), line_of(before, tag)),
     paste("the line of", tag, "is unchanged byte for byte"))
}
ok(!any(readBin(csv, "raw", file.size(csv)) == as.raw(13L)), "the table is written with LF line ends")
ok(!length(list.files(dir, pattern = "^[.]_pooled", all.files = TRUE)), "no temporary file is left behind")

tab <- utils::read.csv(csv, stringsAsFactors = FALSE)
was <- utils::read.csv(text = before, stringsAsFactors = FALSE)
g <- function(tag) tab[tab$model_tag == tag, , drop = FALSE]
r <- g(T_OK)
ok(identical(r$chains, 4L) && r$iter_warmup == 2000L && r$iter_sampling == 8000L &&
     r$seed == 20260607 && r$adapt_delta == 0.95 && r$max_treedepth == 12 &&
     identical(r$sampling_started_utc, "2026-10-02 15:00:00 UTC") && identical(r$formula, FORMULA_TXT),
   "an ERP row with a usable fit gets all eight settings")
acc_line <- line_of(after, T_ACC); ok_line <- line_of(after, T_OK)
ok(has(acc_line, ',4,2000,8000,"20260607",0.95,12,"') &&
     has(ok_line, ',4,2000,8000,"20260607",0.95,12,"2026-10-02 15:00:00 UTC","z_amplitude ~ '),
   "the filled cells are written as the accuracy rows' are (seed and times quoted, numbers bare)")
other <- setdiff(names(pooled), names(.LES_P1_SETTINGS_COLS))
ok(identical(tab[, other], was[, other]), "no cell outside the settings columns changes")
r <- g(T_LONG)
ok(r$iter_warmup == 4000L && r$iter_sampling == 16000L && r$chains == 4L && r$seed == 20260607,
   "a row with its iterations recorded keeps them and gets the other settings")
r <- g(T_DIS)
ok(r$iter_warmup == 2000L && r$iter_sampling == 16000L && r$brms_version == "2.23.0",
   "a recorded value the fit contradicts is kept, and the versions are never written")
ok(any(has(out$msgs, paste0(T_DIS, ": iter_warmup recorded 2000, fit 4000 (kept)"))) &&
     any(has(out$msgs, "brms_version recorded 2.23.0, fit 2.22.0 (kept)")),
   "the disagreements are reported in the log")
r <- g(T_PART)
ok(r$chains == 4L && r$seed == 20260607 && is.na(r$adapt_delta) && is.na(r$max_treedepth) &&
     is.na(r$sampling_started_utc),
   "a setting the fit does not hold stays empty")
for (x in list(c(T_NONE, "no cached fit"), c(T_ROWS, "its data hold 100 rows and the record 5575"),
               c(T_OBJ, "not a brmsfit"), c(T_BAD, "unreadable"))) {
  ok(any(has(out$msgs, paste0(x[1], ": left as it is (", x[2]))) &&
       all(is.na(unlist(g(x[1])[names(.LES_P1_SETTINGS_COLS)]))),
     paste0("a fit that cannot be used (", x[2], ") is named and its row left empty"))
}
ok(setequal(out$res$filled, c(T_OK, T_LONG, T_DIS, T_PART)) &&
     setequal(out$res$skipped, c(T_NONE, T_ROWS, T_OBJ, T_BAD)) && identical(out$res$noted, T_DIS),
   "the run reports which rows it filled, passed over and noted")
ok(any(has(out$msgs, "8 ERP record(s) lacked a setting: filled 26 cell(s) in 4, left 4 as they were")),
   "the summary line counts the cells and the rows")

m <- readRDS(file.path(dir, paste0(T_OK, "_fitmeta.rds")))
ok(all(names(.LES_P1_SETTINGS_COLS) %in% names(m)) && identical(m$chains, 4L) &&
     identical(m$seed, "20260607") && identical(m$max_treedepth, 12),
   "the fit's own record gets the same fields, with the classes 03 writes")
m <- readRDS(file.path(dir, paste0(T_LONG, "_fitmeta.rds")))
ok(identical(m$iter_warmup, 4000L) && identical(m$adapt_delta, 0.95),
   "a fit record keeps the fields it held and gains the others")
m <- readRDS(file.path(dir, paste0(T_DIS, "_fitmeta.rds")))
ok(identical(m$iter_warmup, 2000L) && identical(m$iter_sampling, 16000L),
   "a fit record's value is never replaced")
m <- readRDS(file.path(dir, paste0(T_PART, "_fitmeta.rds")))
ok(!"adapt_delta" %in% names(m) && identical(m$chains, 4L), "a field the fit lacks is not added")

# The pooled rows rebuilt from the updated fit records, as step 05 would bind them, carry
# the same settings as the filled table.
reb <- readRDS(file.path(dir, paste0(T_OK, "_fitmeta.rds")))
ok(all(vapply(names(.LES_P1_SETTINGS_COLS), function(col)
  .les_p1_same(reb[[col]], g(T_OK)[[col]]), logical(1))),
  "a later pooling by step 05 would carry the filled settings")

snap <- readBin(csv, "raw", file.size(csv))
again <- run(dir)
ok(identical(readBin(csv, "raw", file.size(csv)), snap) && !length(again$res$filled) &&
     any(has(again$msgs, "The table was not rewritten.")),
   "a second run finds nothing left to fill and leaves the table as it is")

# --- Refusals -------------------------------------------------------------------
dir2 <- make_folder(); csv2 <- file.path(dir2, "_pooled_fit_metadata.csv")
x <- readLines(csv2)
x[2] <- sub(",0.95,12,", ",0.950,12,", x[2], fixed = TRUE)
writeLines(x, csv2)
snap <- readBin(csv2, "raw", file.size(csv2))
e <- tryCatch(suppressMessages(les_p1_backfill_fit_settings(dir2, fit_settings)), error = function(e) e)
ok(inherits(e, "error") && has(conditionMessage(e), "does not read back as step 05 wrote it") &&
     identical(readBin(csv2, "raw", file.size(csv2)), snap) &&
     is.null(readRDS(file.path(dir2, paste0(T_OK, "_fitmeta.rds")))$chains),
   "a table that would not round-trip is refused before anything is written")
utils::write.csv(pooled[, setdiff(names(pooled), "formula")], csv2, row.names = FALSE)
e <- tryCatch(suppressMessages(les_p1_backfill_fit_settings(dir2, fit_settings)), error = function(e) e)
ok(inherits(e, "error") && has(conditionMessage(e), "lacks the column(s) formula"),
   "a table without a settings column is refused")
utils::write.csv(pooled[pooled$model_tag %in% c(T_ACC, T_DONE), ], csv2, row.names = FALSE)
snap <- readBin(csv2, "raw", file.size(csv2))
res <- suppressMessages(les_p1_backfill_fit_settings(dir2, fit_settings))
ok(!length(res$filled) && identical(readBin(csv2, "raw", file.size(csv2)), snap),
   "a table whose ERP rows are complete is not rewritten")
e <- tryCatch(les_p1_backfill_fit_settings(tempfile("absent_"), fit_settings), error = function(e) e)
ok(inherits(e, "error") && has(conditionMessage(e), "is missing. Run step 05 first."),
   "a results folder without the pooled table is refused")

# The committed table reads back as step 05 wrote it, so the step can rewrite it.
committed <- here::here("paper_1_transfer", "results", "_pooled_fit_metadata.csv")
cm <- utils::read.csv(committed, stringsAsFactors = FALSE)
for (col in names(.LES_P1_SETTINGS_COLS)) cm[[col]] <- .les_p1_as(cm[[col]], .LES_P1_SETTINGS_COLS[[col]])
ok(identical(.les_p1_csv_lines(cm), sub("\r$", "", readLines(committed, warn = FALSE))),
   "the committed pooled table round-trips byte for byte")

# --- The manuscript's guard -------------------------------------------------------
code <- file.path(tempdir(), "paper_1_morphosyntax_purl_sampler.R")
invisible(suppressMessages(knitr::purl(here::here("paper_1_transfer", "paper_1_morphosyntax.qmd"),
                                       output = code, documentation = 0, quiet = TRUE)))
want <- c("LES_ITER_WARMUP_DEFAULT", "LES_ITER_SAMPLING_DEFAULT", "LES_METHOD_CHAINS",
          "LES_METHOD_ADAPT_DELTA", "LES_METHOD_MAX_TREEDEPTH", "sampler_settings_guard")
got <- take(code, want)
ok(setequal(got, want), paste("the guard and its constants are defined in the manuscript; missing:",
                              paste(setdiff(want, got), collapse = ", ")))
guard <- function(m, seed = "20260607") sampler_settings_guard(m, seed = seed)

ok(identical(guard(NULL), ""), "no metadata: no marker")
ok(identical(guard(cm), ""), "the committed metadata agree with the Method: no marker")
ok(identical(guard(tab), ""), "the filled synthetic table agrees with the Method: no marker")
ok(identical(guard(pooled[pooled$model_tag != T_ACC & pooled$model_tag != T_DONE, ]), ""),
   "records without the settings are passed over")
one <- function(col, value, seed = "20260607") {
  d <- do.call(rec, c(list(T_OK, 9008), full)); d[[col]] <- value
  guard(rbind(do.call(rec, c(list(T_ACC, 13536), full)), d), seed = seed)
}
for (x in list(list("chains", 3L, "chains 3"), list("adapt_delta", 0.9, "adapt_delta 0.9"),
               list("max_treedepth", 10, "max_treedepth 10"),
               list("iter_warmup", 1000L, "iter_warmup 1000"),
               list("iter_sampling", 4000L, "iter_sampling 4000"),
               list("seed", "12345", "seed 12345"))) {
  g1 <- one(x[[1]], x[[2]])
  ok(startsWith(g1, " **[Check: one fit was sampled with settings the Method does not state: ") &&
       has(g1, paste0(T_OK, " (", x[[3]], ")")) && endsWith(g1, ".]**") && !has(g1, T_ACC),
     paste("a fit recorded with", x[[3]], "is named in a marker"))
}
ok(identical(one("iter_warmup", 4000L), "") && identical(one("iter_sampling", 16000L), ""),
   "a fit run longer than the defaults is left to iter_exceptions()")
ok(identical(one("seed", "12345", seed = NA_character_), ""),
   "without a printed seed the seed is not compared")
ok(identical(one("seed", "20260607 "), ""), "the seed is compared without surrounding space")
many <- do.call(rbind, lapply(1:7, function(i) {
  d <- do.call(rec, c(list(paste0("erp_fit_", i), 9008), full)); d$chains <- 2L; d$seed <- "1"; d
}))
gm <- guard(many)
ok(startsWith(gm, " **[Check: 7 fits were sampled") && has(gm, "erp_fit_1 (chains 2, seed 1)") &&
     has(gm, "erp_fit_5 (chains 2, seed 1); 2 more.]**") && !has(gm, "erp_fit_6"),
   "several fits are counted, the first five named and the rest summed")
ok(identical(guard(cm[, setdiff(names(cm), c("chains", "seed", "adapt_delta"))]), ""),
   "a table that predates the settings columns gives no marker")

# --- The Method's typed settings ------------------------------------------------
qmd <- paste(readLines(here::here("paper_1_transfer", "paper_1_morphosyntax.qmd"), warn = FALSE),
             collapse = " ")
qmd <- gsub("[[:space:]]+", " ", qmd)
words <- c("one", "two", "three", "four", "five", "six", "seven", "eight")
sentence <- sprintf(paste0("Each model was run with %s chains of %s iterations, of which the ",
                           "first %s in each chain were discarded as warm-up. We set ",
                           "`adapt_delta = %s` and `max_treedepth = %d`"),
                    words[LES_METHOD_CHAINS],
                    format(LES_ITER_WARMUP_DEFAULT + LES_ITER_SAMPLING_DEFAULT, big.mark = ","),
                    format(LES_ITER_WARMUP_DEFAULT, big.mark = ","),
                    format(LES_METHOD_ADAPT_DELTA), LES_METHOD_MAX_TREEDEPTH)
ok(has(qmd, sentence), "the guard's constants are the values the Method types")
ok(has(qmd, "posteriors.`r iter_exceptions()``r sampler_settings_guard()`"),
   "the guard is called beside the Method's sentence")
# The first assignment of each constant is its literal default. The iterations are assigned
# again through the LES_ITER_* overrides, which are left out.
shared <- new.env()
for (e in parse(here::here("_shared", "R", "01_bayesian_settings.R"), keep.source = FALSE)) {
  if (is.call(e) && identical(e[[1]], as.name("<-")) && is.name(e[[2]]) &&
      as.character(e[[2]]) %in% c("LES_CHAINS", "LES_ITER_WARMUP", "LES_ITER_SAMPLING",
                                  "LES_CONTROL") &&
      !exists(as.character(e[[2]]), envir = shared, inherits = FALSE)) eval(e, shared)
}
ok(identical(shared$LES_CHAINS, LES_METHOD_CHAINS) &&
     identical(shared$LES_ITER_WARMUP, LES_ITER_WARMUP_DEFAULT) &&
     identical(shared$LES_ITER_SAMPLING, LES_ITER_SAMPLING_DEFAULT) &&
     identical(shared$LES_CONTROL$adapt_delta, LES_METHOD_ADAPT_DELTA) &&
     identical(as.integer(shared$LES_CONTROL$max_treedepth), LES_METHOD_MAX_TREEDEPTH),
   "the Method's settings are those of _shared/R/01_bayesian_settings.R")

cat("All sampler-settings backfill and guard checks passed.\n")
