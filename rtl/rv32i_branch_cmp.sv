// rv32i_branch_cmp: branch condition from funct3 (taken = base(funct3[2:1]) ^ funct3[0]).
// Kept apart from the ALU to keep control simple; illegal funct3 values are caught by the decoder.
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
