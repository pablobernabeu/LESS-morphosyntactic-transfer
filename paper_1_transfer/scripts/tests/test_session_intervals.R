# =============================================================================
# paper_1_transfer/scripts/tests/test_session_intervals.R
# -----------------------------------------------------------------------------
# Checks the realised session spacing (ISSUES.md R1-03, R2-65) from the participant key to
# the manuscript, on a synthetic key:
#   1. .les_text_dates() and .les_session_dates() in 00_extract_participants.R read every
#      type readr gives the session-date columns (dates, date-times, Excel serials and text
#      in several forms), keep the date as written, and stop, naming the column, the lab ID
#      and the cell, on an unreadable cell, a day and month that could be either way round,
#      and a date outside the span a session can fall in. They never guess.
#   2. .les_session_intervals() counts the participants who attended both sessions of each
#      pair (2 to 3, 3 to 4, 4 to 6, then 1 to 5) by the flow's attendance rule, gives the
#      median, quartiles and range in days, reads only the columns the pairs name, and
#      counts in n_reversed, and leaves out of the statistics, a participant whose later
#      session is dated before the earlier one, naming the lab ID but no date.
#   3. les_write_session_intervals() writes the record alone, to Paper 1, with no lab ID or
#      date in it, and writes nothing when a date cannot be read, also when the script runs
#      as its own process with --intervals-only, as the cluster job runs it.
#      les_extract_participants() writes the record beside its three tables, which the
#      dates do not change, and stops on an unreadable date before writing any file.
#   4. The shared helpers in _shared/R/06_manuscript_helpers.R and the manuscript's
#      session_interval_sentence() and session_interval_guard() print nothing while the
#      record is absent, print the realised values from the record the script wrote, mark
#      a record that lacks an interval or a column without stopping the render, and flag a
#      typed 'one week' or 'about four and a half months' that a median no longer bears out, at and
#      beyond both edges of each band. The manuscript calls both helpers once, and every
#      place the guard's marker names still types its phrase.
# LES_DATA_ROOT and LES_STORE point into tempdir(), so the synthetic key lies there and no
# file of the repository is read or written apart from the scripts and the manuscript.
# Strings with non-ASCII characters are compared byte by byte, because the suite also runs
# in a C locale.
#
# Run from the project root:
#   Rscript --vanilla paper_1_transfer/scripts/tests/test_session_intervals.R
# =============================================================================

suppressPackageStartupMessages(library(here))
tmp <- file.path(tempdir(), "p1_session_intervals_test")
unlink(tmp, recursive = TRUE)
dir.create(file.path(tmp, "data"), recursive = TRUE)
Sys.setenv(LES_DATA_ROOT = file.path(tmp, "data"), LES_STORE = file.path(tmp, "store"))
Sys.unsetenv(c("LES_P1_EXCLUDE_REPROCESSED", "LES_P1_ACC_DIVERSITY"))
# The whole script, as the cluster job sources it (its entry point does not run when it is
# sourced), and the shared manuscript helpers.
invisible(capture.output(suppressPackageStartupMessages(suppressMessages({
  source(here::here("paper_1_transfer", "scripts", "00_extract_participants.R"))
  source(here::here("_shared", "R", "06_manuscript_helpers.R"))
}))))

ok <- function(cond, msg) {
  if (!isTRUE(cond)) stop("FAIL: ", msg, call. = FALSE)
  cat("PASS:", msg, "\n")
}
has <- function(x, pattern) grepl(pattern, x, fixed = TRUE)
err <- function(expr) tryCatch({ force(expr); "" }, error = function(e) conditionMessage(e))
D <- function(x) as.Date(x)

ok(startsWith(participant_key_csv(), file.path(tmp, "data")) &&
     startsWith(paper1_results("_session_intervals.csv"), file.path(tmp, "store")),
   "the key and the results folders resolve into the temporary tree")

# =============================================================================
# 1. Reading the dates
# =============================================================================
txt <- c("2023-03-01", "2023/03/01", "2023.03.01", "2023-3-1", "01.03.2023", "1.3.2023",
         "44986", "44986.75", "2023-03-01 10:00", "2023-03-01 10:00:30", "2023-03-01T10:00:00Z",
         "2023-03-01T23:30:00+01:00", "2023-03-01 10.00", "01.03.2023 14.30",
         "2023-03-01 10:00 UTC")
d <- .les_text_dates(txt)
ok(!anyNA(d) && all(d == D("2023-03-01")) && !any(attr(d, "ambiguous")),
   "every unambiguous form of 1 March 2023 is read as that date, whatever time or zone follows")
