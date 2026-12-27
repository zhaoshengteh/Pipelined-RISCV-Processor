// =============================================================================
// Header: rv32i_defs.svh
// Description: Module-scoped RV32I opcodes, ALU operations, and control codes.
//              (Intentionally unguarded so each module receives localparams.)
// =============================================================================

/* verilator lint_off UNUSEDPARAM */
// Base RV32I Opcodes [6:0]
localparam logic [6:0] OP_LUI    = 7'b0110111;
localparam logic [6:0] OP_AUIPC  = 7'b0010111;
localparam logic [6:0] OP_JAL    = 7'b1101111;
localparam logic [6:0] OP_JALR   = 7'b1100111;
localparam logic [6:0] OP_BRANCH = 7'b1100011;
localparam logic [6:0] OP_LOAD   = 7'b0000011;
localparam logic [6:0] OP_STORE  = 7'b0100011;
localparam logic [6:0] OP_OPIMM  = 7'b0010011;
localparam logic [6:0] OP_OP     = 7'b0110011;

// ALU Operation Codes
localparam logic [3:0] ALU_ADD   = 4'd0;
localparam logic [3:0] ALU_SUB   = 4'd1;
localparam logic [3:0] ALU_SLL   = 4'd2;
localparam logic [3:0] ALU_SLT   = 4'd3;
localparam logic [3:0] ALU_SLTU  = 4'd4;
localparam logic [3:0] ALU_XOR   = 4'd5;
localparam logic [3:0] ALU_SRL   = 4'd6;
localparam logic [3:0] ALU_SRA   = 4'd7;
localparam logic [3:0] ALU_OR    = 4'd8;
localparam logic [3:0] ALU_AND   = 4'd9;
localparam logic [3:0] ALU_PASSB = 4'd10;

// ALU Operand A Select
localparam logic [1:0] ALUA_RS1  = 2'd0;
localparam logic [1:0] ALUA_PC   = 2'd1;
localparam logic [1:0] ALUA_ZERO = 2'd2;

// Writeback Mux Select
localparam logic [1:0] WB_ALU    = 2'd0;
localparam logic [1:0] WB_MEM    = 2'd1;
localparam logic [1:0] WB_PC4    = 2'd2;

// Forwarding Mux Select
localparam logic [1:0] FWD_NONE  = 2'd0;
localparam logic [1:0] FWD_MEM   = 2'd1; // From EX/MEM stage
localparam logic [1:0] FWD_WB    = 2'd2; // From MEM/WB stage

// NOP Instruction (addi x0, x0, 0)
localparam logic [31:0] RV_NOP   = 32'h0000_0013;
/* verilator lint_on UNUSEDPARAM */
