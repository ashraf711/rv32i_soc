// acc_mac_pe: one multiply-accumulate element (signed 8x8 product into ACC_W bits).
// 'first' starts a new sum without a clear cycle; acc_q holds the result between runs.
`default_nettype none

module acc_mac_pe #(
  parameter int ACC_W = 32
) (
  input  logic                    clk,
  input  logic                    rst_n,
  input  logic                    en,
  input  logic                    first,
  input  logic signed [7:0]       a,
  input  logic signed [7:0]       b,
  output logic signed [ACC_W-1:0] acc_q
);

  logic signed [15:0]      prod;
  logic signed [ACC_W-1:0] acc_base;

  assign prod     = a * b;                       // both operands signed
  assign acc_base = first ? '0 : acc_q;

  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n)  acc_q <= '0;
    else if (en) acc_q <= acc_base + ACC_W'(prod);  // sign-extending cast
  end

endmodule

`default_nettype wire
