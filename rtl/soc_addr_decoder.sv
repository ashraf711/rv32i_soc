// soc_addr_decoder: full 32-bit decode of the memory map (spec Table 2), no aliasing.
// IMEM 0x0000_0000, DMEM 0x0001_0000, ACC 0x4000_0000, TEST 0x4000_1000 (simulation only).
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
