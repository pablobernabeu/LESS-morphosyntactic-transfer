# =============================================================================
# paper_1_transfer/scripts/tests/test_instruction_screens.R
# -----------------------------------------------------------------------------
# Checks the helpers of paper_1_transfer/audit/instruction_screens.R on synthetic logs:
# a log's flags for the two sets of instruction timestamps, the variant of a
# participant-session pooled over its split logs, and the counts by miniature language,
# session and variant, which hold no participant-level row.
#
# The helpers are taken from the script itself: it is parsed, and only the named
# definitions are evaluated, so no data tree is read.
#
# Run from the project root:
#   Rscript --vanilla paper_1_transfer/scripts/tests/test_instruction_screens.R
# =============================================================================

suppressPackageStartupMessages(library(here))

ok <- function(cond, msg) {
  if (!isTRUE(cond)) stop("FAIL: ", msg, call. = FALSE)
  cat("PASS:", msg, "\n")
}

want <- c("LES_INSTRUCTION_COLS", ".les_logged_any", ".les_instruction_variant",
          ".les_instruction_summary")
got <- character()
for (e in parse(here::here("paper_1_transfer", "audit", "instruction_screens.R"), keep.source = FALSE)) {
  if (is.call(e) && identical(e[[1]], as.name("<-")) && is.name(e[[2]]) &&
      as.character(e[[2]]) %in% want) {
    eval(e, globalenv())
    got <- c(got, as.character(e[[2]]))
  }
}
ok(setequal(got, want), paste("every helper is defined in the script; missing:",
                              paste(setdiff(want, got), collapse = ", ")))

log_en <- data.frame(time_training_instructions_en = c(NA, "120345"), stringsAsFactors = FALSE)
log_other <- data.frame(time_pretraining_instructions = "4567", time_test_instructions = NA,
                        stringsAsFactors = FALSE)
log_none <- data.frame(time_training_instructions = c(NA, ""), unrelated = "1",
                       stringsAsFactors = FALSE)
ok(.les_logged_any(log_en, LES_INSTRUCTION_COLS$en) && !.les_logged_any(log_en, LES_INSTRUCTION_COLS$other),
   "a log with only English-screen timestamps is flagged for that set alone")
ok(.les_logged_any(log_other, LES_INSTRUCTION_COLS$other) && !.les_logged_any(log_none, LES_INSTRUCTION_COLS$other),
   "a timestamp in any phase flags the set, and empty cells do not")
ok(identical(c(.les_instruction_variant(TRUE, FALSE), .les_instruction_variant(FALSE, TRUE),
               .les_instruction_variant(c(TRUE, FALSE), c(FALSE, TRUE)),
               .les_instruction_variant(FALSE, FALSE)), c("other", "en", "both", "none")),
   "a participant-session is 'other', 'en', 'both' or 'none'")

flags <- data.frame(participant_lab_ID = c(1L, 1L, 2L, 3L, 4L, 5L),
                    session = c(2L, 2L, 2L, 2L, 2L, 3L),
                    other = c(FALSE, FALSE, TRUE, TRUE, FALSE, TRUE),
                    en = c(TRUE, FALSE, FALSE, FALSE, TRUE, FALSE))
key <- data.frame(participant_lab_ID = c("1", "2", "3", "4"),
                  language = c("Mini-English", "Mini-Norwegian", "Mini-Norwegian", "Mini-English"),
                  stringsAsFactors = FALSE)
s <- .les_instruction_summary(flags, key)
ok(identical(names(s), c("language", "session", "variant", "n_participants")) &&
     !any(grepl("participant_lab_ID", names(s))),
   "the summary holds counts only, with no participant-level column")
get <- function(l, ses, v) s$n_participants[s$language == l & s$session == ses & s$variant == v]
ok(identical(get("Mini-English", 2L, "en"), 2L) && identical(get("Mini-Norwegian", 2L, "other"), 2L) &&
     identical(get("NA", 3L, "other"), 1L),
   "split logs are pooled within a session, and a lab ID absent from the key counts under NA")

