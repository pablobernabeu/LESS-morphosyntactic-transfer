# =============================================================================
# paper_1_transfer/scripts/tests/test_rsvp_design.R
# -----------------------------------------------------------------------------
# Checks the RSVP design values that 01b_extract_rsvp_timing.R adds to the timing census
# (ISSUES.md R1-13) and the manuscript's helpers that print and guard them:
#   * build_rsvp_timing() on synthetic OpenSesame logs of Sessions 2, 3, 4 and 6 in the
#     format 01b reads (one semicolon-delimited): the duration ranges; the share of words
#     that follow the display-duration rule, with every character of a token counted,
#     attached punctuation included (tokens with an a-ring, an o-slash and a full stop);
#     the median asynchrony between non-critical words; the words after a critical word in
#     the third and in the fourth position; the filler sentences; the rows with another
#     target word; and rows the census excludes or ignores;
#   * the one-row CSV: the committed columns first, in their order, then the new ones;
#   * .les_rsvp_design() on its own, on a duration logged as if the full stop did not count;
#   * the rule constants of 01b against those the manuscript types;
#   * rsvp_design(), rsvp_rule_guard() and rsvp_position_guard() in the manuscript: the
#     typed values without the new columns, the record's values with them (also after a
#     round trip through the CSV reader), the pending marker on an incomplete record, and
#     the markers on a contradiction;
#   * long_critical_guard(), on the count of critical words of ten or more characters by
#     condition (results/_long_critical_words.csv): silent on the committed count and on
#     equal shares, and marked on unequal ones, a missing condition or a missing column.
# The 01b definitions are parsed from the script, and the manuscript's are taken from
# knitr::purl(); only the named definitions are evaluated, so no real log is read and
# nothing is rendered. Non-ASCII tokens are written as escapes and compared as bytes, so
# the checks hold in a C locale too.
#
# Run from the project root:
#   Rscript --vanilla paper_1_transfer/scripts/tests/test_rsvp_design.R
# =============================================================================

suppressPackageStartupMessages({
  library(here)
  source(here::here("_shared", "R", "00_paths.R"))
  source(here::here("_shared", "R", "03_data_manifest.R"))
  source(here::here("paper_1_transfer", "scripts", "_config.R"))
})

ok <- function(cond, msg) {
  if (!isTRUE(cond)) stop("FAIL: ", msg, call. = FALSE)
  cat("PASS:", msg, "\n")
}
has <- function(x, pattern) grepl(pattern, x, fixed = TRUE)
same_bytes <- function(a, b) identical(charToRaw(enc2utf8(a)), charToRaw(enc2utf8(b)))

# Evaluates the named top-level assignments of a parsed file in the global environment.
eval_named <- function(path, want) {
  got <- character()
  for (e in parse(path, keep.source = FALSE, encoding = "UTF-8")) {
    if (is.call(e) && identical(e[[1]], as.name("<-")) && is.name(e[[2]]) &&
        as.character(e[[2]]) %in% want) {
      eval(e, globalenv())
      got <- c(got, as.character(e[[2]]))
    }
  }
  got
}

# --- The census, from 01b ----------------------------------------------------
want_01b <- c(".les_word_cols", ".les_dur_cols", ".les_onset_cols", ".LES_RSVP_DURATION_RULE",
              ".read_one_logfile", ".les_rsvp_matrices", ".les_rsvp_n_words", ".les_rsvp_design",
              "build_rsvp_timing", ".les_rsvp_timing_row")
got <- eval_named(here::here("paper_1_transfer", "scripts", "01b_extract_rsvp_timing.R"), want_01b)
ok(setequal(got, want_01b), paste("every census definition is in 01b; missing:",
                                  paste(setdiff(want_01b, got), collapse = ", ")))

