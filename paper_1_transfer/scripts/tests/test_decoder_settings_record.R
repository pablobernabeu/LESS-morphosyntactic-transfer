# =============================================================================
# paper_1_transfer/scripts/tests/test_decoder_settings_record.R
# -----------------------------------------------------------------------------
# Checks the record of the three decoder settings the Method states (ISSUES.md R1-10): the
# ridge of the discriminant, the cluster-forming level and the temporal-generalisation
# stride.
#   * The manuscript's phrases (dec_ridge_txt(), dec_forming_txt(), dec_stride_txt()) print
#     the typed text while the decoding record lacks the settings, and the recorded values
#     once it holds them.
#   * dec_settings_guard() is silent on the committed files and marks a default changed in
#     09_run_decoding.R, a value hpc/08_decoding.slurm sets or records, a recorded value the
#     sentence cannot state, a recorded level other than the .05 that stays typed and a
#     robustness record that disagrees.
#   * The job's provenance step (step 3 of hpc/08_decoding.slurm), run on its own against a
#     temporary store, writes the three settings as new rows after the existing three: 09's
#     defaults when unset, the value when set, an empty value when set but empty. Where no
#     usable bash is found, these checks are skipped and say so.
#
# The helpers are taken from the manuscript itself, whose R code knitr::purl() extracts, and
# only the named definitions are evaluated, so nothing is rendered and no decoding runs.
#
# Run from the project root:
#   Rscript --vanilla paper_1_transfer/scripts/tests/test_decoder_settings_record.R
# =============================================================================

suppressPackageStartupMessages(library(here))

ok <- function(cond, msg) {
  if (!isTRUE(cond)) stop("FAIL: ", msg, call. = FALSE)
  cat("PASS:", msg, "\n")
}
has <- function(x, pattern) grepl(pattern, x, fixed = TRUE)

# --- The helpers, from the manuscript ----------------------------------------
qmd_path <- here::here("paper_1_transfer", "paper_1_morphosyntax.qmd")
code <- file.path(tempdir(), "paper_1_morphosyntax_purl_decsettings.R")
invisible(suppressMessages(knitr::purl(qmd_path, output = code, documentation = 0, quiet = TRUE)))
want <- c(".DEC_TYPED", ".dec_setting", ".dec_usable", ".dec_eq", ".dec_stated", "dec_ridge_txt",
          "dec_forming_txt", "dec_stride_txt", ".dec_script_default", ".dec_job_values",
          "dec_settings_guard")
got <- character()
for (e in parse(code, keep.source = FALSE)) {
  if (is.call(e) && identical(e[[1]], as.name("<-")) && is.name(e[[2]]) &&
      as.character(e[[2]]) %in% want) {
    eval(e, globalenv())
    got <- c(got, as.character(e[[2]]))
  }
}
ok(setequal(got, want), paste("every helper is defined in the manuscript; missing:",
                              paste(setdiff(want, got), collapse = ", ")))

script <- here::here("paper_1_transfer", "scripts", "09_run_decoding.R")
job    <- here::here("paper_1_transfer", "hpc", "08_decoding.slurm")
results <- here::here("paper_1_transfer", "results")
read <- function(f) utils::read.csv(f, stringsAsFactors = FALSE)
NAMES <- c("LES_DECODE_RIDGE", "LES_DECODE_CLUSTER_ALPHA", "LES_DECODE_TGM_STRIDE")
phrases <- function() c(dec_ridge_txt(), dec_forming_txt(), dec_stride_txt())
TYPED <- c("one thousandth of its mean diagonal", "95th", "two")
guard <- function(tbl, rob = NULL, s = script, j = job) {
  dec_settings_guard(tbl = tbl, rob = rob, script = s, job = j)
}
# A decoding record as the job writes it: the three existing rows, then the given settings.
record <- function(ridge = "1e-3", alpha = "0.05", stride = "2", extra = NULL) {
  v <- c(ridge = ridge, alpha = alpha, stride = stride)
  keep <- !is.na(v)
  d <- data.frame(component = c("seed:LES_DECODE_SEED", "LES_DECODE_NPERM", "LES_DECODE_TIME_STEP_MS",
                                NAMES[keep], extra),
                  version = c("20260702", "1000", "4", unname(v[keep]),
                              if (length(extra)) rep("1", length(extra))),
                  recorded_utc = "2026-12-04T12:00:00Z", stringsAsFactors = FALSE)
  f <- tempfile(fileext = ".csv")
  writeLines(c("component,version,recorded_utc",
               paste(d$component, d$version, d$recorded_utc, sep = ",")), f)
  read(f)
}
# A copy of 09 or of the job file with one line changed.
variant <- function(path, from, to, fixed = TRUE) {
  x <- readLines(path, warn = FALSE)
  hit <- grepl(from, x, fixed = fixed)
  stopifnot(sum(hit) == 1L)
  x[hit] <- if (is.null(to)) x[hit] else sub(from, to, x[hit], fixed = fixed)
  f <- tempfile(fileext = paste0(".", tools::file_ext(path)))
  writeLines(x, f)
  f
}
add_line <- function(path, after, line) {
  x <- readLines(path, warn = FALSE)
  i <- which(startsWith(x, after))[1]
  f <- tempfile()
  writeLines(append(x, line, i), f)
  f
}

