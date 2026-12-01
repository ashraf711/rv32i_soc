// =====================================================================
// acc_top.sv
// 2x2 INT8 matrix-multiply accelerator: MMIO register bank + controller
// + MAC array (spec v1.1 sec. 7).
//
// Bus: one access per cycle, combinational read, write at rising edge.
//   sel   region selected by the SoC address decoder
//   we    store; be = byte enables; addr = word offset (byte offset[7:2])
//
// Controller (no separate operand/result capture registers needed):
//   * A/B registers are the operand capture: writes to them are blocked
//     while BUSY, so they are stable for the whole computation.
//   * PE accumulators are the result registers: they only change while
//     BUSY, so C stays stable from DONE until the next accepted START.
//
//            START accepted                          k == N-1
//   IDLE ------------------------> BUSY(k=0) -> ... -> BUSY(k=N-1) --> IDLE
//   busy=0                         busy=1, en=1                       done=1
//
// Timing for N = 2: START store commits at edge t. Edge t+1: C <= A*0k
// product (first=1). Edge t+2: C += second product, BUSY<=0, DONE<=1.
// Latency = N = 2 cycles (spec bound: <= 4). The instruction right after
// the START store already reads BUSY=1.
// =====================================================================
`default_nettype none

module acc_top
  import rv32i_pkg::*;
#(
  parameter int ACC_W = 32
) (
  input  logic        clk,
  input  logic        rst_n,

  input  logic        sel,
  input  logic        we,
  input  logic [7:2]  addr,        // word offset in the 256 B window
  input  logic [31:0] wdata,
  input  logic [3:0]  be,
  output logic [31:0] rdata
);

  localparam int N  = 2;
  localparam int KW = 1;                // $clog2(N)

  // ------------------------------------------------------------------
  // Registers
  // ------------------------------------------------------------------
  logic [31:0]          a_q, b_q;
  logic                 busy_q, done_q, err_q;
  logic [KW-1:0]        k_q;
  logic [ACC_W*N*N-1:0] c;

  // ------------------------------------------------------------------
  // Bus write decode
  // ------------------------------------------------------------------
  logic wr, wr_ctrl, wr_a, wr_b, start_req, accept;
  assign wr        = sel && we;
  assign wr_ctrl   = wr && (addr == ACC_CTRL[7:2]);
  assign wr_a      = wr && (addr == ACC_A[7:2]);
  assign wr_b      = wr && (addr == ACC_B[7:2]);
  assign start_req = wr_ctrl && be[0] && wdata[0];
  assign accept    = start_req && !busy_q;

  // Byte-enable merge for the operand registers
  logic [31:0] a_merged, b_merged;
  always_comb begin
    for (int i = 0; i < 4; i++) begin
      a_merged[8*i +: 8] = be[i] ? wdata[8*i +: 8] : a_q[8*i +: 8];
      b_merged[8*i +: 8] = be[i] ? wdata[8*i +: 8] : b_q[8*i +: 8];
    end
  end

  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
      a_q    <= '0;
      b_q    <= '0;
      busy_q <= 1'b0;
      done_q <= 1'b0;
      err_q  <= 1'b0;
      k_q    <= '0;
    end else begin
      // operand writes: accepted only when idle
      if (wr_a && !busy_q) a_q <= a_merged;
      if (wr_b && !busy_q) b_q <= b_merged;

      // error flag: sticky, cleared by an accepted START
      if (accept)
        err_q <= 1'b0;
      else if (busy_q && (wr_a || wr_b || start_req))
        err_q <= 1'b1;

      // controller
      if (accept) begin
        busy_q <= 1'b1;
        done_q <= 1'b0;
        k_q    <= '0;
      end else if (busy_q) begin
        if (k_q == KW'(N-1)) begin
          busy_q <= 1'b0;
          done_q <= 1'b1;
          k_q    <= '0;
        end else begin
          k_q <= k_q + 1'b1;
        end
      end
    end
  end

  // ------------------------------------------------------------------
  // Operand routing for step k: A[i][k] (column k), B[k][j] (row k)
  // Packing (spec Table 5): A00[7:0] A01[15:8] A10[23:16] A11[31:24]
  //   => A[i][k] = a_q[8*(N*i+k) +: 8],  B[k][j] = b_q[8*(N*k+j) +: 8]
  // ------------------------------------------------------------------
  logic [8*N-1:0] a_col, b_row;
  always_comb begin
    for (int i = 0; i < N; i++) begin
      a_col[8*i +: 8] = a_q[8*(N*i + int'(k_q)) +: 8];
      b_row[8*i +: 8] = b_q[8*(N*int'(k_q) + i) +: 8];
    end
  end

  acc_mac_array #(.N(N), .ACC_W(ACC_W)) u_array (
    .clk, .rst_n,
    .en   (busy_q),
    .first(k_q == '0),
    .a_col, .b_row, .c
  );

  // ------------------------------------------------------------------
  // Read mux (no side effects)
  // ------------------------------------------------------------------
  always_comb begin
    case (addr)
      ACC_STATUS[7:2]: rdata = {29'd0, err_q, done_q, busy_q};
      ACC_A[7:2]:      rdata = a_q;
      ACC_B[7:2]:      rdata = b_q;
      ACC_C00[7:2]:    rdata = 32'($signed(c[ACC_W*0 +: ACC_W]));
      ACC_C01[7:2]:    rdata = 32'($signed(c[ACC_W*1 +: ACC_W]));
      ACC_C10[7:2]:    rdata = 32'($signed(c[ACC_W*2 +: ACC_W]));
      ACC_C11[7:2]:    rdata = 32'($signed(c[ACC_W*3 +: ACC_W]));
      ACC_ID_OFF[7:2]: rdata = ACC_ID_VALUE;
      default:         rdata = 32'd0;        // CTRL reads 0; RAZ elsewhere
    endcase
  end

endmodule

`default_nettype wire