txt <- c("13/03/2023", "13-03-2023", "03/13/2023", "03/13/2023 1:00 PM", "03/03/2023")
d <- .les_text_dates(txt)
ok(identical(as.vector(d), as.vector(D(c(rep("2023-03-13", 4), "2023-03-03")))) &&
     !any(attr(d, "ambiguous")),
   "a day and month separated by '/' or '-' are read when the cell itself settles their order")
bad <- c("01.03.23", "1 March 2023", "March 1, 2023", "2023-02-30", "2023-13-01",
         "2023-03-01 25:00", "2023-03-01 10:60", "03/13/2023 13:00 PM", "13/13/2023",
         "2023-03/01", "01.03-2023", "2023-03-01 10", "cancelled", "n/a", "x2023-03-01",
         "4498", "449860", "2023-03-01 later")
d <- .les_text_dates(bad)
ok(all(is.na(d)) && !any(attr(d, "ambiguous")),
   "two-digit years, month names, impossible days or times, mixed separators and notes are not read")
d <- .les_text_dates(c("03/04/2023", "04-03-2023 10:00", "12/11/2023"))
ok(all(is.na(d)) && all(attr(d, "ambiguous")),
   "a day and month that could be either way round are marked ambiguous and not read")
ok(identical(.les_text_dates("2024-02-29")[[1]], D("2024-02-29")) &&
     is.na(.les_text_dates("2023-02-29")), "a leap day is read only in a leap year")

ids <- c(201, 202, 203, 204)
x <- as.POSIXct(c("2023-03-01 23:30", NA, "2023-03-02 00:15", "2023-03-03 10:00"), tz = "UTC")
ok(identical(.les_session_dates(x, "S", ids), D(c("2023-03-01", NA, "2023-03-02", "2023-03-03"))),
   "a date-time gives its own date, so a session late in the evening keeps its day")
x <- as.POSIXct(c("2023-03-01 23:30", "2023-03-02 00:15"), tz = "Europe/Oslo")
ok(identical(.les_session_dates(x, "S", ids[1:2]), D(c("2023-03-01", "2023-03-02"))),
   "a date-time in another zone gives its date in that zone")
ok(identical(.les_session_dates(D(c("2023-03-01", NA)), "S", ids[1:2]), D(c("2023-03-01", NA))),
   "a date is kept as it is")
ok(identical(.les_session_dates(c(44986, 44986.99, NA), "S", ids[1:3]),
             D(c("2023-03-01", "2023-03-01", NA))),
   "an Excel serial gives its date, and its fraction, the time of day, is dropped")
ok(identical(.les_session_dates(c(NA, NA), "S", ids[1:2]), D(c(NA, NA))) &&
     identical(.les_session_dates(c("", "  "), "S", ids[1:2]), D(c(NA, NA))),
   "an empty column and blank cells give no date, so nobody attended")
m <- err(.les_session_dates(c("2023-03-01", "cancelled", "2023-03-02", "n/a"), "Session3_date_time", ids))
ok(has(m, "Session3_date_time: 2 filled cell(s) cannot be read as a date") &&
     has(m, "lab ID 202 ('cancelled'), lab ID 204 ('n/a')"),
   "an unreadable cell stops the run, naming the column, the lab ID and the cell")
m <- err(.les_session_dates(c("03/04/2023", "2023-03-01"), "Session3_date_time", ids[1:2]))
ok(has(m, "either way round") && has(m, "lab ID 201 ('03/04/2023')") && has(m, "YYYY-MM-DD"),
   "an ambiguous day and month stop the run, naming the cell and the form to use")
m <- err(.les_session_dates(c("1999-12-31", "2023-03-01"), "S", ids[1:2]))
ok(has(m, "1 date(s) outside 2000-01-01 to") && has(m, "lab ID 201"),
   "a date before 2000 stops the run")
m <- err(.les_session_dates(format(Sys.Date() + 2), "S", ids[1]))
ok(has(m, "outside 2000-01-01 to"), "a date after the day of the run stops the run")
m <- err(.les_session_dates(c(20230301, 44986), "S", ids[1:2]))
ok(has(m, "outside") && has(m, "lab ID 201 ('20230301')"),
   "a number that is not an Excel serial of a plausible day stops the run")
ok(has(err(.les_session_dates(c(TRUE, NA), "S", ids[1:2])), "cannot be read"),
   "a logical cell is not taken for a date")
ok(has(err(.les_session_dates(hms::as_hms(c("10:00:00", NA)), "S", ids[1:2])), "cannot be read"),
   "a time of day without a date stops the run")
