#!/bin/bash
# =============================================================================
# 00i_ica_channels.slurm  --  census of the channels each recording's ICA decomposed (HTC)
# -----------------------------------------------------------------------------
# Runs paper_1_transfer/scripts/eeg_reconstruction/checks/ica_channels.py (ISSUES.md R1-14),
# after its checks on synthetic histories. For every participant-session with trial-by-trial
# exports in Sessions 2, 3, 4 and 6, it reads the Analyzer history that each export header
# names and writes one row: the channels the Ocular Correction ICA decomposed, and the
# channels interpolated before it. The appendix on EEG processing prints its counts from that
# record.
#
# Reads only the export headers (.vhdr, in $LES_DATA_ROOT/raw data/EEG/Session <s>/Export)
# and the history files (.ehst2, in .../History), never an EEG sample or a marker file. Uses
# the Python environment of _shared/hpc/py_env.sh, which 00e_submit_reprocessing.sh built. Writes
# $LES_STORE/paper_1_transfer/results/_ica_channels.csv and nothing else. Pull it with
#   LES_PULL_APPLY=1 bash _shared/hpc/pull_results.sh paper_1_transfer _ica_channels.csv
# Submit from the project root (standard QoS only -- never --qos=priority):
#   sbatch --clusters=htc --account=educ-intract paper_1_transfer/hpc/00i_ica_channels.slurm
#
# Resources: one process reads about 210 history files in turn, each loaded whole and
# released after its recording, so memory stays well under 1 GB. Expect a few minutes.
# =============================================================================
#SBATCH --job-name=p1_ica_channels
#SBATCH --partition=short
#SBATCH --ntasks=1
#SBATCH --cpus-per-task=1
#SBATCH --mem=4G
#SBATCH --time=00:30:00
#SBATCH -o paper_1_transfer/hpc/logs/00i_ica_channels_%j.out

source _shared/hpc/arc_env.sh
source _shared/hpc/py_env.sh
set -o errexit
set -o nounset
mkdir -p paper_1_transfer/hpc/logs

cd paper_1_transfer/scripts/eeg_reconstruction
python -B checks/test_ica_channels.py
python -B checks/ica_channels.py
echo "00i finished $(date)"
