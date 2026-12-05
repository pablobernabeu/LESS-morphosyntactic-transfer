# =============================================================================
# paper_1_transfer/scripts/tests/test_rt_screen_prose.R
# -----------------------------------------------------------------------------
# Checks the manuscript's prose about the legacy reaction-time screen, which since
# 19 October 2026 is a sensitivity analysis (tag _rtscreen; ISSUES.md G06-03), against the
# reported fits on every judgement:
#   * rt_screen_sentence(), the Results sentence comparing the screened refits with the
#     reported ones: the refits missing, every contrast unchanged, one contrast that stops
#     being credible and one that becomes so, and a screened sample that is not the smaller
#     one;
#   * the appendix table of the contrasts whose credibility a refit decides
#     (.sdt_refit_flips(), .sdt_refit_table() and the text for an empty table), the helpers
#     that count and name those contrasts (.flip_property_note(), .flip_names(),
#     .rt_flip_naming()), byitem_sentence(), byitem_loss_clause() and sens_gender_grade();
#   * rtscreen_weight_paragraph() (Strength of evidence) and sens_difference_concession()
#     (the misanalysis account), on the expected pattern and on cases that leave it;
#   * the claims about the refit with the by-participant grammaticality x session slope
#     (maxranef_claims_guard(), crit_direction_clause(), crit_maxranef_shift()) and the
#     differential-object-marking sentences (dom_edge_clause(), dom_sens_guard());
#   * rt_legacy_sentence() (the Method), on the band counts and on a table that no longer
#     adds up;
#   * the second sensitivity analysis, the refit on the judgements below the screen's upper
#     bound alone (tag _rtslow): rt_slow_sentence(), rtslow_weight_paragraph(), its rows in
#     the appendix table and its place in the Discussion's concession and opening grade;
#   * change46_refits(), the Discussion's list of the refits in which the group difference in
#     the Session 4 to 6 change of gender-agreement sensitivity is not credible;
#   * that both weight paragraphs read a direction only from group differences, and mark a
#     gender-agreement change within one group that their refit decides.
# The expected pattern is the one the fits pulled on 22 and 28 October 2026 show, read from
# the committed table. The sections before the last read it without the _rtslow fits, so
# that they test the screen alone.
#
# The helpers are taken from the manuscript itself: knitr::purl() extracts its R code, and
# only the named function definitions are evaluated, so nothing is rendered.
#
# Run from the project root:
#   Rscript --vanilla paper_1_transfer/scripts/tests/test_rt_screen_prose.R
# =============================================================================

suppressPackageStartupMessages({
  library(here)
  # The property labels the helpers name, apa_num() and .pd_math().
  source(here::here("_shared", "R", "03_data_manifest.R"))
  source(here::here("_shared", "R", "06_manuscript_helpers.R"))
})

ok <- function(cond, msg) {
  if (!isTRUE(cond)) stop("FAIL: ", msg, call. = FALSE)
  cat("PASS:", msg, "\n")
}
has <- function(x, pattern) grepl(pattern, x, fixed = TRUE)

# --- The helpers, from the manuscript ----------------------------------------
code <- file.path(tempdir(), "paper_1_morphosyntax_purl_rt.R")
invisible(suppressMessages(knitr::purl(here::here("paper_1_transfer", "paper_1_morphosyntax.qmd"),
                                       output = code, documentation = 0, quiet = TRUE)))
want <- c(".has_sdt_model", ".sdt_contrast_label", ".sdt_contrast_short", ".flip_property_note",
          ".num_word", ".flip_order", ".flip_names", ".cap1", ".rt_flip_naming", ".fmt_est",
          ".sdt_refit_flips", ".sdt_refit_table", ".BYITEM_PAIRS", ".byitem_comparison",
          "byitem_sentence", "byitem_loss_clause", ".phrase_list", "sens_gender_grade",
          ".sdt_refit_empty_text", ".rt_flip_body", ".rt_terms_txt", ".slow_ms", "rt_slow_sentence",
          "rtslow_weight_paragraph",
          ".rt_comparison", ".is_group_contrast", ".rt_term_flips", "rt_screen_sentence", ".sdt_row", "report_sdt", ".les_digits",
          ".num_signed", "rtscreen_weight_paragraph", "sens_difference_concession",
          "sdt_credible_sessions", "sdt_language_clause", "sdt_language_clause_model", "sens_gender_clause",
          "sdt_claims_guard", "rt_legacy_sentence", "rt_screen", "crit_direction_clause",
          "crit_maxranef_shift", "maxranef_claims_guard", "dom_edge_clause", "dom_sens_guard",
          ".SDT_REFIT_LABELS", ".and_list", "sdt_mcse_sentence", "change46_refits")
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

# --- The state the setup chunks would leave ----------------------------------
LES_P1_PROPERTIES <- c(gender_agreement = "S1", differential_object_marking = "S2",
                       verb_object_number_agreement = "S3")
ids <- paste0("accuracy_", names(LES_P1_PROPERTIES))
committed_all <- utils::read.csv(here::here("paper_1_transfer", "results", "_accuracy_sdt_contrasts.csv"),
                                 stringsAsFactors = FALSE)
stopifnot(all(c(ids, paste0(ids, "_rtscreen"), paste0(ids, "_rtslow")) %in% committed_all$model))
committed <- committed_all[!grepl("_rtslow$", committed_all$model), ]
reported <- committed[committed$model %in% ids, ]
screened_pulled <- committed[committed$model %in% paste0(ids, "_rtscreen"), ]
screened <- function(rows = reported) { rows$model <- paste0(rows$model, "_rtscreen"); rows }
.rt_tbl    <- data.frame(n_valid_trials = 41184, n_kept = 41181, n_rt_excluded = 3)
.rt_tbl_sc <- data.frame(n_valid_trials = 41184, n_kept = 33022, rt_min_ms = 200, rt_max_ms = 4000)
.rt_tbl_slow <- NULL
LES_P1_ACC_RT_MS <- c(200, 4000)
n_contrasts <- sum(reported$contrast != "value")
post_rep <- utils::read.csv(here::here("paper_1_transfer", "results", "_pooled_posterior_summaries.csv"),
                            stringsAsFactors = FALSE)
post_rep <- post_rep[post_rep$model %in% ids, ]
post_tbl <- NULL

