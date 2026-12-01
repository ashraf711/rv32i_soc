#!/usr/bin/env bash
# =====================================================================
# run_all.sh -- complete verification run: lint (if Verilator is
# installed), unit tests, program tests with ISS trace comparison, and a
# random-program regression. Writes reports/summary_<sim>.txt.
# Usage: SIM=vcs|iverilog [NRAND=20] [SEED=1] scripts/run_all.sh
# =====================================================================
set -u
SIM=${SIM:-vcs}
NRAND=${NRAND:-20}
SEED=${SEED:-1}
cd "$(dirname "$0")/.."
OUT=reports/summary_${SIM}.txt
mkdir -p reports
st=0
{
  echo "================================================================"
  echo " RV32I SoC full regression   sim=${SIM}   $(date -Iseconds)"
  echo "================================================================"
} | tee "$OUT"

if command -v verilator > /dev/null; then
  echo "--- lint (Verilator -Wall)" | tee -a "$OUT"
  if make --no-print-directory lint > reports/lint.log 2>&1; then
    echo "PASS  lint: $(grep -c 'lint clean' reports/lint.log) modules clean" | tee -a "$OUT"
  else echo "FAIL  lint (reports/lint.log)" | tee -a "$OUT"; st=1; fi
else
  echo "--- lint skipped (verilator not installed)" | tee -a "$OUT"
fi

echo "--- unit tests" | tee -a "$OUT"
make --no-print-directory unit SIM="$SIM" SEED="$SEED" 2>&1 | grep -E "^(PASS|FAIL)|ALL|FAILED" | tee -a "$OUT"
[ "${PIPESTATUS[0]}" -eq 0 ] || st=1

echo "--- programs (tests/programs.txt)" | tee -a "$OUT"
SIM=$SIM scripts/run_programs.sh tests/programs.txt 2>&1 | grep -E "^(PASS|FAIL)|ALL|FAILED" | tee -a "$OUT"
[ "${PIPESTATUS[0]}" -eq 0 ] || st=1

echo "--- random programs (${NRAND}, first seed ${SEED})" | tee -a "$OUT"
SIM=$SIM scripts/run_random.sh "$NRAND" "$SEED" 2>&1 | grep -E "^(PASS|FAIL)|ALL|FAILED" | tee -a "$OUT"
[ "${PIPESTATUS[0]}" -eq 0 ] || st=1

echo "--- coverage of random + program traces" | tee -a "$OUT"
python3 scripts/trace_coverage.py reports/sim/programs/*.rtl.trace 2>&1 | tail -3 | tee -a "$OUT"

if [ $st -eq 0 ]; then echo "OVERALL: PASS" | tee -a "$OUT"; else echo "OVERALL: FAIL" | tee -a "$OUT"; fi
exit $st
