# =====================================================================
# run-dc.tcl -- Design Compiler synthesis (UAH lab convention).
#
# Run from build/dc-syn/<DESIGN>/ (the Makefile does this):
#     make syn DESIGN=soc_top CLK_NS=10
# which executes, in build/dc-syn/soc_top:
#     dc_shell -f <repo>/syn/scripts/run-dc.tcl
#
# Environment (all optional):
#   DESIGN     soc_top | rv32i_core | acc_top        (soc_top)
#   CLK_NS     clock period in ns                    (10.0)
#   T_IMEM_NS  instruction-memory access budget      (1.5)
#   T_DMEM_NS  data-memory access budget             (1.5)
#   COMPILE    lab | ultra                           (lab = compile -map_effort medium -area_effort medium)
#   RF_RESET   1 | 0  register-file reset            (1)
#   LIB_CORNER, SAED90_EDK  see common.tcl
#
# Outputs (lab layout):
#   reports/<DESIGN>_{timing,area,power,qor,constraints,hierarchy,resources,
#                     reference,check_design,latches,budget}.rpt
#   output/<DESIGN>_syn.{ddc,sv,sdc,sdf,svf}   summary.txt (one line)
#
# Memory budgeting (spec v1.1 sec. 11). IMEM and DMEM are outside the
# synthesis boundary, but the single-cycle path runs through both:
#   PC -> IMEM -> decode/RF/ALU -> DMEM -> load align -> RF
# L = T - T_IMEM - T_DMEM is split 5% / 60% / 35% over the three in-core
# segments. Every reported clock period is conditional on these budgets.
# =====================================================================
source [file join [file dirname [info script]] common.tcl]

set DESIGN   [env_or DESIGN soc_top]
set CLK_NS   [env_or CLK_NS 10.0]
set T_IMEM   [env_or T_IMEM_NS 1.5]
set T_DMEM   [env_or T_DMEM_NS 1.5]
set COMPILE  [env_or COMPILE lab]
set RF_RESET [env_or RF_RESET 1]
set F1 0.05
set F2 0.60
set F3 0.35

file mkdir work reports output

# ---------------- libraries (as in the lab tutorials) ----------------
set_app_var search_path    [concat . $DB_DIR $RTL_DIR $search_path]
set_app_var target_library [list $DB_DIR/$TARGET_DB]
set_app_var link_library   [list * $DB_DIR/$TARGET_DB]
catch { set_app_var hdlin_sverilog_std 2012 }
define_design_lib WORK -path work

# SVF for Formality (GCD tutorial)
set_svf output/${DESIGN}_syn.svf

# ---------------- read and elaborate ----------------
analyze -library WORK -format sverilog $RTL_PATHS
# Elaborate with default parameters so the top keeps its plain name
# (gate-level simulation instantiates "soc_top"). Only the area study
# with RF_RESET=0 overrides the parameter.
if {$RF_RESET == 1 || $DESIGN eq "acc_top"} {
  elaborate -architecture verilog -library WORK $DESIGN
} else {
  elaborate -architecture verilog -library WORK $DESIGN -parameters "RF_RESET=$RF_RESET"
}
current_design $DESIGN
link
uniquify
check_design > reports/${DESIGN}_check_design_pre.rpt

# ---------------- constraints ----------------
set T $CLK_NS
set L [expr {$T - $T_IMEM - $T_DMEM}]
if {$L <= 0} {
  puts "ERROR: CLK_NS=$T leaves no time for logic after T_IMEM+T_DMEM"
  exit 1
}

create_clock clk -name clk -period $T
set_clock_uncertainty [expr {0.05 * $T}] [get_clocks clk]
set_clock_transition  0.10 [get_clocks clk]
set_ideal_network [get_ports clk]
set_ideal_network [get_ports rst_n]
set_false_path -from [get_ports rst_n]

set in_ports [remove_from_collection [all_inputs] [get_ports {clk rst_n}]]
if {[catch {set_driving_cell -lib_cell INVX1 -pin ZN $in_ports} msg]} {
  puts "WARNING: set_driving_cell failed ($msg)"
}
if {[catch {set_load [expr {4 * [load_of [get_lib_pins */INVX1/INP]]}] [all_outputs]} msg]} {
  puts "WARNING: load_of INVX1/INP failed ($msg); using 0.02"
  set_load 0.02 [all_outputs]
}

proc ports {names} {
  set c {}
  foreach n $names { if {[sizeof_collection [get_ports -quiet $n]]} { lappend c $n } }
  return [get_ports $c]
}
set D_IMEM_RDATA [expr {$F1 * $L + $T_IMEM}]
set D_DMEM_OUT   [expr {$T_DMEM + $F3 * $L}]
set D_DMEM_RDATA [expr {$T - $F3 * $L}]