# --- rt_screen_sentence() --------------------------------------------------------
sdt_tbl <- reported
ok(has(rt_screen_sentence(), "pending"), "the refits missing print the pending marker")

sdt_tbl <- rbind(reported, screened())
s <- rt_screen_sentence()
ok(has(s, "On the 33,022 judgement trials the screen keeps (8,159 fewer)"),
   "the sentence gives the screened sample and what the screen removes")
ok(has(s, sprintf("the %d signal-detection contrasts", n_contrasts)) &&
     has(s, "all kept their credibility."), "identical refits keep every contrast's credibility")
ok(has(s, "criteria averaged over sessions was $\\Delta =") && has(s, "without it."),
   "the gender criterion difference is reported from the screened refit, beside the reported one")
ok(!has(s, "population-level"), "without the pooled summaries the term clause is left out")
post_tbl <- rbind(post_rep, transform(post_rep, model = paste0(model, "_rtscreen")))
ok(has(rt_screen_sentence(), sprintf("None of the %d population-level terms", nrow(post_rep))),
   "identical terms are reported as unchanged")
pt <- post_tbl; j <- which(pt$model == "accuracy_gender_agreement_rtscreen" &
                             (pt$ci_low > 0 | pt$ci_high < 0))[1]
pt$ci_low[j] <- -abs(pt$ci_high[j]); post_tbl <- pt
ok(has(rt_screen_sentence(), "One of the"), "a term that changes is counted")
post_tbl <- NULL

# One credible contrast loses its credibility, and one that was not credible gains it.
cr <- function(d) d$ci_low > 0 | d$ci_high < 0
sc <- screened()
i_lose <- which(sc$contrast != "value" & cr(sc))[1]
i_gain <- which(sc$contrast != "value" & !cr(sc))[1]
sc$ci_low[i_lose] <- -0.01; sc$ci_high[i_lose] <- abs(sc$ci_high[i_lose])
w <- sc$ci_high[i_gain] - sc$ci_low[i_gain]
sc$ci_low[i_gain] <- 0.02; sc$ci_high[i_gain] <- 0.02 + w
sdt_tbl <- rbind(reported, sc)
s <- rt_screen_sentence()
ok(has(s, "kept their credibility in all but two (@tbl-sdt-refit-flips). With the screen,"),
   "the changes are counted, and the appendix table lists them")
m <- .rt_comparison(); f <- m[which(m$cred != m$cred_sc), ]
ok(nrow(f) == 2L && identical(f$contrast[f$cred_sc], sc$contrast[i_gain]) &&
     identical(as.character(f$session[f$cred_sc]), as.character(sc$session[i_gain])) &&
     has(s, paste0("With the screen, one contrast became credible: ", .flip_names(f[f$cred_sc, ]), ".")) &&
     has(s, paste0("One other ceased to be credible: ", .flip_names(f[!f$cred_sc, ]), ".")),
   "the contrast that gains credibility is named as gaining it, and the one that loses it as losing it")
ok(has(s, "In each of the two, the interval that excluded zero did so by no more than"),
   "the sentence bounds the margin of the changed contrasts")

# The screened sample must be the reported trials less those the screen removes.
sdt_tbl <- rbind(reported, screened())
.rt_tbl_sc$n_kept <- 41181
ok(has(rt_screen_sentence(), "[Check:"), "a screened sample no smaller than the reported one is flagged")
.rt_tbl_sc$n_kept <- 33022; .rt_tbl_sc$n_valid_trials <- 41000
ok(has(rt_screen_sentence(), "[Check:"), "a different count of valid trials is flagged")
.rt_tbl_sc$n_valid_trials <- 41184

# --- Strength of evidence, the misanalysis concession and the opening clause --------
sdt_tbl <- rbind(reported, screened_pulled)
p <- rtscreen_weight_paragraph()
ok(!has(p, "[Check:") && !has(p, "pending"), "the expected pattern fits the paragraph")
ok(has(p, "for gender agreement at Sessions 3, 4 and 6") &&
     has(p, paste0("the six results that only one of the two fits supports (@tbl-sdt-refit-flips). ",
                   "Three were credible only with the screen: the criterion difference for gender ",
                   "agreement at Session 3 and the two group differences in sensitivity change for ",
                   "differential object marking. The other three were credible only without it: the ",
                   "sensitivity difference for gender agreement at Session 6 and the two group ",
                   "differences in sensitivity change for gender agreement. Each interval excluded ",
                   "zero, in the fit that supports it, by no more than 0.11 on the logit scale. The ",
                   "intervals of the four group differences in change did so by less than two Monte Carlo ",
                   "standard errors of the bound nearest zero, so these runs do not settle which side ",
                   "of zero they fall on.")) &&
     has(p, "larger at every session") &&
     has(p, "The gender-agreement sensitivity differences run against") &&
     has(p, "Those for differential object marking concern a property absent"),
   "the paragraph names the results the screen decides by the fit that supports them, and cites the table")
ok(!has(p, "95% CrI $[-3.7083"), "the paragraph leaves the estimates of those contrasts to the table")
ok(sens_difference_concession() ==
     "which was credible only at Session 6, and not in the refit with the reaction-time screen",
   "with the screened refit alone, the concession says the difference is credible only without the screen")
ok(sens_gender_clause() ==
     "the Mini-Norwegian group was credibly less sensitive to gender agreement only at Session 6",
   "the Discussion's opening clause gives the session and the direction")
ok(sdt_claims_guard() == "", "the typed claims of the abstract, Discussion and Conclusion hold")
sdt_tbl <- reported
ok(has(rtscreen_weight_paragraph(), "pending"), "the paragraph is pending without the refits")
ok(sens_difference_concession() == "which was credible only at Session 6",
   "without the screened refit the concession names only the session")
sdt_tbl <- rbind(reported, screened())
ok(has(rtscreen_weight_paragraph(), "[Check:"),
   "identical refits leave the pattern (nothing changes, nothing grows) and are flagged")
ok(sens_difference_concession() ==
     "which was credible only at Session 6, in the reported fit and in every refit",
   "a sensitivity difference credible in every refit is said to be")
