// =====================================================================
// rv32i_branch_cmp.sv
// Branch condition evaluation, separate from the ALU.
//
// The RV32I funct3 encoding is regular:
//   funct3[2:1] = 00 -> equality, 10 -> signed <, 11 -> unsigned <
//   funct3[0]   = 1  -> invert (BNE, BGE, BGEU)
// so  taken = base(funct3[2:1]) ^ funct3[0].
//
// funct3 = 010/011 are illegal branch encodings. Here they evaluate as
// BEQ/BNE; the decoder flags them illegal and suppresses the branch.
//
// Why separate from the ALU: in this single-cycle core the ALU is free
// during a branch, so it could do the comparison with its subtractor.
// A dedicated comparator costs area but keeps control simpler and
// removes the ALU from the branch-decision path. Sharing the ALU is a
// recorded optimization candidate.
// =====================================================================
`default_nettype none

module rv32i_branch_cmp (
  input  logic [31:0] a,        // rs1
  input  logic [31:0] b,        // rs2
  input  logic [2:0]  funct3,
  output logic        taken
);

  logic eq, lt_s, lt_u, base;

  assign eq   = (a == b);
  assign lt_s = ($signed(a) < $signed(b));
  assign lt_u = (a < b);

  always_comb begin
    case (funct3[2:1])
      2'b10:   base = lt_s;
      2'b11:   base = lt_u;
      default: base = eq;      // 00 (and illegal 01)
    endcase
  end

  assign taken = base ^ funct3[0];

endmodule

`default_nettype wire
