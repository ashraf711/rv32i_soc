#!/usr/bin/env bash
# =====================================================================
# dc_sweep.sh -- clock-period sweep to find the achievable clock.
# Usage: SAED90_DB=... syn/scripts/dc_sweep.sh <DESIGN> "10 8 6 5 4.5 4"
# Each period is synthesized in syn/work/<DESIGN>_<period>/; the summary
# table goes to syn/work/sweep_<DESIGN>.txt. The smallest period with
# met=yes is the achievable clock under the stated memory budgets.
# =====================================================================
set -u
DESIGN=${1:?design}
PERIODS=${2:-"10 8 6 5 4"}
ROOT=$(cd "$(dirname "$0")/../.." && pwd)
OUT=$ROOT/syn/work/sweep_${DESIGN}.txt
mkdir -p "$ROOT/syn/work"
: > "$OUT"
for p in $PERIODS; do
  d=$ROOT/syn/work/${DESIGN}_${p}
  mkdir -p "$d"
  ( cd "$d" && DESIGN=$DESIGN CLK_NS=$p dc_shell -f "$ROOT/syn/scripts/dc_synth.tcl" > dc_shell.log 2>&1 )
  if [ -f "$d/summary.txt" ]; then cat "$d/summary.txt" | tee -a "$OUT"
  else echo "design=$DESIGN clk_ns=$p FAILED (see $d/dc_shell.log)" | tee -a "$OUT"; fi
done
echo "table: $OUT"
