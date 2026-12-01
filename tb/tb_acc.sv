// =====================================================================
// tb_acc.sv -- bus-level self-checking testbench for acc_top
//
// Drives the MMIO port exactly as the core would (one access per cycle,
// writes commit at the rising edge, reads combinational) and checks every
// rule of spec v1.1 sec. 7:
//   reset values, ID, RAZ/WI offsets, CTRL reads 0
//   exact latency (BUSY the cycle after START, DONE after 2 cycles)
//   ERR on operand write / START while BUSY, ignored writes, ERR sticky
//   through DONE and cleared by the next accepted START
//   read-only registers ignore writes without ERR; START needs be[0] & bit0
//   byte-enable writes of individual A/B elements
//   results stable after DONE; back-to-back transactions
//   asynchronous reset in mid-transaction
//   golden vectors from model/acc_model.py (+vectors=) and SV random
// =====================================================================
`timescale 1ns/1ps
`default_nettype none

module tb_acc;
  import rv32i_pkg::*;

  `include "tb_util.svh"

  localparam int MAX_VEC = 4096;
  localparam int N_RAND  = 2000;

  logic        clk = 1'b0;
  logic        rst_n;
  logic        sel, we;
  logic [7:0]  baddr;          // byte offset (bits [1:0] unused by DUT)
  logic [31:0] wdata, rdata;
  logic [3:0]  be;

  acc_top dut (.clk, .rst_n, .sel, .we, .addr(baddr[7:2]), .wdata, .be, .rdata);

  always #5 clk = ~clk;

  // ---------------- bus tasks ----------------
  task automatic idle();
    sel = 0; we = 0; be = 4'h0; baddr = 8'h00; wdata = 32'h0;
  endtask

  // One write cycle: drive after negedge, commits at the next posedge.
  task automatic wr(logic [7:0] off, logic [31:0] d, logic [3:0] b = 4'hF);
    @(negedge clk);
    sel = 1; we = 1; baddr = off; wdata = d; be = b;
    @(posedge clk); #1;
    idle();
  endtask

  // Combinational read in the current cycle (no clock edge consumed).
  task automatic rd(logic [7:0] off, output logic [31:0] d);
    sel = 1; we = 0; baddr = off; be = 4'h0;
    #1 d = rdata;
    idle();
  endtask

  task automatic expect_reg(string what, logic [7:0] off, logic [31:0] exp);
    logic [31:0] d;
    rd(off, d);
    check32(what, d, exp);
  endtask

  function automatic logic [31:0] status_word(logic busy, logic done, logic err);
    return {29'd0, err, done, busy};
  endfunction

  // ---------------- reference ----------------
  function automatic int sx8(logic [31:0] w, int idx);
    return int'($signed(w[8*idx +: 8]));
  endfunction
  // C[i][j] = A[i][0]B[0][j] + A[i][1]B[1][j]; element (r,c) at index 2r+c
  function automatic logic [31:0] ref_c(logic [31:0] a, logic [31:0] b, int i, int j);
    return 32'(sx8(a, 2*i) * sx8(b, j) + sx8(a, 2*i + 1) * sx8(b, 2 + j));
  endfunction

  // Run one product and check latency and results.
  task automatic run_and_check(logic [31:0] a, logic [31:0] b, string tag,
                               bit gold = 1'b0,
                               logic [31:0] c00 = 0, logic [31:0] c01 = 0,
                               logic [31:0] c10 = 0, logic [31:0] c11 = 0);
    logic [31:0] e [4];
    wr(ACC_A, a);
    wr(ACC_B, b);
    wr(ACC_CTRL, 32'h1);                                   // edge t
    expect_reg({tag, " BUSY at t+0"}, ACC_STATUS, status_word(1, 0, 0));
    @(posedge clk); #1;                                    // t+1
    expect_reg({tag, " BUSY at t+1"}, ACC_STATUS, status_word(1, 0, 0));
    @(posedge clk); #1;                                    // t+2
    expect_reg({tag, " DONE at t+2"}, ACC_STATUS, status_word(0, 1, 0));
    for (int i = 0; i < 2; i++) for (int j = 0; j < 2; j++) e[2*i+j] = ref_c(a, b, i, j);
    if (gold) begin  // golden vector supplied: cross-check SV reference too
      check32({tag, " sv-ref vs py C00"}, e[0], c00);
      check32({tag, " sv-ref vs py C01"}, e[1], c01);
      check32({tag, " sv-ref vs py C10"}, e[2], c10);
      check32({tag, " sv-ref vs py C11"}, e[3], c11);
    end
    expect_reg({tag, " C00"}, ACC_C00, e[0]);
    expect_reg({tag, " C01"}, ACC_C01, e[1]);
    expect_reg({tag, " C10"}, ACC_C10, e[2]);
    expect_reg({tag, " C11"}, ACC_C11, e[3]);
  endtask

  logic [191:0] vec [MAX_VEC];
  string        fname;
  int           n_vec;

  initial begin
    logic [31:0] d, a0, b0, c_snap [4];
`ifdef DUMP_VCD
    $dumpfile("tb_acc.vcd"); $dumpvars(0, tb_acc);
