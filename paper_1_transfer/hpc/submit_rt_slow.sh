#!/bin/bash
# =============================================================================
# submit_rt_slow.sh  --  the slow-bound sensitivity fits of both papers (HTC)
# -----------------------------------------------------------------------------
# On 27 October 2026 the senior author judged the legacy screen's upper bound (4000 ms)
# defensible on its own. Both papers keep every judgement in their reported analyses, and
# this script adds a second sensitivity analysis, on the judgements below 4000 ms
# (LES_P1_ACC_RT_SLOW=1, tag _rtslow). Its role was fixed before any of its fits ran: it is
# graded like the legacy screen (_rtscreen). Run it on the login node from the code root:
#
#   bash paper_1_transfer/hpc/submit_rt_slow.sh                  # dry run: prints everything
#   LES_SUBMIT=1 LES_CODE_COMMIT=<deployed commit> \
#     bash paper_1_transfer/hpc/submit_rt_slow.sh                # submit
#
# WHAT IT SUBMITS (HTC, standard QoS, alternating educ-lift and educ-intract)
#   Paper 1
#     02  accuracy below 4000 ms (accuracy_<property>_rtslow.rds and _rtslow side files)
#     04  the three accuracy models on those data (one array of three), after 02
#     05  summaries and contrasts, after 04
#   Paper 2
#     02  learning trajectory below 4000 ms (learning_trajectory_rtslow.rds)
#     04  Part A raw pooled and gender-agreement models on it, after 02, with the
#         provenance guard, so results/_provenance.csv keeps describing the reported run
#     06  summaries, after 04
# It supersedes nothing, so nothing is archived. Every file it writes carries the _rtslow
# tag, and the reported data, fits and logs keep their names. Steps 05 and 06 rebuild the
# pooled tables from every current fit, which adds the _rtslow rows to them.
#
# TIME LIMITS cover the runtimes of 21-22 October 2026 with a margin. Paper 1's 02 took
# under 6 minutes and each 04 task 9 to 25; Paper 2's raw pooled-and-gender fit 1 h 53 min.
# =============================================================================
set -o errexit
set -o nounset
cd "${LES_CODE_ROOT:-$HOME/new_LESS}"
source _shared/hpc/arc_env.sh >/dev/null

SUBMIT="${LES_SUBMIT:-0}"
H1=paper_1_transfer/hpc
H2=paper_2_plasticity/hpc

# The jobs export the submitting shell's environment, so a variant switch left set would
# reach every stage. The slow-bound switch is set below on the jobs it belongs to.
unset LES_P1_ACC_RT_SCREEN LES_P1_ACC_RT_SLOW LES_P1_ACC_NO_RT_SCREEN LES_P1_ACC_DIVERSITY \
      LES_P1_ACC_MAXRANEF LES_P1_ACC_ITEM LES_PRIOR_SET LES_PRIOR_PREDICTIVE \
      LES_P1_EXCLUDE_REPROCESSED LES_P1_ITEM_SLOPE LES_P2_STROOP_NO_SCREEN \
      LES_P2_STROOP_KEEP_PRACTICE LES_P2_SDT LES_P2_IAF_RESOLVED LES_P2_SIGN_ALIGNED \
      LES_PROVENANCE_SKIP LES_P2_DERIVED_CONTRASTS

# --- Preconditions -------------------------------------------------------------
if squeue --clusters=htc,arc -u "$USER" -h -o '%j' | grep -q '^p[12]_'; then
  echo "[rt-slow] FATAL: a Paper 1 or Paper 2 job is live; this chain must start from a quiet queue" >&2
  exit 1
fi
grep -q 'les_p1_acc_rt_slow <- function' paper_1_transfer/scripts/_config.R &&
  grep -q '_rtslow' paper_1_transfer/scripts/05_posterior_summaries_and_contrasts.R &&
  grep -q '_rtslow' paper_1_transfer/hpc/04_fit_accuracy.slurm &&
  grep -q 'les_p2_trajectory_rds' paper_2_plasticity/scripts/04_fit_brms_predictors.R &&
  grep -q '_rtslow' paper_2_plasticity/scripts/06_summaries.R &&
  grep -q 'LES_P1_ACC_RT_SLOW' paper_2_plasticity/hpc/02_extract_trajectory.slurm || {
  echo "[rt-slow] FATAL: the deployed code predates the slow-bound switch (27 October); deploy first" >&2; exit 1; }

# --- Submission helpers --------------------------------------------------------
: "${LES_CODE_COMMIT:=unknown}"
mkdir -p "${H1}/logs" "${H2}/logs"
EV="ALL,LES_CODE_COMMIT=${LES_CODE_COMMIT}"
SL="${EV},LES_P1_ACC_RT_SLOW=1"
COUNT=$(mktemp); trap 'rm -f "$COUNT"' EXIT
sub() {   # sub <name> <sbatch args...>; echoes the job id (or a named placeholder in a dry run)
  local name="$1"; shift
  echo >> "$COUNT"
  if [ "$SUBMIT" = "1" ]; then
    local id; id=$(sbatch --parsable --clusters=htc "$@" | cut -d';' -f1)
    [[ "$id" =~ ^[0-9]+$ ]] || { echo "[rt-slow] FATAL: sbatch gave '${id}' for ${name}" >&2; exit 1; }
    echo "[rt-slow] ${name}: ${id}" >&2; echo "$id"
  else
    echo "[rt-slow] ${name}: sbatch --clusters=htc $*" >&2; echo "<${name// /_}>"
  fi
}
L=--account=educ-lift
I=--account=educ-intract

# --- Paper 1 -----------------------------------------------------------------------
X1=$(sub "P1 02 accuracy, slow bound" $L --export="$SL" --time=00:30:00 "${H1}/02_extract_accuracy.slurm")
F1=$(sub "P1 04 slow bound" $I --export="$SL" --dependency="afterok:${X1}" --time=03:00:00 \
         "${H1}/04_fit_accuracy.slurm")
sub "P1 05 summaries" $L --export="$EV" --dependency="afterok:${F1}" --time=02:00:00 \
    "${H1}/05_summaries.slurm" >/dev/null

# --- Paper 2 -----------------------------------------------------------------------
X2=$(sub "P2 02 trajectory, slow bound" $I --export="$SL" --time=00:30:00 \
         "${H2}/02_extract_trajectory.slurm")
F2=$(sub "P2 04 Part A raw, slow bound" $L --export="${SL},LES_PROVENANCE_SKIP=1" \
         --dependency="afterok:${X2}" --time=06:00:00 "${H2}/04_fit_predictors.slurm")
sub "P2 06 summaries" $I --export="$EV" --dependency="afterok:${F2}" --time=02:00:00 \
    "${H2}/06_summaries.slurm" >/dev/null

echo "[rt-slow] $(wc -l < "$COUNT") submissions$([ "$SUBMIT" = "1" ] || echo ' (dry run: nothing submitted)')"
