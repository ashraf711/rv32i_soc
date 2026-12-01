// =====================================================================
// acc_mac_array.sv
// N x N output-stationary MAC array computing C = A * B, one k-step per
// cycle. PE(i,j) owns C[i][j]. In step k, column k of A is broadcast along
// the rows (A[i][k] -> every PE in row i) and row k of B is broadcast down
// the columns (B[k][j] -> every PE in column j):
//
//        B[k][0]   B[k][1]
//          |         |
// A[0][k]-PE00------PE01        after K = N steps:
//          |         |            PE(i,j) = sum_k A[i][k] * B[k][j]
// A[1][k]-PE10------PE11
//
// This is a broadcast (not skewed/systolic) array: N^2 multipliers, N
// cycles per product, no operand shift registers. A skewed systolic form
// is a long-term extension (it scales better in wiring and fan-out).
//
// Flat packed ports (portable across VCS, DC, Icarus, Verilator):
//   a_col[8*i +: 8]           = A[i][k]       (signed INT8)
//   b_row[8*j +: 8]           = B[k][j]       (signed INT8)
//   c[ACC_W*(i*N+j) +: ACC_W] = C[i][j]       (signed)
// =====================================================================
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
