// =====================================================================
// acc_mac_pe.sv
// Output-stationary multiply-accumulate processing element.
//
//   prod   = a * b                       (signed 8 x 8 -> 16 bit)
//   acc_d  = (first ? 0 : acc_q) + sext(prod)      when en = 1
//
// 'first' restarts accumulation without a separate clear cycle: the first
// product of a new dot product overwrites the old result. Between
// transactions (en = 0) acc_q holds, so it doubles as the result register.
//
// Range: |prod| <= 128*128 = 2^14, so K products need at most
// 16 + ceil(log2 K) bits; ACC_W = 32 is the spec's INT32 accumulator.
// =====================================================================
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
