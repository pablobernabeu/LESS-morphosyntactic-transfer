# =============================================================================
# paper_1_transfer/scripts/tests/test_ica_channels_prose.R
# -----------------------------------------------------------------------------
# Checks the appendix sentences on the channels the ocular-correction ICA decomposed
# (ISSUES.md R1-14) against the census that eeg_reconstruction/checks/ica_channels.py writes
# (results/_ica_channels.csv): ica_channels_text() and ica_interp_text(), which print the
# sentences from the census, and ica_channels_guard(), which checks the claims that stay typed and reports a recording the
# sentences cannot describe. The cases are a missing census, which must leave the typed
# wording exactly as it was, a census holding every kind of recording the sentences
# describe, censuses without exceptions and with exceptions in other numbers and sessions,
# the recordings the paragraph drops (the invalid export that no recovery replaced and the
# participant excluded for a protocol deviation), and censuses that contradict the
# paragraph in each way the guard looks for. Each
# synthetic census is written as the pass writes it (no quotes, empty cells for missing
# values) and read back with the manuscript's reader. When the census has been pulled, the
# guard must be silent on it.
#
# The helpers are taken from the manuscript itself: knitr::purl() extracts its R code, and
# only the named definitions are evaluated, so nothing is rendered.
#
# Run from the project root:
#   Rscript --vanilla paper_1_transfer/scripts/tests/test_ica_channels_prose.R
# =============================================================================

suppressPackageStartupMessages({
  library(here)
  source(here::here("_shared", "R", "00_paths.R"))
  source(here::here("_shared", "R", "03_data_manifest.R"))
  source(here::here("_shared", "R", "06_manuscript_helpers.R"))
  source(here::here("paper_1_transfer", "scripts", "_config.R"))
})

ok <- function(cond, msg) {
  if (!isTRUE(cond)) stop("FAIL: ", msg, call. = FALSE)
  cat("PASS:", msg, "\n")
}
has <- function(x, pattern) grepl(pattern, x, fixed = TRUE)

qmd <- here::here("paper_1_transfer", "paper_1_morphosyntax.qmd")
code <- file.path(tempdir(), "paper_1_morphosyntax_purl_ica.R")
invisible(suppressMessages(knitr::purl(qmd, output = code, documentation = 0, quiet = TRUE)))
want <- c(".ica_tbl", ".ICA_COLS", ".ica_rec", ".ICA_TYPED", ".ICA_MIXED", ".ica_scalp",
          ".ica_class", ".ica_where", "ica_channels_text", "ica_interp_text", "ica_channels_guard",
          ".num_word", ".and_list", ".cap1")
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
txt <- gsub("\\s+", " ", paste(readLines(qmd, warn = FALSE), collapse = "\n"))
ok(has(txt, paste0("selected semi-automatically.`r ica_channels_text()` In Session 2, the decomposition ",
                   "used all 32 electrodes, including TP9 and TP10.`r ica_interp_text()` The recovered ",
                   "FCz was left unchanged by the ocular correction in every session.`r ica_channels_guard()`")),
   "the appendix paragraph prints both sentences and carries the guard")
committed <- .ica_tbl

# --- Synthetic inputs ----------------------------------------------------------
# The 30 analysed electrodes, as _electrode_coordinates.csv lists them, and the recovery
# record's rows for the two invalid exports that were recovered.
E30 <- c("F3", "F7", "FC5", "Fp1", "FT9", "C3", "CP5", "T7", "O1", "P3", "P7", "FC1", "FC2", "Fz",
         "CP1", "CP2", "Cz", "Oz", "Pz", "F4", "F8", "FC6", "Fp2", "FT10", "C4", "CP6", "T8", "O2",
         "P4", "P8")
COORDS <- data.frame(electrode = E30, brain_region = "r", stringsAsFactors = FALSE)
REC <- data.frame(participant_lab_ID = c(5L, 7L), session = c(6L, 2L), kind = "reprocessed",
                  status = "pass", stringsAsFactors = FALSE)
