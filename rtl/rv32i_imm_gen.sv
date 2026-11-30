// =====================================================================
// rv32i_imm_gen.sv
// Immediate generator for the five RV32I immediate formats.
// The sign bit is always instr[31], so sign extension needs no mux on
// the sign source: only the bit positions differ between formats.
//
//   I: imm[11:0]            = instr[31:20]
//   S: imm[11:5|4:0]        = instr[31:25] | instr[11:7]
//   B: imm[12|10:5|4:1|11]  = instr[31] | instr[30:25] | instr[11:8] | instr[7]
//   U: imm[31:12]           = instr[31:12]
//   J: imm[20|10:1|11|19:12]= instr[31] | instr[30:21] | instr[20] | instr[19:12]
// B and J immediates have imm[0]=0 implicitly.
// =====================================================================
`default_nettype none

module rv32i_imm_gen
  import rv32i_pkg::*;
(
  input  logic [31:7] instr,   // opcode bits [6:0] are not needed
  input  imm_sel_e    sel,
  output logic [31:0] imm
);

  always_comb begin
    case (sel)
      IMM_I:   imm = {{20{instr[31]}}, instr[31:20]};
      IMM_S:   imm = {{20{instr[31]}}, instr[31:25], instr[11:7]};
      IMM_B:   imm = {{19{instr[31]}}, instr[31], instr[7], instr[30:25],
                      instr[11:8], 1'b0};
      IMM_U:   imm = {instr[31:12], 12'd0};
      IMM_J:   imm = {{11{instr[31]}}, instr[31], instr[19:12], instr[20],
                      instr[30:21], 1'b0};
      default: imm = 32'd0;
    endcase
  end

endmodule

`default_nettype wire