# --- The committed state ---------------------------------------------------------
committed <- read(file.path(results, "_decoding_provenance.csv"))
ok(!any(NAMES %in% committed$component), "the committed decoding record predates the settings")
.dprov_tbl <- committed
ok(identical(phrases(), TYPED), "without the settings in the record the Method prints its typed text")
.dprov_tbl <- NULL
ok(identical(phrases(), TYPED), "without any decoding record it prints the same text")
ok(identical(unname(vapply(NAMES, .dec_script_default, "", path = script)), c("1e-3", "0.05", "2")),
   "the defaults are read from 09_run_decoding.R without running it")
ok(identical(lapply(NAMES, .dec_job_values, path = job), list("1e-3", "0.05", "2")),
   "the job file gives each setting only as the default it records")
ok(identical(guard(committed, read(file.path(results, "_decoding_provenance_exclreproc.csv"))), ""),
   "the committed records, 09 and the job file agree with the Method: no marker")
ok(identical(guard(NULL), ""), "no decoding record: no marker")

# --- A changed default is caught before the next run -----------------------------------
g <- guard(committed, s = variant(script, 'unset = "1e-3"', 'unset = "1e-2"'))
ok(startsWith(g, " **[Check: ") && endsWith(g, ".]**") &&
     has(g, "09_run_decoding.R defaults LES_DECODE_RIDGE to 1e-2, the Method states 0.001"),
   "a ridge default changed in 09 is marked")
g <- guard(committed, s = variant(script, 'unset = "2"))', 'unset = "4"))'))
ok(has(g, "09_run_decoding.R defaults LES_DECODE_TGM_STRIDE to 4, the Method states 2"),
   "a stride default changed in 09 is marked")
g <- guard(committed, s = variant(script, 'as.numeric(Sys.getenv("LES_DECODE_CLUSTER_ALPHA", unset = "0.05"))',
                                  '0.05'))
ok(has(g, "the default of LES_DECODE_CLUSTER_ALPHA could not be read from 09_run_decoding.R"),
   "a level no longer read from the environment is marked")
ok(identical(guard(committed, s = tempfile()), ""), "without the script there is nothing to compare")
g <- guard(committed, j = add_line(job, "export LES_DECODE_SEED=", "export LES_DECODE_CLUSTER_ALPHA=0.01"))
ok(has(g, "08_decoding.slurm gives LES_DECODE_CLUSTER_ALPHA as '0.01', the Method states 0.05"),
   "a level the job exports is marked")
g <- guard(committed, j = add_line(job, "#SBATCH --array", "#SBATCH --export=ALL,LES_DECODE_TGM_STRIDE=4"))
ok(has(g, "08_decoding.slurm gives LES_DECODE_TGM_STRIDE as '4'"), "a stride in an #SBATCH --export list is marked")
g <- guard(committed, j = variant(job, '${LES_DECODE_RIDGE-1e-3}', '${LES_DECODE_RIDGE-1e-2}'))
ok(has(g, "08_decoding.slurm gives LES_DECODE_RIDGE as '1e-2'"), "a default the job records out of step is marked")
ok(identical(guard(committed, j = add_line(job, "export LES_DECODE_SEED=",
                                           'export LES_DECODE_RIDGE="${LES_DECODE_RIDGE:-1e-3}"')), "") &&
     identical(guard(committed, j = add_line(job, "export LES_DECODE_SEED=",
                                             "# export LES_DECODE_RIDGE=5")), ""),
   "an export of the stated default and a commented-out line are not marked")

# --- The record holds the settings ------------------------------------------------
.dprov_tbl <- record()
ok(identical(phrases(), TYPED), "a record of the defaults prints the same text")
ok(identical(guard(.dprov_tbl), ""), "and gives no marker")
ok(identical(guard(.dprov_tbl, s = variant(script, 'unset = "1e-3"', 'unset = "1e-2"')), ""),
   "once recorded, a setting is no longer compared with 09's current default")
