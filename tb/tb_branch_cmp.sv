// =====================================================================
// tb_branch_cmp.sv -- self-checking testbench for rv32i_branch_cmp
// Directed boundary cases + random vectors against a per-mnemonic
// reference (written as a case on mnemonic, not on funct3 bit fields).
// =====================================================================
`timescale 1ns/1ps
`default_nettype none

module tb_branch_cmp;
  import rv32i_pkg::*;

  `include "tb_util.svh"

  localparam int unsigned N_RANDOM = 20000;

  logic [31:0] a, b;
  logic [2:0]  funct3;
  logic        taken;

  rv32i_branch_cmp dut (.a(a), .b(b), .funct3(funct3), .taken(taken));

  function automatic logic [2:0] legal_f3(int unsigned i);
    case (i % 6)
      0: return F3_BEQ;  1: return F3_BNE;  2: return F3_BLT;
      3: return F3_BGE;  4: return F3_BLTU; default: return F3_BGEU;
    endcase
  endfunction

  function automatic logic ref_taken(logic [2:0] f, logic [31:0] x, logic [31:0] y);
    longint sx, sy;          // 64-bit signed
    longint unsigned ux, uy; // 64-bit unsigned
    sx = longint'($signed(x)); sy = longint'($signed(y));
    ux = {32'd0, x};           uy = {32'd0, y};
    case (f)
      F3_BEQ:  return x == y;
      F3_BNE:  return x != y;
      F3_BLT:  return sx <  sy;
      F3_BGE:  return sx >= sy;
      F3_BLTU: return ux <  uy;
      F3_BGEU: return ux >= uy;
      default: return 1'bx;
    endcase
  endfunction

  task automatic apply(logic [2:0] f, logic [31:0] x, logic [31:0] y);
    funct3 = f; a = x; b = y;
    #1;
    check32($sformatf("f3=%03b a=0x%08h b=0x%08h", f, x, y),
            {31'd0, taken}, {31'd0, ref_taken(f, x, y)});
  endtask

  initial begin
`ifdef DUMP_VCD
    $dumpfile("tb_branch_cmp.vcd"); $dumpvars(0, tb_branch_cmp);
`endif
    tb_init_seed();

    // All pairs of corner values for all six conditions (6*10*10 = 600)
    for (int f = 0; f < 6; f++)
      for (int i = 0; i < 10; i++)
        for (int j = 0; j < 10; j++)
          apply(legal_f3(f), corner_value(i), corner_value(j));

    // Hand-checked anchors (signed vs unsigned disagree here)
    funct3 = F3_BLT;  a = 32'hFFFF_FFFF; b = 32'h1; #1; check32("anchor BLT -1<1",   {31'd0,taken}, 32'd1);
    funct3 = F3_BLTU; a = 32'hFFFF_FFFF; b = 32'h1; #1; check32("anchor BLTU max<1", {31'd0,taken}, 32'd0);
    funct3 = F3_BGE;  a = 32'h8000_0000; b = 32'h8000_0000; #1; check32("anchor BGE eq", {31'd0,taken}, 32'd1);

    for (int n = 0; n < N_RANDOM; n++)
      apply(legal_f3(rnd()), rand_operand(), rand_operand());

    tb_finish("tb_branch_cmp");
  end

endmodule

`default_nettype wire
