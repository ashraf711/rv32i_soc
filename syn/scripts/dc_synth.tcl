# =====================================================================
# dc_synth.tcl -- Synopsys Design Compiler flow for the RV32I SoC
#
# Run from a scratch directory (the top-level Makefile uses
# syn/work/<DESIGN>/):
#     DESIGN=rv32i_core CLK_NS=10 dc_shell -f ../../scripts/dc_synth.tcl
#
# Environment variables (all optional except the library location):
#   DESIGN        rv32i_core | acc_top | soc_top          (rv32i_core)
#   CLK_NS        clock period in ns                       (10.0)
#   SAED90_DB     full path of the SAED90 .db timing library   ** set this **
#   DRIVE_CELL    input driving cell                       (INVX1)
#   DRIVE_PIN     its output pin                           (ZN)
#   LOAD_CELL_PIN input pin used for output load           (INVX1/INP)
#   T_IMEM_NS     instruction-memory access budget         (1.5)
#   T_DMEM_NS     data-memory access budget                (1.5)
#   COMPILE       ultra | plain                            (ultra)
#   RF_RESET      1 | 0  register-file reset (area study)  (1)
#
# Outputs (in the run directory):
#   reports/*.rpt, netlist/<DESIGN>.v, .ddc, .sdc, .sdf, and
#   summary.txt -- one-line result used by syn/scripts/dc_sweep.sh
#
# Memory budgeting (spec v1.1 sec. 11). IMEM and DMEM are outside the
# synthesis boundary, so the single-cycle critical path
#   PC -> IMEM -> decode/RF/ALU -> DMEM -> load align -> RF
# is split into three core segments around the two memory delays:
#   L  = T - T_IMEM - T_DMEM           (time left for core logic)
#   seg1 (PC reg -> imem_addr)          F1 * L
#   seg2 (imem_rdata -> dmem_addr ...)  F2 * L
#   seg3 (dmem_rdata -> RF setup)       F3 * L        F1+F2+F3 = 1
# Every reported clock period is conditional on these budgets.
# =====================================================================

proc env_or {name default} {
  if {[info exists ::env($name)] && $::env($name) ne ""} { return $::env($name) }
  return $default
}

set DESIGN    [env_or DESIGN rv32i_core]
set CLK_NS    [env_or CLK_NS 10.0]
set LIB_DB    [env_or SAED90_DB ""]
set DRIVE_CELL [env_or DRIVE_CELL INVX1]
set DRIVE_PIN  [env_or DRIVE_PIN ZN]
set LOAD_PIN   [env_or LOAD_CELL_PIN INVX1/INP]
set T_IMEM    [env_or T_IMEM_NS 1.5]
set T_DMEM    [env_or T_DMEM_NS 1.5]
set COMPILE   [env_or COMPILE ultra]
set RF_RESET  [env_or RF_RESET 1]
set F1 0.05
set F2 0.60
set F3 0.35

if {$LIB_DB eq "" || ![file exists $LIB_DB]} {
  puts "ERROR: set SAED90_DB to the SAED90 .db library, e.g."
  puts "       export SAED90_DB=/path/to/SAED90_EDK/.../synopsys/models/saed90nm_typ.db"
  exit 1
}

set RTL_DIR [file normalize [file dirname [info script]]/../../rtl]
set RTL_FILES [list \
  rv32i_pkg.sv rv32i_alu.sv rv32i_branch_cmp.sv rv32i_imm_gen.sv rv32i_regfile.sv \
  rv32i_decoder.sv rv32i_lsu.sv rv32i_core.sv \
  acc_mac_pe.sv acc_mac_array.sv acc_top.sv \
  soc_addr_decoder.sv soc_top.sv]

file mkdir reports netlist work
set_app_var search_path      [concat . [file dirname $LIB_DB] $RTL_DIR $search_path]
set_app_var target_library   [list $LIB_DB]
set_app_var link_library     [concat * $LIB_DB]
# Version-dependent settings: ignore if this DC release does not have them
catch { set_app_var hdlin_sverilog_std 2012 }
catch { set_app_var hdlin_check_no_latch true }   ;# warn on any inferred latch
define_design_lib WORK -path ./work

