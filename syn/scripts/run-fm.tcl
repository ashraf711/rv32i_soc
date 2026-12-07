# run-fm.tcl -- Formality check, RTL vs synthesized netlist (make fm, after run-dc.tcl).
# Writes reports/<DESIGN>_formality.rpt and fm_summary.txt.
source [file join [file dirname [info script]] common.tcl]
set DESIGN [env_or DESIGN soc_top]
file mkdir reports

# Formality resolves relative names through search_path, so "." must be on it.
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