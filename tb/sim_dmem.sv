// sim_dmem: simulation-only 4 KiB data memory (combinational read, byte-enabled write).
// Image from +dmem=<file> (optional).
`timescale 1ns/1ps
`default_nettype none

module sim_dmem #(
  parameter int WORDS = 1024
) (
  input  logic        clk,
  input  logic        we,
  input  logic [3:0]  be,
  input  logic [31:0] addr,
  input  logic [31:0] wdata,
  output logic [31:0] rdata
);
  localparam int AW = $clog2(WORDS);
  logic [31:0] mem [WORDS];
  string fname;

  initial begin
    for (int i = 0; i < WORDS; i++) mem[i] = 32'd0;
    if ($value$plusargs("dmem=%s", fname)) $readmemh(fname, mem);
  end

  assign rdata = mem[addr[AW+1:2]];

  always @(posedge clk) begin
    if (we) begin
      for (int i = 0; i < 4; i++)
        if (be[i]) mem[addr[AW+1:2]][8*i +: 8] <= wdata[8*i +: 8];
    end
  end
endmodule

`default_nettype wire