# ------------------------------------------------------------------
# Read and elaborate
# ------------------------------------------------------------------
set full_paths {}
foreach f $RTL_FILES { lappend full_paths [file join $RTL_DIR $f] }
analyze -format sverilog $full_paths
if {$DESIGN eq "acc_top"} {
  elaborate $DESIGN
} else {
  elaborate $DESIGN -parameters "RF_RESET=$RF_RESET"
}
current_design $DESIGN
link
uniquify
redirect reports/check_design_pre.rpt { check_design }

# ------------------------------------------------------------------
# Constraints
# ------------------------------------------------------------------
set T  $CLK_NS
set L  [expr {$T - $T_IMEM - $T_DMEM}]
if {$L <= 0} {
  puts "ERROR: CLK_NS=$T leaves no time for logic after T_IMEM+T_DMEM"
  exit 1
}

create_clock -name clk -period $T [get_ports clk]
set_clock_uncertainty [expr {0.05 * $T}] [get_clocks clk]
set_clock_transition  0.10 [get_clocks clk]
set_ideal_network [get_ports clk]

# Asynchronous reset: ideal, no timing (released synchronously by design)
set_ideal_network [get_ports rst_n]
set_false_path -from [get_ports rst_n]

set in_ports  [remove_from_collection [all_inputs] [get_ports {clk rst_n}]]
if {[catch {set_driving_cell -lib_cell $DRIVE_CELL -pin $DRIVE_PIN $in_ports} msg]} {
  puts "WARNING: set_driving_cell failed ($msg); inputs are ideal drivers"
}
if {[catch {set_load [expr {4 * [load_of [get_lib_pins */$LOAD_PIN]]}] [all_outputs]} msg]} {
  puts "WARNING: load_of $LOAD_PIN failed ($msg); using 0.02"
  set_load 0.02 [all_outputs]
}

proc port_list {names} {
  set c {}
  foreach n $names { set p [get_ports -quiet $n]; if {[sizeof_collection $p]} { lappend c $n } }
  return [get_ports $c]
}

set D_IMEM_RDATA [expr {$F1 * $L + $T_IMEM}]                 ;# arrival of instruction
set D_DMEM_OUT   [expr {$T_DMEM + $F3 * $L}]                 ;# required before edge
set D_DMEM_RDATA [expr {$T - $F3 * $L}]                      ;# arrival of load data

switch -- $DESIGN {
  rv32i_core {
    set_output_delay [expr {$T - $F1 * $L}] -clock clk [port_list {imem_addr*}]
    set_input_delay  $D_IMEM_RDATA -clock clk [port_list {imem_rdata* imem_err}]
    set_output_delay $D_DMEM_OUT   -clock clk [port_list {dmem_addr* dmem_wdata* dmem_be* dmem_we dmem_re}]
    set_input_delay  $D_DMEM_RDATA -clock clk [port_list {dmem_rdata* dmem_err}]
    set_output_delay [expr {0.2 * $T}] -clock clk [port_list {halted fault_cause* fault_pc* fault_tval*}]
  }
  soc_top {
    set_output_delay [expr {$T - $F1 * $L}] -clock clk [port_list {imem_addr*}]
    set_input_delay  $D_IMEM_RDATA -clock clk [port_list {imem_rdata*}]
    set_output_delay $D_DMEM_OUT   -clock clk [port_list {ext_addr* ext_wdata* ext_be* dmem_we test_we}]
    set_input_delay  $D_DMEM_RDATA -clock clk [port_list {dmem_rdata* test_rdata*}]
    set_output_delay [expr {0.2 * $T}] -clock clk [port_list {halted fault_cause* fault_pc* fault_tval*}]
  }
  acc_top {
    # Bus signals come from the core's address/ALU path late in the cycle;
    # read data goes back through the load-alignment / write-back path.
    set_input_delay  [expr {0.60 * $T}] -clock clk $in_ports
    set_output_delay [expr {0.30 * $T}] -clock clk [all_outputs]
  }
  default {
    set_input_delay  [expr {0.30 * $T}] -clock clk $in_ports
    set_output_delay [expr {0.30 * $T}] -clock clk [all_outputs]
  }
}