files <- list(coords = COORDS, rec = REC)
real_read <- .read_csv_if
.read_csv_if <- function(path) {
  if (endsWith(path, "_electrode_coordinates.csv")) return(files$coords)
  if (endsWith(path, "eeg_overlay_recovery_provenance.csv")) return(files$rec)
  real_read(path)
}

row <- function(id, s, ica, interp = character(), note = "", n = length(ica)) {
  data.frame(participant_lab_ID = id, session = s, n_exports = 4L,
             n_ica_channels = if (is.na(n)) NA_integer_ else n,
             ica_channels = paste(ica, collapse = " "),
             n_interpolation_nodes = if (is.na(n)) NA_integer_ else as.integer(length(interp) > 0L),
             interpolated_channels = paste(interp, collapse = " "), note = note,
             stringsAsFactors = FALSE)
}
no <- function(...) setdiff(E30, c(...))
S2 <- c(E30, "TP9", "TP10")
# A census holding each kind of recording the sentences describe: Session 2 recordings of
# the 32 electrodes (one keeping its interpolated CP6), Session 3, 4 and 6 recordings of the
# 30 analysed electrodes, a Session 3 recording of 29 that left out its interpolated CP2, a
# Session 4 and a Session 6 recording that still held TP9 and TP10, a Session 4 recording
# whose exports came from two decompositions, and a Session 4 recording that kept its
# interpolated FC1. Session 3 of lab ID 48, the invalid export no recovery replaced, is left
# out of the counts.
CENSUS <- rbind(row(7, 2, S2), row(10, 2, S2), row(12, 2, S2, "CP6"),
                row(10, 3, E30), row(48, 3, no("CP2"), "CP2"), row(40, 3, no("CP2"), "CP2"),
                row(59, 3, E30), row(7, 4, E30), row(34, 4, E30), row(8, 4, c(E30, "TP9", "TP10")),
                row(9, 4, character(), note = .ICA_MIXED, n = NA), row(37, 4, E30, "FC1"),
                row(5, 6, E30), row(10, 6, E30), row(3, 6, c(E30, "TP9", "TP10")))
TEXT <- paste0(" In Sessions 3, 4 and 6, TP9 and TP10 had been discarded at re-referencing in most ",
               "recordings, and the decomposition used the 30 remaining electrodes. In two recordings, ",
               "one in Session 4 and one in Session 6, TP9 and TP10 were still present, and the ",
               "decomposition used all 32. The exports of one Session 4 recording came from ",
               "decompositions of different sets of electrodes. In one Session 3 recording, the ",
               "decomposition left out CP2, which had been interpolated, and used 29.")
INTERP <- paste0(" In two recordings, one in Session 2 and one in Session 4, the electrodes ",
                 "interpolated before the decomposition were included in it.")
BASE <- paste0(" In Sessions 3, 4 and 6, TP9 and TP10 had been discarded at re-referencing, and the ",
               "decomposition used the 30 remaining electrodes.")
# Sessions 2 to 6 with no exception and no interpolation.
PLAIN <- rbind(row(10, 2, S2), row(11, 2, S2), row(10, 3, E30), row(11, 3, E30),
               row(10, 4, E30), row(11, 4, E30), row(10, 6, E30), row(11, 6, E30))
use <- function(d) {
  f <- tempfile(fileext = ".csv")
  utils::write.csv(d, f, quote = FALSE, na = "", row.names = FALSE)
  .ica_tbl <<- .read_csv_if(f)
  invisible(f)
}
guard_has <- function(...) {
  g <- ica_channels_guard()
  startsWith(g, " **[Check: ") && endsWith(g, ".]**") && all(vapply(c(...), function(p) has(g, p), NA))
}
recs <- function() paste(.ica_rec()$participant_lab_ID, .ica_rec()$session)

