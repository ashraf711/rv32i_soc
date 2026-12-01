// =====================================================================
// tb_decoder.sv -- self-checking testbench for rv32i_decoder
//
// Expected values come from the independent Python reference decoder
// (model/gen_decoder_vectors.py -> tests/vectors/decoder_vectors.hex).
// Side-effect outputs (rf_we, mem_*, branch/jump, ecall/ebreak, illegal)
// are always compared; datapath selects only where they matter.
// Extra SV-side invariant: illegal => no side-effect output asserted.
//
// Plusarg: +vectors=<file> (default tests/vectors/decoder_vectors.hex,
// relative to the simulation run directory set by the Makefile).
// =====================================================================
`timescale 1ns/1ps
`default_nettype none

module tb_decoder;
  import rv32i_pkg::*;

  `include "tb_util.svh"

  localparam int MAX_VEC = 65536;

  logic [95:0] vec [MAX_VEC];
  logic [31:0] instr;

  logic     rf_we, alu_a_pc, alu_b_imm, is_branch, is_jal, is_jalr;
  logic     mem_re, mem_we, is_ecall, is_ebreak, illegal;
  wb_sel_e  wb_sel;
  alu_op_e  alu_op;
  imm_sel_e imm_sel;

  rv32i_decoder dut (.*);

  logic [31:0] got, exp, care;
  string       fname;
  int          n_vec;

  // Pack the DUT outputs in the same order as the generator.
  function automatic logic [31:0] pack_dut();
    return {12'd0, illegal, is_ebreak, is_ecall, mem_we, mem_re, is_jalr,
            is_jal, is_branch, 3'(imm_sel), alu_b_imm, alu_a_pc,
            4'(alu_op), 2'(wb_sel), rf_we};
  endfunction

  initial begin
`ifdef DUMP_VCD
    $dumpfile("tb_decoder.vcd"); $dumpvars(0, tb_decoder);
`endif
    tb_init_seed();
    if (!$value$plusargs("vectors=%s", fname))
      fname = "../../../tests/vectors/decoder_vectors.hex";
    for (int i = 0; i < MAX_VEC; i++) vec[i] = 'x;
    $readmemh(fname, vec);
    n_vec = 0;
    while (n_vec < MAX_VEC && vec[n_vec][95:64] !== 32'hxxxx_xxxx) n_vec++;
    $display("loaded %0d vectors from %s", n_vec, fname);
    if (n_vec == 0) begin
      $display("ERROR no vectors loaded");
      tb_finish("tb_decoder");
    end

    for (int i = 0; i < n_vec; i++) begin
      instr = vec[i][95:64];
      exp   = vec[i][63:32];
      care  = vec[i][31:0];
      #1;
      got = pack_dut();
      check32($sformatf("instr=%08h (masked fields, care=%05h)", instr, care),
              got & care, exp & care);
      // invariant independent of the vectors
      if (illegal)
        check32($sformatf("illegal %08h has no side effects", instr),
                {24'd0, rf_we, mem_re, mem_we, is_branch, is_jal, is_jalr,
                 is_ecall, is_ebreak}, 32'd0);
    end

    tb_finish("tb_decoder");
  end

endmodule

`default_nettype wire
