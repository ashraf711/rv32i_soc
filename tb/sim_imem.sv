// sim_imem: simulation-only 4 KiB instruction memory, image from +imem=<file>.
// Unloaded words read 0, which is illegal, so a runaway program halts quickly.
`timescale 1ns/1ps
`default_nettype none

module sim_imem #(
  parameter int WORDS = 1024
) (
  input  logic [31:0] addr,
  output logic [31:0] rdata
);
  logic [31:0] mem [WORDS];
  string fname;

  initial begin
    for (int i = 0; i < WORDS; i++) mem[i] = 32'd0;
    if ($value$plusargs("imem=%s", fname)) $readmemh(fname, mem);
    else $display("sim_imem: WARNING no +imem=<file> given");
  end

  assign rdata = mem[addr[$clog2(WORDS)+1:2]];
endmodule

`default_nettype wire
