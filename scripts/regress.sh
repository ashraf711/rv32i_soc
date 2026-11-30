#!/usr/bin/env bash
# =====================================================================
# regress.sh -- run each testbench and summarize PASS/FAIL.
# Usage: SIM=vcs|iverilog SEED=<n> scripts/regress.sh tb_a tb_b ...
# A test passes only if its log contains exactly one "TEST PASSED" line
# and no "TEST FAILED" / "ERROR" / "Error" lines.
# Exit status is nonzero if any test fails.
# =====================================================================
set -u
SIM=${SIM:-vcs}
SEED=${SEED:-1}
cd "$(dirname "$0")/.."
mkdir -p reports/sim
SUMMARY=reports/sim/summary_${SIM}.txt
: > "$SUMMARY"
fail=0

{
  echo "Regression  sim=${SIM}  seed=${SEED}  date=$(date -Iseconds)"
  echo "host=$(hostname)  $( [ "$SIM" = vcs ] && vcs -ID 2>/dev/null | head -1 || iverilog -V 2>/dev/null | head -1 )"
} >> "$SUMMARY"

for tb in "$@"; do
  make --no-print-directory sim TB="$tb" SIM="$SIM" SEED="$SEED" > "build_${tb}.out" 2>&1
  log="reports/sim/${tb}.${SIM}.log"
  if [ -f "$log" ] && [ "$(grep -c 'TEST PASSED' "$log")" -eq 1 ] \
     && ! grep -qE 'TEST FAILED|ERROR|Error' "$log"; then
    line=$(grep 'TEST PASSED' "$log")
    printf "PASS  %-22s %s\n" "$tb" "$line" | tee -a "$SUMMARY"
  else
    printf "FAIL  %-22s (see %s and build_%s.out)\n" "$tb" "$log" "$tb" | tee -a "$SUMMARY"
    fail=1
    continue
  fi
  rm -f "build_${tb}.out"
done

[ $fail -eq 0 ] && echo "ALL TESTS PASSED" | tee -a "$SUMMARY" || echo "REGRESSION FAILED" | tee -a "$SUMMARY"
exit $fail