# Synthetic logs. Each sentence gives its tokens, nominal durations, target word and the
# onset-to-onset steps; onsets are their running sum. The nominal durations follow
# max(250, 250 + 35 x (characters - 3)), less 40 for the critical word, with every
# character counted: 'bl\u00e5' (3 characters, 4 bytes) 250, 's\u00f8ster.' (7 characters
# with its full stop) 390, 'n\u00e5.' 250, 'ogsaa.' 355.
sentence <- function(part, target, words, durations, steps, trial, t0 = 1000) {
  stopifnot(length(words) == length(durations), length(steps) == length(words) - 1L)
  list(part = part, target = target, words = words, durations = durations,
       onsets = t0 + c(0, cumsum(steps)), trial = trial)
}
log_lines <- function(sentences, delim = ",") {
  q <- function(x) if (delim == ",") paste0('"', x, '"') else x
  head <- c("subject_nr", "session_part", "target_word_location", "trial",
            .les_word_cols, .les_dur_cols, .les_onset_cols, "response")
  rows <- vapply(sentences, function(s) {
    n <- length(s$words); pad <- function(x) c(as.character(x), rep("", 10L - n))
    onsets <- as.character(s$onsets); onsets[is.na(s$onsets)] <- ""
    paste(q(c("1", s$part, s$target, s$trial, pad(s$words), pad(s$durations),
              c(onsets, rep("", 10L - n)), "left")), collapse = delim)
  }, character(1))
  c(paste(q(head), collapse = delim), rows)
}
lab <- file.path(tempdir(), "les_rsvp_design_logs")
unlink(lab, recursive = TRUE)
write_log <- function(session, file, sentences, delim = ",") {
  dir.create(file.path(lab, paste("Session", session)), recursive = TRUE, showWarnings = FALSE)
  con <- file(file.path(lab, paste("Session", session), file), "wb")
  writeBin(charToRaw(enc2utf8(paste0(paste(log_lines(sentences, delim), collapse = "\n"), "\n"))), con)
  close(con)
}
bad <- rep(999, 6)                                   # durations no counted row may carry
write_log(2, "subject-1.csv", list(
  sentence("Experiment", "word3", c("Gateje", "er", "dyreju", "og", "noekkelje", "ogsaa."),
           c(355, 250, 315, 250, 460, 355), c(610, 505, 745, 505, 715), 1),
  sentence("Experiment", "word4",
           c("Det", "er", "bl\u00e5", "huset", "i", "dag", "med", "s\u00f8ster."),
           c(250, 250, 250, 280, 250, 250, 250, 390), c(505, 505, 505, 748, 505, 505, 505), 2),
  sentence("Experiment", "", c("Katten", "sover", "under", "bordet."),
           c(355, 320, 320, 390), c(605, 570, 570), 3),
  sentence("Experiment", "", c("Hei", "der"), c(250, 250), c(NA), 4),        # onset missing
  sentence("Test", "word3", letters[1:6], bad, rep(100, 5), 5),
  sentence("Experiment", "word5", letters[1:6], bad, rep(100, 5), 6)))
write_log(3, "subject-2.csv", list(
  sentence("Experiment", "word3", c("The", "car", "zetruck", "is", "red", "and", "big", "too."),
           c(250, 250, 350, 250, 250, 250, 250, 285), c(505, 505, 760, 505, 505, 505, 505), 1)),
  delim = ";")
write_log(4, "subject-3.csv", list(
  sentence("Experiment", "word4",
           c("Jeg", "har", "en", "stol", "som", "er", "veldig", "fin", "og", "ny."),
           c(250, 250, 250, 245, 250, 250, 355, 250, 250, 250),
           c(505, 505, 505, 746, 505, 505, 610, 505, 505), 1)))
write_log(6, "subject-4.csv", list(
  sentence("Experiment", "word3", letters[1:6], bad, c(505, 505, 745, NA, 505), 1),  # excluded
  sentence("Experiment", "word4", c("Vi", "ser", "et", "hus", "i", "byen", "n\u00e5."),
           c(250, 250, 250, 210, 250, 285, 250), c(505, 505, 505, 801, 505, 540), 2)))

behavioural_lab_path <- function(...) file.path(lab, ...)
timing <- suppressMessages(build_rsvp_timing())

# The census's own fields, which the design values must leave as they were.
ok(timing$n_trials == 5L && identical(as.integer(timing$n_trials_by_session), c(2L, 1L, 1L, 1L)),
   "five critical-word trials are counted, two of them in Session 2")
ok(timing$next_onset_min_ms == 745 && timing$next_onset_max_ms == 801 &&
     timing$next_onset_median_ms == 748, "the first subsequent onsets give 745--801 ms, median 748")
ok(timing$second_onset_min_ms == 1250 && timing$max_onsets_within_900ms == 1L &&
     timing$min_onsets_within_900ms == 1L, "one subsequent onset within 900 ms, the second at 1250 ms")
ok(identical(unname(timing$n_rows_excluded), c(1L, 0L, 0L, 0L)) && timing$n_files_read == 4L,
   "the row with a missing onset is tallied, and the Test row is ignored")

# The design values.
ok(timing$noncritical_duration_min_ms == 250 && timing$noncritical_duration_max_ms == 460,
   "non-critical durations range 250--460 ms, the excluded rows' 999 ms left out")
