// =====================================================================
// tb_lsu.sv -- self-checking testbench for rv32i_lsu
//
// Reference model works byte-by-byte on a little-endian memory word
// (no shifts by lane, no replication), so it is structurally different
// from the RTL:
//   store: byte i is enabled  <=>  ofs <= i < ofs+size ; its value must
//          be store_data byte (i-ofs). Disabled lanes are don't-care.
//   load : value = bytes[ofs .. ofs+size-1] assembled LSB-first, then
//          extended per funct3.
// Exhaustive over funct3 x addr[1:0] x {load,store,neither}, plus random
// data on every combination.
// =====================================================================
`timescale 1ns/1ps
`default_nettype none

module tb_lsu;
  import rv32i_pkg::*;

  `include "tb_util.svh"

  localparam int N_PER_COMBO = 500;

  logic [1:0]  addr_lo;
  logic [2:0]  funct3;
  logic        is_load, is_store, misaligned;
  logic [31:0] store_data, wdata, rdata_word, load_data;
  logic [3:0]  be;

  rv32i_lsu dut (.*);

  function automatic int size_of(logic [2:0] f3);
    case (f3[1:0])
      2'b00:   return 1;
      2'b01:   return 2;
      default: return 4;
    endcase
  endfunction

  initial begin
    int sz, o;
    logic exp_mis;
    logic [3:0] exp_be;
    logic [31:0] exp_ld, v;
    logic [2:0] f3s [5];
    f3s[0] = F3_B; f3s[1] = F3_H; f3s[2] = F3_W; f3s[3] = F3_BU; f3s[4] = F3_HU;
`ifdef DUMP_VCD
    $dumpfile("tb_lsu.vcd"); $dumpvars(0, tb_lsu);
`endif
    tb_init_seed();

    for (int fi = 0; fi < 5; fi++) begin
      for (o = 0; o < 4; o++) begin
        for (int mode = 0; mode < 3; mode++) begin   // 0 load, 1 store, 2 none
          for (int n = 0; n < N_PER_COMBO; n++) begin
            funct3     = f3s[fi];
            addr_lo    = o[1:0];
            is_load    = (mode == 0);
            is_store   = (mode == 1) && !funct3[2];  // no SBU/SHU stores
            store_data = rand_operand();
            rdata_word = rand_operand();
            #1;
            sz = size_of(funct3);
            // ---- misalignment ----
            exp_mis = (is_load || is_store) && ((o % sz) != 0);
            check32($sformatf("mis f3=%b ofs=%0d mode=%0d", funct3, o, mode),
                    {31'd0, misaligned}, {31'd0, exp_mis});
            if ((o % sz) == 0) begin  // data is irrelevant when misaligned
            // ---- store ----
            exp_be = 4'b0000;
            if (is_store) begin
              for (int i = 0; i < 4; i++) if (i >= o && i < o + sz) exp_be[i] = 1'b1;
              for (int i = 0; i < 4; i++)
                if (exp_be[i])
                  check32($sformatf("st lane%0d f3=%b ofs=%0d", i, funct3, o),
                          {24'd0, wdata[8*i +: 8]}, {24'd0, store_data[8*(i-o) +: 8]});
            end
            check32($sformatf("be f3=%b ofs=%0d st=%0d", funct3, o, is_store),
                    {28'd0, be}, {28'd0, exp_be});
            // ---- load ----
            if (is_load) begin
              v = 32'd0;
              for (int i = 0; i < sz; i++) v[8*i +: 8] = rdata_word[8*(o+i) +: 8];
              case (funct3)
                F3_B:    exp_ld = v[7]  ? (v | 32'hFFFF_FF00) : v;
                F3_H:    exp_ld = v[15] ? (v | 32'hFFFF_0000) : v;
                default: exp_ld = v;                 // W, BU, HU
              endcase
              check32($sformatf("ld f3=%b ofs=%0d word=%08h", funct3, o, rdata_word),
                      load_data, exp_ld);
            end
            end  // aligned
          end
        end
      end
    end

    // Hand anchors
    funct3 = F3_B;  addr_lo = 2'd3; is_load = 1; is_store = 0; rdata_word = 32'h80_00_00_7F; #1;
    check32("anchor LB lane3 = 0x80 -> -128", load_data, 32'hFFFF_FF80);
    funct3 = F3_HU; addr_lo = 2'd2; rdata_word = 32'h8001_0000; #1;
    check32("anchor LHU upper half", load_data, 32'h0000_8001);
    funct3 = F3_H;  addr_lo = 2'd2; #1;
    check32("anchor LH upper half", load_data, 32'hFFFF_8001);
    funct3 = F3_H;  addr_lo = 2'd2; is_load = 0; is_store = 1; store_data = 32'h1234_ABCD; #1;
    check32("anchor SH ofs2 be", {28'd0, be}, 32'h0000_000C);
    check32("anchor SH ofs2 data", wdata & 32'hFFFF_0000, 32'hABCD_0000);

    tb_finish("tb_lsu");
  end

endmodule

`default_nettype wire
