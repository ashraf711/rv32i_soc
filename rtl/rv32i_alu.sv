// rv32i_alu: 32-bit combinational ALU.
// ADD, SUB, SLT and SLTU share one 33-bit adder; shifts use b[4:0] only.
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
