// =============================================================================
// Module: alu
// Description: 32-bit RV32I ALU with signed/unsigned comparisons and branch
//              condition flags.
// =============================================================================
`timescale 1ns / 1ps

module alu (
    input  logic [31:0] a,
    input  logic [31:0] b,
    input  logic [3:0]  alu_op,
    output logic [31:0] result,
    output logic        cmp_eq,
    output logic        cmp_lt,
    output logic        cmp_ltu
);
    `include "rv32i_defs.svh"

    wire signed [31:0] a_s = $signed(a);
    wire signed [31:0] b_s = $signed(b);

    assign cmp_eq  = (a == b);
    assign cmp_lt  = (a_s < b_s);
    assign cmp_ltu = (a < b);

    always_comb begin
        case (alu_op)
            ALU_ADD:   result = a + b;
            ALU_SUB:   result = a - b;
            ALU_SLL:   result = a << b[4:0];
            ALU_SLT:   result = {31'd0, cmp_lt};
            ALU_SLTU:  result = {31'd0, cmp_ltu};
            ALU_XOR:   result = a ^ b;
            ALU_SRL:   result = a >> b[4:0];
            ALU_SRA:   result = $unsigned(a_s >>> b[4:0]);
            ALU_OR:    result = a | b;
            ALU_AND:   result = a & b;
            ALU_PASSB: result = b;
            default:   result = 32'd0;
        endcase
    end

endmodule
