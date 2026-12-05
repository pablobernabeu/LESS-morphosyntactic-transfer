# =============================================================================
# paper_1_transfer/scripts/01b_extract_rsvp_timing.R
# Phase 1b -- Recover the RSVP timing of the post-critical word onsets
#             from the OpenSesame presentation logs
# =============================================================================
#
# WHAT THIS SCRIPT PRODUCES
# -------------------------
# paper_1_transfer/data_derived/rsvp_timing_overlap.rds -- a small named list
# holding, for every critical-word trial in the raw presentation logs:
#   * n_trials                  : number of critical-word trials entering the count,
#   * next_onset_min_ms         : minimum   onset latency of the FIRST word after the
#   * next_onset_max_ms         : maximum   critical word, relative to critical-word
#   * next_onset_median_ms      : median    onset (ms),
#   * max_onsets_within_900ms   : the largest number of subsequent word onsets any
#                                 trial shows within (0, 900] ms of the critical
#                                 onset (the manuscript's claim is exactly one),
# together with supporting context (per-session counts, the minimum onset of the
# SECOND subsequent word, exclusion tallies, and provenance fields), followed by the
# RSVP design values the Procedure states (see RSVP DESIGN VALUES below).
#
# paper_1_transfer/results/_rsvp_timing.csv -- the same census as ONE row, which the
# manuscript reads. data_derived/ is not in version control, so a fresh clone would
# otherwise render the timing sentences as pending; results/ is tracked, and the values
# can be checked against the archive. Its columns are every scalar field of the list
# above, under the same names, plus the per-session counts as n_trials_s<session>, the
# exclusion tallies as n_rows_excluded_<reason>, and n_files_skipped. The design values
# were added on 4 December 2026 as columns after generated_utc, so the earlier columns
# keep their order and, for the same logs, their values.
#
# WHY THIS QUANTITY MATTERS
# -------------------------
# Paper 1's late analysis window runs 400--900 ms after critical-word onset. The
# presentation script held the critical word's stimulus-onset asynchrony fixed at
# approximately 750 ms, so on every trial the FOLLOWING word appears inside the
# final roughly 150 ms of that window. The manuscript therefore states (Method,
# "the final ~150 ms of the 400--900 ms window contains the beginning of the
# response to the following word") that across all critical-word trials exactly
# one subsequent word onset falls within 900 ms of the critical word, at
# 743--864 ms. Those numbers were first computed ad hoc in an exploratory session
# (2026-07-25) and never persisted; this script is their reproducible source.
#
# INPUTS (READ-ONLY)
# ------------------
# data/raw data/behavioural data from lab sessions/Session {2,3,4,6}/*.csv
# -- every OpenSesame logfile, one per participant x session (including the
# "-test" and "-experiment" split files that the accuracy extraction's stricter
# ^subject-\d+\.csv$ pattern deliberately leaves out). The relevant columns are
# session_part (the "Experiment" block), target_word_location ("word3"/"word4"
# on critical-word trials; empty on Session 2's locative fillers), word1..word10
# (the displayed tokens), word{i}_duration (nominal display duration, ms) and
# time_word{i} (the logged onset timestamp of word i, ms).
#
# WHY ALL *.csv, AND WHY THE DELIMITER IS SNIFFED
# -----------------------------------------------
# The statement being reproduced is about the stimulus presentation itself, so
# its denominator is every logged critical-word trial, not the modelled subset:
# the manuscript's 64,907 was derived from the full raw logs, before any of the
# EEG-side exclusions (the 1 Hz mis-filtered Session-3 datasets, participants
# with unusable trigger streams, artefact rejection) and with no de-duplication.
# This differs from 02_extract_accuracy.R on two documented points, both
# deliberate there and both reversed here because the question is different:
#   * 02 reads only ^subject-\d+\.csv$; here the split "-test"/"-experiment"
#     files are timing evidence like any other log, so all *.csv are read.
#   * 02 fixes the delimiter to a comma, silently dropping the two Session-4
#     logs (participants 3 and 5) that were re-saved by hand in a spreadsheet,
#     which left them semicolon-delimited and unquoted (ISSUES.md, X5-03); a
#     timing census must not lose 864 trials to a delimiter, so the separator
#     is sniffed from each file's header line. Neither choice writes anything
#     back, so the modelled datasets are unaffected.
#
# DERIVATION (mirrors the original 2026-07-25 computation)
# --------------------------------------------------------
# For every row with session_part == "Experiment" and target_word_location in
# {"word3", "word4"}: count the displayed words (stopping at the first empty
# word slot), require every onset time_word1..time_word{n} to parse and the
# critical word's nominal duration to be present, and require the onset-to-onset
# step to the next word to lie in (0, 5000] ms (a guard against corrupt rows;
# in practice it excludes nothing). The trial then contributes
#   * offsets time_word{j} - time_word{cp} for all j > cp (cp = 3 or 4), of
#     which those in (0, 900] are counted, and
#   * the first subsequent onset latency, whose min/median/max are reported.
# A row with fewer than two displayed words, or with no word after the critical one,
# is counted under no_following_word, and one with a missing onset under
# missing_onset, so every row that reaches the loop is either counted or tallied.
# Session 2's locative filler sentences log no target word and are excluded by
# the target_word_location filter, exactly as in the original computation.
#
# The raw logs carry a known blemish that the original computation did not
# remove and this script therefore keeps, counting it separately: a minority of
# files close by re-logging their final trial at session close. n_duplicate_rows
# counts the counted trials that repeat another row's file, trial number and
# critical-word onset. In practice that is the final row of 107 logfiles, re-logged
# with its response, accuracy and session-end timing fields rewritten, so the
# repeats are not byte-identical; their onsets, which are all this census reads,
# are the same.
#
# NOTE ON THE MEDIAN
# ------------------
# This extraction reproduces the manuscript's 64,907 trials and 743--864 ms
# range exactly, but the median of the full 64,907-trial set is 747 ms, not the
# 748 ms the text carried. The 748 traces to a companion run on the curated
# subset (data/behavioural data from lab sessions/, 46,578 trials, median 748);
# the exploratory session recorded the full-set value as "median 747-748" and
# the drafted wording kept 748. The middle rank of the full set (32,454 of
# 64,907) falls well inside the block of 747 ms values (33,118 trials are at or
# below 747 ms), so 747 is not a rounding knife-edge. The artefact stores the
# full-set value; the manuscript should be wired to it rather than corrected by
# hand.
#
# RSVP DESIGN VALUES
# ------------------
# The Procedure also states the display-duration rule, the duration ranges, the asynchrony
# between non-critical words and how many words follow the critical one. The census takes
# them from the counted critical-word trials and from Session 2's filler sentences
# (Experiment rows with no target word; a filler enters when it has at least two displayed
# words and all their onsets parse, and the rest are tallied in n_filler_rows_excluded):
#   * noncritical_duration_min_ms / _max_ms and critical_duration_min_ms / _max_ms: the
#     range of the nominal durations (word<i>_duration) of the displayed words other than
#     the critical one, and of the critical words;
#   * noncritical_duration_rule_share and critical_duration_rule_share: the share of those
#     words whose nominal duration equals max(250, 250 + 35 x (characters - 3)) ms, and
#     that value less 40 ms for the critical word. The constants are
#     .LES_RSVP_DURATION_RULE below, recorded as the duration_rule_* columns. A missing
#     duration counts as not following the rule;
#   * noncritical_soa_median_ms: the median onset-to-onset step between consecutive
#     displayed words, leaving out the steps into and out of the critical word, whose
#     timing the presentation script sets separately;
#   * words_after_critical_min / _max: displayed words after the critical word, over the
#     counted critical-word trials;
#   * n_rows_other_target_location: Experiment rows whose target word is neither word3 nor
#     word4. The census filter drops such rows, so this count is what lets the record
#     contradict the Procedure's 'third or fourth position'.
# The steps include those of the session-close duplicate rows, as the census's own counts
# do. No plausibility bound applies to them: the census's bound excludes a trial, whereas
# a few corrupt steps cannot move a median taken over several hundred thousand.
#
# How characters are counted. The presentation script does not compute the durations:
# each session's experiment loop reads word<i>_duration, with the words, from its stimulus
# list (session_materials/Session <n>/stimuli/experiment/, the loop's source_file), and
# the log records those values. In the 48 lists, every one of the 136,800 durations
# follows the rule when every character of the token counts, a sentence-final full stop
# included ('ogsaa.', six characters, 355 ms), whereas 13% of the non-critical durations
# fail it when the full stop is left out. No token holds a letter outside ASCII (the
# Norwegian letters are spelt out, as in 'noekkelje' and 'ogsaa') or punctuation inside a
# word. The count is therefore nchar(type = "chars") of the token as read (readr trims
# surrounding white space), punctuation included. It counts code points, as Python's
# len() does, so a token stored in decomposed form would also count its combining marks.
#
# OUTPUT CONTRACT
# ---------------
# Idempotent; writes the .rds under paper_1_transfer/data_derived/ and the one-row CSV
# under paper_1_transfer/results/ (both guarded by les_assert_readonly_data), and runs
# locally via
#   Rscript paper_1_transfer/scripts/01b_extract_rsvp_timing.R
# The counting window and the plausibility bound on the onset-to-onset step are
# LES_P1_RSVP_WINDOW_MS and LES_P1_RSVP_SOA_MAX_MS in _config.R.
# =============================================================================