set_max_area 0
redirect reports/check_timing.rpt { check_timing }

# ------------------------------------------------------------------
# Compile
# ------------------------------------------------------------------
if {$COMPILE eq "ultra"} {
  if {[catch {compile_ultra -no_autoungroup} msg]} {
    puts "WARNING: compile_ultra unavailable ($msg); falling back to compile"
    compile -map_effort high -area_effort high
  }
} else {
  compile -map_effort high -area_effort high
}

# ------------------------------------------------------------------
# Reports
# ------------------------------------------------------------------
redirect reports/check_design.rpt { check_design }
redirect reports/qor.rpt          { report_qor }
redirect reports/area.rpt         { report_area -hierarchy }
redirect reports/reference.rpt    { report_reference -hierarchy }
redirect reports/timing_max.rpt   { report_timing -delay_type max -max_paths 10 -nworst 1 \
                                      -input_pins -nets -transition_time -capacitance -significant_digits 3 }
redirect reports/timing_min.rpt   { report_timing -delay_type min -max_paths 5 -significant_digits 3 }
redirect reports/constraints.rpt  { report_constraint -all_violators }
redirect reports/power.rpt        { report_power -hierarchy }
redirect reports/clock.rpt        { report_clock -attributes }

set latches [all_registers -level_sensitive]
set n_latch [sizeof_collection $latches]
redirect reports/latches.rpt {
  puts "level-sensitive registers (latches): $n_latch"
  foreach_in_collection l $latches { puts "  [get_object_name $l]" }
}
set n_ff [sizeof_collection [all_registers -edge_triggered]]

# Budget statement (to quote alongside the achieved clock period)
redirect reports/budget.rpt {
  puts "design=$DESIGN  T=$T ns  T_IMEM=$T_IMEM ns  T_DMEM=$T_DMEM ns  L=$L ns"
  puts "seg1 PC->imem_addr      <= [format %.3f [expr {$F1*$L}]] ns"
  puts "seg2 instr->dmem_addr   <= [format %.3f [expr {$F2*$L}]] ns"
  puts "seg3 dmem_rdata->RF     <= [format %.3f [expr {$F3*$L}]] ns"
}

# One-line summary
redirect -variable area_txt { report_area }
regexp {Total cell area:\s+([0-9.]+)} $area_txt -> cell_area
set wp [get_timing_paths -delay_type max -max_paths 1]
set wns [get_attribute $wp slack]
set sp  [get_object_name [get_attribute $wp startpoint]]
set ep  [get_object_name [get_attribute $wp endpoint]]
set fh [open summary.txt w]
puts $fh [format "design=%s clk_ns=%.3f wns_ns=%.3f met=%s cell_area=%s flops=%d latches=%d t_imem=%s t_dmem=%s rf_reset=%s worst_path=%s->%s" \
  $DESIGN $T $wns [expr {$wns >= 0 ? "yes" : "NO"}] $cell_area $n_ff $n_latch $T_IMEM $T_DMEM $RF_RESET $sp $ep]
close $fh
puts "SUMMARY: [exec cat summary.txt]"

# ------------------------------------------------------------------
# Outputs
# ------------------------------------------------------------------
change_names -rules verilog -hierarchy
write -format ddc     -hierarchy -output netlist/$DESIGN.ddc
write -format verilog -hierarchy -output netlist/$DESIGN.v
write_sdc  netlist/$DESIGN.sdc
write_sdf  netlist/$DESIGN.sdf
exit