for (x in list(list(record(ridge = "0.01"), "one hundredth of its mean diagonal", 1),
               list(record(ridge = "1e-04"), "one ten-thousandth of its mean diagonal", 1),
               list(record(ridge = "0.0025"), "0.0025 times its mean diagonal", 1),
               list(record(alpha = "0.025"), "97.5th", 2),
               list(record(alpha = "0.01"), "99th", 2),
               list(record(alpha = "0.09"), "91st", 2),
               list(record(stride = "4"), "four", 3),
               list(record(stride = "12"), "12", 3))) {
  .dprov_tbl <- x[[1]]
  ok(identical(phrases()[x[[3]]], x[[2]]), paste0("a recorded value is printed as '", x[[2]], "'"))
}
.dprov_tbl <- record(alpha = "0.01")
g <- guard(.dprov_tbl)
ok(has(g, "the decoding record gives LES_DECODE_CLUSTER_ALPHA = 0.01, but the FDR level (q < .05)"),
   "a recorded level other than .05 is marked, since the FDR level and the figure note stay typed")
for (x in list(list(record(ridge = ""), "LES_DECODE_RIDGE (NA)", 1),
               list(record(ridge = "-1"), "LES_DECODE_RIDGE (-1)", 1),
               list(record(stride = "1"), "LES_DECODE_TGM_STRIDE (1)", 3),
               list(record(alpha = "abc"), "LES_DECODE_CLUSTER_ALPHA (NA)", 2),
               list(record(extra = "LES_DECODE_RIDGE"), "LES_DECODE_RIDGE (NA)", 1))) {
  .dprov_tbl <- x[[1]]
  g <- guard(.dprov_tbl)
  ok(has(g, paste0("the decoding record's ", x[[2]], " cannot be stated, so the typed")) &&
       identical(phrases()[x[[3]]], TYPED[x[[3]]]),
     paste("an unusable record value,", x[[2]], ", keeps the typed text and is marked"))
}
.dprov_tbl <- record(ridge = NA, stride = NA)
ok(identical(phrases(), TYPED) && identical(guard(.dprov_tbl), ""),
   "a record holding only some settings prints those and keeps the typed text for the rest")
ok(has(guard(.dprov_tbl, s = variant(script, 'unset = "2"))', 'unset = "3"))')), "LES_DECODE_TGM_STRIDE to 3"),
   "and the settings it lacks are still compared with 09's defaults")
.dprov_tbl <- record()
ok(identical(guard(.dprov_tbl, rob = record()), ""), "a robustness record that agrees gives no marker")
g <- guard(.dprov_tbl, rob = record(ridge = "0.01"))
ok(has(g, "the robustness decoding record gives LES_DECODE_RIDGE = 0.01, the Method states 0.001"),
   "a robustness record that disagrees is marked")
ok(has(guard(committed, rob = record(stride = "4")), "LES_DECODE_TGM_STRIDE = 4, the Method states 2"),
   "a robustness record is compared with the typed value while the primary record lacks it")

# --- Where the manuscript uses them ------------------------------------------------
qmd <- gsub("[[:space:]]+", " ", paste(readLines(qmd_path, warn = FALSE), collapse = " "))
ok(has(qmd, "AUC exceeded the `r dec_forming_txt()` percentile of the pooled permutation null.") &&
     has(qmd, "was ridged by `r dec_ridge_txt()` for numerical stability.`r dec_settings_guard()`") &&
     has(qmd, "coarsened by a factor of `r dec_stride_txt()` on both axes."),
   "the Method prints the three phrases and calls the guard")
ok(has(qmd, "the cluster-forming threshold, the 95th percentile of the pooled within-participant permutation null") &&
     has(qmd, "(*q* < .05)") && has(qmd, "(*p* < .05)") && has(qmd, "procedure ($q < .05$)"),
   "the typed .05 phrases the guard answers for are where it says")

