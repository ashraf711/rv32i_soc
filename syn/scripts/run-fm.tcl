# =====================================================================
# run-fm.tcl -- Formality equivalence check, RTL vs. synthesized netlist
# (GCD tutorial flow). Run from build/dc-syn/<DESIGN>/ after run-dc.tcl:
#     make fm DESIGN=soc_top
# Output: reports/<DESIGN>_formality.rpt, reports/<DESIGN>_fm_unmatched.rpt,
#         fm_summary.txt ("stage=fm design=... status=SUCCEEDED|FAILED")
# =====================================================================
source [file join [file dirname [info script]] common.tcl]
set DESIGN [env_or DESIGN soc_top]
file mkdir reports

# Formality resolves relative file names through search_path, so "." must be
# on it; the DC outputs are also given by absolute path to be safe.
set_app_var search_path ". $DB_DIR $RTL_DIR"
set OUT [file normalize output]
set_app_var synopsys_auto_setup true
set_svf $OUT/${DESIGN}_syn.svf

read_db -technology_library $TARGET_DB
read_sverilog -r $RTL_PATHS -work_library WORK
set_top r:/WORK/$DESIGN

read_ddc -i $OUT/${DESIGN}_syn.ddc
set_top i:/WORK/$DESIGN

match
report_unmatched_points > reports/${DESIGN}_fm_unmatched.rpt
set ok [verify]
report_status > reports/${DESIGN}_formality.rpt

set fh [open fm_summary.txt w]
puts $fh "stage=fm design=$DESIGN status=[expr {$ok ? "SUCCEEDED" : "FAILED"}]"
close $fh
puts "SUMMARY: stage=fm design=$DESIGN status=[expr {$ok ? "SUCCEEDED" : "FAILED"}]"
quit