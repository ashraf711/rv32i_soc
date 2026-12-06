# =====================================================================
# run-icc-power.tcl -- fallback power analysis in IC Compiler, for systems
# where PrimeTime (pt_shell) does not run. Uses the routed design saved by
# run-icc.tcl (soc_top_route), its extracted parasitics, and the same
# switching activity (SAIF from the post-P&R gate-level run of fw_acc).
# Run from build/pt-pwr/ via:   make power_icc
# Output: reports/soc_top_icc_saif.rpt, reports/soc_top_icc_pwr.rpt,
#         summary.txt ("stage=power tool=icc ...")
# =====================================================================
if {[info exists ::env(PROJ_ROOT)]} {
  source $::env(PROJ_ROOT)/syn/scripts/common.tcl
} else {
  source [file join [file dirname [info script]] common.tcl]
}
set DESIGN [env_or DESIGN soc_top]
set WORKLD [env_or POWER_TEST fw_acc]
set ACT    $PROJ_ROOT/build/vcs-post-par
file mkdir reports

set_app_var search_path    "$DB_DIR/"
set_app_var target_library $TARGET_DB
set_app_var link_library   "* $TARGET_DB"

open_mw_lib $PROJ_ROOT/build/icc-par/${DESIGN}_LIB
open_mw_cel ${DESIGN}_route
set_tlu_plus_files -max_tluplus $TLU_MAX -min_tluplus $TLU_MIN -tech2itf_map $TECH2ITF
extract_rc

read_saif -input $ACT/soc.saif -instance_name tb_soc/dut
report_saif -hier                       > reports/${DESIGN}_icc_saif.rpt
report_power -analysis_effort high -hier > reports/${DESIGN}_icc_pwr_hier.rpt

redirect -variable p_txt { report_power -analysis_effort high }
set fh [open reports/${DESIGN}_icc_pwr.rpt w]
puts $fh $p_txt
close $fh
set dyn "?"; set dyn_u ""; set leak "?"; set leak_u ""
regexp {Total Dynamic Power\s*=\s*([0-9.eE+-]+)\s*(\S+)} $p_txt -> dyn dyn_u
regexp {Cell Leakage Power\s*=\s*([0-9.eE+-]+)\s*(\S+)} $p_txt -> leak leak_u
set fh [open summary.txt w]
puts $fh "stage=power tool=icc design=$DESIGN mode=saif workload=$WORKLD dynamic=${dyn}${dyn_u} leakage=${leak}${leak_u} corner=$LIB_CORNER"
close $fh
puts "SUMMARY: [exec cat summary.txt]"

close_mw_cel
close_mw_lib
exit