ok(timing$critical_duration_min_ms == 210 && timing$critical_duration_max_ms == 350,
   "critical durations range 210--350 ms")
ok(identical(timing$noncritical_duration_rule_share, 1) &&
     identical(timing$critical_duration_rule_share, 1),
   "every duration follows the rule with all characters counted, a-ring, o-slash and full stop included")
ok(timing$n_noncritical_words == 38L, "38 non-critical words: the counted trials' and the filler's")
ok(timing$n_noncritical_steps == 27L && timing$noncritical_soa_median_ms == 505,
   "27 non-critical steps, none into or out of a critical word, with median 505 ms")
ok(timing$words_after_critical_min == 3L && timing$words_after_critical_max == 6L,
   "three to six words follow the critical word, in the third and the fourth position")
ok(timing$n_filler_sentences == 1L && timing$n_filler_rows_excluded == 1L,
   "one filler enters, and the one with a missing onset is tallied")
ok(timing$n_rows_other_target_location == 1L, "the Experiment row with target word5 is counted")
ok(identical(c(timing$duration_rule_base_ms, timing$duration_rule_ms_per_character,
               timing$duration_rule_free_characters, timing$duration_rule_critical_offset_ms),
             c(250, 35, 3, 40)), "the record carries the rule it tested")
ok(length(timing) == 34L, "the census list has its 34 fields")

# The one-row CSV keeps the columns of the earlier record, in order, and appends the 18
# added for the revision. The committed record already has them all.
row <- .les_rsvp_timing_row(timing)
committed <- utils::read.csv(here::here("paper_1_transfer", "results", "_rsvp_timing.csv"),
                             stringsAsFactors = FALSE)
new_cols <- c("noncritical_duration_min_ms", "noncritical_duration_max_ms",
              "critical_duration_min_ms", "critical_duration_max_ms",
              "noncritical_duration_rule_share", "critical_duration_rule_share",
              "noncritical_soa_median_ms", "words_after_critical_min", "words_after_critical_max",
              "n_noncritical_words", "n_noncritical_steps", "n_filler_sentences",
              "n_filler_rows_excluded", "n_rows_other_target_location", "duration_rule_base_ms",
              "duration_rule_ms_per_character", "duration_rule_free_characters",
              "duration_rule_critical_offset_ms")
ok(identical(names(row), names(committed)) && identical(utils::tail(names(row), 18L), new_cols),
   "the CSV row has the committed columns in their order, the 18 added for the revision last")
ok(nrow(row) == 1L && all(vapply(row, length, integer(1)) == 1L), "the CSV row is one row")

# --- .les_rsvp_design() on its own ---------------------------------------------------------
W <- rbind(c("Vi", "ser", "bl\u00e5", "s\u00f8ster.", "i", "dag", rep(NA, 4)),
           c("Det", "er", "et", "hus", "ved", "sj\u00f8en.", rep(NA, 4)))
D <- rbind(c(250, 250, 210, 390, 250, 250, rep(NA, 4)),
           c(250, 250, 250, 210, 250, 355, rep(NA, 4)))
O <- rbind(c(0, 505, 1010, 1750, 2395, 2900, rep(NA, 4)),
           c(0, 505, 1010, 1515, 2260, 2765, rep(NA, 4)))
d <- .les_rsvp_design(W, D, O, .les_rsvp_n_words(W), c(3L, 4L))
ok(identical(.les_rsvp_n_words(W), c(6L, 6L)), "displayed words stop at the first empty slot")
ok(identical(d$critical_ms, c(210, 210)) && all(d$critical_rule),
   "critical words in the third and fourth positions are 40 ms below the rule ('bl\u00e5' has three characters)")
ok(identical(sort(d$steps_ms), c(505, 505, 505, 505, 505, 645)),
   "the steps into and out of each critical word are left out, row by row")
ok(identical(d$words_after, c(3L, 2L)), "words after the critical word are counted per row")
ok(all(d$noncritical_rule), "'s\u00f8ster.' at 390 ms and 'sj\u00f8en.' at 355 ms follow the rule")
D2 <- D; D2[1, 4] <- 355                             # as if the full stop did not count
d2 <- .les_rsvp_design(W, D2, O, .les_rsvp_n_words(W), c(3L, 4L))
ok(sum(!d2$noncritical_rule) == 1L, "a duration that leaves the full stop out does not follow the rule")
D3 <- D; D3[2, 2] <- NA
ok(sum(!.les_rsvp_design(W, D3, O, .les_rsvp_n_words(W), c(3L, 4L))$noncritical_rule) == 1L,
   "a missing duration does not follow the rule")
