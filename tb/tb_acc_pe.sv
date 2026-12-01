// =====================================================================
// tb_acc_pe.sv -- self-checking testbench for acc_mac_pe
// Exhaustive over all 65,536 signed INT8 pairs (first = 1), each followed
// by an accumulate step with a random pair and a hold cycle (en = 0).
// Reference uses 32-bit 'int' arithmetic, so 8x8 sizing/sign errors in the
// RTL multiplier cannot be mirrored by the model.
// =====================================================================
`timescale 1ns/1ps
`default_nettype none

module tb_acc_pe;

  `include "tb_util.svh"

  logic              clk = 1'b0;
  logic              rst_n, en, first;
  logic signed [7:0] a, b;
  logic signed [31:0] acc_q;

  acc_mac_pe #(.ACC_W(32)) dut (.*);

  always #5 clk = ~clk;

  initial begin
    int exp, a2, b2;
`ifdef DUMP_VCD
    $dumpfile("tb_acc_pe.vcd"); $dumpvars(0, tb_acc_pe);
`endif
    tb_init_seed();
    rst_n = 0; en = 0; first = 0; a = 0; b = 0;
    repeat (2) @(posedge clk);
    #1 rst_n = 1;
    check32("reset", acc_q, 32'd0);

    for (int x = -128; x < 128; x++) begin
      for (int y = -128; y < 128; y++) begin
        // step 1: first product
        @(negedge clk); en = 1; first = 1; a = x[7:0]; b = y[7:0];
        @(posedge clk); #1;
        exp = x * y;
        check32($sformatf("first %0d*%0d", x, y), acc_q, exp);
        // step 2: accumulate a random pair
        a2 = int'($signed(8'(rnd()))); b2 = int'($signed(8'(rnd())));
        @(negedge clk); first = 0; a = a2[7:0]; b = b2[7:0];
        @(posedge clk); #1;
        exp = exp + a2 * b2;
        check32($sformatf("acc %0d*%0d + %0d*%0d", x, y, a2, b2), acc_q, exp);
        // step 3: hold
        @(negedge clk); en = 0; a = 8'h7F; b = 8'h80;
        @(posedge clk); #1;
        check32("hold", acc_q, exp);
      end
    end

    tb_finish("tb_acc_pe");
  end

endmodule

`default_nettype wire
