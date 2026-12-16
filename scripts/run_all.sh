#!/usr/bin/env bash
# Run the whole pipeline in order. Set SKIP_IMPORT=1 to reuse results/cache/primary-raw.rds.
set -euo pipefail
cd "$(dirname "$0")/.."
export MEM_MAX="${MEM_MAX:-8G}"
run() { echo "== $(date +%T) $*"; scripts/run_capped.sh "$@"; }
[ -n "${SKIP_IMPORT:-}" ] || run scripts/01_import.R primary
run scripts/02_curate.R
run scripts/03_thesaurus.R primary-curated
run scripts/03b_import_openrefine.R
run scripts/04_conceptual.R primary-curated
run scripts/04_conceptual.R primary-edge
run scripts/04b_factorial.R
run scripts/05_intellectual.R primary-curated
run scripts/05b_cocitation_matrix.R
run scripts/05_intellectual.R primary-edge
run scripts/06_social.R primary-curated
python3 -I scripts/07_openalex_check.py
run scripts/09_reading_list.R   # before 08: it labels the coupling clusters
run scripts/08_figures.R
echo "== $(date +%T) done"