switch -- $DESIGN {
  rv32i_core {
    set_output_delay [expr {$T - $F1 * $L}] -clock clk [ports {imem_addr*}]
    set_input_delay  $D_IMEM_RDATA -clock clk [ports {imem_rdata* imem_err}]
    set_output_delay $D_DMEM_OUT   -clock clk [ports {dmem_addr* dmem_wdata* dmem_be* dmem_we dmem_re}]
    set_input_delay  $D_DMEM_RDATA -clock clk [ports {dmem_rdata* dmem_err}]
    set_output_delay [expr {0.2 * $T}] -clock clk [ports {halted fault_cause* fault_pc* fault_tval*}]
  }
  soc_top {
    set_output_delay [expr {$T - $F1 * $L}] -clock clk [ports {imem_addr*}]
    set_input_delay  $D_IMEM_RDATA -clock clk [ports {imem_rdata*}]
    set_output_delay $D_DMEM_OUT   -clock clk [ports {ext_addr* ext_wdata* ext_be* dmem_we test_we}]
    set_input_delay  $D_DMEM_RDATA -clock clk [ports {dmem_rdata* test_rdata*}]
    set_output_delay [expr {0.2 * $T}] -clock clk [ports {halted fault_cause* fault_pc* fault_tval*}]
  }
  acc_top {
    set_input_delay  [expr {0.60 * $T}] -clock clk $in_ports
    set_output_delay [expr {0.30 * $T}] -clock clk [all_outputs]
  }
  default {
    set_input_delay  [expr {0.30 * $T}] -clock clk $in_ports
    set_output_delay [expr {0.30 * $T}] -clock clk [all_outputs]
  }
}
set_max_area 0
check_timing > reports/${DESIGN}_check_timing.rpt

# ---------------- compile ----------------
if {$COMPILE eq "ultra"} {
  compile_ultra -no_autoungroup
} else {
  compile -map_effort medium -area_effort medium
}
check_design > reports/${DESIGN}_check_design.rpt
set_svf -off

# ---------------- reports (GCD tutorial set + extras) ----------------
report_timing -transition_time -nets -attributes -nosplit -max_paths 10 > reports/${DESIGN}_timing.rpt
report_timing -delay_type min -max_paths 5 -nosplit > reports/${DESIGN}_timing_hold.rpt
report_area -nosplit -hierarchy > reports/${DESIGN}_area.rpt
report_power -nosplit -hier     > reports/${DESIGN}_power.rpt
report_qor                      > reports/${DESIGN}_qor.rpt
report_constraints -all_violators > reports/${DESIGN}_constraints.rpt
report_hierarchy                > reports/${DESIGN}_hierarchy.rpt
report_resources                > reports/${DESIGN}_resources.rpt
report_reference -hierarchy     > reports/${DESIGN}_reference.rpt

set n_latch [sizeof_collection [all_registers -level_sensitive]]
set n_ff    [sizeof_collection [all_registers -edge_triggered]]
set fh [open reports/${DESIGN}_latches.rpt w]
puts $fh "level-sensitive registers (latches): $n_latch"
close $fh
set fh [open reports/${DESIGN}_budget.rpt w]
puts $fh "design=$DESIGN T=$T ns corner=$LIB_CORNER T_IMEM=$T_IMEM ns T_DMEM=$T_DMEM ns L=$L ns"
puts $fh "seg1 PC->imem_addr      <= [format %.3f [expr {$F1*$L}]] ns"
puts $fh "seg2 instr->dmem_addr   <= [format %.3f [expr {$F2*$L}]] ns"
puts $fh "seg3 dmem_rdata->RF     <= [format %.3f [expr {$F3*$L}]] ns"
close $fh

redirect -variable area_txt { report_area }
set cell_area "?"
regexp {Total cell area:\s+([0-9.]+)} $area_txt -> cell_area
set wp  [get_timing_paths -delay_type max -max_paths 1]
set wns [get_attribute $wp slack]
set sp  [get_object_name [get_attribute $wp startpoint]]
set ep  [get_object_name [get_attribute $wp endpoint]]
set fh [open summary.txt w]
puts $fh [format "stage=syn design=%s clk_ns=%.3f wns_ns=%.3f met=%s cell_area=%s flops=%d latches=%d corner=%s t_imem=%s t_dmem=%s rf_reset=%s worst_path=%s->%s" \
  $DESIGN $T $wns [expr {$wns >= 0 ? "yes" : "NO"}] $cell_area $n_ff $n_latch $LIB_CORNER $T_IMEM $T_DMEM $RF_RESET $sp $ep]
close $fh
puts "SUMMARY: [exec cat summary.txt]"

# ---------------- outputs (lab layout) ----------------
change_names -rules verilog -hierarchy
write -format ddc     -hierarchy -output output/${DESIGN}_syn.ddc
write -format verilog -hierarchy -output output/${DESIGN}_syn.sv
write_sdc -nosplit output/${DESIGN}_syn.sdc
write_sdf output/${DESIGN}_syn.sdf
quit