# --- The manuscript's guard on the sentence giving the language of instruction -----
suppressPackageStartupMessages({
  source(here::here("_shared", "R", "00_paths.R"))
  source(here::here("_shared", "R", "03_data_manifest.R"))
  source(here::here("_shared", "R", "06_manuscript_helpers.R"))
})
qmd <- here::here("paper_1_transfer", "paper_1_morphosyntax.qmd")
code <- file.path(tempdir(), "paper_1_morphosyntax_purl_instr.R")
invisible(suppressMessages(knitr::purl(qmd, output = code, documentation = 0, quiet = TRUE)))
want <- c("instr_tbl", "instruction_language_guard", ".and_list")
got <- character()
for (e in parse(code, keep.source = FALSE)) {
  if (is.call(e) && identical(e[[1]], as.name("<-")) && is.name(e[[2]]) &&
      as.character(e[[2]]) %in% want) {
    eval(e, globalenv())
    got <- c(got, as.character(e[[2]]))
  }
}
ok(setequal(got, want), paste("every guard helper is defined in the manuscript; missing:",
                              paste(setdiff(want, got), collapse = ", ")))
txt <- gsub("\\s+", " ", paste(readLines(qmd, encoding = "UTF-8", warn = FALSE), collapse = "\n"))
ok(grepl(paste0("The on-screen instructions were in the language of the stems, English for Mini-English ",
                "learners and Norwegian for Mini-Norwegian learners.`r instruction_language_guard()`"),
         txt, fixed = TRUE) && grepl("[@jensen2026]", txt, fixed = TRUE),
   "the Design section types the language of instruction beside the guard, and the Limitations cite the study")
committed <- instr_tbl
rec <- data.frame(language = rep(c("Mini-English", "Mini-Norwegian"), each = 3),
                  session = rep(c(2L, 3L, 6L), 2),
                  variant = c("en", "en", "none", "other", "other", "none"),
                  n_participants = c(33L, 28L, 17L, 30L, 28L, 18L), stringsAsFactors = FALSE)
instr_tbl <- NULL
ok(identical(instruction_language_guard(), ""), "without the record the guard is silent")
instr_tbl <- rec
ok(identical(instruction_language_guard(), ""),
   "the guard is silent when every logged screen is in the group's language, and sessions without a log of them pass")
r <- rec; r$variant[r$language == "Mini-Norwegian" & r$session == 2L] <- "en"
instr_tbl <- rbind(r, data.frame(language = "Mini-English", session = 4L, variant = "both",
                                 n_participants = 1L))
ok(identical(instruction_language_guard(),
             paste0(" **[Check: the logged instruction screens do not bear out the language of ",
                    "instruction: Mini-Norwegian in Session 2, 'en' (30), Mini-English in Session 4, ",
                    "'both' (1).]**")),
   "screens in the other language, or in both, are named with their group, session and count")
instr_tbl <- rec[rec$language == "Mini-English", ]
ok(identical(instruction_language_guard(),
             " **[Check: the logged instruction screens do not bear out the language of instruction: no logged screens for Mini-Norwegian.]**"),
   "a group without any logged screen in its language is reported")
instr_tbl <- rbind(rec, data.frame(language = "NA", session = 3L, variant = "other", n_participants = 1L))
ok(grepl("NA in Session 3, 'other' (1)", instruction_language_guard(), fixed = TRUE),
   "a lab ID the key does not place in a group is reported")
instr_tbl <- rec[, c("language", "session", "n_participants")]
ok(identical(instruction_language_guard(), " **[Check: the instruction-screen record lacks one of its columns.]**"),
   "a record without one of its columns is reported")
if (is.null(committed)) {
  cat("SKIP: results/_instruction_screens.csv has not been pulled\n")
} else {
  instr_tbl <- committed
  ok(identical(instruction_language_guard(), ""), "the guard is silent on the committed record")
}

cat("\nAll instruction-screen checks passed.\n")
