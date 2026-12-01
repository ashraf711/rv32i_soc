// =====================================================================
// rv32i_lsu.sv
// Combinational load/store alignment unit.
//
// Store side: byte enables from size and addr[1:0]; store data is
// REPLICATED across lanes ({4{b}} or {2{h}}) so the addressed lane
// always carries the data without a shifter; dmem_be selects the lane.
//
// Load side: memory returns the full aligned word. The addressed byte or
// halfword is shifted down to bit 0 and sign/zero extended per funct3:
//   LB  000 sign-extend byte    LBU 100 zero-extend byte
//   LH  001 sign-extend half    LHU 101 zero-extend half
//   LW  010 whole word
//
// Misalignment (spec Table 3, causes 4/6): halfword with addr[0]=1, word
// with addr[1:0]!=0. Bytes are always aligned. 'misaligned' is only
// asserted for actual loads/stores.
// =====================================================================
`default_nettype none

module rv32i_lsu
  import rv32i_pkg::*;
(
  input  logic [1:0]  addr_lo,      // addr[1:0]; upper bits are not needed
  input  logic [2:0]  funct3,
  input  logic        is_load,
  input  logic        is_store,

  // store path
  input  logic [31:0] store_data,   // rs2
  output logic [3:0]  be,
  output logic [31:0] wdata,

  // load path
  input  logic [31:0] rdata_word,
  output logic [31:0] load_data,

  output logic        misaligned
);

  logic [1:0]  size;        // 00 byte, 01 half, 10 word
  logic [1:0]  ofs;
  logic [15:0] shifted;      // addressed byte/half moved to bit 0

  assign size = funct3[1:0];
  assign ofs  = addr_lo;

  // ---------------- alignment ----------------
  always_comb begin
    case (size)
      2'b00:   misaligned = 1'b0;
      2'b01:   misaligned = ofs[0];
      default: misaligned = (ofs != 2'b00);
    endcase
    misaligned = misaligned && (is_load || is_store);
  end

  // ---------------- store ----------------
  always_comb begin
    case (size)
      2'b00: begin
        be    = 4'b0001 << ofs;
        wdata = {4{store_data[7:0]}};
      end
      2'b01: begin
        be    = ofs[1] ? 4'b1100 : 4'b0011;
        wdata = {2{store_data[15:0]}};
      end
      default: begin
        be    = 4'b1111;
        wdata = store_data;
      end
    endcase
    if (!is_store) be = 4'b0000;
  end

  // ---------------- load ----------------
  assign shifted = 16'(rdata_word >> {ofs, 3'b000});

  always_comb begin
    case (funct3)
      F3_B:    load_data = {{24{shifted[7]}},  shifted[7:0]};
      F3_BU:   load_data = {24'd0,             shifted[7:0]};
      F3_H:    load_data = {{16{shifted[15]}}, shifted[15:0]};
      F3_HU:   load_data = {16'd0,             shifted[15:0]};
      default: load_data = rdata_word;         // LW (others are illegal)
    endcase
  end

endmodule

`default_nettype wire
