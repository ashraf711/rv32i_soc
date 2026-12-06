# =====================================================================
# common.tcl -- library locations and project paths shared by the DC,
# Formality, ICC and PrimeTime scripts. Defaults follow the UAH CPE 427/527
# lab tutorials on blackhawk (SAED90 EDK under /apps/designlib).
#
# Override with environment variables if your installation differs:
#   SAED90_EDK   .../SAED_EDK90nm          (EDK root)
#   LIB_CORNER   max | typ | min           (default max, as in the GCD flow)
#   PROJ_ROOT    repository root           (set by the Makefile)
# =====================================================================

proc env_or {name default} {
  if {[info exists ::env($name)] && $::env($name) ne ""} { return $::env($name) }
  return $default
}

set EDK        [env_or SAED90_EDK /apps/designlib/SAED90_EDK/SAED_EDK90nm]
set LIB_CORNER [env_or LIB_CORNER max]
set PROJ_ROOT  [file normalize [env_or PROJ_ROOT [file dirname [info script]]/../..]]

set STDCELL    $EDK/Digital_Standard_cell_Library
set DB_DIR     $STDCELL/synopsys/models
set TARGET_DB  saed90nm_${LIB_CORNER}.db
set CELL_VLOG  $STDCELL/verilog/saed90nm.v
set MW_TECH    $EDK/Technology_Kit/milkyway/saed90nm_icc_1p9m.tf
set MW_REF     $STDCELL/process/astro/fram/saed90nm
set TLU_MAX    $EDK/Technology_Kit/starrcxt/tluplus/saed90nm_1p9m_1t_Cmax.tluplus
set TLU_MIN    $EDK/Technology_Kit/starrcxt/tluplus/saed90nm_1p9m_1t_Cmin.tluplus
set TECH2ITF   $STDCELL/process/astro/tech/tech2itf.map

set RTL_DIR    $PROJ_ROOT/rtl
set RTL_FILES  [list rv32i_pkg.sv rv32i_alu.sv rv32i_branch_cmp.sv rv32i_imm_gen.sv \
                     rv32i_regfile.sv rv32i_decoder.sv rv32i_lsu.sv rv32i_core.sv \
                     acc_mac_pe.sv acc_mac_array.sv acc_top.sv \
                     soc_addr_decoder.sv soc_top.sv]
set RTL_PATHS  {}
foreach f $RTL_FILES { lappend RTL_PATHS [file join $RTL_DIR $f] }

if {![file exists $DB_DIR/$TARGET_DB]} {
  puts "ERROR: library $DB_DIR/$TARGET_DB not found."
  puts "       Set SAED90_EDK to the SAED_EDK90nm directory of your installation."
  exit 1
}
puts "INFO: library $DB_DIR/$TARGET_DB  (corner $LIB_CORNER)"