# A gender sensitivity difference credible in the Mini-Norwegian group's favour is flagged.
rp <- reported
k <- rp$measure == "sensitivity" & rp$contrast == "language_difference" &
  rp$model == "accuracy_gender_agreement" & rp$session == "2"
rp$median[k] <- 1; rp$ci_low[k] <- 0.1; rp$ci_high[k] <- 2
sdt_tbl <- rbind(rp, screened_pulled)
ok(has(sens_difference_concession(), "[Check:"), "a credible Mini-Norwegian advantage is flagged")
ok(has(rtscreen_weight_paragraph(), "[Check:"), "and the paragraph flags it too")
ok(has(sens_gender_clause(), "[Check:"), "and the opening clause flags it too")
ok(has(sdt_claims_guard(), "credibly more sensitive"), "and the claims guard names it")

# --- The refit with the added slope and the differential-object-marking sentences ----
LES_ERP_SESSIONS <- c(2, 3, 4, 6)
sdt_tbl <- committed
ok(maxranef_claims_guard() == "", "the typed claims about the refit with the added slope hold")
ok(crit_maxranef_shift() == "0.06", "the largest shift of the criterion difference is rounded up")
d <- crit_direction_clause()
ok(has(d, "at least .96 in each") && has(d, "more liberal at Sessions 4 and 6"),
   "the direction clause gives the lowest probability over every fit, floored")
t <- committed
k <- t$model == "accuracy_gender_agreement" & t$measure == "sensitivity" &
  t$contrast == "change_s4_to_s6_language_difference"
t$ci_high[k] <- -0.00004; sdt_tbl <- t
ok(has(report_sdt("gender_agreement", "sensitivity", "change_s4_to_s6_language_difference", "4->6"),
       ", -0.0000]$"), "a bound within rounding of zero keeps its sign")
sdt_tbl <- committed
ok(has(dom_edge_clause(), "Its interval included zero, as it did in the refit with the added slope ("),
   "the differential-object-marking sentence says every interval includes zero")
ok(dom_sens_guard() == "", "the Discussion's differential-object-marking clause holds")
ok(sens_difference_concession() == paste0(
     "which was credible only at Session 6, and not in three of the six refits (with the ",
     "reaction-time screen, with the diversity covariate and with both the added slope and the ",
     "by-item term)"),
   "over every refit, the concession names the three in which the Session 6 difference is not credible")
m <- sdt_mcse_sentence()
ok(grepl("^For the signal-detection contrasts, the Monte Carlo standard error of an interval bound had a median of 0\\.0[0-9]{2} and a maximum of 0\\.0[0-9]{2} on the logit scale\\.$", m),
   "the Monte Carlo sentence gives the median and largest standard error of the bounds")
sdt_tbl <- committed[, setdiff(names(committed), c("mcse_low", "mcse_high"))]
ok(has(sdt_mcse_sentence(), "pending"), "without the standard errors the sentence is a marker")
sdt_tbl <- committed
# Each typed claim fails on its own when the estimates move.
mx <- function(t, session, contrast = "language_difference") {
  t$model == "accuracy_gender_agreement_maxranef" & t$measure == "criterion" &
    t$contrast == contrast & t$session == session
}
t <- committed; t$ci_high[mx(t, "6")] <- -0.01; sdt_tbl <- t
ok(has(maxranef_claims_guard(), "credible at some session with the added slope"),
   "a criterion difference credible at a session with the slope is named")
t <- committed; t$ci_high[mx(t, "2->6", "change_first_to_last_language_difference")] <- -0.01
sdt_tbl <- t
ok(has(maxranef_claims_guard(), "no longer credible only in the reported fit"),
   "growth credible with the slope is named")
t <- committed
k <- t$model == "accuracy_gender_agreement_weakprior" & t$measure == "criterion" &
  t$contrast == "language_difference" & t$session == "6"
t$median[k] <- 0.1; sdt_tbl <- t
ok(has(crit_direction_clause(), "[Check:") &&
     has(maxranef_claims_guard(), "no longer has the Mini-Norwegian criterion as the more liberal"),
   "a fit with the difference the other way is flagged in the clause and named by the guard")
t <- committed
k <- t$model == "accuracy_differential_object_marking" & t$measure == "sensitivity" &
  t$contrast == "change_first_to_last_language_difference" & t$session == "3->6"
t$ci_low[k] <- 0.01; sdt_tbl <- t
ok(has(dom_sens_guard(), "[Check:") && has(dom_edge_clause(), "Its interval excluded zero, and it included"),
   "a credible differential-object-marking contrast is flagged and the sentence follows it")

# --- The appendix table of contrasts that depend on the fit, and the by-item sentences ----
sdt_tbl <- committed
fl <- .sdt_refit_flips()
# The same contrasts, recomputed here from the committed table without the manuscript's code.
cred <- function(lo, hi) lo > 0 | hi < 0
comparisons <- list(c("", "_byitem", "By-item term, reported by-participant structure"),
                    c("_maxranef", "_maxranef_byitem", "By-item term, with the added slope"),
                    c("", "_rtscreen", "Reaction-time screen"))
key <- c("measure", "contrast", "mini_language", "session")
expect <- do.call(rbind, lapply(comparisons, function(cp) do.call(rbind, lapply(
  names(LES_P1_PROPERTIES), function(p) {
    a <- committed[committed$model == paste0("accuracy_", p, cp[1]) & committed$contrast != "value", ]
    b <- committed[committed$model == paste0("accuracy_", p, cp[2]) & committed$contrast != "value", ]
    x <- merge(a, b, by = key)
    x <- x[cred(x$ci_low.x, x$ci_high.x) != cred(x$ci_low.y, x$ci_high.y), , drop = FALSE]
    if (!nrow(x)) return(NULL)
    data.frame(property = p, refit = cp[3], x[, key], med0 = x$median.x, lo0 = x$ci_low.x,
               hi0 = x$ci_high.x, med1 = x$median.y, lo1 = x$ci_low.y, hi1 = x$ci_high.y,
               stringsAsFactors = FALSE)
  }))))
id <- function(d) paste(d$property, d$refit, d$measure, d$contrast, d$mini_language, d$session)
ok(nrow(fl) == 12L && nrow(expect) == 12L && setequal(id(fl), id(expect)),
   "the table holds exactly the contrasts each comparison changes, recomputed from the committed fits")
