# =============================================================================
# paper_1_transfer/scripts/tests/test_temporal_generalization.R
# -----------------------------------------------------------------------------
# Checks .les_temporal_generalization() in 09_run_decoding.R on synthetic tensors:
#   * a training time without enough complete trials (here the last one) leaves an empty
#     slot, so its row of the matrix is NA and the run does not stop (ISSUES.md R1-44);
#   * an empty training time in the middle leaves every other cell as it is when that
#     time is absent altogether;
#   * every AUC lies in [0, 1], and a time with a planted effect decodes above chance.
#
# The functions are taken from the script itself: it is parsed, and only the named
# definitions are evaluated, so no tensor is read and no run starts.
#
# Run from the project root:
#   Rscript --vanilla paper_1_transfer/scripts/tests/test_temporal_generalization.R
# =============================================================================

suppressPackageStartupMessages(library(here))

ok <- function(cond, msg) {
  if (!isTRUE(cond)) stop("FAIL: ", msg, call. = FALSE)
  cat("PASS:", msg, "\n")
}

want <- c("LES_DECODE_RIDGE", ".les_lda_fit", ".les_lda_score", ".les_auc", ".les_balance_train",
          ".les_temporal_generalization")
got <- character()
for (e in parse(here::here("paper_1_transfer", "scripts", "09_run_decoding.R"), keep.source = FALSE)) {
  if (is.call(e) && identical(e[[1]], as.name("<-")) && is.name(e[[2]]) &&
      as.character(e[[2]]) %in% want) {
    eval(e, globalenv())
    got <- c(got, as.character(e[[2]]))
  }
}
ok(setequal(got, want), paste("every function is defined in the script; missing:",
                              paste(setdiff(want, got), collapse = ", ")))

# Six participants, twenty trials each (half of each label), three channels and five time
# points; the ungrammatical trials carry an effect on channel 1 at the third time point.
set.seed(20261203)
n_part <- 6L; n_per <- 20L; n_ch <- 3L; times <- c(0, 100, 200, 300, 400)
meta <- data.frame(participant_lab_ID = rep(seq_len(n_part), each = n_per),
                   grammaticality = rep(rep(c("Grammatical", "Ungrammatical"), each = n_per / 2), n_part),
                   stringsAsFactors = FALSE)
X <- array(stats::rnorm(nrow(meta) * n_ch * length(times)), dim = c(nrow(meta), n_ch, length(times)),
           dimnames = list(NULL, NULL, as.character(times)))
X[meta$grammaticality == "Ungrammatical", 1, 3] <- X[meta$grammaticality == "Ungrammatical", 1, 3] + 2

run <- function(X) { set.seed(1); .les_temporal_generalization(X, meta, stride = 1L) }
full <- run(X)
ok(nrow(full) == length(times)^2 && all(full$auc >= 0 & full$auc <= 1, na.rm = TRUE),
   "the matrix has one cell per pair of times, every AUC in [0, 1]")
diag3 <- full$auc[full$train_time_ms == 200 & full$test_time_ms == 200]
ok(diag3 > 0.75, "the planted effect decodes well above chance")

X_last <- X; X_last[, , length(times)] <- NA
res_last <- tryCatch(run(X_last), error = function(e) e)
ok(!inherits(res_last, "error"),
   "an empty last training time does not stop the run")
ok(all(is.na(res_last$auc[res_last$train_time_ms == 400])) &&
     isTRUE(all.equal(res_last$auc[res_last$train_time_ms != 400 & res_last$test_time_ms != 400],
                      full$auc[full$train_time_ms != 400 & full$test_time_ms != 400])),
   "its row is NA, and the other cells are unchanged")

X_mid <- X; X_mid[, , 2] <- NA
res_mid <- run(X_mid)
X_drop <- X[, , -2, drop = FALSE]
res_drop <- run(X_drop)
keep <- res_mid$train_time_ms != 100 & res_mid$test_time_ms != 100
ok(all(is.na(res_mid$auc[res_mid$train_time_ms == 100])) &&
     isTRUE(all.equal(res_mid$auc[keep], res_drop$auc)),
   "an empty training time in the middle leaves every other cell as it is without that time")

cat("\nAll temporal-generalisation checks passed.\n")
