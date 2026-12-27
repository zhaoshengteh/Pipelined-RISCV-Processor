// =============================================================================
// Module: decoder
// Description: RV32I instruction control decoder generating datapath control
//              signals and source-register usage flags for hazard detection.
// =============================================================================
`timescale 1ns / 1ps

module decoder (
    /* verilator lint_off UNUSEDSIGNAL */
    input  logic [31:0] instr,
    /* verilator lint_on UNUSEDSIGNAL */

    output logic [3:0]  alu_op,
    output logic [1:0]  alu_src_a,
    output logic        alu_src_b,     // 0: rs2, 1: imm
    output logic        reg_write,
    output logic        mem_read,
    output logic        mem_write,
    output logic [2:0]  funct3,
    output logic [1:0]  wb_sel,
    output logic        is_branch,
    output logic        is_jal,
    output logic        is_jalr,
    output logic        uses_rs1,
    output logic        uses_rs2,
    output logic        illegal_instr
);
    `include "rv32i_defs.svh"

    wire [6:0] opcode = instr[6:0];
    wire [6:0] funct7 = instr[31:25];
    assign     funct3 = instr[14:12];

    always_comb begin
        alu_op        = ALU_ADD;
        alu_src_a     = ALUA_RS1;
        alu_src_b     = 1'b0;
        reg_write     = 1'b0;
        mem_read      = 1'b0;
        mem_write     = 1'b0;
        wb_sel        = WB_ALU;
        is_branch     = 1'b0;
        is_jal        = 1'b0;
        is_jalr       = 1'b0;
        uses_rs1      = 1'b0;
        uses_rs2      = 1'b0;
        illegal_instr = 1'b0;

        case (opcode)
            OP_LUI: begin
                alu_op    = ALU_PASSB;
                alu_src_a = ALUA_ZERO;
                alu_src_b = 1'b1;
                reg_write = 1'b1;
                wb_sel    = WB_ALU;
            end

            OP_AUIPC: begin
                alu_op    = ALU_ADD;
                alu_src_a = ALUA_PC;
                alu_src_b = 1'b1;
                reg_write = 1'b1;
                wb_sel    = WB_ALU;
            end

            OP_JAL: begin
                alu_op    = ALU_ADD;
                alu_src_a = ALUA_PC;
                alu_src_b = 1'b1;
                reg_write = 1'b1;
                wb_sel    = WB_PC4;
                is_jal    = 1'b1;
            end

            OP_JALR: begin
                alu_op    = ALU_ADD;
                alu_src_a = ALUA_RS1;
                alu_src_b = 1'b1;
                reg_write = 1'b1;
                wb_sel    = WB_PC4;
                is_jalr   = 1'b1;
                uses_rs1  = 1'b1;
            end

            OP_BRANCH: begin
                alu_op    = ALU_SUB;
                alu_src_a = ALUA_RS1;
                alu_src_b = 1'b0;
                is_branch = 1'b1;
                uses_rs1  = 1'b1;
                uses_rs2  = 1'b1;
                if (funct3 == 3'b010 || funct3 == 3'b011) illegal_instr = 1'b1;
            end

            OP_LOAD: begin
                alu_op    = ALU_ADD;
                alu_src_a = ALUA_RS1;
                alu_src_b = 1'b1;
                reg_write = 1'b1;
                mem_read  = 1'b1;
                wb_sel    = WB_MEM;
                uses_rs1  = 1'b1;
                if (funct3 == 3'b011 || funct3 == 3'b110 || funct3 == 3'b111)
                    illegal_instr = 1'b1;
            end

            OP_STORE: begin
                alu_op    = ALU_ADD;
                alu_src_a = ALUA_RS1;
                alu_src_b = 1'b1;
                mem_write = 1'b1;
                uses_rs1  = 1'b1;
                uses_rs2  = 1'b1;
                if (funct3 > 3'b010) illegal_instr = 1'b1;
            end

            OP_OPIMM: begin
                alu_src_a = ALUA_RS1;
                alu_src_b = 1'b1;
                reg_write = 1'b1;
                wb_sel    = WB_ALU;
                uses_rs1  = 1'b1;
                case (funct3)
                    3'b000: alu_op = ALU_ADD;
                    3'b010: alu_op = ALU_SLT;
                    3'b011: alu_op = ALU_SLTU;
                    3'b100: alu_op = ALU_XOR;
                    3'b110: alu_op = ALU_OR;
                    3'b111: alu_op = ALU_AND;
                    3'b001: begin
                        alu_op = ALU_SLL;
                        if (funct7 != 7'b0000000) illegal_instr = 1'b1;
                    end
                    3'b101: begin
                        if (funct7 == 7'b0000000)      alu_op = ALU_SRL;
                        else if (funct7 == 7'b0100000) alu_op = ALU_SRA;
                        else                           illegal_instr = 1'b1;
                    end
                    default: illegal_instr = 1'b1;
                endcase
            end

            OP_OP: begin
                alu_src_a = ALUA_RS1;
                alu_src_b = 1'b0;
                reg_write = 1'b1;
                wb_sel    = WB_ALU;
                uses_rs1  = 1'b1;
                uses_rs2  = 1'b1;
                case ({funct7, funct3})
                    {7'b0000000, 3'b000}: alu_op = ALU_ADD;
                    {7'b0100000, 3'b000}: alu_op = ALU_SUB;
                    {7'b0000000, 3'b001}: alu_op = ALU_SLL;
                    {7'b0000000, 3'b010}: alu_op = ALU_SLT;
                    {7'b0000000, 3'b011}: alu_op = ALU_SLTU;
                    {7'b0000000, 3'b100}: alu_op = ALU_XOR;
                    {7'b0000000, 3'b101}: alu_op = ALU_SRL;
                    {7'b0100000, 3'b101}: alu_op = ALU_SRA;
                    {7'b0000000, 3'b110}: alu_op = ALU_OR;
                    {7'b0000000, 3'b111}: alu_op = ALU_AND;
                    default:              illegal_instr = 1'b1;
                endcase
            end

            default: begin
                illegal_instr = 1'b1;
            end
        endcase
    end

endmodule