km <- match(id(fl), id(expect))
ok(isTRUE(all.equal(fl[, c("med0", "lo0", "hi0", "med1", "lo1", "hi1")],
                    expect[km, c("med0", "lo0", "hi0", "med1", "lo1", "hi1")], check.attributes = FALSE)),
   "Without holds the fit without the term or screen, and With the fit with it")
ok(identical(unique(fl$property), names(LES_P1_PROPERTIES)) &&
     identical(unique(fl$refit[fl$property == "gender_agreement"]), vapply(comparisons, `[`, "", 3)),
   "the rows run by property, and within one by comparison, in the manuscript's order")
tb <- .sdt_refit_table(fl); bd <- tb$body
ok(nrow(bd) == 24L && identical(bd$Fit, rep(c("Without", "With"), 12L)) &&
     all(bd$Contrast[c(FALSE, TRUE)] == "") && all(bd$Sessions[c(FALSE, TRUE)] == "") &&
     identical(tb$refit, fl$refit[rep(1:12, each = 2)]),
   "the table gives two rows per contrast, Without first, with the label and sessions on the first")
row_of <- function(refit, property, measure, contrast, session) {
  i <- which(fl$refit == refit & fl$property == property & fl$measure == measure &
               fl$contrast == contrast & fl$session == session)
  stopifnot(length(i) == 1L)
  list(unlist(bd[2 * i - 1, ], use.names = FALSE), unlist(bd[2 * i, ], use.names = FALSE))
}
# Byte by byte, so that the comparison holds in any locale: in a C locale a string built
# with paste0() loses its UTF-8 mark, and identical() then reads the same bytes differently.
same <- function(a, b) length(a) == length(b) &&
  all(mapply(function(x, y) identical(charToRaw(x), charToRaw(y)), a, b))
mi <- "\u2212"
r1 <- row_of("Reaction-time screen", "gender_agreement", "criterion", "language_difference", "3")
ok(same(r1[[1]], c("Criterion difference", "3", "Without", paste0(mi, "0.46"), paste0(mi, "0.97"), "0.05")) &&
     same(r1[[2]], c("", "", "With", paste0(mi, "0.67"), paste0(mi, "1.27"), paste0(mi, "0.09"))),
   "a contrast's rows give its label, its session and both fits' estimates")
r2 <- row_of("By-item term, reported by-participant structure", "gender_agreement", "sensitivity",
             "change_s4_to_s6_language_difference", "4->6")
ok(same(r2[[1]], c("Sensitivity difference in change", "4–6", "Without", paste0(mi, "0.6065"),
                        paste0(mi, "1.2361"), paste0(mi, "0.0000"))) &&
     same(r2[[2]], c("", "", "With", paste0(mi, "0.6093"), paste0(mi, "1.2507"), "0.0043")),
   "a bound within rounding of zero sets four decimals for both fits of its contrast only, and keeps its sign")
r3 <- row_of("By-item term, with the added slope", "gender_agreement", "sensitivity",
             "change_first_to_last", "2->6")
ok(same(r3[[1]][1:2], c("Mini-English sensitivity change", "2–6")),
   "a group's own change is labelled with the group")
ok(identical(.flip_names(fl[fl$refit == "By-item term, with the added slope", ]),
             c("the sensitivity difference for gender agreement at Session 6",
               "the Mini-English group's changes in sensitivity to gender agreement from Sessions 2 and 4 to Session 6",
               "the Mini-Norwegian group's change in criterion for verb--object number agreement from Session 4 to Session 6")),
   "changes of one kind, group and end session are named together")
b <- byitem_sentence()
ok(has(b, paste0("The accuracy models were also refitted with the ERP models' crossed by-item term. ",
                 "Compared under each by-participant structure in turn, the 54 signal-detection ",
                 "contrasts of the three properties kept their credibility in all but six of the 108 ",
                 "comparisons, five of the six for gender agreement and one for verb--object number ",
                 "agreement (@tbl-sdt-refit-flips). In each of the six, the interval that excluded zero ",
                 "did so by no more than 0.06 on the logit scale.")),
   "the by-item sentence counts the changes by property and cites the table")
ok(byitem_loss_clause("verb_object_number_agreement", "criterion", "change_first_to_last", "4->6",
                      "Mini-Norwegian") ==
     ", though not credibly in the refit that also adds the by-item term (@tbl-sdt-refit-flips)",
   "the verb--object criterion change credible with the added slope is qualified by the refit with both terms")
t <- committed
k <- t$model == "accuracy_verb_object_number_agreement_maxranef_byitem" & t$measure == "criterion" &
  t$contrast == "change_first_to_last" & t$session == "4->6" & t$mini_language == "Mini-Norwegian"
t$ci_high[k] <- -0.01; sdt_tbl <- t
ok(byitem_loss_clause("verb_object_number_agreement", "criterion", "change_first_to_last", "4->6",
                      "Mini-Norwegian") == "",
   "the clause is left out while both terms keep the change credible")
sdt_tbl <- committed
s <- rt_screen_sentence()
ok(has(s, paste0("kept their credibility in all but six (@tbl-sdt-refit-flips). With the screen, three ",
                 "contrasts became credible: the criterion difference for gender agreement at Session ",
                 "3 and the group differences in how far sensitivity to differential object marking ",
                 "changed from Sessions 3 and 4 to Session 6. Three others ceased to be credible: the ",
                 "sensitivity difference for gender agreement at Session 6 and the group differences ",
                 "in how far sensitivity to gender agreement changed from Sessions 2 and 4 to Session 6. ",
                 "In each of the six, the interval that excluded zero did so by no more than 0.11 on ",
                 "the logit scale.")),
   "on the committed fits, the screen sentence counts the six changes and names them")
one <- fl[fl$refit == "Reaction-time screen" & fl$measure == "criterion", ]
one$cred_sc <- TRUE
ok(.rt_flip_naming(one) == paste0("With the screen, one contrast became credible: the criterion ",
                                  "difference for gender agreement at Session 3.") &&
     .rt_flip_naming(one, graded = TRUE) == paste0("It is the criterion difference for gender ",
                                                   "agreement at Session 3, credible only with the screen."),
   "a single change takes the singular, and a single graded result is named in full")
