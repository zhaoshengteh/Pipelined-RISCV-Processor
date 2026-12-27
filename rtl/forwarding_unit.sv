// =============================================================================
// Module: forwarding_unit
// Description: Data forwarding control unit resolving EX-to-EX and MEM-to-EX
//              RAW data hazards without stalling the pipeline.
// =============================================================================
`timescale 1ns / 1ps

module forwarding_unit (
    input  logic [4:0] idex_rs1,
    input  logic [4:0] idex_rs2,

    input  logic       exmem_reg_write,
    input  logic [4:0] exmem_rd,

    input  logic       memwb_reg_write,
    input  logic [4:0] memwb_rd,

    output logic [1:0] fwd_a,
    output logic [1:0] fwd_b
);
    `include "rv32i_defs.svh"

    always_comb begin
        // Operand A forwarding (EX/MEM has priority over MEM/WB)
        if (exmem_reg_write && (exmem_rd != 5'd0) && (exmem_rd == idex_rs1)) begin
            fwd_a = FWD_MEM;
        end else if (memwb_reg_write && (memwb_rd != 5'd0) && (memwb_rd == idex_rs1)) begin
            fwd_a = FWD_WB;
        end else begin
            fwd_a = FWD_NONE;
        end

        // Operand B forwarding
        if (exmem_reg_write && (exmem_rd != 5'd0) && (exmem_rd == idex_rs2)) begin
            fwd_b = FWD_MEM;
        end else if (memwb_reg_write && (memwb_rd != 5'd0) && (memwb_rd == idex_rs2)) begin
            fwd_b = FWD_WB;
        end else begin
            fwd_b = FWD_NONE;
        end
    end

endmodule