m <- err(.les_session_dates(rep("cancelled", 7), "S", 301:307))
ok(has(m, "7 filled cell(s)") && has(m, "lab ID 305 ('cancelled') and 2 more") && !has(m, "306"),
   "a message names at most five cells and counts the rest")

# =============================================================================
# 2. The intervals, from a key read as the script reads it
# =============================================================================
# Session 2 holds ISO date-times (readr: POSIXct), Session 3 text in several forms
# (character), Session 4 Excel serials with a time of day (numeric) and Sessions 1, 5 and 6
# ISO dates (Date). The IDs and dates are made up. Participant 105 missed Sessions 3 and 5,
# 104 Sessions 4 and 5 and 103 Session 6. The pilot row has no mini-language and an
# unreadable cell, and the key ends with an empty row.
xl <- function(d) as.numeric(as.Date(d) - as.Date("1899-12-30"))   # Excel serial of a date
ok(xl("2023-03-01") == 44986, "the Excel origin gives serial 44986 for 1 March 2023")
key_csv <- c(
  "participant_home_ID,participant_LHQ3_ID,participant_lab_ID,language,Session1_date,Session2_date_time,Session3_date_time,Session4_date_time,Session5_date,Session6_date_time",
  sprintf("h101,q101,101,Mini-English,2023-01-30,2023-02-06 10:00,2023-02-12 10:00,%s,2023-05-01,2023-06-19", xl("2023-02-20") + 0.4166),
  sprintf("h102,q102,102,Mini-Norwegian,2023-01-31,2023-02-07 14:30,14.02.2023 14.30,%s,2023-04-29,2023-06-26", xl("2023-02-21") + 0.6),
  sprintf("h103,q103,103,Mini-English,2023-02-01,2023-02-08 09:00,15/02/2023,%s,2023-04-26,", xl("2023-02-23")),
  "h104,q104,104,Mini-Norwegian,2023-02-02,2023-02-09 16:00,2023/02/18,,,2023-06-20",
  sprintf("h105,q105,105,Mini-English,2023-02-03,2023-02-10 11:15,,%s,,2023-07-03", xl("2023-02-24")),
  sprintf("h106,q106,106,Mini-Norwegian,2023-02-06,2023-02-13 13:00,02/21/2023 1:00 PM,%s,2023-05-08,2023-06-27", xl("2023-02-28")),
  sprintf("h107,q107,107,Mini-English,2023-02-07,2023-02-14 10:00,%s,%s,2023-05-16,2023-06-22", xl("2023-02-21"), xl("2023-02-28")),
  sprintf("h108,q108,108,Mini-Norwegian,2023-02-08,2023-02-15 23:30,2023-02-22T09:00:00+01:00,%s,2023-05-12,2023-07-10", xl("2023-03-01")),
  "pilot,,,,,,not a date,,,",
  ",,,,,,,,,")
writeLines(key_csv, participant_key_csv())
key <- .les_enrolled_key()
ok(nrow(key) == 8L && inherits(key$Session2_date_time, "POSIXct") &&
     inherits(key$Session1_date, "Date") && inherits(key$Session5_date, "Date") &&
     inherits(key$Session6_date_time, "Date") && is.character(key$Session3_date_time) &&
     is.numeric(key$Session4_date_time),
   "the enrolled rows are read, with date-times, dates, text and numbers in the date columns")

iv <- .les_session_intervals(key)
ok(identical(names(iv), c("from_session", "to_session", "n_participants", "n_reversed",
                          "median_days", "q1_days", "q3_days", "min_days", "max_days")) &&
     nrow(iv) == 4L && all(iv$n_reversed == 0L),
   "one row per pair, with summary columns only")
ok(identical(iv$from_session, c(2L, 3L, 4L, 1L)) && identical(iv$to_session, c(3L, 4L, 6L, 5L)),
   "the pairs are 2-3, 3-4, 4-6 and 1-5, in that order")
# Hand-computed from the dates above: 6, 7, 7, 9, 8, 7, 7 days from Session 2 to 3; 8, 7,
# 8, 7, 7, 7 from 3 to 4; 119, 125, 129, 119, 114, 131 from 4 to 6; and 91, 88, 84, 91, 98,
# 93 from 1 to 5.
expect <- data.frame(n_participants = c(7, 6, 6, 6), median_days = c(7, 7, 122, 91),
                     q1_days = c(7, 7, 119, 88.75), q3_days = c(7.5, 7.75, 128, 92.5),
                     min_days = c(6, 7, 114, 84), max_days = c(9, 8, 131, 98))
ok(isTRUE(all.equal(as.data.frame(lapply(iv[names(expect)], as.numeric)), expect)),
   "the counts, medians, quartiles and ranges are those computed by hand")
