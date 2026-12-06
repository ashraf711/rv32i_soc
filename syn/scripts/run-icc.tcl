# =====================================================================
# run-icc.tcl -- IC Compiler placement & routing of the synthesized SoC
# (UAH GCD / gray-counter tutorial flow). Run from build/icc-par/:
#     make par                (= icc_shell -shared_license -f run-icc.tcl)
# Input : build/dc-syn/soc_top/output/soc_top_syn.{ddc,sdc}
# Output: output/soc_top_par.{v,sdc,sbpf.max,sbpf.min}, reports/*.rpt,
#         summary.txt, Milkyway library soc_top_LIB/
# Env   : CORE_UTIL (default 0.6), DESIGN (default soc_top)
# =====================================================================
source [file join [file dirname [info script]] common.tcl]
set DESIGN    [env_or DESIGN soc_top]
set CORE_UTIL [env_or CORE_UTIL 0.6]
set SYN       $PROJ_ROOT/build/dc-syn/$DESIGN/output
file mkdir reports output

# ---------------- libraries ----------------
set_app_var search_path    "$DB_DIR/"
set_app_var target_library $TARGET_DB
set_app_var link_library   "* $TARGET_DB"

# Start from a clean Milkyway library on re-runs
if {[file exists ${DESIGN}_LIB]} { file delete -force ${DESIGN}_LIB }
create_mw_lib -technology $MW_TECH -mw_reference_library $MW_REF ${DESIGN}_LIB
open_mw_lib ${DESIGN}_LIB

import_designs $SYN/${DESIGN}_syn.ddc -format ddc -top $DESIGN -cel $DESIGN
read_sdc $SYN/${DESIGN}_syn.sdc
set_tlu_plus_files -max_tluplus $TLU_MAX -min_tluplus $TLU_MIN -tech2itf_map $TECH2ITF
save_mw_cel -as ${DESIGN}_init

# ---------------- floorplan and power plan (GCD tutorial) ----------------
create_floorplan -core_utilization $CORE_UTIL -start_first_row \
  -left_io2core 30 -bottom_io2core 30 -right_io2core 30 -top_io2core 30
derive_pg_connection -power_net VDD -power_pin VDD -ground_net VSS -ground_pin VSS -create_ports top
initialize_floorplan -control_type aspect_ratio -core_aspect_ratio 1 \
  -core_utilization $CORE_UTIL -row_core_ratio 1 \
  -left_io2core 30 -bottom_io2core 30 -right_io2core 30 -top_io2core 30 -start_first_row
create_fp_placement
synthesize_fp_rail -power_budget 1000 -voltage_supply 1.2 -target_voltage_drop 250 \
  -output_dir ./pna_output -nets {VDD VSS} -create_virtual_rails M1 \
  -synthesize_power_plan -synthesize_power_pads -use_strap_ends_as_pads
commit_fp_rail
save_mw_cel -as ${DESIGN}_fp

# ---------------- placement (gray-counter tutorial) ----------------
place_opt
derive_pg_connection -power_net VDD -power_pin VDD -ground_net VSS -ground_pin VSS
report_placement_utilization > reports/${DESIGN}_place_util.rpt
save_mw_cel -as ${DESIGN}_place

# ---------------- clock tree and routing (GCD tutorial) ----------------
clock_opt -only_cts -no_clock_route
route_group -all_clock_nets -search_repair_loop 15
report_qor > reports/${DESIGN}_cts_qor.rpt
route_opt -initial_route_only
route_opt -skip_initial_route -effort medium -power
insert_stdcell_filler -cell_with_metal SHFILL2 -connect_to_power VDD -connect_to_ground VSS
route_opt -incremental -size_only
save_mw_cel -as ${DESIGN}_route_opt

# The GCD tutorial always runs route_search_repair. It is slow on a design
# of this size, so run it only if the router still reports violations.
redirect -variable vr0 { verify_zrt_route }
set drc0 0
regexp {Total number of DRCs = ([0-9]+)} $vr0 -> drc0
if {$drc0 > 0} {
  puts "INFO: $drc0 routing DRCs after route_opt; running route_search_repair"
  route_search_repair -rerun_drc -loop 2
} else {
  puts "INFO: no routing DRCs after route_opt; skipping route_search_repair"
}
save_mw_cel -as ${DESIGN}_route

# ---------------- reports ----------------
verify_zrt_route                                  > reports/${DESIGN}_verify_route.rpt
report_placement_utilization                      > reports/${DESIGN}_route_util.rpt
report_qor                                        > reports/${DESIGN}_route_qor.rpt
report_area                                       > reports/${DESIGN}_route_area.rpt
report_timing -delay max -max_paths 10            > reports/${DESIGN}_route_setup.rpt
report_timing -delay min -max_paths 10            > reports/${DESIGN}_route_hold.rpt
report_power                                      > reports/${DESIGN}_route_power.rpt

# ---------------- outputs ----------------
change_names -rules verilog -hierarchy
# Netlist without physical-only cells (fillers), so it simulates with saed90nm.v
if {[catch {write_verilog -no_physical_only_cells output/${DESIGN}_par.v}]} {
  if {[catch {write_verilog -no_core_filler_cells output/${DESIGN}_par.v}]} {
    write_verilog output/${DESIGN}_par.v
  }
}
write_sdc output/${DESIGN}_par.sdc
extract_rc -coupling_cap
write_parasitics -format SBPF -output output/${DESIGN}_par.sbpf

# One-line summary
redirect -variable area_txt { report_area }
set cell_area "?"
regexp {Total cell area:\s+([0-9.]+)} $area_txt -> cell_area
redirect -variable util_txt { report_placement_utilization }
set util "?"
regexp {[Uu]tilization[^0-9]*([0-9.]+%)} $util_txt -> util
set wp  [get_timing_paths -delay_type max -max_paths 1]
set wns [get_attribute $wp slack]
set hp  [get_timing_paths -delay_type min -max_paths 1]
set whs [get_attribute $hp slack]
redirect -variable vr_txt { verify_zrt_route }
set drc "?"
regexp {Total number of DRCs = ([0-9]+)} $vr_txt -> drc
set fh [open summary.txt w]
puts $fh [format "stage=par design=%s wns_ns=%.3f hold_wns_ns=%.3f met=%s cell_area=%s utilization=%s route_drcs=%s corner=%s core_util_target=%s" \
  $DESIGN $wns $whs [expr {$wns >= 0 && $whs >= 0 ? "yes" : "NO"}] $cell_area $util $drc $LIB_CORNER $CORE_UTIL]
close $fh
puts "SUMMARY: [exec cat summary.txt]"

save_mw_cel
close_mw_cel
exit