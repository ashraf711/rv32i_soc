#!/usr/bin/env bash
# dc_sweep.sh -- clock-period sweep (make sweep): syn/scripts/dc_sweep.sh <DESIGN> "12 10 8 7 6"
# Table in reports/impl/sweep_<DESIGN>.txt; results hold only under the stated memory budgets.
set -u
DESIGN=${1:?design}
PERIODS=${2:-"12 10 8 7 6"}
ROOT=$(cd "$(dirname "$0")/../.." && pwd)
OUT=$ROOT/reports/impl/sweep_${DESIGN}.txt
mkdir -p "$ROOT/reports/impl"
echo "# clock sweep for $DESIGN  $(date -Iseconds)" > "$OUT"
for p in $PERIODS; do
  d=$ROOT/build/dc-syn/${DESIGN}_${p}
  mkdir -p "$d"
  ( cd "$d" && PROJ_ROOT=$ROOT DESIGN=$DESIGN CLK_NS=$p dc_shell -f "$ROOT/syn/scripts/run-dc.tcl" > dc.log 2>&1 )
  if [ -f "$d/summary.txt" ]; then cat "$d/summary.txt" | tee -a "$OUT"
  else echo "stage=syn design=$DESIGN clk_ns=$p FAILED (see $d/dc.log)" | tee -a "$OUT"; fi
done
echo "table: $OUT"
