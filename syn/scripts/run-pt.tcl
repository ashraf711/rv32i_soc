# =====================================================================
# run-pt.tcl -- PrimeTime PX power analysis of the placed-and-routed SoC
# (UAH GCD tutorial flow). Run from build/pt-pwr/ via `make power`, which
# first produces build/vcs-post-par/soc.vcd (gate-level simulation of a
# workload, default fw_acc) and soc.saif (vcd2saif).
# Output: reports/soc_top_pwr_average.rpt [, soc_top_pwr_timebased.rpt],
#         reports/soc_top_switching.rpt, summary.txt
# Env   : PT_TIME_BASED=1 to also run time-based analysis from the VCD
# =====================================================================
# Locate common.tcl via PROJ_ROOT (set by the Makefile); fall back to this
# script's directory. PrimeTime's -f does not set [info script].
if {[info exists ::env(PROJ_ROOT)]} {
  source $::env(PROJ_ROOT)/syn/scripts/common.tcl
} else {
  source [file join [file dirname [info script]] common.tcl]
}
set DESIGN  [env_or DESIGN soc_top]
set PAR     $PROJ_ROOT/build/icc-par/output
set ACT     $PROJ_ROOT/build/vcs-post-par
set WORKLD  [env_or POWER_TEST fw_acc]
file mkdir reports

set search_path       "$DB_DIR/"
set target_library    $TARGET_DB
set link_path         "* $target_library"
set power_enable_analysis true

read_verilog $PAR/${DESIGN}_par.v
current_design $DESIGN
link
read_sdc $PAR/${DESIGN}_par.sdc

# ---------------- averaged mode (SAIF) ----------------
set power_analysis_mode averaged
read_saif $ACT/soc.saif -strip_path tb_soc/dut
report_switching_activity -list_not_annotated > reports/${DESIGN}_switching.rpt
read_parasitics -increment -format sbpf $PAR/${DESIGN}_par.sbpf.max
report_power -verbose -hierarchy > reports/${DESIGN}_pwr_average.rpt

redirect -variable p_txt { report_power }
set total "?"
regexp {Total Power\s*=\s*([0-9.eE+-]+)} $p_txt -> total
set fh [open summary.txt w]
puts $fh "stage=power design=$DESIGN mode=averaged workload=$WORKLD total_power_W=$total corner=$LIB_CORNER"
close $fh
puts "SUMMARY: [exec cat summary.txt]"

# ---------------- time-based mode (VCD), optional ----------------
if {[env_or PT_TIME_BASED 0] == 1} {
  set power_analysis_mode time_based
  read_vcd $ACT/soc.vcd -strip_path tb_soc/dut
  read_parasitics -increment -format sbpf $PAR/${DESIGN}_par.sbpf.max
  report_power -verbose -hierarchy > reports/${DESIGN}_pwr_timebased.rpt
}
quit