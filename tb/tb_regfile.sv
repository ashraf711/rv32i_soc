// =====================================================================
// tb_regfile.sv -- self-checking testbench for rv32i_regfile
//
// Checks: reset clears x1..x31; x0 reads 0 and ignores writes; write at
// edge t is visible after t and NOT before (no bypass); two independent
// read ports; we=0 holds state; asynchronous reset mid-run.
// Random phase: each cycle drives random read/write traffic and compares
// both read ports against a shadow model, sampled just before the edge.
// Parameter RESET_REGS is set via -pvalue / -P in the Makefile; the
// reset-specific checks are skipped when RESET_REGS=0.
// =====================================================================
`timescale 1ns/1ps
`default_nettype none

module tb_regfile;

  `include "tb_util.svh"

`ifdef RF_NO_RESET
  localparam bit RESET_REGS = 1'b0;
`else
  localparam bit RESET_REGS = 1'b1;
`endif
  localparam int unsigned N_RANDOM = 20000;
  localparam time T_CLK = 10ns;

  logic        clk = 1'b0;
  logic        rst_n;
  logic [4:0]  rs1_addr, rs2_addr, rd_addr;
  logic [31:0] rs1_data, rs2_data, rd_data;
  logic        we;

  logic [31:0] model [32];

  rv32i_regfile #(.RESET_REGS(RESET_REGS)) dut (
    .clk, .rst_n, .rs1_addr, .rs2_addr, .rs1_data, .rs2_data,
    .we, .rd_addr, .rd_data
  );

  always #(T_CLK/2) clk = ~clk;

  // Inputs change 2 ns after the rising edge; outputs are checked 1 ns
  // before the next rising edge.
  task automatic cycle_write(logic w, logic [4:0] rd, logic [31:0] d);
    @(posedge clk); #2;
    we = w; rd_addr = rd; rd_data = d;
  endtask

  task automatic check_reads(string tag);
    check32($sformatf("%s rs1=x%0d", tag, rs1_addr), rs1_data, model[rs1_addr]);
    check32($sformatf("%s rs2=x%0d", tag, rs2_addr), rs2_data, model[rs2_addr]);
  endtask

  task automatic model_reset();
    foreach (model[i]) model[i] = 32'd0;
  endtask

  initial begin
`ifdef DUMP_VCD
    $dumpfile("tb_regfile.vcd"); $dumpvars(0, tb_regfile);
`endif
    tb_init_seed();
    $display("RESET_REGS = %0d", RESET_REGS);

    // ---------------- reset ----------------
    rst_n = 1'b0; we = 1'b0; rd_addr = '0; rd_data = '0;
    rs1_addr = '0; rs2_addr = '0;
    repeat (2) @(posedge clk);
    #2 rst_n = 1'b1;
    model_reset();

    if (!RESET_REGS) begin
      // Without reset the contents are X: initialize every register.
      for (int r = 1; r < 32; r++) cycle_write(1'b1, r[4:0], 32'd0);
      cycle_write(1'b0, 5'd0, 32'd0);
    end

    for (int r = 0; r < 32; r++) begin
      rs1_addr = r[4:0]; rs2_addr = 5'(31 - r); #1;
      check_reads("after-reset");
    end

    // ---------------- x0 is hardwired ----------------
    cycle_write(1'b1, 5'd0, 32'hFFFF_FFFF);
    @(posedge clk); #1;
    rs1_addr = 5'd0; rs2_addr = 5'd0; #1;
    check32("x0 after write", rs1_data, 32'd0);
    check32("x0 port2",       rs2_data, 32'd0);

    // ---------------- write timing / no bypass ----------------
    @(negedge clk);
    we = 1'b1; rd_addr = 5'd5; rd_data = 32'hCAFE_F00D;
    rs1_addr = 5'd5; rs2_addr = 5'd6; #1;
    check32("x5 before edge (old value)", rs1_data, 32'd0);
    @(posedge clk); #1;
    check32("x5 after edge", rs1_data, 32'hCAFE_F00D);
    check32("x6 unaffected", rs2_data, 32'd0);
    model[5] = 32'hCAFE_F00D;
    we = 1'b0; rd_data = 32'h1111_1111;   // we=0 must not write
    @(posedge clk); #1;
    check32("x5 held with we=0", rs1_data, 32'hCAFE_F00D);

    // ---------------- write every register, read both ports ----------------
    for (int r = 1; r < 32; r++) begin
      cycle_write(1'b1, r[4:0], {r[7:0], 8'hA5, ~r[7:0], 8'h5A});
      model[r] = {r[7:0], 8'hA5, ~r[7:0], 8'h5A};
    end
    cycle_write(1'b0, 5'd0, 32'd0);
    for (int r = 0; r < 32; r++) begin
      rs1_addr = r[4:0]; rs2_addr = 5'(r ^ 5'h1F); #1;
      check_reads("walk");
    end

    // ---------------- random traffic ----------------
    for (int n = 0; n < N_RANDOM; n++) begin
      @(posedge clk); #2;
      we       = rnd() % 2;
      rd_addr  = rnd();
      rd_data  = rand_operand();
      rs1_addr = rnd();
      // 25% of the time read the register being written (no-bypass check)
      rs2_addr = ((rnd() % 4) == 0) ? rd_addr : 5'(rnd());
      #(T_CLK - 3);            // 1 ns before the next edge
      check_reads("rnd");
      if (we && rd_addr != 5'd0) model[rd_addr] = rd_data;  // commits at edge
    end
    @(posedge clk); #2 we = 1'b0;

    // ---------------- asynchronous reset mid-cycle ----------------
    if (RESET_REGS) begin
      @(negedge clk); #1 rst_n = 1'b0;   // no clock edge involved
      #1;
      model_reset();
      for (int r = 0; r < 32; r++) begin
        rs1_addr = r[4:0]; rs2_addr = r[4:0]; #1;
        check_reads("async-reset");
      end
      @(posedge clk); #2 rst_n = 1'b1;
    end

    if (RESET_REGS) tb_finish("tb_regfile");
    else            tb_finish("tb_regfile_noreset");
  end

endmodule

`default_nettype wire