`endif
    tb_init_seed();
    idle();
    rst_n = 0;
    repeat (2) @(posedge clk);
    #1 rst_n = 1;

    // ---------------- reset state and constant registers ----------------
    expect_reg("reset STATUS", ACC_STATUS, 32'd0);
    expect_reg("reset A",      ACC_A,      32'd0);
    expect_reg("reset B",      ACC_B,      32'd0);
    expect_reg("reset C00",    ACC_C00,    32'd0);
    expect_reg("reset C11",    ACC_C11,    32'd0);
    expect_reg("ID",           ACC_ID_OFF, ACC_ID_VALUE);
    expect_reg("CTRL reads 0", ACC_CTRL,   32'd0);
    for (int o = 8'h24; o < 256; o += 4) expect_reg($sformatf("RAZ 0x%02h", o), o[7:0], 32'd0);
    expect_reg("sub-word offset reads word", 8'h23, ACC_ID_VALUE);  // addr[1:0] ignored

    // ---------------- golden vectors from Python ----------------
    if (!$value$plusargs("vectors=%s", fname)) fname = "acc_vectors.hex";
    for (int i = 0; i < MAX_VEC; i++) vec[i] = 'x;
    $readmemh(fname, vec);
    n_vec = 0;
    while (n_vec < MAX_VEC && vec[n_vec][191:160] !== 32'hxxxx_xxxx) n_vec++;
    $display("loaded %0d golden vectors from %s", n_vec, fname);
    if (n_vec == 0) check32("golden vectors present", 32'd0, 32'd1);
    for (int v = 0; v < n_vec; v++)
      run_and_check(vec[v][191:160], vec[v][159:128], $sformatf("gold%0d", v), 1'b1,
                    vec[v][127:96], vec[v][95:64], vec[v][63:32], vec[v][31:0]);

    // ---------------- SV random ----------------
    for (int n = 0; n < N_RAND; n++) run_and_check(rnd(), rnd(), $sformatf("rnd%0d", n));

    // ---------------- results stable after DONE ----------------
    run_and_check(32'h0403_0201, 32'h0807_0605, "stable");   // 19 22 43 50
    repeat (5) @(posedge clk);
    wr(ACC_A, 32'h7F7F_7F7F);   // idle operand writes must not disturb C
    wr(ACC_B, 32'h8080_8080);
    expect_reg("stable C00", ACC_C00, 32'd19);
    expect_reg("stable C01", ACC_C01, 32'd22);
    expect_reg("stable C10", ACC_C10, 32'd43);
    expect_reg("stable C11", ACC_C11, 32'd50);
    expect_reg("stable STATUS", ACC_STATUS, status_word(0, 1, 0));

    // ---------------- byte-enable element writes ----------------
    wr(ACC_A, 32'h0000_0000);
    wr(ACC_A, 32'h0000_00AA, 4'b0001);
    wr(ACC_A, 32'h0000_BB00, 4'b0010);
    wr(ACC_A, 32'hCCCC_CCCC, 4'b0100);   // only lane 2 taken
    wr(ACC_A, 32'hDD00_0000, 4'b1000);
    expect_reg("A byte lanes", ACC_A, 32'hDDCC_BBAA);
    wr(ACC_B, 32'h1111_2222, 4'b0011);
    wr(ACC_B, 32'h3333_4444, 4'b1100);
    expect_reg("B half lanes", ACC_B, 32'h3333_2222);

    // ---------------- writes and START while BUSY ----------------
    a0 = 32'h0102_0304; b0 = 32'hFF7F_80FE;
    wr(ACC_A, a0); wr(ACC_B, b0);
    wr(ACC_CTRL, 32'h1);                       // accepted at t
    wr(ACC_A, 32'hFFFF_FFFF);                  // t+1: busy -> ignored, ERR
    expect_reg("A unchanged while busy", ACC_A, a0);
    expect_reg("ERR after A write while busy (t+1)", ACC_STATUS, status_word(1, 0, 1));
    @(posedge clk); #1;                        // t+2
    expect_reg("DONE with ERR (t+2)", ACC_STATUS, status_word(0, 1, 1));
    for (int i = 0; i < 2; i++) for (int j = 0; j < 2; j++)
      expect_reg($sformatf("busy-write result C%0d%0d", i, j), 8'(ACC_C00 + 4*(2*i+j)), ref_c(a0, b0, i, j));
    repeat (3) @(posedge clk); #1;
    expect_reg("ERR sticky after DONE", ACC_STATUS, status_word(0, 1, 1));
    wr(ACC_CTRL, 32'h1);                       // accepted: clears ERR and DONE
    expect_reg("accepted START clears ERR", ACC_STATUS, status_word(1, 0, 0));
    wr(ACC_CTRL, 32'h1);                       // START while busy: ignored, ERR
    expect_reg("START while busy -> ERR (t+1)", ACC_STATUS, status_word(1, 0, 1));
    @(posedge clk); #1;
    expect_reg("finishes normally (t+2)", ACC_STATUS, status_word(0, 1, 1));
    expect_reg("ignored START did not restart (C00)", ACC_C00, ref_c(a0, b0, 0, 0));
    wr(ACC_CTRL, 32'h1);
    @(negedge clk); sel = 1; we = 1; baddr = ACC_B; wdata = 32'h0; be = 4'hF;  // B while busy
    @(posedge clk); #1; idle();
    expect_reg("B write while busy ignored", ACC_B, b0);
    expect_reg("ERR from B write (t+1)", ACC_STATUS, status_word(1, 0, 1));
    @(posedge clk); #1;

    // ---------------- read-only and malformed writes ----------------
    wr(ACC_CTRL, 32'h1); @(posedge clk); @(posedge clk); #1;       // clean DONE, ERR=0
    expect_reg("clean DONE", ACC_STATUS, status_word(0, 1, 0));
    wr(ACC_STATUS, 32'hFFFF_FFFF);
    wr(ACC_C00, 32'h1234_5678);
    wr(ACC_ID_OFF, 32'h0);
    wr(8'h40, 32'hFFFF_FFFF);
    expect_reg("STATUS write ignored, no ERR", ACC_STATUS, status_word(0, 1, 0));
    expect_reg("C00 write ignored", ACC_C00, ref_c(a0, b0, 0, 0));
    expect_reg("ID write ignored", ACC_ID_OFF, ACC_ID_VALUE);
    expect_reg("RAZ/WI 0x40", 8'h40, 32'd0);
    wr(ACC_CTRL, 32'h1, 4'b1110);              // be[0] = 0: no START
    expect_reg("START needs be[0]", ACC_STATUS, status_word(0, 1, 0));
    wr(ACC_CTRL, 32'hFFFF_FFFE);               // bit0 = 0: no START
    expect_reg("START needs bit0", ACC_STATUS, status_word(0, 1, 0));
    @(negedge clk); sel = 0; we = 1; baddr = ACC_CTRL; wdata = 32'h1; be = 4'hF;  // not selected
    @(posedge clk); #1; idle();
    expect_reg("unselected write ignored", ACC_STATUS, status_word(0, 1, 0));

    // ---------------- back-to-back transactions ----------------
    wr(ACC_A, 32'h0101_0101); wr(ACC_B, 32'h0101_0101);
    wr(ACC_CTRL, 32'h1);                       // accepted at edge t
    @(posedge clk); @(posedge clk); #1;        // t+2: DONE visible
    expect_reg("DONE visible at t+2", ACC_STATUS, status_word(0, 1, 0));
    wr(ACC_CTRL, 32'h1);                       // earliest re-START: commits at t+3
    expect_reg("back-to-back accepted", ACC_STATUS, status_word(1, 0, 0));
    @(posedge clk); @(posedge clk); #1;
    expect_reg("back-to-back DONE", ACC_STATUS, status_word(0, 1, 0));
    expect_reg("back-to-back C11", ACC_C11, 32'd2);

    // ---------------- asynchronous reset mid-transaction ----------------
    wr(ACC_A, 32'h7F7F_7F7F); wr(ACC_B, 32'h7F7F_7F7F);
    wr(ACC_CTRL, 32'h1);
    #2 rst_n = 0;                              // between edges
    #1;
    expect_reg("async reset STATUS", ACC_STATUS, 32'd0);
    expect_reg("async reset C00", ACC_C00, 32'd0);
    expect_reg("async reset A", ACC_A, 32'd0);
    @(posedge clk); #1 rst_n = 1;
    repeat (3) @(posedge clk); #1;
    expect_reg("no spurious DONE after reset", ACC_STATUS, 32'd0);

    tb_finish("tb_acc");
  end

endmodule

`default_nettype wire