one$cred_sc <- FALSE
ok(.rt_flip_naming(one) == paste0("With the screen, one contrast ceased to be credible: the criterion ",
                                  "difference for gender agreement at Session 3.") &&
     .rt_flip_naming(one, graded = TRUE) == paste0("It is the criterion difference for gender ",
                                                   "agreement at Session 3, credible only without the screen."),
   "a change in one direction only names the screen in full")
two <- fl[fl$refit == "Reaction-time screen" & fl$property == "gender_agreement" &
            fl$contrast == "language_difference", ]
two$cred_sc <- two$measure == "criterion"
ok(.rt_flip_naming(two, graded = TRUE) == paste0(
     "One was credible only with the screen: the criterion difference for gender agreement at ",
     "Session 3. The other was credible only without it: the sensitivity difference for gender ",
     "agreement at Session 6."),
   "one result each way is graded as 'One' and 'The other'")
ok(.flip_property_note("differential_object_marking") == ", for differential object marking" &&
     .flip_property_note(rep("gender_agreement", 2)) == ", both for gender agreement" &&
     .flip_property_note(rep("gender_agreement", 3)) == ", all three for gender agreement" &&
     .flip_property_note(c("differential_object_marking", "verb_object_number_agreement")) ==
       ", neither for gender agreement" &&
     .flip_property_note(rep("differential_object_marking", 3)) == ", none of the three for gender agreement" &&
     .flip_property_note(c("verb_object_number_agreement", "gender_agreement", "gender_agreement")) ==
       ", two of the three for gender agreement and one for verb--object number agreement",
   "the property note covers one contrast, two, all, none and a mixture")
ok(identical(paste(fl$measure, fl$contrast, fl$session)[fl$refit == "Reaction-time screen" &
                                                          fl$property == "gender_agreement"],
             c("criterion language_difference 3", "sensitivity language_difference 6",
               "sensitivity change_first_to_last_language_difference 2->6",
               "sensitivity change_s4_to_s6_language_difference 4->6")) &&
     identical(paste(fl$contrast, fl$session)[fl$refit == "By-item term, with the added slope" &
                                                fl$property == "gender_agreement"],
               c("language_difference 6", "change_first_to_last 2->6", "change_s4_to_s6 4->6")),
   "within a comparison the criterion precedes sensitivity, differences precede changes, and sessions run in order")
ok(identical(tb$group, unname(LES_PROPERTY_LABELS_TABLE[fl$property[rep(1:12, each = 2)]])),
   "each row carries its property's table label")
ok(sens_gender_grade() == ", a difference we grade as suggestive (see *Strength of evidence*)",
   "the Discussion's opening grades the Session 6 sensitivity difference the screen removes")
# Synthetic contrasts for the paths the committed fits do not reach.
syn <- function(contrast, session, measure = "sensitivity", property = "gender_agreement",
                mini_language = "Mini-Norwegian - Mini-English")
  data.frame(property = property, measure = measure, contrast = contrast,
             mini_language = mini_language, session = session, stringsAsFactors = FALSE)
ok(.flip_names(syn("language_difference", "average", "criterion")) ==
     "the criterion difference for gender agreement averaged over sessions" &&
     .flip_names(syn("change_first_to_last_language_difference", "2->6", "criterion")) ==
       "the group difference in how far the criterion for gender agreement changed from Session 2 to Session 6",
   "a difference averaged over sessions and a criterion difference in change are named")
ok(identical(.flip_names(rbind(syn("change_first_to_last", "2->6", mini_language = "Mini-English"),
                               syn("change_first_to_last", "2->6", mini_language = "Mini-Norwegian"))),
             c("the Mini-English group's change in sensitivity to gender agreement from Session 2 to Session 6",
               "the Mini-Norwegian group's change in sensitivity to gender agreement from Session 2 to Session 6")),
   "the two groups' changes are named apart")
ok(.flip_names(rbind(syn("change_first_to_last_language_difference", "2->6"),
                     syn("change_s3_to_s6_language_difference", "3->6"),
                     syn("change_s4_to_s6_language_difference", "4->6"))) ==
     "the group differences in how far sensitivity to gender agreement changed from Sessions 2, 3 and 4 to Session 6" &&
     .flip_names(rbind(syn("change_first_to_last", "2->6", mini_language = "Mini-English"),
                       syn("change_s4_to_s6", "4->6", mini_language = "Mini-English")), short = TRUE) ==
       "the Mini-English group's two changes in sensitivity to gender agreement",
   "three start sessions are merged, and the short form drops the sessions")
ok(.phrase_list(c("a", "b and c", "d")) == "a; b and c; and d" && .phrase_list(c("a", "b", "c")) == "a, b and c",
   "a list of names with an 'and' of their own is joined with semicolons")
ok(identical(vapply(c(1, 9, 10, 12, 13), .num_word, ""), c("one", "nine", "ten", "twelve", "13")),
   "counts are spelled out to twelve")
fs <- syn("language_difference", "average")[c(1, 1), ]; fs$session <- c("average", "2")
fs$refit <- "Reaction-time screen"; fs$med0 <- c(-1, 0.5); fs$lo0 <- c(-2, -0.2); fs$hi0 <- c(-0.1, 1.2)
fs$med1 <- c(-0.9, 0.6); fs$lo1 <- c(-1.9, 0.1); fs$hi1 <- c(0.1, 1.3)
ok(identical(.sdt_refit_table(fs)$body$Sessions, c("Average", "", "2", "")),
   "a difference averaged over sessions is labelled Average in the table")
sdt_tbl <- committed_all
ok(.sdt_refit_empty_text() == paste0("*No signal-detection contrast changed its credibility with the ",
                                     "by-item term, the reaction-time screen or the screen's upper bound alone.*"),
   "an empty table names every family of refits")
sdt_tbl <- committed
# The Monte Carlo clause when the close intervals are not exactly the differences in change.
t <- committed
k <- t$model == "accuracy_gender_agreement" & t$measure == "sensitivity" &
  t$contrast == "change_first_to_last_language_difference" & t$session == "2->6"
t$mcse_high[k] <- 1e-6; t$mcse_low[k] <- 1e-6; sdt_tbl <- t
ok(has(rtscreen_weight_paragraph(), "on the logit scale. Three of them did so by less than two Monte Carlo"),
   "three close intervals that are not all the differences in change are counted")
