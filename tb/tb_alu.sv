// =====================================================================
// tb_alu.sv -- self-checking testbench for rv32i_alu
//
// 1. Directed known-answer vectors (hand-computed constants).
// 2. Random vectors vs. a reference model written differently from the
//    RTL (native signed compare, arithmetic in 64 bits, shifts by loop)
//    so a shared misconception is unlikely to hide a bug.
// =====================================================================
`timescale 1ns/1ps
`default_nettype none

module tb_alu;
  import rv32i_pkg::*;

  `include "tb_util.svh"

  localparam int unsigned N_RANDOM = 20000;

  logic [31:0] a, b, result;
  alu_op_e     op;

  rv32i_alu dut (.a(a), .b(b), .op(op), .result(result));

  // ---------------- reference model ----------------
  function automatic logic [31:0] ref_alu(alu_op_e o, logic [31:0] x, logic [31:0] y);
    logic [63:0] wide;
    logic [31:0] r;
    int sh;
    sh = y[4:0];
    case (o)
      ALU_ADD:  begin wide = {32'd0, x} + {32'd0, y}; r = wide[31:0]; end
      ALU_SUB:  begin wide = {32'd0, x} - {32'd0, y}; r = wide[31:0]; end
      ALU_SLT:  r = ($signed(x) < $signed(y)) ? 32'd1 : 32'd0;
      ALU_SLTU: r = ({32'd0, x} < {32'd0, y}) ? 32'd1 : 32'd0;
      ALU_SLL:  begin r = x; repeat (sh) r = {r[30:0], 1'b0};  end
      ALU_SRL:  begin r = x; repeat (sh) r = {1'b0, r[31:1]};  end
      ALU_SRA:  begin r = x; repeat (sh) r = {r[31], r[31:1]}; end
      ALU_XOR:  r = x ^ y;
      ALU_OR:   r = x | y;
      ALU_AND:  r = x & y;
      ALU_PASS_B: r = y;
      default:  r = 32'hDEAD_BEEF;  // unreachable
    endcase
    return r;
  endfunction

  task automatic apply(alu_op_e o, logic [31:0] x, logic [31:0] y,
                       logic [31:0] exp, string tag);
    op = o; a = x; b = y;
    #1;
    check32($sformatf("%s %s(0x%08h,0x%08h)", tag, o.name(), x, y), result, exp);
  endtask

  localparam int unsigned N_OPS = 11;   // ALU_ADD .. ALU_PASS_B are 0..10
  function automatic alu_op_e op_at(int unsigned i);
    return alu_op_e'(4'(i));
  endfunction

  initial begin
    logic [31:0] x, y;
    alu_op_e o;
`ifdef DUMP_VCD
    $dumpfile("tb_alu.vcd"); $dumpvars(0, tb_alu);
`endif
    tb_init_seed();

    // ---------------- directed known answers ----------------
    apply(ALU_ADD,  32'h7FFF_FFFF, 32'h0000_0001, 32'h8000_0000, "dir"); // signed overflow wraps
    apply(ALU_ADD,  32'hFFFF_FFFF, 32'h0000_0001, 32'h0000_0000, "dir"); // carry out dropped
    apply(ALU_SUB,  32'h0000_0000, 32'h0000_0001, 32'hFFFF_FFFF, "dir");
    apply(ALU_SUB,  32'h8000_0000, 32'h0000_0001, 32'h7FFF_FFFF, "dir");
    apply(ALU_SLT,  32'h8000_0000, 32'h7FFF_FFFF, 32'd1, "dir");         // INT_MIN < INT_MAX
    apply(ALU_SLT,  32'h7FFF_FFFF, 32'h8000_0000, 32'd0, "dir");         // overflowing subtract
    apply(ALU_SLT,  32'hFFFF_FFFF, 32'h0000_0000, 32'd1, "dir");         // -1 < 0
    apply(ALU_SLT,  32'h0000_0005, 32'h0000_0005, 32'd0, "dir");
    apply(ALU_SLTU, 32'hFFFF_FFFF, 32'h0000_0000, 32'd0, "dir");         // 0xFFFFFFFF not < 0 unsigned
    apply(ALU_SLTU, 32'h0000_0000, 32'hFFFF_FFFF, 32'd1, "dir");
    apply(ALU_SLTU, 32'h0000_0000, 32'h0000_0001, 32'd1, "dir");         // seqz idiom (sltiu rd,rs,1)
    apply(ALU_SLTU, 32'h0000_0001, 32'h0000_0001, 32'd0, "dir");
    apply(ALU_SLL,  32'h0000_0001, 32'd31,        32'h8000_0000, "dir");
    apply(ALU_SLL,  32'h0000_0001, 32'hFFFF_FFE1, 32'h0000_0002, "dir"); // only b[4:0]=1 used
    apply(ALU_SRL,  32'h8000_0000, 32'd31,        32'h0000_0001, "dir");
    apply(ALU_SRA,  32'h8000_0000, 32'd31,        32'hFFFF_FFFF, "dir");
    apply(ALU_SRA,  32'h8000_0000, 32'd0,         32'h8000_0000, "dir");
    apply(ALU_SRA,  32'h7FFF_FFFF, 32'd4,         32'h07FF_FFFF, "dir");
    apply(ALU_SRA,  32'hF000_0000, 32'h0000_0024, 32'hFF00_0000, "dir"); // b=36 -> shamt 4
    apply(ALU_XOR,  32'hFFFF_0000, 32'h0F0F_0F0F, 32'hF0F0_0F0F, "dir");
    apply(ALU_OR,   32'hFFFF_0000, 32'h0F0F_0F0F, 32'hFFFF_0F0F, "dir");
    apply(ALU_AND,  32'hFFFF_0000, 32'h0F0F_0F0F, 32'h0F0F_0000, "dir");
    apply(ALU_PASS_B, 32'h1234_5678, 32'hABCD_E000, 32'hABCD_E000, "dir");

    // Exhaustive shift amounts on corner operands
    for (int i = 0; i < 3; i++) begin
      o = (i == 0) ? ALU_SLL : (i == 1) ? ALU_SRL : ALU_SRA;
      for (int s = 0; s < 64; s++) begin
        x = (s % 2) ? 32'h8000_0001 : 32'hA5A5_5A5A;
        y = s;   // includes b[5]=1 to prove upper bits are ignored
        apply(o, x, y, ref_alu(o, x, y), "shift");
      end
    end

    // ---------------- random ----------------
    for (int n = 0; n < N_RANDOM; n++) begin
      o = op_at(rnd() % N_OPS);
      x = rand_operand();
      y = rand_operand();
      apply(o, x, y, ref_alu(o, x, y), "rnd");
    end

    tb_finish("tb_alu");
  end

endmodule

`default_nettype wire
