// =====================================================================
// soc_addr_decoder.sv
// Full 32-bit address decode for the memory map of spec v1.1 Table 2.
// Combinational; no aliasing. Region sizes are powers of two and
// naturally aligned, so each test is an equality on the upper bits.
//
//   IMEM 0x0000_0000 +4 KiB  fetch only    (data access -> d_err)
//   DMEM 0x0001_0000 +4 KiB
//   ACC  0x4000_0000 +256 B
//   TEST 0x4000_1000 +256 B  (simulation test device, outside the SoC)
//
// d_err is qualified by d_re | d_we so it is 0 when no access is made.
// =====================================================================
`default_nettype none

module soc_addr_decoder
  import rv32i_pkg::*;
(
  // Full addresses are taken for readability; low bits are unused by design.
  /* verilator lint_off UNUSEDSIGNAL */
  input  logic [31:0] i_addr,
  output logic        i_err,

  input  logic [31:0] d_addr,
  /* verilator lint_on UNUSEDSIGNAL */
  input  logic        d_re,
  input  logic        d_we,
  output logic        sel_dmem,
  output logic        sel_acc,
  output logic        sel_test,
  output logic        d_err
);

  assign i_err    = (i_addr[31:12] != IMEM_BASE[31:12]);

  assign sel_dmem = (d_addr[31:12] == DMEM_BASE[31:12]);
  assign sel_acc  = (d_addr[31:8]  == ACC_BASE[31:8]);
  assign sel_test = (d_addr[31:8]  == TEST_BASE[31:8]);

  assign d_err    = (d_re || d_we) && !(sel_dmem || sel_acc || sel_test);

endmodule

`default_nettype wire