t$mcse_high[k] <- NA; t$mcse_low[k] <- NA; sdt_tbl <- t
ok(has(rtscreen_weight_paragraph(), "on the logit scale. Three of them did so by less than two Monte Carlo"),
   "a missing Monte Carlo error is not read as close")
# Fewer graded results: the screened fits are edited so that only some contrasts change.
scr_row <- function(t, property, measure, contrast, session)
  t$model == paste0("accuracy_", property, "_rtscreen") & t$measure == measure &
    t$contrast == contrast & t$session == session
set_scr <- function(t, property, measure, contrast, session, lo, hi) {
  k <- scr_row(t, property, measure, contrast, session); t$ci_low[k] <- lo; t$ci_high[k] <- hi; t
}
t <- set_scr(committed, "gender_agreement", "criterion", "language_difference", "3", -1.27, 0.01)
t <- set_scr(t, "gender_agreement", "sensitivity", "language_difference", "6", -3.99, -0.01)
t <- set_scr(t, "gender_agreement", "sensitivity", "change_first_to_last_language_difference", "2->6", -3.31, -0.01)
t <- set_scr(t, "gender_agreement", "sensitivity", "change_s4_to_s6_language_difference", "4->6", -1.10, -0.01)
sdt_tbl <- t
p2 <- rtscreen_weight_paragraph()
ok(has(p2, paste0("grade as suggestive the two results that only one of the two fits supports ",
                  "(@tbl-sdt-refit-flips). Both were credible only with the screen: the two group ",
                  "differences in sensitivity change for differential object marking. Each interval ",
                  "excluded zero")) &&
     has(p2, "on the logit scale. Both did so by less than two Monte Carlo standard errors"),
   "two results that go one way, both close, are 'Both'")
k <- scr_row(committed, "gender_agreement", "sensitivity", "change_first_to_last_language_difference", "2->6")
t3 <- set_scr(t, "gender_agreement", "sensitivity", "change_first_to_last_language_difference", "2->6",
              committed$ci_low[k], committed$ci_high[k]); sdt_tbl <- t3
p3 <- rtscreen_weight_paragraph()
ok(has(p3, paste0("Two were credible only with the screen: the two group differences in sensitivity ",
                  "change for differential object marking. The other was credible only without it: the ",
                  "group difference in sensitivity change for gender agreement.")) &&
     has(p3, "on the logit scale. All three did so by less than two Monte Carlo standard errors"),
   "results that divide are 'Two' and 'The other', and three close intervals are 'All three'")
t1 <- set_scr(t, "differential_object_marking", "sensitivity", "change_s4_to_s6_language_difference", "4->6",
              -0.01, 3.55); sdt_tbl <- t1
ok(has(rtscreen_weight_paragraph(), paste0(
     "grade as suggestive the result that only one of the two fits supports (@tbl-sdt-refit-flips). ",
     "It is the group difference in how far sensitivity to differential object marking changed from ",
     "Session 3 to Session 6, credible only with the screen. Its interval excluded zero, in the fit ",
     "that supports it, by no more than 0.01 on the logit scale. It did so by less than two Monte ",
     "Carlo standard errors of the bound nearest zero, so these runs do not settle which side of zero ",
     "it falls on.")),
   "a single graded result is named in full and takes the singular")
# The opening's grade: every session at which the reported fit has the difference credible.
t <- committed
k4 <- function(model, session = "4") t$model == model & t$measure == "sensitivity" &
  t$contrast == "language_difference" & t$session == session
t$ci_high[k4("accuracy_gender_agreement")] <- -0.01
t$ci_high[k4("accuracy_gender_agreement_rtscreen")] <- -0.01; sdt_tbl <- t
ok(sens_gender_grade() == "", "a difference the screen leaves credible at one of its sessions is not graded")
t$ci_high[k4("accuracy_gender_agreement_rtscreen")] <- 0.1; sdt_tbl <- t
ok(nzchar(sens_gender_grade()), "and is graded when the screen removes it at every such session")
t <- committed
t$ci_high[k4("accuracy_gender_agreement", "average")] <- -0.01
t$ci_high[k4("accuracy_gender_agreement_rtscreen", "average")] <- -0.01; sdt_tbl <- t
ok(nzchar(sens_gender_grade()), "the difference averaged over sessions does not count as a session")
# One by-item change only: the by-item fits copy their base fits except one contrast.
copy_fit <- function(t, from, to, keep = rep(FALSE, nrow(t))) {
  for (p in names(LES_P1_PROPERTIES)) {
    a <- t$model == paste0("accuracy_", p, from); b <- t$model == paste0("accuracy_", p, to) & !keep
    ka <- paste(t$measure, t$contrast, t$mini_language, t$session)[a]
    kb <- paste(t$measure, t$contrast, t$mini_language, t$session)[b]
    for (col in c("median", "ci_low", "ci_high")) t[[col]][b] <- t[[col]][a][match(kb, ka)]
  }
  t
}
t <- copy_fit(committed, "", "_byitem")
vona <- t$model == "accuracy_verb_object_number_agreement_maxranef_byitem" & t$measure == "criterion" &
  t$contrast == "change_first_to_last" & t$session == "4->6" & t$mini_language == "Mini-Norwegian"
t <- copy_fit(t, "_maxranef", "_maxranef_byitem", keep = vona); sdt_tbl <- t
ok(has(byitem_sentence(), paste0("kept their credibility in all but one of the 108 comparisons, for ",
                                 "verb--object number agreement (@tbl-sdt-refit-flips). In that ",
                                 "comparison, the interval")),
   "a single by-item change is counted in the singular and its property named")
t <- committed; t <- t[!(t$model == "accuracy_verb_object_number_agreement_maxranef_byitem"), ]; sdt_tbl <- t
ok(byitem_loss_clause("verb_object_number_agreement", "criterion", "change_first_to_last", "4->6",
                      "Mini-Norwegian") == "",
   "the clause is left out while the refit with both terms is missing")
sdt_tbl <- rbind(reported, screened())
ok(sens_gender_grade() == "", "a difference the screen leaves credible is not graded in the opening")
sdt_tbl <- committed[!grepl("_rtscreen$", committed$model), ]
ok(sens_gender_grade() == "" && .sdt_refit_empty_text() ==
     paste0("*No signal-detection contrast changed its credibility with the by-item term. The refits ",
            "with the reaction-time screen and the screen's upper bound alone are pending.*"),
   "with the screened refits missing, the opening is not graded and the empty table says what is pending")