suppressPackageStartupMessages({
  source(here::here("_shared", "R", "00_paths.R"))
  source(here::here("_shared", "R", "03_data_manifest.R"))
  source(here::here("paper_1_transfer", "scripts", "_config.R"))
  library(readr)
})

# Columns consumed below (the logfiles are far wider).
.les_word_cols  <- paste0("word", 1:10)
.les_dur_cols   <- paste0("word", 1:10, "_duration")
.les_onset_cols <- paste0("time_word", 1:10)

# The display-duration rule the logged durations are checked against (ms): a non-critical
# word of n characters is shown for max(base_ms, base_ms + ms_per_character x (n -
# free_characters)), the critical word for critical_offset_ms less (see RSVP DESIGN VALUES
# in the header). Kept here, not in _config.R, because 08 fingerprints _config.R for the
# decoding tensors.
.LES_RSVP_DURATION_RULE <- c(base_ms = 250, ms_per_character = 35, free_characters = 3,
                             critical_offset_ms = 40)

#' Read one logfile with its delimiter sniffed from the header line
#'
#' Two Session-4 logs, re-saved by hand, are semicolon-delimited (see header); everything
#' else is comma-delimited. Sniffing keeps both without touching any other pipeline.
#' @param file Path of one OpenSesame logfile.
#' @return Its rows, every column as character, restricted to session_part,
#'   target_word_location, trial and the word, duration and onset columns it has.
.read_one_logfile <- function(file) {
  header <- readLines(file, n = 1L, warn = FALSE)
  n_semi  <- lengths(regmatches(header, gregexpr(";", header, fixed = TRUE)))
  n_comma <- lengths(regmatches(header, gregexpr(",", header, fixed = TRUE)))
  delim <- if (isTRUE(n_semi > n_comma)) ";" else ","
  df <- suppressWarnings(readr::read_delim(
    file, delim = delim, na = c("", "NA", "undefined"),
    col_types = readr::cols(.default = readr::col_character()),
    show_col_types = FALSE, progress = FALSE
  ))
  keep <- intersect(names(df),
                    c("session_part", "target_word_location", "trial",
                      .les_word_cols, .les_dur_cols, .les_onset_cols))
  df[, keep, drop = FALSE]
}

