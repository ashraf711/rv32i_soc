// =====================================================================
// rv32i_decoder.sv
// Purely combinational instruction decoder / main control for the
// single-cycle RV32I core. Implements the legality rules of spec v1.1
// sec. 3.1 exactly; any encoding not listed there as executable sets
// 'illegal'.
//
// Safety rule: whenever 'illegal' is set, every control output with an
// architectural side effect (rf_we, mem_re, mem_we, is_branch, is_jal,
// is_jalr, is_ecall, is_ebreak) is forced to 0, so a bad encoding can
// never write state even before the core's fault gating is applied.
//
// Control summary
//   opcode   rf_we wb   a_pc b_imm imm alu      other
//   LUI      1     ALU  0    1     U   PASS_B
//   AUIPC    1     ALU  1    1     U   ADD
//   JAL      1     PC4  -    -     J   -        is_jal
//   JALR     1     PC4  0    1     I   ADD      is_jalr  (target from ALU)
//   BRANCH   0     -    -    -     B   -        is_branch (branch_cmp)
//   LOAD     1     MEM  0    1     I   ADD      mem_re
//   STORE    0     -    0    1     S   ADD      mem_we
//   OP-IMM   1     ALU  0    1     I   f3/f7
//   OP       1     ALU  0    0     -   f3/f7
//   FENCE    0     (no-op)
//   SYSTEM   ECALL / EBREAK only
// =====================================================================
`default_nettype none

module rv32i_decoder
  import rv32i_pkg::*;
(
  input  logic [31:0] instr,

  output logic        rf_we,
  output wb_sel_e     wb_sel,
  output alu_op_e     alu_op,
  output logic        alu_a_pc,    // ALU operand A = PC (else rs1)
  output logic        alu_b_imm,   // ALU operand B = imm (else rs2)
  output imm_sel_e    imm_sel,

  output logic        is_branch,
  output logic        is_jal,
  output logic        is_jalr,
  output logic        mem_re,
  output logic        mem_we,

  output logic        is_ecall,
  output logic        is_ebreak,
  output logic        illegal
);

  logic [6:0] opcode;
  logic [2:0] funct3;
  logic [6:0] funct7;

  assign opcode = instr[6:0];
  assign funct3 = instr[14:12];
  assign funct7 = instr[31:25];

  // funct3 -> ALU op for OP/OP-IMM with funct7 = 0000000
  function automatic alu_op_e f3_to_alu(input logic [2:0] f3);
    case (f3)
      F3_ADD:  return ALU_ADD;
      F3_SLL:  return ALU_SLL;
      F3_SLT:  return ALU_SLT;
      F3_SLTU: return ALU_SLTU;
      F3_XOR:  return ALU_XOR;
      F3_SR:   return ALU_SRL;
      F3_OR:   return ALU_OR;
      default: return ALU_AND;   // F3_AND
    endcase
  endfunction

  always_comb begin
    // ---------- defaults: a no-op that writes nothing ----------
    rf_we     = 1'b0;
    wb_sel    = WB_ALU;
    alu_op    = ALU_ADD;
    alu_a_pc  = 1'b0;
    alu_b_imm = 1'b0;
    imm_sel   = IMM_I;
    is_branch = 1'b0;
    is_jal    = 1'b0;
    is_jalr   = 1'b0;
    mem_re    = 1'b0;
    mem_we    = 1'b0;
    is_ecall  = 1'b0;
    is_ebreak = 1'b0;
    illegal   = 1'b0;

    case (opcode)
      OPC_LUI: begin
        rf_we = 1'b1; alu_b_imm = 1'b1; imm_sel = IMM_U; alu_op = ALU_PASS_B;
      end

      OPC_AUIPC: begin
        rf_we = 1'b1; alu_a_pc = 1'b1; alu_b_imm = 1'b1; imm_sel = IMM_U;
        alu_op = ALU_ADD;
      end

      OPC_JAL: begin
        rf_we = 1'b1; wb_sel = WB_PC4; is_jal = 1'b1; imm_sel = IMM_J;
      end

      OPC_JALR: begin
        if (funct3 != 3'b000) illegal = 1'b1;
        rf_we = 1'b1; wb_sel = WB_PC4; is_jalr = 1'b1;
        alu_b_imm = 1'b1; imm_sel = IMM_I; alu_op = ALU_ADD;
      end

      OPC_BRANCH: begin
        if (funct3 == 3'b010 || funct3 == 3'b011) illegal = 1'b1;
        is_branch = 1'b1; imm_sel = IMM_B;
      end

      OPC_LOAD: begin
        // legal: 000 001 010 100 101
        if (funct3 == 3'b011 || funct3 == 3'b110 || funct3 == 3'b111) illegal = 1'b1;
        rf_we = 1'b1; wb_sel = WB_MEM; mem_re = 1'b1;
        alu_b_imm = 1'b1; imm_sel = IMM_I; alu_op = ALU_ADD;
      end

      OPC_STORE: begin
        // legal: 000 001 010
        if (funct3[2] || funct3 == 3'b011) illegal = 1'b1;
        mem_we = 1'b1; alu_b_imm = 1'b1; imm_sel = IMM_S; alu_op = ALU_ADD;
      end

      OPC_OP_IMM: begin
        rf_we = 1'b1; alu_b_imm = 1'b1; imm_sel = IMM_I;
        alu_op = f3_to_alu(funct3);
        if (funct3 == F3_SLL) begin
          if (funct7 != F7_ZERO) illegal = 1'b1;       // incl. shamt[5]=1
        end else if (funct3 == F3_SR) begin
          if (funct7 == F7_ALT)       alu_op = ALU_SRA;
          else if (funct7 != F7_ZERO) illegal = 1'b1;
        end
      end

      OPC_OP: begin
        rf_we = 1'b1;
        alu_op = f3_to_alu(funct3);
        if (funct7 == F7_ALT) begin
          if (funct3 == F3_ADD)     alu_op = ALU_SUB;
          else if (funct3 == F3_SR) alu_op = ALU_SRA;
          else                      illegal = 1'b1;
        end else if (funct7 != F7_ZERO) begin
          illegal = 1'b1;
        end
      end

      OPC_MISC_MEM: begin
        // FENCE (incl. FENCE.TSO, PAUSE): no-op. FENCE.I etc.: illegal.
        if (funct3 != 3'b000) illegal = 1'b1;
      end

      OPC_SYSTEM: begin
        if      (instr == INSTR_ECALL)  is_ecall  = 1'b1;
        else if (instr == INSTR_EBREAK) is_ebreak = 1'b1;
        else                            illegal   = 1'b1;
      end

      default: illegal = 1'b1;   // unknown opcode or instr[1:0] != 2'b11
    endcase

    // ---------- safety: illegal encodings have no side effects ----------
    if (illegal) begin
      rf_we     = 1'b0;
      mem_re    = 1'b0;
      mem_we    = 1'b0;
      is_branch = 1'b0;
      is_jal    = 1'b0;
      is_jalr   = 1'b0;
      is_ecall  = 1'b0;
      is_ebreak = 1'b0;
    end
  end

endmodule

`default_nettype wire
