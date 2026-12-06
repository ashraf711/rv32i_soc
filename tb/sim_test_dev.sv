// =====================================================================
// sim_test_dev.sv -- SIMULATION-ONLY test device (spec v1.1 sec. 8)
//   +0x00 TEST_STATUS  RW  1 = pass, other nonzero = fail code, 0 ignored
//   +0x04 CYCLE        R   cycles since reset release
//   +0x08 CONSOLE      W   byte lane 0 is printed as a character
//   +0x0C VALUE        W   word is logged as "VALUE: 0x... (dec)"
// =====================================================================
`timescale 1ns/1ps
`default_nettype none

module sim_test_dev (
  input  logic        clk,
  input  logic        rst_n,
  input  logic        we,
  input  logic [3:0]  be,
  input  logic [31:0] addr,
  input  logic [31:0] wdata,
  output logic [31:0] rdata,
  output logic [31:0] status_q,     // last nonzero TEST_STATUS write
  output logic        status_set,   // 1 once TEST_STATUS has been written
  input  logic        quiet         // suppress CONSOLE printing (VALUE is always logged)
);
  logic [31:0] cycle_q;
  logic [31:0] masked;

  always_comb
    for (int i = 0; i < 4; i++) masked[8*i +: 8] = be[i] ? wdata[8*i +: 8] : 8'h00;

  always_comb begin
    case (addr[7:2])
      6'h00:   rdata = status_q;
      6'h01:   rdata = cycle_q;
      default: rdata = 32'd0;
    endcase
  end

  always @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
      cycle_q    <= 32'd0;
      status_q   <= 32'd0;
      status_set <= 1'b0;
    end else begin
      cycle_q <= cycle_q + 32'd1;
      if (we) begin
        case (addr[7:2])
          6'h00: if (masked != 32'd0 && !status_set) begin
                   status_q   <= masked;
                   status_set <= 1'b1;
                 end
          6'h02: if (be[0] && !quiet) $write("%c", wdata[7:0]);
          6'h03: $display("VALUE: 0x%08h (%0d)", masked, $signed(masked));  // always logged: measurements
          default: ;
        endcase
      end
    end
  end
endmodule

`default_nettype wire