# --- The job's provenance step, run on its own --------------------------------------
# Step 3 of hpc/08_decoding.slurm, from the line that stamps the time to the redirection into
# the record, run with bash against a temporary store.
x <- readLines(job, warn = FALSE)
from <- which(startsWith(x, 'NOW="$(date -u'))
to <- which(grepl('_decoding_provenance${TAG}.csv"', x, fixed = TRUE))
ok(length(from) == 1L && length(to) == 1L && to > from, "step 3 of the job is found")
step3 <- x[from:to]
store <- normalizePath(tempfile("store_"), winslash = "/", mustWork = FALSE)
dir.create(file.path(store, "paper_1_transfer", "results"), recursive = TRUE)
# A shell script written with LF line ends on every platform, run with bash. Returns its
# standard output, with the exit status as an attribute.
bash <- Sys.which("bash")
run_sh <- function(lines) {
  sh <- tempfile(fileext = ".sh")
  con <- file(sh, "wb")
  writeLines(lines, con)
  close(con)
  suppressWarnings(tryCatch(system2(bash, shQuote(normalizePath(sh, winslash = "/")),
                                    stdout = TRUE, stderr = FALSE),
                            error = function(e) structure(character(), status = 127L)))
}
# Asked up to three times, since a shell can fail to start on a busy Windows machine.
usable <- FALSE
for (attempt in seq_len(3L)) {
  usable <- nzchar(bash) && identical(run_sh(sprintf('test -d "%s" && echo yes', store)), "yes")
  if (usable) break
}
run_step3 <- function(settings, tag = "") {
  out <- run_sh(c("set -o errexit", "set -o nounset",
                  "unset LES_DECODE_RIDGE LES_DECODE_CLUSTER_ALPHA LES_DECODE_TGM_STRIDE",
                  settings,
                  sprintf('LES_STORE="%s"', store), sprintf('TAG="%s"', tag),
                  "LES_DECODE_SEED=20260702", "LES_DECODE_NPERM=1000", "LES_DECODE_TIME_STEP_MS=4",
                  step3))
  status <- if (is.null(attr(out, "status"))) 0L else attr(out, "status")
  f <- file.path(store, "paper_1_transfer", "results", paste0("_decoding_provenance", tag, ".csv"))
  list(status = status, lines = readLines(f, warn = FALSE), tbl = read(f))
}
if (!usable) {
  cat("SKIP: no bash that can reach the temporary folder, so step 3 of the job was not run\n")
} else {
  r <- run_step3(character())
  ok(r$status == 0L && identical(r$tbl$component, c("seed:LES_DECODE_SEED", "LES_DECODE_NPERM",
                                                    "LES_DECODE_TIME_STEP_MS", NAMES)) &&
       identical(r$lines[1], "component,version,recorded_utc") && length(unique(r$tbl$recorded_utc)) == 1L,
     "step 3 writes the three settings as rows after the existing three, under the same header and time")
  ok(identical(sub(",[^,]*$", "", r$lines[-1]),
               c("seed:LES_DECODE_SEED,20260702", "LES_DECODE_NPERM,1000", "LES_DECODE_TIME_STEP_MS,4",
                 "LES_DECODE_RIDGE,1e-3", "LES_DECODE_CLUSTER_ALPHA,0.05", "LES_DECODE_TGM_STRIDE,2")),
     "with the three unset it records 09's defaults, and the existing rows are unchanged")
  .dprov_tbl <- r$tbl
  ok(identical(phrases(), TYPED) && identical(guard(r$tbl), ""),
     "the manuscript reads that record back as its typed text, with no marker")
  r <- run_step3(c("export LES_DECODE_RIDGE=0.01", "export LES_DECODE_CLUSTER_ALPHA=0.025",
                   "export LES_DECODE_TGM_STRIDE=4"), tag = "_exclreproc")
  ok(identical(sub(",[^,]*$", "", r$lines[5:7]),
               c("LES_DECODE_RIDGE,0.01", "LES_DECODE_CLUSTER_ALPHA,0.025", "LES_DECODE_TGM_STRIDE,4")),
     "set values are recorded as exported, in the robustness arm's own file")
  .dprov_tbl <- r$tbl
  ok(identical(phrases(), c("one hundredth of its mean diagonal", "97.5th", "four")),
     "and the manuscript prints them")
  r <- run_step3("export LES_DECODE_RIDGE=")
  ok(r$status == 0L && startsWith(r$lines[5], "LES_DECODE_RIDGE,,"),
     "a variable set but empty is recorded empty, as 09 receives it")
  ok(has(guard(r$tbl), "the decoding record's LES_DECODE_RIDGE (NA) cannot be stated"),
     "and the manuscript marks it")
  # The watcher of the gender run (08b) reads the permutation count from the same file.
  awk <- grep("awk -F,.*LES_DECODE_NPERM", readLines(here::here("paper_1_transfer", "hpc", "08b_verify_gender_decoding.slurm"),
                                  warn = FALSE), value = TRUE)
  out <- run_sh(c(sprintf('PROV="%s/paper_1_transfer/results/_decoding_provenance.csv"', store),
                  trimws(awk), 'echo "${EXPECT}"'))
  ok(length(awk) == 1L && identical(as.vector(out), "1000"),
     "08b still reads the permutation count from the longer record")
}

cat("All decoder-settings record checks passed.\n")