present <- function(col) !is.na(key[[col]]) & trimws(as.character(key[[col]])) != ""
ok(all(vapply(seq_len(nrow(iv)), function(i) {
  a <- .les_session_date_cols[[paste0("S", iv$from_session[i])]]
  b <- .les_session_date_cols[[paste0("S", iv$to_session[i])]]
  iv$n_participants[i] == sum(present(a) & present(b))
}, logical(1))), "each pair counts the participants who attended both sessions by the flow's rule")

with_msgs <- function(expr) {
  m <- character()
  v <- withCallingHandlers(expr, message = function(e) {
    m <<- c(m, conditionMessage(e)); invokeRestart("muffleMessage")
  })
  list(value = v, msg = paste(m, collapse = " "))
}
stats_cols <- c("median_days", "q1_days", "q3_days", "min_days", "max_days")
bad <- key; bad$Session4_date_time[1] <- xl("2023-02-11")   # before Session 3 (12 February)
z <- with_msgs(.les_session_intervals(bad))
ref <- suppressMessages(.les_session_intervals(bad[-1, ]))
ok(has(z$msg, "Session 4 is dated before Session 3 for lab ID 101") && !grepl("2023|02-1", z$msg),
   "a session dated before the one it follows is reported, naming the lab ID and no date")
ok(z$value$n_participants[2] == iv$n_participants[2] && z$value$n_reversed[2] == 1L &&
     isTRUE(all.equal(z$value[2, stats_cols], ref[2, stats_cols], check.attributes = FALSE)) &&
     identical(z$value[c(1, 4), ], iv[c(1, 4), ]),
   "the reversed pair is counted as attended and in n_reversed, and left out of its statistics alone")
bad <- key; bad$Session5_date[1] <- D("2023-01-29")          # before Session 1 (30 January)
z <- with_msgs(.les_session_intervals(bad))
ok(has(z$msg, "Session 5 is dated before Session 1 for lab ID 101") && z$value$n_reversed[4] == 1L &&
     identical(z$value[1:3, ], iv[1:3, ]),
   "so is a Session 5 dated before Session 1")
for (col in c("Session1_date", "Session5_date", "Session3_date_time")) {
  bad <- key; bad[[col]] <- as.character(bad[[col]]); bad[[col]][2] <- "n/a"
  ok(has(err(.les_session_intervals(bad)),
         paste0(col, ": 1 filled cell(s) cannot be read as a date: lab ID 102 ('n/a')")),
     sprintf("an unreadable cell in %s stops the intervals, naming the cell", col))
}
k <- key; k$Session6_date_time <- "not read"
ok(identical(.les_session_intervals(k, pairs = list(c(2L, 3L))), iv[1, , drop = FALSE]) &&
     has(err(.les_session_intervals(k)), "Session6_date_time"),
   "only the columns the pairs name are read")
bad <- key; bad$Session6_date_time <- NA
z <- .les_session_intervals(bad)
ok(z$n_participants[3] == 0L && all(is.na(unlist(z[3, c("median_days", "q1_days", "q3_days",
                                                         "min_days", "max_days")]))),
   "a pair nobody attended has n_participants 0 and no statistics")

# =============================================================================
# 3. Writing the record
# =============================================================================
p1 <- paper1_results("_session_intervals.csv")
p2 <- paper2_results("_session_intervals.csv")
listing <- function() sort(list.files(file.path(tmp, "store"), recursive = TRUE))
invisible(capture.output(w <- suppressMessages(les_write_session_intervals())))
ok(identical(w, iv) && identical(listing(), "paper_1_transfer/results/_session_intervals.csv"),
   "les_write_session_intervals() writes the record alone, to Paper 1's results")
rec <- utils::read.csv(p1, stringsAsFactors = FALSE)
ok(isTRUE(all.equal(rec, iv, check.attributes = FALSE)),
   "the written record holds the intervals computed above")
raw <- readLines(p1)
ok(!any(grepl("10[1-8]\\b|h10|q10|2023|pilot", raw)),
   "the written record holds no lab ID, home ID, LHQ3 ID or date")
unlink(file.path(tmp, "store"), recursive = TRUE)
writeLines(sub("2023-02-10 11:15,,", "2023-02-10 11:15,cancelled,", key_csv, fixed = TRUE),
           participant_key_csv())
m <- err(capture.output(suppressMessages(les_write_session_intervals())))
ok(has(m, "lab ID 105 ('cancelled')") && !length(listing()),
   "an unreadable date stops les_write_session_intervals() before it writes anything")
