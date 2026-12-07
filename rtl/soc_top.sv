// soc_top: synthesizable SoC (core, address decoder and read mux, accelerator, reset sync).
// IMEM, DMEM and the test device are outside this boundary and connect through the ports.
`default_nettype none

module soc_top
  import rv32i_pkg::*;
#(
  parameter bit RF_RESET = 1'b1
) (
  input  logic        clk,
  input  logic        rst_n,

  // instruction memory
  output logic [31:0] imem_addr,
  input  logic [31:0] imem_rdata,

  // external data bus
  output logic [31:0] ext_addr,
  output logic [31:0] ext_wdata,
  output logic [3:0]  ext_be,
  output logic        dmem_we,
  input  logic [31:0] dmem_rdata,
  output logic        test_we,
  input  logic [31:0] test_rdata,

  // status
  output logic        halted,
  output logic [3:0]  fault_cause,
  output logic [31:0] fault_pc,
  output logic [31:0] fault_tval
);

  // Reset synchronizer
  logic rst_meta_q, rst_sync_q;
  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) {rst_sync_q, rst_meta_q} <= 2'b00;
    else        {rst_sync_q, rst_meta_q} <= {rst_meta_q, 1'b1};
  end

  // Core
  logic        imem_err;
  logic [31:0] d_addr, d_wdata, d_rdata;
  logic [3:0]  d_be;
  logic        d_we, d_re, d_err;

  rv32i_core #(.RF_RESET(RF_RESET)) u_core (
    .clk, .rst_n(rst_sync_q),
    .imem_addr, .imem_rdata, .imem_err,
    .dmem_addr(d_addr), .dmem_wdata(d_wdata), .dmem_be(d_be),
    .dmem_we(d_we), .dmem_re(d_re), .dmem_rdata(d_rdata), .dmem_err(d_err),
    .halted, .fault_cause, .fault_pc, .fault_tval
  );

  // Address decode and read mux
  logic sel_dmem, sel_acc, sel_test;

  soc_addr_decoder u_decode (
    .i_addr(imem_addr), .i_err(imem_err),
    .d_addr, .d_re, .d_we, .sel_dmem, .sel_acc, .sel_test, .d_err
  );

  logic [31:0] acc_rdata;

  always_comb begin
    if      (sel_dmem) d_rdata = dmem_rdata;
    else if (sel_acc)  d_rdata = acc_rdata;
    else if (sel_test) d_rdata = test_rdata;
    else               d_rdata = 32'd0;
  end

  // Accelerator
  acc_top u_acc (
    .clk, .rst_n(rst_sync_q),
    .sel(sel_acc), .we(d_we), .addr(d_addr[7:2]),
    .wdata(d_wdata), .be(d_be), .rdata(acc_rdata)
  );

  // External bus
  assign ext_addr  = d_addr;
  assign ext_wdata = d_wdata;
  assign ext_be    = d_be;
  assign dmem_we   = d_we && sel_dmem;
  assign test_we   = d_we && sel_test;

endmodule

`default_nettype wire
