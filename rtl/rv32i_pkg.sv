// =====================================================================
// rv32i_pkg.sv
// Shared constants for the RV32I core and SoC.
// Source of truth: docs/spec_isa_mmio.tex v1.0 and the RISC-V
// Unprivileged ISA, ch. "RV32I Base Integer Instruction Set, v2.1".
// =====================================================================
`default_nettype none

// Not every module uses every constant; waive package-wide.
/* verilator lint_off UNUSEDPARAM */
package rv32i_pkg;

  // ------------------------------------------------------------------
  // Major opcodes, instr[6:0]  (RISC-V base opcode map)
  // ------------------------------------------------------------------
  localparam logic [6:0] OPC_LOAD     = 7'b000_0011;
  localparam logic [6:0] OPC_MISC_MEM = 7'b000_1111;
  localparam logic [6:0] OPC_OP_IMM   = 7'b001_0011;
  localparam logic [6:0] OPC_AUIPC    = 7'b001_0111;
  localparam logic [6:0] OPC_STORE    = 7'b010_0011;
  localparam logic [6:0] OPC_OP       = 7'b011_0011;
  localparam logic [6:0] OPC_LUI      = 7'b011_0111;
  localparam logic [6:0] OPC_BRANCH   = 7'b110_0011;
  localparam logic [6:0] OPC_JALR     = 7'b110_0111;
  localparam logic [6:0] OPC_JAL      = 7'b110_1111;
  localparam logic [6:0] OPC_SYSTEM   = 7'b111_0011;

  // ------------------------------------------------------------------
  // funct3 values
  // ------------------------------------------------------------------
  // Branches
  localparam logic [2:0] F3_BEQ  = 3'b000;
  localparam logic [2:0] F3_BNE  = 3'b001;
  localparam logic [2:0] F3_BLT  = 3'b100;
  localparam logic [2:0] F3_BGE  = 3'b101;
  localparam logic [2:0] F3_BLTU = 3'b110;
  localparam logic [2:0] F3_BGEU = 3'b111;
  // Loads / stores (size in [1:0], unsigned in [2])
  localparam logic [2:0] F3_B    = 3'b000;
  localparam logic [2:0] F3_H    = 3'b001;
  localparam logic [2:0] F3_W    = 3'b010;
  localparam logic [2:0] F3_BU   = 3'b100;
  localparam logic [2:0] F3_HU   = 3'b101;
  // OP / OP-IMM
  localparam logic [2:0] F3_ADD  = 3'b000;  // ADD/SUB/ADDI
  localparam logic [2:0] F3_SLL  = 3'b001;
  localparam logic [2:0] F3_SLT  = 3'b010;
  localparam logic [2:0] F3_SLTU = 3'b011;
  localparam logic [2:0] F3_XOR  = 3'b100;
  localparam logic [2:0] F3_SR   = 3'b101;  // SRL/SRA
  localparam logic [2:0] F3_OR   = 3'b110;
  localparam logic [2:0] F3_AND  = 3'b111;

  localparam logic [6:0] F7_ZERO = 7'b000_0000;
  localparam logic [6:0] F7_ALT  = 7'b010_0000;  // SUB, SRA, SRAI

  localparam logic [31:0] INSTR_ECALL  = 32'h0000_0073;
  localparam logic [31:0] INSTR_EBREAK = 32'h0010_0073;

  // ------------------------------------------------------------------
  // ALU operation select
  // ------------------------------------------------------------------
  typedef enum logic [3:0] {
    ALU_ADD    = 4'd0,
    ALU_SUB    = 4'd1,
    ALU_SLL    = 4'd2,
    ALU_SLT    = 4'd3,
    ALU_SLTU   = 4'd4,
    ALU_XOR    = 4'd5,
    ALU_SRL    = 4'd6,
    ALU_SRA    = 4'd7,
    ALU_OR     = 4'd8,
    ALU_AND    = 4'd9,
    ALU_PASS_B = 4'd10   // result = b (used by LUI)
  } alu_op_e;

  // ------------------------------------------------------------------
  // Immediate format select
  // ------------------------------------------------------------------
  typedef enum logic [2:0] {
    IMM_I = 3'd0,
    IMM_S = 3'd1,
    IMM_B = 3'd2,
    IMM_U = 3'd3,
    IMM_J = 3'd4
  } imm_sel_e;

  // ------------------------------------------------------------------
  // Write-back source select
  // ------------------------------------------------------------------
  typedef enum logic [1:0] {
    WB_ALU = 2'd0,   // ALU result (OP, OP-IMM, LUI, AUIPC)
    WB_MEM = 2'd1,   // aligned/extended load data
    WB_PC4 = 2'd2    // link address (JAL, JALR)
  } wb_sel_e;

  // ------------------------------------------------------------------
  // Fault causes (RISC-V mcause exception numbering), spec Table 3
  // ------------------------------------------------------------------
  localparam logic [3:0] CAUSE_INSTR_MISALIGNED = 4'd0;
  localparam logic [3:0] CAUSE_INSTR_ACCESS     = 4'd1;
  localparam logic [3:0] CAUSE_ILLEGAL          = 4'd2;
  localparam logic [3:0] CAUSE_BREAKPOINT       = 4'd3;
  localparam logic [3:0] CAUSE_LOAD_MISALIGNED  = 4'd4;
  localparam logic [3:0] CAUSE_LOAD_ACCESS      = 4'd5;
  localparam logic [3:0] CAUSE_STORE_MISALIGNED = 4'd6;
  localparam logic [3:0] CAUSE_STORE_ACCESS     = 4'd7;
  localparam logic [3:0] CAUSE_ECALL            = 4'd11;

  // ------------------------------------------------------------------
  // Memory map, spec Table 2
  // ------------------------------------------------------------------
  localparam logic [31:0] RESET_PC   = 32'h0000_0000;
  localparam logic [31:0] IMEM_BASE  = 32'h0000_0000;
  localparam int unsigned IMEM_BYTES = 4096;
  localparam logic [31:0] DMEM_BASE  = 32'h0001_0000;
  localparam int unsigned DMEM_BYTES = 4096;
  localparam logic [31:0] ACC_BASE   = 32'h4000_0000;
  localparam int unsigned ACC_BYTES  = 256;
  localparam logic [31:0] TEST_BASE  = 32'h4000_1000;
  localparam int unsigned TEST_BYTES = 256;

  // Accelerator register offsets, spec Table 5
  localparam logic [7:0] ACC_CTRL   = 8'h00;
  localparam logic [7:0] ACC_STATUS = 8'h04;
  localparam logic [7:0] ACC_A      = 8'h08;
  localparam logic [7:0] ACC_B      = 8'h0C;
  localparam logic [7:0] ACC_C00    = 8'h10;
  localparam logic [7:0] ACC_C01    = 8'h14;
  localparam logic [7:0] ACC_C10    = 8'h18;
  localparam logic [7:0] ACC_C11    = 8'h1C;
  localparam logic [7:0] ACC_ID_OFF = 8'h20;
  localparam logic [31:0] ACC_ID_VALUE = 32'hACC0_0202;

  // Simulation test-device offsets (spec v1.1, sec. 8)
  localparam logic [7:0] TEST_STATUS_OFF  = 8'h00;
  localparam logic [7:0] TEST_CYCLE_OFF   = 8'h04;
  localparam logic [7:0] TEST_CONSOLE_OFF = 8'h08;
  localparam logic [7:0] TEST_VALUE_OFF   = 8'h0C;

endpackage
/* verilator lint_on UNUSEDPARAM */

`default_nettype wire