# The script as the cluster job runs it: its own process, with --intervals-only. It
# inherits LES_DATA_ROOT and LES_STORE from this one.
run_script <- function() {
  unlink(file.path(tmp, "store"), recursive = TRUE)
  out <- suppressWarnings(system2(file.path(R.home("bin"), "Rscript"),
                                  c("--vanilla", shQuote(here::here("paper_1_transfer", "scripts",
                                                                    "00_extract_participants.R")),
                                    "--intervals-only"), stdout = TRUE, stderr = TRUE))
  list(status = if (is.null(attr(out, "status"))) 0L else attr(out, "status"), out = out)
}
writeLines(key_csv, participant_key_csv())
r <- run_script()
ok(r$status == 0L && identical(listing(), "paper_1_transfer/results/_session_intervals.csv") &&
     identical(utils::read.csv(p1, stringsAsFactors = FALSE), rec) &&
     any(has(r$out, "wrote _session_intervals.csv to Paper 1")),
   "the script run with --intervals-only writes the record alone")
writeLines(sub("2023-02-10 11:15,,", "2023-02-10 11:15,cancelled,", key_csv, fixed = TRUE),
           participant_key_csv())
r <- run_script()
ok(r$status != 0L && !length(listing()) && any(has(r$out, "lab ID 105 ('cancelled')")),
   "and on an unreadable date it fails, naming the cell, and writes nothing")

# les_extract_participants(), with the two LHQ3 workbooks replaced by synthetic tables (its
# readxl::read_excel calls are pointed at read_excel below). Its derived inputs are absent,
# so the usable-data stages are written as NA.
lhq3_ids <- sprintf("q%d", 101:108)
read_excel <- function(path, ...) {
  if (grepl("Aggregate", basename(path))) {
    return(tibble::tibble(`Participant ID` = lhq3_ids, Age = 20:27,
                          Gender = rep(c("Female", "Male"), 4),
                          `L2 Proficiency (English)` = seq(0.6, 0.95, length.out = 8),
                          `Multilingual Language Diversity Score` = seq(0.3, 0.7, length.out = 8)))
  }
  # The raw export, read without column names: a title row, the item row, the slot labels,
  # then one row per record, with Norwegian and English in the first two slots.
  m <- matrix(NA_character_, 3 + length(lhq3_ids), 32)
  m[2, c(1, 8)] <- c("Participant ID", "Handedness")
  for (k in 1:4) m[3, .les_english_slot_bases[k] + 0:5] <- c(paste("Language", k), .les_lhq3_modalities)
  rows <- -(1:3)
  m[rows, 1] <- lhq3_ids; m[rows, 8] <- "Right"
  m[rows, 9:20] <- rep(c("Norwegian", "0", "1", "6", "6", "20", "English", "6", "8", "8", "9", "15"),
                       each = length(lhq3_ids))
  m[rows, 21] <- c("German", NA)
  tibble::as_tibble(as.data.frame(m, stringsAsFactors = FALSE), .name_repair = "minimal")
}
unqualify <- function(x) {
  if (!is.call(x)) return(x)
  if (identical(x, quote(readxl::read_excel))) return(quote(read_excel))
  for (i in seq_along(x)) {
    if (!is.null(x[[i]]) && !identical(x[[i]], quote(expr = ))) x[[i]] <- unqualify(x[[i]])
  }
  x
}
body(les_extract_participants) <- unqualify(body(les_extract_participants))
ok(!any(grepl("readxl::", deparse(les_extract_participants))),
   "the LHQ3 reads of les_extract_participants() are pointed at the synthetic workbooks")
three <- c("_sample_flow.csv", "_participants.csv", "_participants_other_languages.csv")
run_00 <- function(lines) {
  unlink(file.path(tmp, "store"), recursive = TRUE)
  writeLines(lines, participant_key_csv())
  value <- tryCatch(suppressWarnings(suppressMessages(les_extract_participants())),
                    error = function(e) conditionMessage(e))
  list(value = value, files = listing(),
       md5 = tools::md5sum(file.path(tmp, "store", listing())))
}
r1 <- run_00(key_csv)
ok(identical(names(r1$value), c("flow", "participants", "other_languages", "session_intervals")) &&
     identical(r1$value$session_intervals, iv),
   "les_extract_participants() returns its four tables, with the intervals computed above")
ok(identical(r1$files, sort(c(file.path("paper_1_transfer", "results", c(three, "_session_intervals.csv")),
                              file.path("paper_2_plasticity", "results", three)))),
   "it writes the record to Paper 1 alone, beside the three tables it writes to both papers")
