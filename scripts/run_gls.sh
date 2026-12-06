#!/usr/bin/env bash
# =====================================================================
# run_gls.sh -- gate-level simulation of the synthesized (syn) or
# placed-and-routed (par) soc_top netlist with the SAED90 cell models
# (UAH lab steps "post-synthesis verification" / "post-P&R verification").
#
#   scripts/run_gls.sh syn            # all programs in tests/programs.txt
#   scripts/run_gls.sh par
#   scripts/run_gls.sh par fw_acc     # one program, also dumps soc.vcd for power
#
# Netlists:  build/dc-syn/soc_top/output/soc_top_syn.sv
#            build/icc-par/output/soc_top_par.v
# Work dir:  build/vcs-post-syn/ or build/vcs-post-par/
# Summary:   build/vcs-post-<stage>/summary.txt (copied to reports/impl/)
# Env:       SAED90_EDK (default /apps/designlib/SAED90_EDK/SAED_EDK90nm)
#            GLS_OPTS   extra VCS compile options, e.g. +notimingcheck
# Needs VCS: the cell library is Synopsys-specific.
# =====================================================================
set -u
STAGE=${1:?usage: run_gls.sh syn|par [program]}
ONE=${2:-}
cd "$(dirname "$0")/.."
ROOT=$PWD
EDK=${SAED90_EDK:-/apps/designlib/SAED90_EDK/SAED_EDK90nm}
CELLS=$EDK/Digital_Standard_cell_Library/verilog/saed90nm.v
case "$STAGE" in
  syn) NET=$ROOT/build/dc-syn/soc_top/output/soc_top_syn.sv ;;
  par) NET=$ROOT/build/icc-par/output/soc_top_par.v ;;
  *)   echo "stage must be syn or par"; exit 2 ;;
esac
WD=$ROOT/build/vcs-post-$STAGE
mkdir -p "$WD" reports/impl
[ -f "$NET" ]   || { echo "netlist not found: $NET (run make syn / make par first)"; exit 1; }
[ -f "$CELLS" ] || { echo "cell models not found: $CELLS (set SAED90_EDK)"; exit 1; }
command -v vcs > /dev/null || { echo "vcs not on PATH (source /apps/synopsys2023/synopsys2023.bashrc)"; exit 1; }

DEFS="+define+GATE_SIM"
[ -n "$ONE" ] && DEFS="$DEFS +define+DUMP_VCD"
echo "compiling gate-level simulator ($STAGE) ..."
( cd "$WD" && vcs -full64 -sverilog -timescale=1ns/1ps +incdir+$ROOT/tb $DEFS ${GLS_OPTS:-} \
    -top tb_soc -o simv -l compile.log \
    "$CELLS" "$NET" $ROOT/tb/sim_imem.sv $ROOT/tb/sim_dmem.sv $ROOT/tb/sim_test_dev.sv $ROOT/tb/tb_soc.sv \
    > /dev/null 2>&1 ) || { echo "COMPILE FAILED: $WD/compile.log"; tail -30 "$WD/compile.log"; exit 1; }

SUM=$WD/summary.txt
echo "Gate-level simulation  stage=$STAGE  netlist=$NET  $(date -Iseconds)" > "$SUM"
fail=0; n=0
while read -r name status cause iss; do
  case "$name" in ''|\#*) continue;; esac
  [ -n "$ONE" ] && [ "$name" != "$ONE" ] && continue
  n=$((n+1))
  log=$WD/$name.log
  ( cd "$WD" && ./simv +imem=$ROOT/tests/$name/imem.hex +dmem=$ROOT/tests/$name/dmem.hex \
      +expect_status=$status +expect_cause=$cause +quiet +vcd=$WD/soc.vcd > "$log" 2>&1 )
  v=$(grep -E "TEST (PASSED|FAILED)" "$log" | head -1)
  if [[ "$v" == *PASSED* ]]; then printf "PASS  %-24s %s\n" "$name" "$(grep -m1 '^cycles=' "$log")" | tee -a "$SUM"
  else printf "FAIL  %-24s %s (see %s)\n" "$name" "${v:-no verdict}" "$log" | tee -a "$SUM"; fail=1; fi
done < tests/programs.txt

[ $n -eq 0 ] && { echo "no program named '$ONE' in tests/programs.txt"; exit 1; }
if [ $fail -eq 0 ]; then echo "ALL $n GATE-LEVEL ($STAGE) PROGRAMS PASSED" | tee -a "$SUM"
else echo "GATE-LEVEL ($STAGE) REGRESSION FAILED" | tee -a "$SUM"; fi
[ -z "$ONE" ] && cp "$SUM" reports/impl/gls_${STAGE}_summary.txt
[ -n "$ONE" ] && echo "VCD for power analysis: $WD/soc.vcd"
exit $fail
