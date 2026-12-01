#!/usr/bin/env bash
# =====================================================================
# run_random.sh -- constrained-random program regression.
# Usage: SIM=vcs|iverilog scripts/run_random.sh <count> <first_seed>
# For each seed: generate a program (every 4th one ends in a random
# fault), get the expected TEST_STATUS / halt cause from the ISS, run it
# on tb_soc, and compare the commit traces instruction by instruction.
# =====================================================================
set -u
SIM=${SIM:-vcs}
RF_RESET=${RF_RESET:-1}
N=${1:-20}
SEED0=${2:-1}
cd "$(dirname "$0")/.."
XOPT=""; [ "$RF_RESET" = "0" ] && XOPT="--allow-x"
mkdir -p reports/sim/random
SUM=reports/sim/random/summary_${SIM}.txt
echo "Random regression  sim=${SIM}  count=${N}  first_seed=${SEED0}  $(date -Iseconds)" > "$SUM"
make --no-print-directory compile TB=tb_soc SIM="$SIM" RF_RESET="$RF_RESET" > reports/sim/random/compile.out 2>&1 \
  || { echo "tb_soc compile FAILED"; tail -20 reports/sim/random/compile.out; exit 1; }
fail=0
for ((i = 0; i < N; i++)); do
  seed=$((SEED0 + i))
  dir=tests/random/rand_${seed}
  if (( i % 4 == 3 )); then fopt="--fault random"; else fopt=""; fi
  python3 model/gen_random_prog.py --seed "$seed" -o "$dir" $fopt > /dev/null || { echo "generator failed"; exit 1; }
  read -r st cause < <(python3 model/rv32i_iss.py --imem "$dir/imem.hex" --dmem "$dir/dmem.hex" --expect)
  verdict=$(make --no-print-directory prog SIM="$SIM" RF_RESET="$RF_RESET" TEST="random/rand_${seed}" \
            STATUS="$st" CAUSE="$cause" PLUSARGS=+quiet 2>&1 | grep -E "TEST (PASSED|FAILED)" | head -1)
  tline=$(python3 scripts/compare_trace.py $XOPT --imem "$dir/imem.hex" --dmem "$dir/dmem.hex" \
            --rtl "reports/sim/programs/rand_${seed}.rtl.trace" --name "rand_${seed}" 2>&1 | head -1)
  if [[ "$verdict" == *PASSED* && "$tline" == *PASSED* ]]; then
    printf "PASS  seed %-6d %s\n" "$seed" "${tline#TEST PASSED: }" | tee -a "$SUM"
  else
    printf "FAIL  seed %-6d %s | %s\n" "$seed" "${verdict:-no verdict}" "$tline" | tee -a "$SUM"
    fail=1
  fi
done
if [ $fail -eq 0 ]; then echo "ALL $N RANDOM PROGRAMS PASSED" | tee -a "$SUM"; else echo "RANDOM REGRESSION FAILED" | tee -a "$SUM"; fi
exit $fail