ok(identical(unname(tools::md5sum(paper1_results(three))), unname(tools::md5sum(paper2_results(three)))),
   "the three tables are the same in both papers")
ok(identical(utils::read.csv(p1, stringsAsFactors = FALSE), rec),
   "it writes the same record as les_write_session_intervals()")
# Session 6 two months later for everyone: the record changes and the three tables do not.
shifted <- key_csv
shifted[-1] <- gsub("2023-06-", "2023-08-", shifted[-1], fixed = TRUE)
r2 <- run_00(shifted)
t1 <- r1$md5[grepl("_session_intervals", names(r1$md5)) == FALSE]
t2 <- r2$md5[grepl("_session_intervals", names(r2$md5)) == FALSE]
ok(!identical(r2$value$session_intervals, iv) && identical(unname(t1), unname(t2)),
   "other dates change the record and leave the three tables unchanged, byte for byte")
r3 <- run_00(sub("2023-02-10 11:15,,", "2023-02-10 11:15,cancelled,", key_csv, fixed = TRUE))
ok(is.character(r3$value) && has(r3$value, "lab ID 105 ('cancelled')") && !length(r3$files),
   "an unreadable date stops les_extract_participants() before it writes any file")
r4 <- run_00(sub(",,2023-07-03", ",n/a,2023-07-03", key_csv, fixed = TRUE))
ok(is.character(r4$value) && has(r4$value, "Session5_date") && has(r4$value, "lab ID 105 ('n/a')") &&
     !length(r4$files),
   "so does an unreadable Session5_date cell, which only the 1-5 pair reads")
invisible(run_00(key_csv))   # the first run's files again, for the manuscript below

# =============================================================================
# 4. The manuscript
# =============================================================================
code <- file.path(tmp, "paper_1_morphosyntax_purl_sessions.R")
invisible(suppressMessages(knitr::purl(here::here("paper_1_transfer", "paper_1_morphosyntax.qmd"),
                                       output = code, documentation = 0, quiet = TRUE)))
want <- c("sess_int_tbl", "session_interval_sentence", "session_interval_guard", ".cap1", ".num_word")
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
ok(identical(sess_int_tbl, rec), "the manuscript reads the record from where the script writes it")

ok(isTRUE(all.equal(LES_DAYS_PER_MONTH, 365.25 / 12)) &&
     identical(LES_SPACING_WEEK_DAYS, c(5, 9)) && identical(LES_SPACING_RETENTION_MONTHS, c(4, 5)),
   "the bands are 5 to 9 days and 4 to 5 months of 365.25 / 12 days")
ok(identical(les_days(7), "7 days") && identical(les_days(7.5), "7.5 days") &&
     identical(les_days(1), "1 day") && identical(les_days(122, FALSE), "122") &&
     identical(.les_and(c("a", "b", "c")), "a, b and c") && identical(.les_and("a"), "a"),
   "days are printed whole or to one decimal, and lists without a serial comma")

sess_int_tbl <- NULL
ok(identical(session_interval_sentence(), "") && identical(session_interval_guard(), ""),
   "without the record the sentence and the guard print nothing")

sess_int_tbl <- rec
sentence <- paste0(" Counting only participants who attended both sessions, Session 3 followed ",
                   "Session 2 by a median of 7 days (range 6--9) and Session 4 followed Session 3 ",
                   "by a median of 7 days (range 7--8). Session 6 followed Session 4 by a median ",
                   "of 122 days, or 4.0 months (range 114--131 days).")
s <- session_interval_sentence()
ok(identical(s, sentence), "with the record the sentence prints each median and range, and the retention in months")
ok(all(charToRaw(s) < as.raw(0x80)) && !has(s, ";") && !has(s, ":"),
   "the sentence is ASCII (pandoc sets the en dash) and has no semicolon or colon")
ok(identical(session_interval_guard(), ""), "the guard is silent while the medians bear out the typed spacing")
sess_int_tbl <- within(rec, n_reversed[from_session == 3] <- 1L)
ok(identical(session_interval_sentence(),
             paste0(sentence, " One participant attended Session 4 before Session 3 and is left ",
                    "out of that interval. The data of each such session are analysed with the ",
                    "session whose materials were presented.")) &&
     identical(session_interval_guard(), ""),
   "a participant who attended a pair in reverse order is reported after the intervals")
sess_int_tbl <- within(rec, { n_reversed[from_session == 3] <- 2L; n_reversed[from_session == 4] <- 1L })
ok(has(session_interval_sentence(),
       paste0(" Two participants attended Session 4 before Session 3 and are left out of that ",
              "interval. One participant attended Session 6 before Session 4 and is left out of ",
              "that interval. The data")),
   "several reversals are counted in words, pair by pair")
