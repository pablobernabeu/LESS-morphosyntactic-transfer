# =============================================================================
# paper_1_transfer/audit/instruction_screens.R
# -----------------------------------------------------------------------------
# Which set of instruction screens each lab session displayed, by miniature language
# (ISSUES.md R1-17, the language of instruction). The experiment logs two sets of
# instruction timestamps per phase, time_<phase>_instructions and
# time_<phase>_instructions_en, and _shared/R/07_task_durations.R reads both as phase ends.
# A session shows the set whose timestamps it logged. The presentation scripts show the _en
# set, in English, to the Mini-English group and the other set, in Norwegian, to the
# Mini-Norwegian group, so the record shows whether each group saw the instructions in the
# language of its stems.
#
# Writes paper_1_transfer/results/_instruction_screens.csv, one row per miniature language,
# session and variant ("en" when only the _en screens carry a timestamp, "other" when only
# the others do, "both", or "none"), with the number of participants. Nothing
# participant-level is written. A participant's split logs (subject-<n>-test.csv and the
# like) are pooled within the session. Like every count the papers report, the summary
# leaves out the participant excluded for a protocol deviation, whose Session 2 ran the
# other miniature language and so showed its screens (LES_P1_PROTOCOL_DEVIATION in
# scripts/_config.R).
#
# Run as a short job on the cluster, from the project root (see audit/README.md):
#   sbatch --clusters=htc --account=educ-intract --partition=short --time=00:30:00 --mem=4G \
#     -o paper_1_transfer/hpc/logs/instruction_screens.out \
#     --wrap 'source _shared/hpc/arc_env.sh && Rscript paper_1_transfer/audit/instruction_screens.R'
# =============================================================================

suppressPackageStartupMessages({
  source(here::here("_shared", "R", "00_paths.R"))
  source(here::here("_shared", "R", "03_data_manifest.R"))
  source(here::here("_shared", "R", "07_task_durations.R"))
  source(here::here("_shared", "R", "08_lab_logs.R"))
  source(here::here("paper_1_transfer", "scripts", "_config.R"))   # LES_P1_PROTOCOL_DEVIATION
})

LES_INSTRUCTION_COLS <- list(
  other = c("time_pretraining_instructions", "time_training_instructions",
            "time_test_instructions"),
  en    = c("time_pretraining_instructions_en", "time_training_instructions_en",
            "time_test_instructions_en")
)

# Whether a log (a data frame of character columns) carries a numeric timestamp in any of
# `cols`.
.les_logged_any <- function(d, cols) {
  cols <- intersect(cols, names(d))
  any(vapply(cols, function(cl) any(is.finite(suppressWarnings(as.numeric(d[[cl]])))),
             logical(1)))
}

# The variant of one participant-session from the flags of its logs: "both", "en", "other"
# or "none".
.les_instruction_variant <- function(other, en) {
  o <- any(other); e <- any(en)
  if (o && e) "both" else if (e) "en" else if (o) "other" else "none"
}

# Counts by miniature language, session and variant from one row per log (lab ID, session,
# flags) and the key's lab IDs and languages. Sessions of lab IDs absent from the key count
# under language NA.
.les_instruction_summary <- function(flags, key) {
  per <- aggregate(cbind(other, en) ~ participant_lab_ID + session, data = flags, FUN = any)
  per$variant <- mapply(.les_instruction_variant, per$other, per$en)
  per$language <- key$language[match(as.character(per$participant_lab_ID),
                                     as.character(key$participant_lab_ID))]
  out <- aggregate(participant_lab_ID ~ language + session + variant,
                   data = transform(per, language = ifelse(is.na(language), "NA", language)),
                   FUN = length)
  names(out)[names(out) == "participant_lab_ID"] <- "n_participants"
  out[order(out$language, out$session, out$variant), , drop = FALSE]
}

.run <- function() {
  logs <- les_lab_log_files(LES_DURATION_LAB_SESSIONS)
  logs <- logs[!is.na(logs$participant_lab_ID), , drop = FALSE]
  cols <- unlist(LES_INSTRUCTION_COLS, use.names = FALSE)
  flags <- do.call(rbind, lapply(seq_len(nrow(logs)), function(i) {
    d <- suppressWarnings(les_read_lab_log(logs$path[i], cols = cols))
    data.frame(participant_lab_ID = logs$participant_lab_ID[i], session = logs$session[i],
               other = .les_logged_any(d, LES_INSTRUCTION_COLS$other),
               en = .les_logged_any(d, LES_INSTRUCTION_COLS$en))
  }))
  flags <- flags[!flags$participant_lab_ID %in% LES_P1_PROTOCOL_DEVIATION$participant_lab_ID, ,
                 drop = FALSE]
  out <- .les_instruction_summary(flags, .les_duration_key())
  path <- paper1_results("_instruction_screens.csv")
  les_assert_readonly_data(path)
  utils::write.csv(out, path, row.names = FALSE)
  message("[instructions] wrote ", path, " (", nrow(out), " rows)")
  print(out, row.names = FALSE)
}

if (sys.nframe() == 0L) .run()