f <- .les_rsvp_design(W[1, , drop = FALSE], D[1, , drop = FALSE], O[1, , drop = FALSE], 6L, NA_integer_)
ok(length(f$noncritical_ms) == 6L && length(f$steps_ms) == 5L && !length(f$words_after),
   "a sentence without a critical word gives every word and step as non-critical")
ok(same_bytes(W[1, 4], "s\u00f8ster.") && nchar(W[1, 4], type = "chars") == 7L,
   "the o-slash token has seven characters, full stop included")

# --- The manuscript's helpers -----------------------------------------------------------
code <- file.path(tempdir(), "paper_1_morphosyntax_purl_rsvp.R")
invisible(suppressMessages(knitr::purl(here::here("paper_1_transfer", "paper_1_morphosyntax.qmd"),
                                       output = code, documentation = 0, quiet = TRUE)))
want <- c(".num_word", "rsvp_one_guard", "rsvp_tim", ".RSVP_DESIGN_FIELDS", ".RSVP_TYPED_DESIGN",
          ".RSVP_TYPED_RULE", ".rsvp_design_state", "rsvp_design", "rsvp_rule_guard",
          "rsvp_position_guard", ".LONG_CRIT_VIOLATION", "long_critical_guard")
got <- eval_named(code, want)
ok(setequal(unique(got), want), paste("every helper is defined in the manuscript; missing:",
                                      paste(setdiff(want, got), collapse = ", ")))
ok(identical(.RSVP_DESIGN_FIELDS, intersect(new_cols, .RSVP_DESIGN_FIELDS)) &&
     all(.RSVP_DESIGN_FIELDS %in% new_cols), "the manuscript reads only columns 01b writes")

# The constants the guard checks are the ones the Procedure types and the ones 01b tests.
qmd <- readLines(here::here("paper_1_transfer", "paper_1_morphosyntax.qmd"), encoding = "UTF-8",
                 warn = FALSE)
prose <- paste(qmd, collapse = " ")
m <- regmatches(prose, regexec(paste0("\\$([0-9]+) \\+ ([0-9]+) \\\\times \\(\\\\text\\{characters\\} - ",
                                      "([0-9]+)\\)\\$ ms, and never for less than ([0-9]+) ms"), prose))[[1]]
crit <- regmatches(prose, regexec("The critical word's programmed duration was ([0-9]+) ms shorter", prose))[[1]]
ok(length(m) == 5L && length(crit) == 2L, "the Procedure types the rule in the expected words")
ok(identical(as.numeric(c(m[2:4], crit[2])), unname(.RSVP_TYPED_RULE)) &&
     as.numeric(m[5]) == .RSVP_TYPED_RULE[["base_ms"]],
   "the typed formula, floor and offset are .RSVP_TYPED_RULE")
ok(identical(.LES_RSVP_DURATION_RULE, .RSVP_TYPED_RULE),
   "01b tests the rule the Procedure types, so a changed rule is caught before the next run")

# A census written before the design values: the Procedure keeps its typed values, which
# are those of the committed census.
.rsvp_tim <- as.list(committed[1, setdiff(names(committed), new_cols), drop = FALSE])
ok(.rsvp_design_state() == "absent", "a census without the design columns has no design values")
ok(rsvp_design("noncritical") == "250--600" && rsvp_design("critical") == "210--560" &&
     rsvp_design("soa") == "605" && rsvp_design("words_after") == "three to six",
   "without them the typed values print")
ok(rsvp_rule_guard() == "" && rsvp_position_guard() == "", "and both guards are silent")
.rsvp_tim <- NULL
ok(rsvp_design("words_after") == "three to six" && rsvp_rule_guard() == "",
   "without a census the typed values print and the guards are silent")
.rsvp_tim <- as.list(committed[1, , drop = FALSE])
ok(.rsvp_design_state() == "complete" && rsvp_rule_guard() == "" && rsvp_position_guard() == "" &&
     identical(unname(vapply(names(.RSVP_TYPED_DESIGN), rsvp_design, "")), unname(.RSVP_TYPED_DESIGN)),
   "the committed census is complete, the guards are silent on it, and it prints the typed values")

# A census with the design values, read back as the manuscript reads it.
csv <- file.path(tempdir(), "les_rsvp_timing_test.csv")
utils::write.csv(row, csv, row.names = FALSE)
.rsvp_tim <- as.list(utils::read.csv(csv, stringsAsFactors = FALSE)[1, , drop = FALSE])
ok(.rsvp_design_state() == "complete", "the written census reads back complete")
ok(rsvp_design("noncritical") == "250--460" && rsvp_design("critical") == "210--350" &&
     rsvp_design("soa") == "505" && rsvp_design("words_after") == "three to six",
   "the record's ranges, median and word counts print")