#' A logfile's word slots as matrices
#'
#' Short logs may omit trailing slots, so all ten are made to exist (absent ones behave as
#' empty) before the token, onset and duration columns become matrices.
#' @param df Rows of .read_one_logfile().
#' @return A list of W (tokens), O (onsets, ms) and D (nominal durations, ms), each with one
#'   row per row of df and one column per word slot.
.les_rsvp_matrices <- function(df) {
  for (col in c(.les_word_cols, .les_dur_cols, .les_onset_cols))
    if (!col %in% names(df)) df[[col]] <- NA_character_
  list(
    W = as.matrix(df[, .les_word_cols]),
    O = suppressWarnings(matrix(as.numeric(as.matrix(df[, .les_onset_cols])), nrow = nrow(df))),
    D = suppressWarnings(matrix(as.numeric(as.matrix(df[, .les_dur_cols])), nrow = nrow(df)))
  )
}

#' Displayed words per row
#'
#' Counting stops at the first empty word slot, as in the original computation, so content
#' after a gap is ignored.
#' @param W Token matrix of .les_rsvp_matrices().
#' @return An integer vector, one count per row of W.
.les_rsvp_n_words <- function(W) {
  present <- matrix(!is.na(W) & trimws(W) != "", nrow = nrow(W))
  n <- integer(nrow(W)); unbroken <- rep(TRUE, nrow(W))
  for (j in seq_len(ncol(present))) {
    unbroken <- unbroken & present[, j]
    n <- n + unbroken
  }
  n
}

