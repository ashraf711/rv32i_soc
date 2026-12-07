#!/usr/bin/env bash
# =====================================================================
# demo.sh -- ~3-minute live demo, one step at a time (terminal only).
#
#   scripts/demo.sh --prepare     before the talk: check tools, compile tb_soc once
#   scripts/demo.sh               run the 4 steps live, pausing before each
#   scripts/demo.sh --backup      same 4 steps from pre-captured logs (no tools needed)
#   scripts/demo.sh 2             run only step 2 (also: 1, 3, 4; combine with --backup)
#
# Steps: 1 accelerator firmware (fw_acc, VALUE lines)   2 fault test, precise halt
#        3 trace comparison vs the Python ISS           4 regression summary
# The simulator is run directly from the pre-built build dir (no compile wait).
# SIM=vcs (default) or SIM=iverilog. NOPAUSE=1 skips the Enter prompts.
# =====================================================================
set -u
cd "$(dirname "$0")/.."
ROOT=$PWD
SIM=${SIM:-vcs}
BACKUP=docs/demo/backup
OUT=build/demo
MODE=live
STEPS=()
for a in "$@"; do
  case "$a" in
    --prepare) MODE=prepare ;;
    --backup)  MODE=backup ;;
    1|2|3|4)   STEPS+=("$a") ;;
    -h|--help) sed -n 2,14p "$0"; exit 0 ;;
    *) echo "unknown argument: $a (see --help)"; exit 2 ;;
  esac
