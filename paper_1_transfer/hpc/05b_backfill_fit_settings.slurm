#!/bin/bash
# =============================================================================
# 05b_backfill_fit_settings.slurm  --  record the ERP fits' sampler settings (HTC)
# -----------------------------------------------------------------------------
# Reads each cached ERP fit whose row of results/_pooled_fit_metadata.csv lacks the sampler
# settings, and fills only those empty cells (and the same fields of the fit's
# _fitmeta.rds) from the fitted object. It fits nothing and changes no other cell, row or
# file. See the header of scripts/05b_backfill_fit_settings.R. Reads the cached ERP model
# fits only, and no participant-level data.
#
# Resources. The fits are read one at a time and dropped before the next. Each holds 4 x
# 8,000 draws (one weak-prior fit 4 x 16,000) of roughly 900 to 1,200 parameters, mostly
# the by-participant and by-item effects of up to 62 participants and 288 items, so it
# takes about 0.2 to 0.5 GB in memory. 05_summaries.slurm, which loads every one of these
# fits in turn and computes contrasts from their draws, is given 2 x 12 GB and 4 hours.
# Reading the 114 fits without computing anything should take well under an hour, so
# 8 GB and 2 hours leave a wide margin.
#
# Submit from the code root, while no Paper 1 fitting or summary job is running:
#   sbatch --clusters=htc --account=educ-intract paper_1_transfer/hpc/05b_backfill_fit_settings.slurm
# then, on the rendering box:
#   LES_PULL_APPLY=1 bash _shared/hpc/pull_results.sh paper_1_transfer _pooled_fit_metadata.csv
# =============================================================================
#SBATCH --job-name=p1_backfill_settings
#SBATCH --partition=short
#SBATCH --ntasks=1
#SBATCH --cpus-per-task=1
#SBATCH --mem=8G
#SBATCH --time=02:00:00
#SBATCH -o paper_1_transfer/hpc/logs/05b_backfill_fit_settings.out

source _shared/hpc/arc_env.sh
set -o errexit
set -o nounset
mkdir -p paper_1_transfer/hpc/logs

Rscript "paper_1_transfer/scripts/05b_backfill_fit_settings.R" \
    > "paper_1_transfer/hpc/logs/05b_backfill_fit_settings.Rout" 2>&1

echo "Sampler settings backfill finished at $(date)"
