// =====================================================================
// rv32i_alu.sv
// 32-bit combinational ALU for RV32I.
//
// ADD, SUB, SLT and SLTU share a single 33-bit adder:
//     sum33 = {0,a} + {0, b ^ {32{inv}}} + inv,   inv = SUB|SLT|SLTU
// For a subtraction, sum33[32] is the carry out of a + ~b + 1, which
// is 1 exactly when a >= b (unsigned). Therefore
//     SLTU = ~sum33[32]
//     SLT  = (a[31] != b[31]) ? a[31] : diff[31]
// (with equal signs a-b cannot overflow, so the sign of the difference
// is the answer; with different signs the negative operand is smaller).
//
// Shifts use b[4:0] only, as RV32I requires for both register (rs2[4:0])
// and immediate (shamt) forms. The three barrel shifters are left
// separate for now; merging them by bit reversal is an optimization
// candidate to evaluate with synthesis data.
// =====================================================================
`default_nettype none

module rv32i_alu
  import rv32i_pkg::*;
(
  input  logic [31:0] a,
  input  logic [31:0] b,
  input  alu_op_e     op,
  output logic [31:0] result
);

  logic        inv;
  logic [32:0] sum33;
  logic        lt_signed;
  logic        lt_unsigned;
  logic [4:0]  shamt;

  assign inv   = (op == ALU_SUB) || (op == ALU_SLT) || (op == ALU_SLTU);
  assign sum33 = {1'b0, a} + {1'b0, (b ^ {32{inv}})} + {32'd0, inv};

  assign lt_unsigned = ~sum33[32];
  assign lt_signed   = (a[31] != b[31]) ? a[31] : sum33[31];

  assign shamt = b[4:0];

  always_comb begin
    case (op)
      ALU_ADD,
      ALU_SUB:    result = sum33[31:0];
      ALU_SLT:    result = {31'd0, lt_signed};
      ALU_SLTU:   result = {31'd0, lt_unsigned};
      ALU_SLL:    result = a << shamt;
      ALU_SRL:    result = a >> shamt;
      ALU_SRA:    result = $unsigned($signed(a) >>> shamt);
      ALU_XOR:    result = a ^ b;
      ALU_OR:     result = a | b;
      ALU_AND:    result = a & b;
      ALU_PASS_B: result = b;
      default:    result = 32'd0;
    endcase
  end

endmodule

`default_nettype wire