#' The RSVP design values a set of sentences contributes
#'
#' A word's characters are nchar(type = "chars") of its token, attached punctuation
#' included (see RSVP DESIGN VALUES in the header for the evidence).
#' @param W,D,O Token, nominal-duration and onset matrices of .les_rsvp_matrices(), one row
#'   per sentence.
#' @param n_words Displayed words per row (.les_rsvp_n_words()).
#' @param cp The critical word's position per row, NA for a sentence without one.
#' @param rule The duration rule, .LES_RSVP_DURATION_RULE.
#' @return A list over the displayed words and steps of the rows: noncritical_ms and
#'   noncritical_rule (the non-critical words' nominal durations, and whether each equals
#'   the rule; a missing duration does not), critical_ms and critical_rule (the same for
#'   the critical words, against the rule less critical_offset_ms), steps_ms (onset-to-onset
#'   steps between consecutive displayed words, leaving out the steps into and out of the
#'   critical word) and words_after (displayed words after the critical word, one per row
#'   that has one).
.les_rsvp_design <- function(W, D, O, n_words, cp, rule = .LES_RSVP_DURATION_RULE) {
  # Matrices are column-major, so the per-row vectors n_words and cp recycle down the rows.
  slot  <- col(W)
  shown <- slot <= n_words
  crit  <- !is.na(cp) & slot == cp
  chars <- nchar(W, type = "chars")
  expected <- pmax(rule[["base_ms"]], rule[["base_ms"]] +
                     rule[["ms_per_character"]] * (chars - rule[["free_characters"]])) -
    rule[["critical_offset_ms"]] * crit
  follows <- !is.na(D) & !is.na(expected) & abs(D - expected) < 1e-9
  noncrit <- shown & !crit
  is_crit <- shown & crit
  from <- slot[, -ncol(W), drop = FALSE]
  step_in <- from + 1L <= n_words & (is.na(cp) | (from != cp & from + 1L != cp))
  steps <- O[, -1L, drop = FALSE] - O[, -ncol(O), drop = FALSE]
  list(noncritical_ms = D[noncrit], noncritical_rule = follows[noncrit],
       critical_ms = D[is_crit], critical_rule = follows[is_crit],
       steps_ms = steps[step_in],
       words_after = (n_words - cp)[!is.na(cp)])
}

# =============================================================================
# Walk every critical-word trial and collect the post-critical onset offsets
# =============================================================================