sess_int_tbl <- within(rec, n_reversed[from_session == 1] <- 1L)
ok(identical(session_interval_sentence(), sentence),
   "a reversal between the home sessions, which Paper 2 reports, leaves this sentence alone")
sess_int_tbl <- within(rec, n_reversed[from_session == 3] <- rec$n_participants[rec$from_session == 3])
ok(has(session_interval_sentence(), "lack the interval from Session 3 to Session 4"),
   "a pair everyone attended in reverse order has no statistics and gives the marker")

# A table as the helpers would read it from a file, NA cells and column types included.
as_read <- function(t) {
  f <- file.path(tmp, "case.csv")
  utils::write.csv(t, f, row.names = FALSE)
  utils::read.csv(f, stringsAsFactors = FALSE)
}
with_value <- function(from, col, value) {
  t <- rec; t[[col]] <- as.numeric(t[[col]]); t[[col]][t$from_session == from] <- value; as_read(t)
}
sess_int_tbl <- with_value(2, "median_days", 7.5)
ok(has(session_interval_sentence(), "by a median of 7.5 days (range 6--9)"),
   "a median that falls between two days is printed to one decimal")
text_with <- function(t) { sess_int_tbl <<- t; c(session_interval_sentence(), session_interval_guard()) }
ok(identical(text_with(as_read(rec[rec$from_session != 1, ])), text_with(rec)) &&
     identical(text_with(with_value(1, "median_days", 3)), text_with(rec)),
   "the Session 1 to 5 row, which Paper 2 reports, changes neither the sentence nor the guard")

marker <- function(off) paste0(" **[Check: the spacing typed in the schedule figure, in five further ",
                               "figure notes, in the Results and in the Discussion no longer ",
                               "describes the stored medians: ", off, ".]**")
for (from in c(2, 3)) {
  for (days in c(5, 9)) {
    sess_int_tbl <- with_value(from, "median_days", days)
    ok(identical(session_interval_guard(), ""),
       sprintf("a median of %s days from Session %s still counts as one week", days, from))
  }
  for (days in c(4.5, 9.5, 14)) {
    sess_int_tbl <- with_value(from, "median_days", days)
    ok(identical(session_interval_guard(),
                 marker(sprintf("one week from Session %s to Session %s (median %s)", from, from + 1,
                                les_days(days)))),
       sprintf("a median of %s days from Session %s is flagged against 'one week'", days, from))
  }
}
for (days in c(122, 152, 152.1)) {
  sess_int_tbl <- with_value(4, "median_days", days)
  ok(identical(session_interval_guard(), ""),
     sprintf("a retention interval of %s days still counts as about four and a half months", days))
}
# Just outside the band the months round to 4.0 or 5.0, so the marker gives the days too.
flagged <- c("60" = "60 days, 2.0 months", "121" = "121 days, 4.0 months",
             "121.5" = "121.5 days, 4.0 months", "153" = "153 days, 5.0 months")
for (days in names(flagged)) {
  sess_int_tbl <- with_value(4, "median_days", as.numeric(days))
  ok(identical(session_interval_guard(),
               marker(sprintf("about four and a half months from Session 4 to Session 6 (median %s)", flagged[[days]]))),
     sprintf("a retention interval of %s days is flagged against 'about four and a half months'", days))
}
t <- rec; t$median_days <- c(12, 14, 75, 91); sess_int_tbl <- as_read(t)
ok(identical(session_interval_guard(),
             marker(paste0("one week from Session 2 to Session 3 (median 12 days), one week from ",
                           "Session 3 to Session 4 (median 14 days) and about four and a half months from ",
                           "Session 4 to Session 6 (median 75 days, 2.5 months)"))) &&
     has(session_interval_sentence(), "by a median of 14 days"),
   "every band violated gives one marker naming the three medians, beside the printed values")

# Records the helpers cannot use: a marker, never an error.
lack <- function(spans) paste0(" **[Check: the stored session intervals lack the interval",
                               if (grepl(" and ", spans)) "s", " ", spans,
                               ". Rerun the participant extraction.]**")