sdt_tbl <- committed[!grepl("_byitem$", committed$model), ]
fl2 <- .sdt_refit_flips()
ok(nrow(fl2) == 6L && all(fl2$refit == "Reaction-time screen") && has(byitem_sentence(), "pending"),
   "without the by-item refits the table holds the screen's changes and the by-item sentence waits")
sdt_tbl <- committed[!grepl("_rtscreen$", committed$model), ]
fl2 <- .sdt_refit_flips()
ok(nrow(fl2) == 6L && !any(fl2$refit == "Reaction-time screen") && has(rt_screen_sentence(), "pending"),
   "without the screened refits the table holds the by-item changes and the screen sentence waits")
sdt_tbl <- committed[!grepl("_byitem$|_rtscreen$", committed$model), ]
ok(is.null(.sdt_refit_flips()), "with neither family of refits the table waits")
t <- committed
t$ci_low[which(t$model == "accuracy_gender_agreement_rtscreen" & t$contrast != "value")[1]] <- NA
sdt_tbl <- t
ok(is.character(rt_screen_sentence()) && nrow(.sdt_refit_flips()) <= 12L,
   "a missing bound neither stops the sentence nor adds an empty row to the table")
sdt_tbl <- committed

# --- The Method's account of the legacy screen --------------------------------------
bands <- expand.grid(grammatical_property = names(LES_P1_PROPERTIES)[1],
                     mini_language = c("Mini-English", "Mini-Norwegian"), session = 2,
                     grammaticality = "Grammatical", band = c("fast", "kept", "slow"),
                     stringsAsFactors = FALSE)
bands$n_trials <- c(500, 300, 3000, 3000, 500, 300)
bands$n_correct <- round(bands$n_trials * c(.9, .9, .8, .8, .7, .7))
.rt_bands <- bands
.rt_tbl$n_kept <- sum(bands$n_trials); .rt_tbl_sc$n_kept <- 6000
s <- rt_legacy_sentence()
ok(has(s, "200 ms or less or of 4,000 ms or more") && has(s, "a further 1,600 trials") &&
     has(s, "90.0% correct") && has(s, "70.0%") && has(s, "80.0% for the judgements"),
   "the Method gives the bounds, the trials the screen removes and each band's accuracy")
ok(has(s, "25.0% of the Mini-English group's") && has(s, "16.7% of the Mini-Norwegian") &&
     has(s, "(12.5% against 8.3%)"),
   "the Method gives the two groups' shares and their fast responses")
.rt_tbl_sc$n_kept <- 5999
ok(has(rt_legacy_sentence(), "[Check:"), "bands that do not add up to the extractions are flagged")
# More of the Mini-Norwegian group's fast responses, with the counts still adding up.
.rt_bands$n_trials[.rt_bands$mini_language == "Mini-Norwegian" & .rt_bands$band == "fast"] <- 600
.rt_bands$n_trials[.rt_bands$mini_language == "Mini-Norwegian" & .rt_bands$band == "kept"] <- 2900
.rt_tbl$n_kept <- sum(.rt_bands$n_trials)
.rt_tbl_sc$n_kept <- sum(.rt_bands$n_trials[.rt_bands$band == "kept"])
s <- rt_legacy_sentence()
ok(has(s, "[Check:") && has(s, "group imbalance"), "a fast-response imbalance the other way is flagged")

# --- The refit on the judgements below the screen's upper bound alone ---------------------
.rt_tbl <- utils::read.csv(here::here("paper_1_transfer", "results", "_accuracy_rt_screen.csv"),
                           stringsAsFactors = FALSE)
sdt_tbl <- committed
ok(has(rt_slow_sentence(), "pending") && has(rtslow_weight_paragraph(), "pending") &&
     .slow_ms() == "4,000",
   "without the slow-bound refits the sentence and the paragraph wait, naming the configured bound")
sdt_tbl <- committed_all
ok(has(rt_slow_sentence(), "pending"), "the sentence waits for the extraction's record as well")
.rt_tbl_slow <- utils::read.csv(here::here("paper_1_transfer", "results", "_accuracy_rt_screen_rtslow.csv"),
                                stringsAsFactors = FALSE)
s <- rt_slow_sentence()
ok(has(s, sprintf("On the %s judgements below 4,000 ms (%s fewer), the %d signal-detection contrasts",
                  format(.rt_tbl_slow$n_kept, big.mark = ","),
                  format(.rt_tbl$n_kept - .rt_tbl_slow$n_kept, big.mark = ","), n_contrasts)),
   "the sentence gives the sample below the bound and what the bound removes")
# The contrasts the bound decides, recomputed from the committed table without the
# manuscript's code.
slow_expect <- do.call(rbind, lapply(names(LES_P1_PROPERTIES), function(p) {
  a <- committed_all[committed_all$model == paste0("accuracy_", p) & committed_all$contrast != "value", ]
  b <- committed_all[committed_all$model == paste0("accuracy_", p, "_rtslow") & committed_all$contrast != "value", ]
  x <- merge(a, b, by = key)
  x[cred(x$ci_low.x, x$ci_high.x) != cred(x$ci_low.y, x$ci_high.y), c(key, "ci_low.y", "ci_high.y"), drop = FALSE]
}))
ok(nrow(slow_expect) == 4L &&
     has(s, paste0("kept their credibility in all but four (@tbl-sdt-refit-flips). Without the slow ",
                   "judgements, one contrast became credible: the criterion difference for gender ",
                   "agreement at Session 3. Three others ceased to be credible: the sensitivity difference ",
                   "for gender agreement at Session 6 and the group differences in how far sensitivity to ",
                   "gender agreement changed from Sessions 2 and 4 to Session 6.")),
   "the sentence counts the four changes, cites the table and names each by its direction")
