// =============================================================================
// Module: hazard_unit
// Description: Detects load-use data hazards (1-cycle pipeline stall) and
//              taken branch/jump control hazards (2-cycle IF/ID + ID/EX flush).
// =============================================================================
`timescale 1ns / 1ps

module hazard_unit (
    // Load-use check between ID/EX (load) and IF/ID (consumer)
    input  logic       idex_mem_read,
    input  logic [4:0] idex_rd,
    input  logic [4:0] ifid_rs1,
    input  logic [4:0] ifid_rs2,
    input  logic       id_uses_rs1,
    input  logic       id_uses_rs2,

    // Control transfer resolved in EX stage
    input  logic       ex_branch_taken,

    output logic       stall_if,
    output logic       stall_id,
    output logic       flush_ifid,
    output logic       flush_idex
);
    logic load_use_hazard;

    always_comb begin
        load_use_hazard = idex_mem_read && (idex_rd != 5'd0) &&
                          ((id_uses_rs1 && (idex_rd == ifid_rs1)) ||
                           (id_uses_rs2 && (idex_rd == ifid_rs2)));

        stall_if   = 1'b0;
        stall_id   = 1'b0;
        flush_ifid = 1'b0;
        flush_idex = 1'b0;

        if (ex_branch_taken) begin
            // Control hazard overrides load-use stall in younger stages
            flush_ifid = 1'b1;
            flush_idex = 1'b1;
        end else if (load_use_hazard) begin
            stall_if   = 1'b1;
            stall_id   = 1'b1;
            flush_idex = 1'b1; // Insert NOP bubble into EX stage
        end
    end

endmodule