# --- The census absent: the typed wording, byte for byte -----------------------
.ica_tbl <- NULL
ok(identical(charToRaw(ica_channels_text()),
             charToRaw(paste0(" In Sessions 3, 4 and 6, TP9 and TP10 had been discarded at re-referencing. ",
                              "The decomposition in those sessions used the 30 remaining electrodes (29 in ",
                              "one Session 3 recording in which CP2 had been interpolated)."))),
   "without the census, the sentences keep their typed wording")
ok(identical(ica_interp_text(), "") && identical(ica_channels_guard(), ""),
   "without the census, the second sentence and the guard are silent")

# --- A census of every kind the sentences describe ------------------------------
use(CENSUS)
ok(identical(charToRaw(ica_channels_text()), charToRaw(TEXT)),
   "each kind of exception gets its sentence, its recordings counted by session")
ok(identical(ica_interp_text(), INTERP),
   "the recordings that kept an interpolated electrode are counted, in any session")
ok(identical(ica_channels_guard(), ""), "and the guard is silent on them")
ok(!"48 3" %in% recs() && all(c("5 6", "7 2") %in% recs()),
   "the invalid export no recovery replaced is dropped, and the two recovered ones are kept")
dev <- LES_P1_PROTOCOL_DEVIATION$participant_lab_ID[1]
use(rbind(CENSUS, row(dev, 3, no("O1", "O2"), c("O1", "O2")), row(dev, 4, c(E30, "TP9")),
          row(dev, 2, S2, "CP2")))
ok(identical(ica_channels_text(), TEXT) && identical(ica_interp_text(), INTERP) &&
     identical(ica_channels_guard(), "") && !dev %in% .ica_rec()$participant_lab_ID,
   "the participant excluded for a protocol deviation is left out, exceptions included")
use(CENSUS)
files$rec <- NULL
ok(identical(ica_channels_text(), TEXT) && identical(ica_channels_guard(), "") &&
     !any(recs() %in% c("5 6", "7 2", "48 3")),
   "without the recovery record, all three invalid exports are dropped")
files$rec <- REC
files$coords <- NULL
ok(identical(ica_channels_text(), TEXT) && identical(ica_channels_guard(), ""),
   "without the electrode list, the sentences and the guard take the set most recordings used")
files$coords <- COORDS

# --- No exception, and exceptions in other numbers and sessions -------------------
d <- PLAIN
d$interpolated_channels <- ""; d$n_interpolation_nodes <- 0L
use(d)
ok(is.logical(.ica_tbl$interpolated_channels) && identical(ica_channels_text(), BASE) &&
     identical(ica_interp_text(), "") && identical(ica_channels_guard(), ""),
   "a census without exceptions, whose empty columns read.csv takes as logical, prints the plain sentence")
use(rbind(PLAIN, row(61, 3, no("CP2"), "CP2"), row(62, 3, no("CP2"), "CP2"),
          row(63, 4, no("T7", "CP2"), c("T7", "CP2")), row(64, 6, no("O1"), "O1"),
          row(65, 4, no("O1"), "O1")))
ok(identical(ica_channels_text(),
             paste0(BASE, " In two Session 3 recordings, the decomposition left out CP2, which had been ",
                    "interpolated, and used 29. In two recordings, one in Session 4 and one in Session 6, ",
                    "the decomposition left out O1, which had been interpolated, and used 29. In one ",
                    "Session 4 recording, the decomposition left out T7 and CP2, which had been ",
                    "interpolated, and used 28.")) && identical(ica_channels_guard(), ""),
   "recordings that left out their interpolated channels are grouped by count and channels, ordered by session and count")
use(rbind(PLAIN, row(66, 3, character(), note = .ICA_MIXED, n = NA),
          row(67, 6, character(), note = .ICA_MIXED, n = NA), row(68, 3, c(E30, "TP9", "TP10"))))
