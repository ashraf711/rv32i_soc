// =====================================================================
// rv32i_core.sv
// Single-cycle RV32I core (spec v1.1). One instruction commits on every
// rising clock edge until the core halts.
//
// Datapath (all combinational between the PC register and the RF):
//
//   pc_q --> imem_addr                      imem_rdata = instr
//             |                                   |
//             |      +----------- decoder <-------+
//             |      |            imm_gen <-------+
//             v      v            regfile (rs1, rs2)
//   pc+4 adder   pc+imm adder     |      |
//             \      |       alu_a = rs1|pc   alu_b = rs2|imm
//              \     |                 ALU ---> dmem_addr (loads/stores)
//               \    |                  |       LSU: be, wdata, misaligned
//                next_pc mux <-- jalr target {alu[31:1],0}
//                     ^             branch_cmp(rs1, rs2)
//                     |
//   wb mux: ALU | LSU load_data(dmem_rdata) | pc+4  --> regfile write
//
// Fault handling (spec sec. 5): every fault condition is evaluated in the
// same cycle as the instruction. If any fault is present, nothing commits
// (no RF write, no PC update, dmem_we already suppressed for local
// faults) and halted/fault_* are latched. Priority, highest first:
//   1 fetch access  2 illegal  3 EBREAK/ECALL  4 misaligned target /
//   misaligned load/store  5 load/store access fault
//
// Loop-freedom: dmem_err is a function of dmem_addr/re/we (address
// decoder). dmem_re/dmem_we therefore must NOT depend on dmem_err. They
// are gated only by locally known conditions (halted, fetch fault,
// misalignment, decoder outputs that are already 0 for illegal
// instructions). An access-faulting store is not written because the
// address decoder never writes an unmapped location.
// =====================================================================
`default_nettype none

module rv32i_core
  import rv32i_pkg::*;
#(
  parameter bit RF_RESET = 1'b1   // see rv32i_regfile RESET_REGS
) (
  input  logic        clk,
  input  logic        rst_n,

  // instruction fetch
  output logic [31:0] imem_addr,
  input  logic [31:0] imem_rdata,
  input  logic        imem_err,

  // data access
  output logic [31:0] dmem_addr,
  output logic [31:0] dmem_wdata,
  output logic [3:0]  dmem_be,
  output logic        dmem_we,
  output logic        dmem_re,
  input  logic [31:0] dmem_rdata,
  input  logic        dmem_err,

  // halt / fault status
  output logic        halted,
  output logic [3:0]  fault_cause,
  output logic [31:0] fault_pc,
  output logic [31:0] fault_tval
);

  // ------------------------------------------------------------------
  // Architectural state
  // ------------------------------------------------------------------
  logic [31:0] pc_q, pc_d;
  logic        halted_q;
  logic [3:0]  cause_q;
  logic [31:0] fault_pc_q, tval_q;

  // ------------------------------------------------------------------
  // Fetch and decode
  // ------------------------------------------------------------------
  logic [31:0] instr;
  logic [4:0]  rs1_addr, rs2_addr, rd_addr;
  logic [2:0]  funct3;

  assign imem_addr = pc_q;
  assign instr     = imem_rdata;
  assign rs1_addr  = instr[19:15];
  assign rs2_addr  = instr[24:20];
  assign rd_addr   = instr[11:7];
  assign funct3    = instr[14:12];

  logic     rf_we, alu_a_pc, alu_b_imm, is_branch, is_jal, is_jalr;
  logic     mem_re, mem_we, is_ecall, is_ebreak, illegal;
  wb_sel_e  wb_sel;
  alu_op_e  alu_op;
  imm_sel_e imm_sel;

  rv32i_decoder u_decoder (
    .instr, .rf_we, .wb_sel, .alu_op, .alu_a_pc, .alu_b_imm, .imm_sel,
    .is_branch, .is_jal, .is_jalr, .mem_re, .mem_we,
    .is_ecall, .is_ebreak, .illegal
  );

  logic [31:0] imm;
  rv32i_imm_gen u_imm_gen (.instr(instr[31:7]), .sel(imm_sel), .imm(imm));

  // ------------------------------------------------------------------
  // Register file
  // ------------------------------------------------------------------
  logic [31:0] rs1_data, rs2_data, wb_data;
  logic        rf_we_commit;

  rv32i_regfile #(.RESET_REGS(RF_RESET)) u_regfile (
    .clk, .rst_n,
    .rs1_addr, .rs2_addr, .rs1_data, .rs2_data,
    .we(rf_we_commit), .rd_addr, .rd_data(wb_data)
  );

  // ------------------------------------------------------------------
  // Execute
  // ------------------------------------------------------------------
  logic [31:0] alu_a, alu_b, alu_result;
  assign alu_a = alu_a_pc  ? pc_q : rs1_data;
  assign alu_b = alu_b_imm ? imm  : rs2_data;

  rv32i_alu u_alu (.a(alu_a), .b(alu_b), .op(alu_op), .result(alu_result));

  logic br_taken;
  rv32i_branch_cmp u_branch_cmp (.a(rs1_data), .b(rs2_data), .funct3, .taken(br_taken));

  // ------------------------------------------------------------------
  // Next PC
  // ------------------------------------------------------------------
  logic [31:0] pc_plus4, pc_plus_imm, target, next_pc;
  logic        redirect;

  assign pc_plus4    = pc_q + 32'd4;
  assign pc_plus_imm = pc_q + imm;            // JAL (imm J) and branches (imm B)
  assign redirect    = is_jal || is_jalr || (is_branch && br_taken);
  assign target      = is_jalr ? {alu_result[31:1], 1'b0} : pc_plus_imm;
  assign next_pc     = redirect ? target : pc_plus4;

  // ------------------------------------------------------------------
  // Load/store unit
  // ------------------------------------------------------------------
  logic [3:0]  lsu_be;
  logic [31:0] lsu_wdata, load_data;
  logic        misaligned;

  rv32i_lsu u_lsu (
    .addr_lo(alu_result[1:0]), .funct3, .is_load(mem_re), .is_store(mem_we),
    .store_data(rs2_data), .be(lsu_be), .wdata(lsu_wdata),
    .rdata_word(dmem_rdata), .load_data, .misaligned
  );

  // Local "may access memory" condition (independent of dmem_err).
  logic access_ok;
  assign access_ok = !halted_q && !imem_err && !misaligned;

  assign dmem_addr  = alu_result;
  assign dmem_wdata = lsu_wdata;
  assign dmem_re    = mem_re && access_ok;
  assign dmem_we    = mem_we && access_ok;
  assign dmem_be    = dmem_we ? lsu_be : 4'b0000;

  // ------------------------------------------------------------------
  // Write-back
  // ------------------------------------------------------------------
  always_comb begin
    case (wb_sel)
      WB_MEM:  wb_data = load_data;
      WB_PC4:  wb_data = pc_plus4;
      default: wb_data = alu_result;
    endcase
  end

  // ------------------------------------------------------------------
  // Fault detection and priority
  // ------------------------------------------------------------------
  logic        fault;
  logic [3:0]  cause_d;
  logic [31:0] tval_d;

  always_comb begin
    fault   = 1'b1;
    cause_d = 4'd0;
    tval_d  = 32'd0;
    if (imem_err) begin
      cause_d = CAUSE_INSTR_ACCESS;     tval_d = pc_q;
    end else if (illegal) begin
      cause_d = CAUSE_ILLEGAL;          tval_d = instr;
    end else if (is_ebreak) begin
      cause_d = CAUSE_BREAKPOINT;       tval_d = pc_q;
    end else if (is_ecall) begin
      cause_d = CAUSE_ECALL;            tval_d = 32'd0;
    end else if (redirect && target[1]) begin
      cause_d = CAUSE_INSTR_MISALIGNED; tval_d = target;
    end else if (mem_re && misaligned) begin
      cause_d = CAUSE_LOAD_MISALIGNED;  tval_d = alu_result;
    end else if (mem_we && misaligned) begin
      cause_d = CAUSE_STORE_MISALIGNED; tval_d = alu_result;
    end else if (dmem_re && dmem_err) begin
      cause_d = CAUSE_LOAD_ACCESS;      tval_d = alu_result;
    end else if (dmem_we && dmem_err) begin
      cause_d = CAUSE_STORE_ACCESS;     tval_d = alu_result;
    end else begin
      fault   = 1'b0;
    end
  end

  logic commit;
  assign commit       = !halted_q && !fault;
  assign rf_we_commit = rf_we && commit;
  assign pc_d         = commit ? next_pc : pc_q;

  // ------------------------------------------------------------------
  // State registers
  // ------------------------------------------------------------------
  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
      pc_q       <= RESET_PC;
      halted_q   <= 1'b0;
      cause_q    <= 4'd0;
      fault_pc_q <= 32'd0;
      tval_q     <= 32'd0;
    end else begin
      pc_q <= pc_d;
      if (!halted_q && fault) begin
        halted_q   <= 1'b1;
        cause_q    <= cause_d;
        fault_pc_q <= pc_q;
        tval_q     <= tval_d;
      end
    end
  end

  assign halted      = halted_q;
  assign fault_cause = cause_q;
  assign fault_pc    = fault_pc_q;
  assign fault_tval  = tval_q;

endmodule

`default_nettype wire
