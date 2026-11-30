// =====================================================================
// rv32i_regfile.sv
// 32 x 32-bit integer register file: 2 combinational read ports,
// 1 synchronous write port. x0 is hardwired to zero.
//
// Timing (single-cycle core): reads reflect the state *before* the
// current rising edge. There is no write-to-read bypass: a write at
// edge t is visible to reads from edge t onward (i.e. the next
// instruction). A pipelined core would need forwarding outside this
// module.
//
// x0 is not stored. Writes with rd_addr==0 are dropped and reads of
// address 0 return 0, so no flip-flops are spent on x0.
//
// RESET_REGS=1 (baseline, spec sec. 10): x1..x31 clear on rst_n.
// RESET_REGS=0 removes the reset from the 992 storage flops, which
// lets synthesis use smaller non-reset DFFs (area optimization study).
// =====================================================================
`default_nettype none

module rv32i_regfile #(
  parameter bit RESET_REGS = 1'b1
) (
  input  logic        clk,
  input  logic        rst_n,

  input  logic [4:0]  rs1_addr,
  input  logic [4:0]  rs2_addr,
  output logic [31:0] rs1_data,
  output logic [31:0] rs2_data,

  input  logic        we,
  input  logic [4:0]  rd_addr,
  input  logic [31:0] rd_data
);

  // Index 0 exists only so that 5-bit addresses never go out of range;
  // it is never written and is masked on read, so synthesis removes it.
  logic [31:0] regs_q [32];

  logic wr_en;
  assign wr_en = we && (rd_addr != 5'd0);

  if (RESET_REGS) begin : g_reset
    always_ff @(posedge clk or negedge rst_n) begin
      if (!rst_n) begin
        for (int i = 0; i < 32; i++) regs_q[i] <= '0;
      end else if (wr_en) begin
        regs_q[rd_addr] <= rd_data;
      end
    end
  end else begin : g_no_reset
    // rst_n is intentionally unused in this variant.
    /* verilator lint_off UNUSEDSIGNAL */
    logic unused_rst_n;
    /* verilator lint_on UNUSEDSIGNAL */
    assign unused_rst_n = rst_n;
    always_ff @(posedge clk) begin
      if (wr_en) regs_q[rd_addr] <= rd_data;
    end
  end

  // Combinational reads with x0 forced to zero.
  assign rs1_data = (rs1_addr == 5'd0) ? 32'd0 : regs_q[rs1_addr];
  assign rs2_data = (rs2_addr == 5'd0) ? 32'd0 : regs_q[rs2_addr];

endmodule

`default_nettype wire
