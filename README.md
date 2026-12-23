# The Neurocognition of Longitudinal L3 Morphosyntactic Transfer

Research compendium for a Bayesian single-trial ERP study of third-language morphosyntactic
transfer. Norwegian–English bilinguals learned Mini-English or Mini-Norwegian over four EEG
sessions, from the first post-training session to a post-consolidation retention test, and
three grammatical
properties were tracked throughout: subject–verb gender agreement, differential object
marking, and verb–object number agreement.

The rendered manuscript is [`paper_1_transfer/paper_1_morphosyntax.pdf`](paper_1_transfer/paper_1_morphosyntax.pdf).
The study was preregistered at <https://osf.io/tjr54>.

**You can reproduce every number, table and figure in the Results from this repository
alone.** The machine-written summary tables the manuscript reads are committed under
`paper_1_transfer/results/`, and every statistic in the Results is computed at render time
from those files. A few values in the Method and the appendices describe checks made on the
raw recordings (the correlation of a trial's cluster rows and the narrowing of intervals it
caused, the Session 2 re-reference, the reconstruction of the misfiltered exports and the
recovered Session 2 record). They are typed into the manuscript. The filter settings and
error of the reconstruction and the event counts of the recovered Session 2 record are also
held in `paper_1_transfer/eeg_overlay_provenance.csv` and
`eeg_overlay_recovery_provenance.csv`, and a render-time guard, `p1_typed_guard()`, prints a
marker in the manuscript if the text and those files disagree. No committed table holds the
others. Re-fitting the models from raw EEG is a separate, much heavier job that needs a
cluster and the raw recordings (see *Re-fitting the models* below).

## Layout

| Path | What it holds |
|---|---|
| `paper_1_transfer/` | The paper. `scripts/` (numbered, run in order), `hpc/` (SLURM jobs), `results/` (the tables the manuscript reads), `figures/`, the `.qmd` and its `references.bib`. Each subfolder has its own readme. |
| `_shared/` | Code shared with the companion paper: path resolution, brms settings and priors, convergence diagnostics, the read-only contract over the data, the provenance record, the participant-flow figure. |
| `HPC_RUNBOOK.md` | Cluster layout, job submission, pulling results back, and the failure modes worth knowing about. |
| `renv.lock` | The R packages of the **fitting** environment, pinned at the versions the cluster library held. |

## Where the data are, and what is not

The raw electroencephalographic recordings are far too large for a git repository and are
deposited on OSF at <https://osf.io/tq7vy>. Nothing in this repository writes to them: the
read-only contract is enforced at run time by `les_assert_readonly_data()` in
`_shared/R/03_data_manifest.R`, which stops any script whose write path resolves inside a
data directory.

**This repository holds no raw data from participants.** It has no `data/` directory: the
raw recordings, the raw task exports and the session logbook are deposited on OSF, at the
address above. Some of the derived tables published here have one row or more per
participant, identified by the study's lab ID alone. Every table is screened for fields that
would reconstruct session timing, and the tables report elapsed durations instead of clock
times.

What *is* here is everything derived from those recordings that the paper depends on. The
pooled posterior summaries, the retention contrasts, the convergence diagnostics, the
sample-flow counts, the grand-average waveforms and the decoding time-courses all sit in
`paper_1_transfer/results/`, with `paper_1_transfer/results/README.md` explaining what
writes each one and what reads it.

## Reproducing the manuscript

You need [Quarto](https://quarto.org) and R. The apaquarto extension is vendored under
`paper_1_transfer/_extensions/`, so it needs no separate install. Its local changes are
marked in the Lua filters. Its reference document also sets the Compact style, which
pandoc gives table cells and tight lists, at 10 pt, so that Word tables match the PDF.
Re-apply these changes after updating the extension.

```bash
quarto render paper_1_transfer/paper_1_morphosyntax.qmd --to apaquarto-pdf
```

Two things are worth knowing before the first run.

**Do not run `renv::restore()` to render.** `renv.lock` pins the Linux cluster environment
in which the models were fitted (R 4.5.1, brms 2.23.0, cmdstanr 0.9.0). Rendering happens
in a different environment by design and needs far less: `rmarkdown`, `knitr`, `here`,
`dplyr`, `ggplot2`, `patchwork`, `readr`, `scales` and `tidyselect`, with `mgcv` for the
scalp maps and `brms` for the table of priors. `paper_1_transfer/README.md` lists the
versions behind the committed PDF. The project `.Rprofile` activates renv only when both
`renv/activate.R` and a populated `renv/library/` are present, so a fresh clone stays on
the system library and renders without any of this getting in the way.

**PDF output needs a few LaTeX packages** beyond a bare TinyTeX: `koma-script`,
`footnotehyper`, `fontawesome5` and `pdfcol`. The engine is lualatex. `--to apaquarto-html`
needs none of them and is the quicker way to check a change.

One package is optional. `depictr` (on CRAN, `install.packages("depictr")`) supplies the
figure theme and the colourblind-safe Okabe–Ito palette. Without it every figure still
renders, falling back to `theme_minimal()` and hand-coded colours.

## Re-fitting the models

The fits are cluster work, not desktop work: eighteen ERP cells, three accuracy models,
their prior-sensitivity refits, and a permutation decoding analysis. `HPC_RUNBOOK.md` gives
the layout and `paper_1_transfer/hpc/README.md` the per-stage submission recipes. The order
is set out in `paper_1_transfer/README.md`, and `paper_1_transfer/scripts/README.md` covers
the conventions.

Every fitting run records its own environment. `paper_1_transfer/results/_provenance.csv`,
written by `_shared/R/04_provenance.R` at the moment the models are fitted, holds the R,
brms, cmdstanr, rstan, StanHeaders, posterior, loo, projpred, bayesplot and CmdStan versions
that run actually loaded, together with the seeds. Where any other account of the
environment disagrees with that file, the file is right. CmdStan, the GCC toolchain and the
`CXXFLAGS_OPTIM = -O1` pin are not R packages, so no lockfile can carry them. They are set
in `_shared/hpc/arc_env.sh` and explained in the runbook.

## Audit trail

`ISSUES.md` is the audit log of the code and the manuscript: every finding of the
pre-submission audits, with its severity, its fix and its status, including the
decisions taken after results were seen. The identifiers that code comments cite (for
example `ISSUES.md G06-03`) resolve there. `CHANGELOG.md` records every change that could
alter what the compendium produces. Both files cover the two companion papers, and they
mention material that is not public: the project's private archive and its `data/`
directory, and an internal handover note, `AUTHOR_TASKS.txt`.

## The companion paper

A second paper draws on the same cohort, asking which baseline cognitive and resting-state
EEG measures predict the learning trajectory. It has its own compendium at
<https://github.com/pablobernabeu/LESS-cognitive-predictors> and shares the `_shared/` code
and the cohort definition, but no result. Each paper is self-contained.

## Licence

CC BY 4.0. See [`Licence.md`](Licence.md).
