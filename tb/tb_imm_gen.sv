// =====================================================================
// tb_imm_gen.sv -- self-checking testbench for rv32i_imm_gen
//
// 1. Golden vectors: instruction words produced by the GNU assembler
//    (riscv64-unknown-elf-as -march=rv32i, linked at 0 so branch/jump
//    offsets are resolved) with the immediates written in the source.
//    This is independent of any bit-slicing done by hand.
// 2. Random round trip: draw a legal immediate, ENCODE it into an
//    instruction (field placement written as the inverse mapping),
//    fill all non-immediate fields with random bits, then check the
//    generator DECODES the same value.
// =====================================================================
`timescale 1ns/1ps
`default_nettype none

module tb_imm_gen;
  import rv32i_pkg::*;

  `include "tb_util.svh"

  localparam int unsigned N_RANDOM = 5000;

  logic [31:0] instr;
  imm_sel_e    sel;
  logic [31:0] imm;

  rv32i_imm_gen dut (.instr(instr[31:7]), .sel(sel), .imm(imm));

  task automatic apply(logic [31:0] ins, imm_sel_e s, logic [31:0] exp, string tag);
    instr = ins; sel = s;
    #1;
    check32($sformatf("%s %s instr=0x%08h", tag, s.name(), ins), imm, exp);
  endtask

  // ---- encoders: place imm bits into an instruction whose other bits are 'base'
  function automatic logic [31:0] enc_i(logic [31:0] base, logic [31:0] v);
    logic [31:0] r = base;
    r[31:20] = v[11:0];
    return r;
  endfunction
  function automatic logic [31:0] enc_s(logic [31:0] base, logic [31:0] v);
    logic [31:0] r = base;
    r[31:25] = v[11:5]; r[11:7] = v[4:0];
    return r;
  endfunction
  function automatic logic [31:0] enc_b(logic [31:0] base, logic [31:0] v);
    logic [31:0] r = base;
    r[31] = v[12]; r[30:25] = v[10:5]; r[11:8] = v[4:1]; r[7] = v[11];
    return r;
  endfunction
  function automatic logic [31:0] enc_u(logic [31:0] base, logic [31:0] v);
    logic [31:0] r = base;
    r[31:12] = v[31:12];
    return r;
  endfunction
  function automatic logic [31:0] enc_j(logic [31:0] base, logic [31:0] v);
    logic [31:0] r = base;
    r[31] = v[20]; r[30:21] = v[10:1]; r[20] = v[11]; r[19:12] = v[19:12];
    return r;
  endfunction

  // Sign-extend the low 'bits' bits of v
  function automatic logic [31:0] sext(logic [31:0] v, int bits);
    logic [31:0] m;
    m = 32'hFFFF_FFFF << bits;
    return v[bits-1] ? (v | m) : (v & ~m);
  endfunction

  initial begin
    logic [31:0] base, v;
`ifdef DUMP_VCD
    $dumpfile("tb_imm_gen.vcd"); $dumpvars(0, tb_imm_gen);
`endif
    tb_init_seed();

    // ---------------- assembler golden vectors ----------------
    apply(32'h8001_0093, IMM_I, 32'hFFFF_F800, "gas addi x1,x2,-2048");
    apply(32'h7FF1_0093, IMM_I, 32'h0000_07FF, "gas addi x1,x2,2047");
    apply(32'hFFF2_0193, IMM_I, 32'hFFFF_FFFF, "gas addi x3,x4,-1");
    apply(32'hFFF3_3293, IMM_I, 32'hFFFF_FFFF, "gas sltiu x5,x6,-1");
    apply(32'hFFC4_2383, IMM_I, 32'hFFFF_FFFC, "gas lw x7,-4(x8)");
    apply(32'h4D25_0483, IMM_I, 32'h0000_04D2, "gas lb x9,1234(x10)");
    apply(32'hFFF2_80E7, IMM_I, 32'hFFFF_FFFF, "gas jalr x1,-1(x5)");
    apply(32'h80B6_2023, IMM_S, 32'hFFFF_F800, "gas sw x11,-2048(x12)");
    apply(32'h7ED7_1FA3, IMM_S, 32'h0000_07FF, "gas sh x13,2047(x14)");
    apply(32'hFEF8_0FA3, IMM_S, 32'hFFFF_FFFF, "gas sb x15,-1(x16)");
    apply(32'hFFFF_F8B7, IMM_U, 32'hFFFF_F000, "gas lui x17,0xfffff");
    apply(32'h8000_0937, IMM_U, 32'h8000_0000, "gas lui x18,0x80000");
    apply(32'h1234_5997, IMM_U, 32'h1234_5000, "gas auipc x19,0x12345");
    apply(32'h8020_8063, IMM_B, 32'hFFFF_F000, "gas beq .-4096");
    apply(32'h7E20_9FE3, IMM_B, 32'h0000_0FFE, "gas bne .+4094");
    apply(32'h0041_C0E3, IMM_B, 32'h0000_0800, "gas blt .+2048");
    apply(32'hFE62_FFE3, IMM_B, 32'hFFFF_FFFE, "gas bgeu .-2");
    apply(32'h7FFF_F0EF, IMM_J, 32'h000F_FFFE, "gas jal .+1048574");
    apply(32'h8000_006F, IMM_J, 32'hFFF0_0000, "gas jal .-1048576");
    apply(32'h0010_00EF, IMM_J, 32'h0000_0800, "gas jal .+2048");

    // ---------------- random round trip ----------------
    for (int n = 0; n < N_RANDOM; n++) begin
      base = rnd();        // random opcode/rd/rs/funct bits
      v    = rnd();
      apply(enc_i(base, v), IMM_I, sext(v & 32'h0000_0FFF, 12),           "rt");
      apply(enc_s(base, v), IMM_S, sext(v & 32'h0000_0FFF, 12),           "rt");
      apply(enc_b(base, v), IMM_B, sext(v & 32'h0000_1FFE, 13),           "rt");
      apply(enc_u(base, v), IMM_U, v & 32'hFFFF_F000,                     "rt");
      apply(enc_j(base, v), IMM_J, sext(v & 32'h001F_FFFE, 21),           "rt");
    end

    tb_finish("tb_imm_gen");
  end

endmodule

`default_nettype wire