ok(rsvp_rule_guard() == "", "the rule guard is silent while the record holds the typed rule")
ok(has(rsvp_position_guard(), "[Check: 1 experiment row of the logs places the critical word"),
   "the synthetic row with target word5 is marked")
ok(rsvp_tim("n_trials", big = TRUE) == "5" && rsvp_one_guard() == "",
   "the census's earlier fields still print with the new columns present")
.rsvp_tim$n_rows_other_target_location <- 0L
ok(rsvp_position_guard() == "", "the position guard is silent when no row names another target word")
full <- .rsvp_tim

.rsvp_tim$words_after_critical_max <- 4L; .rsvp_tim$words_after_critical_min <- 4L
.rsvp_tim$noncritical_soa_median_ms <- 506.5
ok(rsvp_design("words_after") == "four" && rsvp_design("soa") == "507",
   "equal ends print one number word, and a half millisecond rounds up")
.rsvp_tim <- full; .rsvp_tim$noncritical_duration_rule_share <- 1 - 1e-6
g <- rsvp_rule_guard()
ok(has(g, "[Check:") && has(g, "99.99%") && has(g, "100.00%"),
   "a share just below 1 is marked and never shown as 100%")
.rsvp_tim <- full; .rsvp_tim$critical_duration_rule_share <- 0.5
ok(has(rsvp_rule_guard(), "50.00% of the critical words"), "a critical share below 1 is marked")
.rsvp_tim <- full; .rsvp_tim$duration_rule_ms_per_character <- 30
ok(has(rsvp_rule_guard(), "different duration rule"), "a census that tested another rule is marked")
.rsvp_tim <- full; .rsvp_tim$n_rows_other_target_location <- 1200L
ok(has(rsvp_position_guard(), "1,200 experiment rows"), "rows with another target word are marked")
.rsvp_tim <- full; .rsvp_tim$words_after_critical_max <- NULL
ok(.rsvp_design_state() == "incomplete" && has(rsvp_design("noncritical"), "pending") &&
     rsvp_rule_guard() == "" && rsvp_position_guard() == "",
   "a missing design column prints the pending marker in place of every value")
.rsvp_tim <- full; .rsvp_tim$critical_duration_min_ms <- NA
ok(.rsvp_design_state() == "incomplete" && has(rsvp_design("critical"), "pending"),
   "a missing value prints the pending marker")

# --- long_critical_guard(): long critical words by condition ---------------------------
lc <- data.frame(property = rep(c("differential_object_marking", "gender_agreement",
                                  "verb_object_number_agreement"), each = 2),
                 grammaticality = c("DOM violation", "grammatical", "gender violation", "grammatical",
                                    "VOA violation", "grammatical"),
                 n_sentences = c(864L, 864L, 1152L, 1152L, 576L, 576L),
                 n_long_critical = c(48L, 48L, 144L, 144L, 72L, 72L), stringsAsFactors = FALSE)
ok(long_critical_guard(NULL) == "" && long_critical_guard(lc) == "",
   "the long-critical-word guard is silent without the record and on equal counts")
x <- lc; x$n_long_critical[x$grammaticality == "DOM violation"] <- 50L
ok(has(long_critical_guard(x), "[Check:") &&
     has(long_critical_guard(x), "differential_object_marking (48 of 864 grammatical sentences, 50 of 864 violations)"),
   "unequal counts are marked with the property and the counts")
x <- lc; x$n_sentences[x$grammaticality == "VOA violation"] <- 1152L
x$n_long_critical[x$grammaticality == "VOA violation"] <- 144L
ok(long_critical_guard(x) == "", "equal shares in conditions of different size pass")
ok(has(long_critical_guard(lc[lc$grammaticality != "gender violation", ]), "lacks a row"),
   "a missing condition is marked")
ok(has(long_critical_guard(lc[, -4]), "lacks one of its columns"), "a missing column is marked")
lc_committed <- utils::read.csv(here::here("paper_1_transfer", "results", "_long_critical_words.csv"),
                                stringsAsFactors = FALSE)
ok(long_critical_guard(lc_committed) == "", "the guard is silent on the committed count")
ok(grepl("analysed here.`r long_critical_guard()`", prose, fixed = TRUE),
   "the Procedure's sentence carries the guard")

cat("\nAll RSVP design-value checks passed.\n")
