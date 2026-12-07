// rv32i_regfile: 32 x 32 register file, 2 combinational reads, 1 synchronous write.
// x0 is not stored. RESET_REGS=0 drops the reset from x1..x31 for the area study.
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