p <- rtslow_weight_paragraph()
ok(!has(p, "[Check:") &&
     has(p, paste0("On this ground, four results are graded as suggestive (@tbl-sdt-refit-flips). One was credible ",
                   "only without the slow judgements: the criterion difference for gender agreement at ",
                   "Session 3. The other three were credible only with them: the sensitivity difference ",
                   "for gender agreement at Session 6 and the two group differences in sensitivity change ",
                   "for gender agreement. Each interval excluded zero, in the fit that supports it, by no ",
                   "more than")) &&
     has(p, "The gender-agreement sensitivity differences run against a Mini-Norwegian advantage") &&
     has(p, "the criterion difference whose credibility this refit decides has the Mini-Norwegian group as the more liberal"),
   "the paragraph names the four results by the fit that supports them and reads their direction")
ok(!has(p, "95% CrI"), "and leaves their estimates to the table")
fl <- .sdt_refit_flips()
sl_rows <- fl[fl$refit == "The screen's upper bound alone (4,000 ms)", ]
ok(nrow(fl) == 16L && nrow(sl_rows) == 4L &&
     setequal(paste(sl_rows$measure, sl_rows$contrast, sl_rows$session),
              paste(slow_expect$measure, slow_expect$contrast, slow_expect$session)),
   "the appendix table adds the four contrasts the bound decides as a fourth comparison")
ok(sens_difference_concession() == paste0(
     "which was credible only at Session 6, and not in four of the seven refits (with the ",
     "reaction-time screen, with that screen's upper bound alone, with the diversity covariate and ",
     "with both the added slope and the by-item term)"),
   "the concession counts the bound among the refits in which the Session 6 difference is not credible")
sdt_tbl <- committed_all[!grepl("_rtscreen$", committed_all$model), ]
ok(nzchar(sens_gender_grade()), "the bound alone grades the Session 6 sensitivity difference in the opening")
sdt_tbl <- committed_all[!grepl("_byitem$|_rtscreen$", committed_all$model), ]
ok(nrow(.sdt_refit_flips()) == 4L, "with the bound's refits alone the table holds its four changes")
t <- committed_all
k <- t$model == "accuracy_gender_agreement_rtslow" & t$measure == "sensitivity" &
  t$contrast == "language_difference" & t$session == "2"
t$median[k] <- 0.9; t$ci_low[k] <- 0.1; t$ci_high[k] <- 1.8; sdt_tbl <- t
ok(has(rtslow_weight_paragraph(), "[Check:"),
   "a credible Mini-Norwegian sensitivity advantage below the bound is flagged")
sdt_tbl <- rbind(committed, transform(committed[committed$model %in% ids, ], model = paste0(model, "_rtslow")))
ok(has(rtslow_weight_paragraph(), "It changed the credibility of none of the") &&
     has(rt_slow_sentence(), "all kept their credibility."),
   "a bound that changes nothing grades nothing")
sdt_tbl <- committed_all[!grepl("_byitem$|_rtscreen$|_rtslow$", committed_all$model), ]
ok(is.null(.sdt_refit_flips()), "with no family of refits the table waits")
# A gender-agreement change within one group that a refit decides, with negative medians in
# both fits, is not read as a direction between the groups: both weight paragraphs mark it.
within_flip <- function(tag) {
  t <- committed_all
  base <- t$measure == "sensitivity" & t$contrast == "change_s4_to_s6" &
    t$mini_language == "Mini-English" & t$session == "4->6"
  k0 <- base & t$model == "accuracy_gender_agreement"
  k1 <- base & t$model == paste0("accuracy_gender_agreement", tag)
  t$median[k0] <- -0.3; t$ci_low[k0] <- -0.8; t$ci_high[k0] <- 0.2
  t$median[k1] <- -0.5; t$ci_low[k1] <- -0.9; t$ci_high[k1] <- -0.1
  t
}
sdt_tbl <- committed_all
ok(!has(rtscreen_weight_paragraph(), "[Check:") && !has(rtslow_weight_paragraph(), "[Check:"),
   "on the committed contrasts neither weight paragraph is marked")
sdt_tbl <- within_flip("_rtscreen")
ok(has(rtscreen_weight_paragraph(), "[Check:"),
   "a within-group change the screen decides is marked in its weight paragraph")
sdt_tbl <- within_flip("_rtslow")
ok(has(rtslow_weight_paragraph(), "a change within one group"),
   "a within-group change the slow bound decides is marked in its weight paragraph")
sdt_tbl <- committed_all
sdt_tbl <- committed[!grepl("_byitem$", committed$model), ]
ok(.sdt_refit_empty_text() == paste0("*No signal-detection contrast changed its credibility with the ",
                                     "reaction-time screen. The refits with the by-item term and the ",
                                     "screen's upper bound alone are pending.*"),
   "the empty table lists every family still pending")

# --- change46_refits() ------------------------------------------------------------
all_refits <- paste0("under weak priors, with the added slope, with the by-item term, with both, ",
                     "with the reaction-time screen or with that screen's upper bound alone")
sdt_tbl <- committed_all
ok(identical(change46_refits(), all_refits),
   "the Discussion lists every refit that loses the Session 4 to 6 difference, the slow bound included")
k46 <- function(tbl, id) tbl$model == id & tbl$measure == "sensitivity" &
  tbl$contrast == "change_s4_to_s6_language_difference" & tbl$session == "4->6"
x <- committed_all; x$ci_high[k46(x, "accuracy_gender_agreement_byitem")] <- -0.01
sdt_tbl <- x
ok(identical(change46_refits(), paste0("under weak priors, with the added slope, with both the added ",
                                       "slope and the by-item term, with the reaction-time screen or ",
                                       "with that screen's upper bound alone")),
   "a refit that keeps the difference is left out, and 'with both' is spelt out without its parts")
x <- committed_all; x$ci_high[k46(x, "accuracy_gender_agreement")] <- 0.01
sdt_tbl <- x
ok(has(change46_refits(), "[Check:") && has(change46_refits(), "not credible in the reported fit"),
   "a difference no longer credible in the reported fit is marked")
x <- committed_all
for (id in paste0("accuracy_gender_agreement", names(.SDT_REFIT_LABELS))) x$ci_high[k46(x, id)] <- -0.01
sdt_tbl <- x
ok(has(change46_refits(), "credible in every refit"), "a difference that every refit keeps is marked")
sdt_tbl <- NULL
ok(identical(change46_refits(), all_refits), "without the contrasts the typed list prints")

cat("\nAll reaction-time-screen prose checks passed.\n")
