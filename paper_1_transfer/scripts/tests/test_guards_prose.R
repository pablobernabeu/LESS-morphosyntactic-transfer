# =============================================================================
# paper_1_transfer/scripts/tests/test_guards_prose.R
# -----------------------------------------------------------------------------
# Checks the render-time guards that protect typed claims in the manuscript: that each is
# silent on the committed results and prints its marker once the result it protects
# changes. crit_change_maxranef_guard() guards the Results' account of the criterion
# changes in the refits with the added slope; erp_upper_guard() the Strength-of-evidence
# claim that the upper limits of the gender grammaticality x language term lie below the
# grammaticality coefficient where it is credible; p1_typed_guard() the audit, filter and
# montage values the Method and appendices type; trigger_wide_sentence() the count of
# trigger-check cells too wide to pass. ret_gap() prints its marker in place of a
# Mini-English Session 6 retention gap once grammatical retention exceeds ungrammatical
# retention in the analysed data.
#
# The helpers are taken from the manuscript itself: knitr::purl() extracts its R code, and
# only the named definitions are evaluated, so nothing is rendered.
#
# Run from the project root:
#   Rscript --vanilla paper_1_transfer/scripts/tests/test_guards_prose.R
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

code <- file.path(tempdir(), "paper_1_morphosyntax_purl_guards.R")
invisible(suppressMessages(knitr::purl(here::here("paper_1_transfer", "paper_1_morphosyntax.qmd"),
                                       output = code, documentation = 0, quiet = TRUE)))
want <- c("LES_P1_PRIMARY", ".sdt_row", "crit_change_maxranef_guard", "erp_upper_guard",
          ".aud_tbl", ".aud_row", "trig_tbl", ".trig_primary", "p1_typed_guard",
          "trigger_wide_n", "trigger_wide_sentence", "erp_ret_tbl", "ret_gap")
got <- character()
for (e in parse(code, keep.source = FALSE)) {
  if (is.call(e) && identical(e[[1]], as.name("<-")) && is.name(e[[2]]) &&
      as.character(e[[2]]) %in% want) {
    eval(e, globalenv())
    got <- c(got, as.character(e[[2]]))
  }
}
ok(setequal(unique(got), want), paste("every helper is defined in the manuscript; missing:",
                                      paste(setdiff(want, got), collapse = ", ")))
if (!is.null(trig_tbl)) trig_tbl$passes <- as.logical(trig_tbl$passes)

res <- function(f) utils::read.csv(here::here("paper_1_transfer", "results", f),
                                   stringsAsFactors = FALSE)

# --- crit_change_maxranef_guard -------------------------------------------------------
sdt_committed <- res("_accuracy_sdt_contrasts.csv")
sdt_tbl <- sdt_committed
ok(identical(crit_change_maxranef_guard(), ""), "the criterion-change guard is silent on the committed contrasts")
pick <- function(t, model, lang, s) t$model == model & t$measure == "criterion" &
  t$contrast == "change_first_to_last" & t$mini_language == lang & as.character(t$session) == s
sdt_tbl <- sdt_committed
sdt_tbl$ci_high[pick(sdt_tbl, "accuracy_verb_object_number_agreement_maxranef", "Mini-Norwegian", "4->6")] <- 0.1
ok(has(crit_change_maxranef_guard(), "[Check:"), "a verb-object criterion change that is no longer credible is flagged")
sdt_tbl <- sdt_committed
sdt_tbl$ci_low[pick(sdt_tbl, "accuracy_differential_object_marking_maxranef", "Mini-English", "3->6")] <- 0.01
ok(has(crit_change_maxranef_guard(), "[Check:"), "a differential-object-marking change that becomes credible is flagged")

# --- erp_upper_guard -------------------------------------------------------------------
post_committed <- res("_pooled_posterior_summaries.csv")
ok(identical(erp_upper_guard(post_committed), ""), "the upper-limit guard is silent on the committed posteriors")
pt <- post_committed
k <- pt$model == "erp_gender_agreement_300_600_midline_itemslope" &
  pt$parameter == "z_recoded_grammaticality:z_recoded_mini_language"
ok(sum(k) == 1L, "the perturbed cell exists")
pt$ci_high[k] <- 0.05
ok(has(erp_upper_guard(pt), "[Check:"), "an upper limit above the grammaticality coefficient is flagged")

# --- p1_typed_guard --------------------------------------------------------------------
trig_committed <- trig_tbl
ok(identical(p1_typed_guard(), ""), "the typed-value guard is silent on the committed files")
trig_tbl$bound <- 1.0
ok(has(p1_typed_guard(), "the 0.91 uV bound"), "a changed equivalence bound is flagged")
trig_tbl <- trig_committed
aud_committed <- .aud_tbl
.aud_tbl$value[.aud_tbl$quantity == "s6_me_gap_dom_pp"] <- 1.1
ok(has(p1_typed_guard(), "grammatical below ungrammatical retention"),
   "an audit retention gap that changes direction is flagged")
.aud_tbl <- aud_committed

# --- trigger_wide_sentence ---------------------------------------------------------------
d <- .trig_primary()
n_wide <- sum(stats::qt(.95, d$df) * d$se > d$bound)
ok(n_wide == 5L && trigger_wide_n() == "five", "the cells too wide to pass are counted")
ok(has(trigger_wide_sentence(), "In five of the cells"), "the appendix sentence names them")
trig_tbl$se <- trig_tbl$se / 10
ok(identical(trigger_wide_sentence(), ""), "with no such cell the sentence is dropped")
trig_tbl <- trig_committed

# --- ret_gap ------------------------------------------------------------------------------
ret_committed <- erp_ret_tbl
ret_props <- c("gender_agreement", "differential_object_marking", "verb_object_number_agreement")
ok(!any(has(vapply(ret_props, ret_gap, ""), "[Check:")),
   "the retention-gap guard is silent on the committed retention")
k <- erp_ret_tbl$scope == "per_condition_canonical" & erp_ret_tbl$session %in% 6 &
  erp_ret_tbl$mini_language == "Mini-English" &
  erp_ret_tbl$grammatical_property == "differential_object_marking" &
  erp_ret_tbl$grammaticality == "Grammatical"
ok(sum(k) == 1L, "the perturbed retention cell exists")
erp_ret_tbl$mean_retained[k] <- erp_ret_tbl$mean_retained[k] + 1
ok(has(ret_gap("differential_object_marking"), "[Check:"),
   "a gap in which grammatical retention exceeds ungrammatical retention is flagged")
erp_ret_tbl <- ret_committed

cat("\nAll guard checks passed.\n")