ok(identical(ica_channels_text(),
             paste0(" In Sessions 3, 4 and 6, TP9 and TP10 had been discarded at re-referencing in most ",
                    "recordings, and the decomposition used the 30 remaining electrodes. In one Session 3 ",
                    "recording, TP9 and TP10 were still present, and the decomposition used all 32. The ",
                    "exports of two recordings, one in Session 3 and one in Session 6, came from ",
                    "decompositions of different sets of electrodes.")),
   "recordings in several sessions are counted session by session, and a subject closes with a comma")
use(rbind(PLAIN, row(69, 3, E30, c("O1", "Oz", "O2"))))
ok(identical(ica_interp_text(),
             " In one Session 3 recording, the electrodes interpolated before the decomposition were included in it."),
   "a recording that kept several interpolated electrodes is counted once")

# --- Contradictions the guard reports --------------------------------------------
other <- "Sessions 3, 4 and 6: a decomposition the paragraph cannot describe"
use(rbind(CENSUS, row(61, 3, c(E30, "TP9"))))
ok(identical(ica_channels_text(), .ICA_TYPED) && guard_has(paste0(other, " (S3/61)")),
   "a decomposition with TP9 alone keeps the typed wording, and the guard names it")
use(rbind(CENSUS, row(61, 3, E30, note = "an interpolation node before the ICA could not be read")))
ok(identical(ica_channels_text(), .ICA_TYPED) && guard_has(paste0(other, " (S3/61)")),
   "a note beside a count is reported")
use(rbind(CENSUS, row(61, 4, character(), note = "0 ICA nodes on an export chain", n = NA)))
ok(guard_has(paste0(other, " (S4/61)")), "a recording without a count, for another reason than two decompositions, is reported")
use(rbind(CENSUS, row(61, 4, no("FC1"))))
ok(guard_has(paste0(other, " (S4/61)")), "a channel left out without an interpolation is reported")
use(rbind(CENSUS, row(61, 4, c(no("Oz"), "FCz"), "Oz")))
ok(guard_has("FCz in the decomposition (S4/61)"), "FCz in a decomposition contradicts its being left unchanged")
use(rbind(CENSUS, row(20, 2, setdiff(S2, "TP10"), "TP10")))
ok(guard_has("Session 2: not the 32 electrodes (S2/20)"), "a Session 2 recording without all 32 electrodes is reported")
use(rbind(CENSUS, row(21, 2, S2, note = "an interpolation node before the ICA could not be read")))
ok(guard_has("Session 2: no count, or a note (S2/21)"), "a Session 2 recording with a note is reported")
use(CENSUS[CENSUS$session != 6, ])
ok(guard_has("no recording of Session 6"), "a session missing from the census is reported")
d <- CENSUS; d$n_ica_channels[d$participant_lab_ID == 34 & d$session == 4] <- 31L
use(d)
ok(guard_has("a count that differs from its list (S4/34)"), "a count that differs from its list is reported")
use(CENSUS[, setdiff(names(CENSUS), "interpolated_channels")])
ok(identical(ica_channels_text(), .ICA_TYPED) && identical(ica_interp_text(), "") &&
     identical(ica_channels_guard(), " **[Check: the ICA channel census lacks one of its columns.]**"),
   "a census without one of its columns keeps the typed wording and is reported")
use(rbind(CENSUS, row(61, 3, c(E30, "TP9")), row(20, 2, setdiff(S2, "TP10"), "TP10")))
ok(has(ica_channels_guard(), paste0("Session 2: not the 32 electrodes (S2/20); ", other, " (S3/61).]**")),
   "several contradictions are listed in one marker")

# --- The committed census, once pulled ----------------------------------------------
.read_csv_if <- real_read
if (is.null(committed)) {
  cat("SKIP: results/_ica_channels.csv has not been pulled; the guard is checked on synthetic censuses only\n")
} else {
  .ica_tbl <- committed
  ok(identical(ica_channels_guard(), "") && !identical(ica_channels_text(), .ICA_TYPED),
     "the guard is silent on the committed census, and the sentences print from it")
  cat("Printed from the committed census:", ica_channels_text(), ica_interp_text(), "\n")
}

cat("\nAll ICA channel census prose checks passed.\n")
