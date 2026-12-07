// acc_mac_array: N x N output-stationary MAC array, C = A * B.
// Each cycle, column k of A goes along the rows and row k of B down the columns;
// PE(i,j) keeps C[i][j]. Broadcast (not systolic), so N cycles per product.
`default_nettype none

module acc_mac_array #(
  parameter int N     = 2,
  parameter int ACC_W = 32
) (
  input  logic                   clk,
  input  logic                   rst_n,
  input  logic                   en,
  input  logic                   first,
  input  logic [8*N-1:0]         a_col,
  input  logic [8*N-1:0]         b_row,
  output logic [ACC_W*N*N-1:0]   c
);

  for (genvar i = 0; i < N; i++) begin : g_row
    for (genvar j = 0; j < N; j++) begin : g_col
      acc_mac_pe #(.ACC_W(ACC_W)) u_pe (
        .clk, .rst_n, .en, .first,
        .a    (a_col[8*i +: 8]),
        .b    (b_row[8*j +: 8]),
        .acc_q(c[ACC_W*(i*N+j) +: ACC_W])
      );
    end
  end

endmodule

`default_nettype wire