#' The RSVP timing census over every critical-word trial in the raw logs
#'
#' Takes no arguments. Reads every *.csv logfile of the sessions in LES_ERP_SESSIONS
#' (behavioural_lab_path()); writes nothing.
#' @return A named list of 34 fields: the scalars n_trials, next_onset_min_ms,
#'   next_onset_max_ms, next_onset_median_ms, max_onsets_within_900ms,
#'   min_onsets_within_900ms, n_trials_exactly_one_onset_within_900ms,
#'   second_onset_min_ms, n_duplicate_rows and n_files_read; n_trials_by_session, a table
#'   of counted trials by session; skipped_files, the base names of logs without the
#'   needed columns; n_rows_excluded, a named integer vector of the exclusion tallies; the
#'   provenance strings source_dir, window_rule and generated_utc (the wall-clock time
#'   of the run); and the 18 scalar design values of RSVP DESIGN VALUES in the header,
#'   from noncritical_duration_min_ms to duration_rule_critical_offset_ms.
build_rsvp_timing <- function() {

  sessions <- LES_ERP_SESSIONS                       # c(2, 3, 4, 6)
  files <- unlist(lapply(sessions, function(s) {
    list.files(behavioural_lab_path(paste("Session", s)),
               pattern = "\\.csv$", full.names = TRUE)
  }))
  if (!length(files)) stop("No behavioural logfiles found under ", behavioural_lab_path())
  session_of <- as.integer(regmatches(files, regexpr("(?<=Session )[0-9]+", files, perl = TRUE)))

  message("[rsvp_timing] reading ", length(files), " logfiles ...")

  # Per-file accumulators (bound into flat vectors after the loop, so that no
  # vector is grown 65,000 times).
  acc <- list(first_onset  = list(),  # first post-critical onset latency, per trial
              second_onset = list(),  # second post-critical onset latency (context)
              n_within_900 = list(),  # subsequent onsets in (0, 900] ms, per trial
              session      = list(),  # session of each counted trial
              dup_key      = list())  # file x trial x critical onset (duplicates)

  skipped_files <- character(0)
  excl <- c(missing_onset = 0L, missing_duration = 0L,
            no_following_word = 0L, soa_out_of_range = 0L)

  # The design values' contributions per file (.les_rsvp_design()), from the counted
  # critical-word trials and from the filler sentences, and the Experiment rows the
  # critical-word filter drops.
  design_critical <- list(); design_filler <- list()
  n_filler <- 0L; n_filler_excluded <- 0L; n_other_location <- 0L

  for (k in seq_along(files)) {
    df <- .read_one_logfile(files[[k]])
    if (!all(c("session_part", "target_word_location", "time_word1") %in% names(df))) {
      skipped_files <- c(skipped_files, files[[k]])
      next
    }

    # Before the critical-word filter below: the Experiment rows it drops, for the design
    # values. A filler sentence has no target word; a row naming another one is counted.
    expt <- !is.na(df$session_part) & df$session_part == "Experiment"
    n_other_location <- n_other_location +
      sum(expt & !is.na(df$target_word_location) &
            !df$target_word_location %in% c("word3", "word4"))
    fill <- df[expt & is.na(df$target_word_location), , drop = FALSE]
    if (nrow(fill)) {
      fm <- .les_rsvp_matrices(fill)
      fn <- .les_rsvp_n_words(fm$W)
      # Each displayed word's onset must parse, as for a critical-word trial.
      onsets_ok <- vapply(seq_len(nrow(fill)),
                          function(i) !anyNA(fm$O[i, seq_len(fn[i])]), logical(1))
      use <- fn >= 2L & onsets_ok
      n_filler <- n_filler + sum(use)
      n_filler_excluded <- n_filler_excluded + sum(!use)
      design_filler[[k]] <- .les_rsvp_design(fm$W[use, , drop = FALSE], fm$D[use, , drop = FALSE],
                                             fm$O[use, , drop = FALSE], fn[use],
                                             rep(NA_integer_, sum(use)))
    }

    df <- df[!is.na(df$session_part) & df$session_part == "Experiment" &
               !is.na(df$target_word_location) &
               df$target_word_location %in% c("word3", "word4"), , drop = FALSE]
    if (!nrow(df)) next

    # All ten word/onset/duration slots, as matrices (.les_rsvp_matrices()).
    m <- .les_rsvp_matrices(df)
    W <- m$W                                                           # tokens
    O <- m$O                                                           # onsets (ms)
    D <- m$D                                                           # durations (ms)
    cp <- ifelse(df$target_word_location == "word3", 3L, 4L)
    # Number of displayed words: stop at the first empty word slot (.les_rsvp_n_words()).
    n_w <- .les_rsvp_n_words(W)

    n_i   <- nrow(df)
    f_on  <- rep(NA_real_, n_i); s_on <- rep(NA_real_, n_i)
    n_900 <- rep(NA_integer_, n_i); d_key <- rep(NA_character_, n_i)

    for (i in seq_len(n_i)) {
      # A row with fewer than two words falls through to the tallies below (seq_len(0) is
      # empty, and cp >= n_words then holds), so it is counted as an exclusion, never
      # dropped silently (ISSUES.md, G05-11).
      n_words <- n_w[i]

      ons <- O[i, seq_len(n_words)]
      if (anyNA(ons)) { excl["missing_onset"] <- excl["missing_onset"] + 1L; next }
      if (cp[i] >= n_words) { excl["no_following_word"] <- excl["no_following_word"] + 1L; next }
      if (is.na(D[i, cp[i]])) { excl["missing_duration"] <- excl["missing_duration"] + 1L; next }

      offsets <- ons[(cp[i] + 1L):n_words] - ons[cp[i]]
      if (offsets[1L] <= 0 || offsets[1L] > LES_P1_RSVP_SOA_MAX_MS) {
        excl["soa_out_of_range"] <- excl["soa_out_of_range"] + 1L; next
      }

      f_on[i]  <- offsets[1L]
      s_on[i]  <- if (length(offsets) >= 2L) offsets[2L] else NA_real_
      n_900[i] <- sum(offsets > 0 & offsets <= LES_P1_RSVP_WINDOW_MS)
      d_key[i] <- paste(files[[k]], df$trial[i], ons[cp[i]])
    }

    counted <- !is.na(f_on)
    acc$first_onset[[k]]  <- f_on[counted]
    acc$second_onset[[k]] <- s_on[counted]     # NA when only one word followed
    acc$n_within_900[[k]] <- n_900[counted]
    acc$session[[k]]      <- rep(session_of[[k]], sum(counted))
    acc$dup_key[[k]]      <- d_key[counted]
    design_critical[[k]]  <- .les_rsvp_design(W[counted, , drop = FALSE],
                                              D[counted, , drop = FALSE],
                                              O[counted, , drop = FALSE],
                                              n_w[counted], cp[counted])
  }

  first_onset   <- unlist(acc$first_onset,  use.names = FALSE)
  second_onset  <- unlist(acc$second_onset, use.names = FALSE)
  n_within_900  <- unlist(acc$n_within_900, use.names = FALSE)
  trial_session <- unlist(acc$session,      use.names = FALSE)
  dup_key       <- unlist(acc$dup_key,      use.names = FALSE)

  pick <- function(field) unlist(lapply(c(design_critical, design_filler), `[[`, field),
                                 use.names = FALSE)
  nc_ms <- pick("noncritical_ms"); nc_rule <- pick("noncritical_rule")
  cr_ms <- pick("critical_ms");    cr_rule <- pick("critical_rule")
  steps <- pick("steps_ms");       after   <- pick("words_after")
  # NA, not Inf or NaN, when there is nothing to summarise.
  lo    <- function(x) if (any(!is.na(x))) min(x, na.rm = TRUE) else NA_real_
  hi    <- function(x) if (any(!is.na(x))) max(x, na.rm = TRUE) else NA_real_
  share <- function(x) if (length(x)) mean(x) else NA_real_
  rule  <- .LES_RSVP_DURATION_RULE

  list(
    # --- the manuscript's four numbers ---------------------------------------
    n_trials                = length(first_onset),
    next_onset_min_ms       = min(first_onset),
    next_onset_max_ms       = max(first_onset),
    next_onset_median_ms    = stats::median(first_onset),
    max_onsets_within_900ms = max(n_within_900),
    # --- supporting context --------------------------------------------------
    min_onsets_within_900ms = min(n_within_900),
    n_trials_exactly_one_onset_within_900ms = sum(n_within_900 == 1L),
    second_onset_min_ms     = min(second_onset, na.rm = TRUE),
    n_trials_by_session     = table(trial_session),
    n_duplicate_rows        = sum(duplicated(dup_key)),
    n_files_read            = length(files) - length(skipped_files),
    skipped_files           = basename(skipped_files),
    n_rows_excluded         = excl,
    # --- provenance ----------------------------------------------------------
    source_dir    = "data/raw data/behavioural data from lab sessions",
    window_rule   = sprintf("subsequent onsets counted when offset is in (0, %d] ms",
                            LES_P1_RSVP_WINDOW_MS),
    generated_utc = format(Sys.time(), tz = "UTC", usetz = TRUE),
    # --- RSVP design values (see the header), after the provenance so that the -----
    # --- earlier columns of the one-row CSV keep their order ------------------------
    noncritical_duration_min_ms     = lo(nc_ms),
    noncritical_duration_max_ms     = hi(nc_ms),
    critical_duration_min_ms        = lo(cr_ms),
    critical_duration_max_ms        = hi(cr_ms),
    noncritical_duration_rule_share = share(nc_rule),
    critical_duration_rule_share    = share(cr_rule),
    noncritical_soa_median_ms       = if (length(steps)) stats::median(steps) else NA_real_,
    words_after_critical_min        = lo(after),
    words_after_critical_max        = hi(after),
    n_noncritical_words             = length(nc_rule),
    n_noncritical_steps             = length(steps),
    n_filler_sentences              = n_filler,
    n_filler_rows_excluded          = n_filler_excluded,
    n_rows_other_target_location    = n_other_location,
    duration_rule_base_ms           = rule[["base_ms"]],
    duration_rule_ms_per_character  = rule[["ms_per_character"]],
    duration_rule_free_characters   = rule[["free_characters"]],
    duration_rule_critical_offset_ms = rule[["critical_offset_ms"]]
  )
}