cases <- list(
  list(as_read(rec[rec$from_session != 4, ]), "from Session 4 to Session 6", "a missing pair"),
  list(as_read(rec[rec$from_session %in% c(3, 1), ]),
       "from Session 2 to Session 3 and from Session 4 to Session 6", "two missing pairs"),
  list(as_read(rec[c(1:4, 2), ]), "from Session 3 to Session 4", "a pair given twice"),
  list(as_read(within(rec, { n_participants[from_session == 2] <- 0L
                             median_days[from_session == 2] <- NA; min_days[from_session == 2] <- NA
                             max_days[from_session == 2] <- NA })),
       "from Session 2 to Session 3", "a pair nobody attended"),
  list(with_value(3, "n_participants", 0), "from Session 3 to Session 4", "a count of 0 beside statistics"),
  list(as_read(within(rec, median_days <- ifelse(from_session == 2, "seven", median_days))),
       "from Session 2 to Session 3", "a median that is not a number"))
for (cs in cases) {
  sess_int_tbl <- cs[[1]]
  s <- tryCatch(session_interval_sentence(), error = function(e) "ERROR")
  g <- tryCatch(session_interval_guard(), error = function(e) "ERROR")
  ok(identical(s, lack(cs[[2]])) && identical(g, ""),
     sprintf("%s gives the sentence's marker, and the guard checks the rest", cs[[3]]))
}
all3 <- "from Session 2 to Session 3, from Session 3 to Session 4 and from Session 4 to Session 6"
for (col in names(rec)) {
  sess_int_tbl <- as_read(rec[setdiff(names(rec), col)])
  s <- tryCatch(session_interval_sentence(), error = function(e) "ERROR")
  g <- tryCatch(session_interval_guard(), error = function(e) "ERROR")
  read <- !col %in% c("q1_days", "q3_days", "n_reversed")
  ok(identical(s, if (read) lack(all3) else sentence) && identical(g, ""),
     sprintf("a record without its %s column gives %s", col,
             if (read) "the sentence's marker and no error" else "the same text, since it is not read"))
}
sess_int_tbl <- NULL

# The manuscript: both calls once, in the Method sentence that gives the schedule, and the
# phrases the marker names still in place. The text is read as bytes with line breaks as
# spaces, so a phrase is found across a wrapped line and in any locale.
doc_bytes <- function(p) {
  b <- readBin(p, "raw", file.size(p))
  b <- b[b != as.raw(0x0d)]
  b[b == as.raw(0x0a)] <- as.raw(0x20)
  b[!(b == as.raw(0x20) & c(FALSE, utils::head(b, -1) == as.raw(0x20)))]
}
n_of <- function(bytes, phrase) {
  hits <- grepRaw(phrase, bytes, fixed = TRUE, all = TRUE)
  if (length(hits) == 1L && hits == -1L) 0L else length(hits)
}
qmd <- here::here("paper_1_transfer", "paper_1_morphosyntax.qmd")
doc <- doc_bytes(qmd)
ok(n_of(doc, charToRaw("`r session_interval_sentence()`")) == 1L &&
     n_of(doc, charToRaw("`r session_interval_guard()`")) == 1L &&
     n_of(doc, charToRaw(paste0("laboratory (Session 6).`r session_interval_sentence()``r ",
                                "session_interval_guard()` @apx-durations gives"))) == 1L,
   "the Method calls the sentence and the guard once, after the sentence that gives the schedule")
lines <- readLines(qmd, encoding = "UTF-8", warn = FALSE)
notes <- lines[startsWith(lines, "#| apa-note:")]
ok(sum(grepl("one week apart|a week apart", notes)) == 6L &&
     sum(grepl("about four and a half months", notes)) == 6L,
   "six figure notes type the spacing, as the marker says (the schedule figure's and five more)")
approx <- c(as.raw(0xe2), as.raw(0x89), as.raw(0x88))   # U+2248, the bracket's 'about'
ok(n_of(doc, charToRaw('label = c("1 week", "1 week", "')) == 1L &&
     n_of(doc, c(approx, charToRaw(" 4.5 months, no exposure"))) == 1L,
   "the schedule figure's brackets type one week twice and about four and a half months once")
# The text outside chunk options and comments: the prose, and the code of the chunks.
body_txt <- lines[!grepl("^\\s*#", lines)]
tf <- file.path(tmp, "body.txt"); writeLines(body_txt, tf, useBytes = TRUE)
body <- doc_bytes(tf)
ok(n_of(body, charToRaw("two sessions a week apart")) == 1L &&
     n_of(body, charToRaw("Session 6 follows about four and a half months without exposure")) == 1L &&
     n_of(body, charToRaw("Session 6 also follows about four and a half months without exposure")) == 1L &&
     n_of(body, charToRaw("one week")) == 0L && n_of(body, charToRaw("four and a half months")) == 2L &&
     n_of(body, charToRaw("four months")) == 0L,
   "the Results and the Discussion type the spacing where the marker says, and nowhere else")

cat("\nAll session-interval checks passed.\n")
