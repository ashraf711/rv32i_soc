#!/usr/bin/env bash
# =====================================================================
# run_programs.sh -- run every program in a list on tb_soc and, where
# marked, compare its commit trace against the Python ISS.
#
# List format (tests/programs.txt), one program per line:
#   <name> <expect_status_hex> <expect_cause_dec> <iss:yes|no>
#   e.g.   isa_alu   1  11  yes
#          f_ebreak  0   3  yes      (status 0 = must not write TEST_STATUS)
# Summary: reports/sim/programs/summary_<sim>.txt ; exit status != 0 on failure.
# =====================================================================
set -u
SIM=${SIM:-vcs}
RF_RESET=${RF_RESET:-1}
LIST=${1:-tests/programs.txt}
cd "$(dirname "$0")/.."
XOPT=""; [ "$RF_RESET" = "0" ] && XOPT="--allow-x"
mkdir -p reports/sim/programs
SUM=reports/sim/programs/summary_${SIM}.txt
echo "Program regression  sim=${SIM}  rf_reset=${RF_RESET}  $(date -Iseconds)" > "$SUM"

make --no-print-directory compile TB=tb_soc SIM="$SIM" RF_RESET="$RF_RESET" > reports/sim/programs/compile.out 2>&1 \
  || { echo "tb_soc compile FAILED (reports/sim/programs/compile.out)"; tail -20 reports/sim/programs/compile.out; exit 1; }

fail=0; n=0
while read -r name status cause iss; do
  case "$name" in ''|\#*) continue;; esac
  n=$((n+1))
  verdict=$(make --no-print-directory prog SIM="$SIM" RF_RESET="$RF_RESET" TEST="$name" STATUS="$status" CAUSE="$cause" PLUSARGS=+quiet 2>&1 | grep -E "TEST (PASSED|FAILED)" | head -1)
  tline=""
  if [ "$iss" = "yes" ]; then
    tline=$(python3 scripts/compare_trace.py $XOPT --imem "tests/$name/imem.hex" --dmem "tests/$name/dmem.hex" \
              --rtl "reports/sim/programs/$name.rtl.trace" --name "$name" \
              --save-iss "reports/sim/programs/$name.iss.trace" 2>&1 | head -1)
  fi
  if [[ "$verdict" == *PASSED* ]] && { [ -z "$tline" ] || [[ "$tline" == *PASSED* ]]; }; then
    printf "PASS  %-26s %s %s\n" "$name" "${verdict#TEST PASSED: }" "${tline:+| ${tline#TEST PASSED: }}" | tee -a "$SUM"
  else
    printf "FAIL  %-26s %s %s\n" "$name" "${verdict:-no verdict}" "${tline:+| $tline}" | tee -a "$SUM"
    fail=1
  fi
done < "$LIST"

if [ $fail -eq 0 ]; then echo "ALL $n PROGRAMS PASSED" | tee -a "$SUM"; else echo "PROGRAM REGRESSION FAILED" | tee -a "$SUM"; fi
exit $fail