done
[ ${#STEPS[@]} -eq 0 ] && STEPS=(1 2 3 4)

if [ "$SIM" = vcs ]; then BDIR=${BDIR:-build/vcs-src/tb_soc}; RUN=./simv
else                      BDIR=${BDIR:-build/iverilog/tb_soc}; RUN="vvp -n sim.vvp"; fi

# ---------------------------------------------------------------- helpers
B=$'\e[1m'; C=$'\e[36m'; G=$'\e[32m'; Y=$'\e[33m'; N=$'\e[0m'
[ -t 1 ] || { B=; C=; G=; Y=; N=; }
banner() { printf '\n%s== %s ==%s\n' "$B$C" "$1" "$N"; }
say()    { printf '%s%s%s\n' "$Y" "$1" "$N"; }
cmd()    { printf '%s$ %s%s\n' "$G" "$1" "$N"; }
pause()  { [ "${NOPAUSE:-0}" = 1 ] && return; printf '\n%s[Enter] %s%s' "$B" "$1" "$N"; read -r _; }

# run tb_soc on one program from the pre-built directory; log + trace in $OUT
simrun() {  # name status cause [extra plusargs]
  local name=$1 st=$2 ca=$3; shift 3
  mkdir -p "$OUT"
  ( cd "$BDIR" && $RUN +imem="$ROOT/tests/$name/imem.hex" +dmem="$ROOT/tests/$name/dmem.hex" \
      +expect_status="$st" +expect_cause="$ca" +trace="$ROOT/$OUT/$name.rtl.trace" "$@" ) \
      > "$OUT/$name.$SIM.log" 2>&1
}

need_live() {
  if [ ! -x "$BDIR/simv" ] && [ ! -f "$BDIR/sim.vvp" ]; then
    echo "No pre-built simulator in $BDIR. Run: scripts/demo.sh --prepare   (or use --backup)"; exit 1
  fi
}

# ---------------------------------------------------------------- prepare
if [ "$MODE" = prepare ]; then
  banner "Preparing the demo (SIM=$SIM)"
  command -v python3 >/dev/null || { echo "python3 not found"; exit 1; }
  if [ "$SIM" = vcs ]; then
    command -v vcs >/dev/null || { echo "vcs not found: source /apps/synopsys2023/synopsys2023.bashrc"; exit 1; }
  fi
  for t in fw_acc f_sw_misaligned; do
    [ -f "tests/$t/imem.hex" ] || { echo "missing tests/$t/imem.hex"; exit 1; }
  done
  [ -f reports/summary_$SIM.txt ] || echo "note: reports/summary_$SIM.txt missing; step 4 will use $BACKUP"
  say "Compiling tb_soc once (later steps run the binary directly)..."
  make --no-print-directory compile TB=tb_soc SIM="$SIM" > build_demo_compile.out 2>&1 \
    || { tail -20 build_demo_compile.out; exit 1; }
  say "Dry run of all steps (output discarded)..."
  simrun fw_acc 1 11 && simrun f_sw_misaligned 0 6 +quiet \
    && python3 scripts/compare_trace.py --imem tests/f_sw_misaligned/imem.hex --dmem tests/f_sw_misaligned/dmem.hex \
         --rtl "$OUT/f_sw_misaligned.rtl.trace" --name f_sw_misaligned | head -1
  grep -h "TEST PASSED" "$OUT"/*.log && echo "${G}ready${N}: run scripts/demo.sh during the talk"
  exit 0
fi

[ "$MODE" = live ] && need_live
SRC=$OUT; [ "$MODE" = backup ] && SRC=$BACKUP

# ---------------------------------------------------------------- steps
step1() {
  banner "1/4  Accelerator firmware: software vs accelerator cycles"
  say "fw_acc times one 2x2 INT8 product in software (shift-add) and on the accelerator."
  cmd "make prog TEST=fw_acc        # demo runs the pre-built simv directly"
  pause "run fw_acc"
  [ "$MODE" = live ] && simrun fw_acc 1 11
  grep -E "^fw_acc:|^VALUE|^cycles=|TEST (PASSED|FAILED)" "$SRC/fw_acc.$SIM.log" 2>/dev/null \
    || grep -E "^VALUE|^cycles=|TEST (PASSED|FAILED)" "$SRC/fw_acc.vcs.log"
  say "VALUE order (sw/c/fw_acc.c:99): sw(-128), acc(-128), sw(random), acc(random)"
}

step2() {
  banner "2/4  Fault test: precise halt on a misaligned store"
  say "f_sw_misaligned stores to 0x00010006 (not word-aligned):"
  grep -E "^ +(14|18|1c):" tests/f_sw_misaligned/prog.dis
  cmd "make prog TEST=f_sw_misaligned STATUS=0 CAUSE=6"
  pause "run the fault test"
  [ "$MODE" = live ] && simrun f_sw_misaligned 0 6 +quiet
  grep -E "^cycles=|^TEST_STATUS|TEST (PASSED|FAILED)" "$SRC/f_sw_misaligned.$SIM.log" 2>/dev/null \
    || grep -E "^cycles=|^TEST_STATUS|TEST (PASSED|FAILED)" "$SRC/f_sw_misaligned.vcs.log"
  say "cause=6 (store address misaligned), fault_pc=0x18 (the sw), tval=0x00010006 (the address)."
  say "retired=6: the six instructions before it committed; the store itself did not."
}

step3() {
  banner "3/4  Trace comparison against the independent Python ISS"
  local tr="$SRC/f_sw_misaligned.rtl.trace"
  if [ ! -f "$tr" ]; then
    tr="$BACKUP/f_sw_misaligned.iss.trace"
    say "(backup: showing the ISS trace; the RTL trace is identical, per the captured result below)"
  fi
  cmd "python3 scripts/compare_trace.py --imem tests/f_sw_misaligned/imem.hex \\"
  cmd "    --dmem tests/f_sw_misaligned/dmem.hex --rtl $tr"
  pause "compare RTL trace with ISS"
  head -6 "$tr"
  grep -E "^HALT|dmem\[0001000[048]\]" "$tr"
  if [ "$MODE" = live ]; then
    python3 scripts/compare_trace.py --imem tests/f_sw_misaligned/imem.hex --dmem tests/f_sw_misaligned/dmem.hex \
      --rtl "$tr" --name f_sw_misaligned | head -1
  else
    cat "$BACKUP/compare_f_sw_misaligned.txt"
  fi
  say "Final DMEM at 0x00010004/08 is still 0: the faulting store never reached memory."
}

step4() {
  banner "4/4  Full regression summary (scripts/run_all.sh, last run)"
  local s=reports/summary_vcs.txt; [ "$MODE" = backup ] && s=$BACKUP/summary_vcs.txt
  cmd "grep -E 'regression|ALL|OVERALL|holes' $s"
  pause "show the regression summary"
  grep -E "full regression|ALL |OVERALL|coverage holes" "$s"
}

for s in "${STEPS[@]}"; do "step$s"; done
banner "done"