#' The census as one row, for results/_rsvp_timing.csv
#'
#' Every scalar field keeps its name. The per-session table becomes n_trials_s<session>,
#' the exclusion tallies n_rows_excluded_<reason>, and the skipped-file list its length.
#' generated_utc is a wall-clock stamp, so two runs on identical inputs differ in that
#' column only; a rebuild-and-compare check should leave it out (ISSUES.md, X3-05).
#' @param timing The list build_rsvp_timing() returns.
#' @return A one-row data frame.
.les_rsvp_timing_row <- function(timing) {
  row <- list()
  for (nm in names(timing)) {
    v <- timing[[nm]]
    if (nm == "n_trials_by_session") {
      for (s in names(v)) row[[paste0("n_trials_s", s)]] <- as.integer(v[[s]])
    } else if (nm == "n_rows_excluded") {
      for (r in names(v)) row[[paste0("n_rows_excluded_", r)]] <- as.integer(v[[r]])
    } else if (nm == "skipped_files") {
      row[["n_files_skipped"]] <- length(v)
    } else if (is.atomic(v) && length(v) == 1L) {
      row[[nm]] <- v
    }
  }
  as.data.frame(row, stringsAsFactors = FALSE, check.names = FALSE)
}

# =============================================================================
# Entry point
# =============================================================================
# Writes paper1_derived("rsvp_timing_overlap.rds") and paper1_results("_rsvp_timing.csv"),
# each through les_assert_readonly_data(), and reports the census.
.run <- function() {
  timing <- build_rsvp_timing()

  out_path <- paper1_derived("rsvp_timing_overlap.rds")
  les_assert_readonly_data(out_path)
  saveRDS(timing, out_path)

  csv_path <- paper1_results("_rsvp_timing.csv")
  les_assert_readonly_data(csv_path)
  utils::write.csv(.les_rsvp_timing_row(timing), csv_path, row.names = FALSE)
  message("[rsvp_timing] wrote ", basename(csv_path))

  message(sprintf(
    paste0("[rsvp_timing] saved %s: n_trials=%d, first subsequent onset ",
           "%d--%d ms (median %s), onsets within 900 ms per trial: min=%d max=%d ",
           "(exactly one on %d trials), second onset earliest %d ms."),
    basename(out_path), timing$n_trials,
    timing$next_onset_min_ms, timing$next_onset_max_ms,
    format(timing$next_onset_median_ms),
    timing$min_onsets_within_900ms, timing$max_onsets_within_900ms,
    timing$n_trials_exactly_one_onset_within_900ms,
    timing$second_onset_min_ms
  ))
  message("[rsvp_timing] trials by session: ",
          paste(names(timing$n_trials_by_session), unname(timing$n_trials_by_session),
                sep = "=", collapse = ", "),
          "; duplicate session-close rows counted: ", timing$n_duplicate_rows,
          "; files skipped: ",
          if (length(timing$skipped_files)) {
            paste(timing$skipped_files, collapse = ", ")
          } else "none",
          "; rows excluded: ",
          paste(names(timing$n_rows_excluded), unname(timing$n_rows_excluded),
                sep = "=", collapse = ", "))
  message("[rsvp_timing] design values: non-critical durations ",
          timing$noncritical_duration_min_ms, "--", timing$noncritical_duration_max_ms,
          " ms (share following the rule ", format(timing$noncritical_duration_rule_share),
          " of ", timing$n_noncritical_words, "), critical ",
          timing$critical_duration_min_ms, "--", timing$critical_duration_max_ms,
          " ms (share ", format(timing$critical_duration_rule_share),
          "); non-critical SOA median ", format(timing$noncritical_soa_median_ms),
          " ms over ", timing$n_noncritical_steps, " steps; words after the critical word ",
          timing$words_after_critical_min, "--", timing$words_after_critical_max,
          "; filler sentences ", timing$n_filler_sentences, " (excluded ",
          timing$n_filler_rows_excluded, "); Experiment rows with another target word ",
          timing$n_rows_other_target_location, ".")
}

if (sys.nframe() == 0L) .run()
