// =============================================================================
// Module: riscv_core
// Description: 5-stage pipelined 32-bit RV32I processor core (IF-ID-EX-MEM-WB)
//              with EX/MEM and MEM/WB data forwarding, load-use hazard stalling,
//              branch/jump flushing, and hardware cycle/instret/stall/flush
//              performance counters.
// =============================================================================
`timescale 1ns / 1ps

module riscv_core #(
    parameter logic [31:0] RESET_PC = 32'h0000_0000
) (
    input  logic        clk,
    input  logic        rst_n,

    // Instruction memory interface
    output logic [31:0] imem_addr,
    input  logic [31:0] imem_rdata,

    // Data memory interface
    output logic        dmem_write,
    output logic        dmem_read,
    output logic [2:0]  dmem_funct3,
    output logic [31:0] dmem_addr,
    output logic [31:0] dmem_wdata,
    input  logic [31:0] dmem_rdata,

    // Performance counters
    output logic [31:0] cycle_count,
    output logic [31:0] instret_count,
    output logic [31:0] stall_count,
    output logic [31:0] flush_count,

    // Retirement / debug probe
    output logic        wb_valid_o,
    output logic [31:0] wb_pc_o,
    output logic [4:0]  wb_rd_o,
    output logic [31:0] wb_wdata_o,
    output logic        wb_we_o,
    output logic        illegal_instr_o
);
    `include "rv32i_defs.svh"

    // =========================================================================
    // Pipeline Control & Hazard Signals
    // =========================================================================
    logic        stall_if, stall_id, flush_ifid, flush_idex;
    logic [1:0]  fwd_a, fwd_b;
    logic        ex_branch_taken;
    logic [31:0] ex_branch_target;

    // =========================================================================
    // STAGE 1: Instruction Fetch (IF)
    // =========================================================================
    logic [31:0] pc;
    wire  [31:0] pc_plus4 = pc + 32'd4;
    wire  [31:0] pc_next  = ex_branch_taken ? ex_branch_target : pc_plus4;

    assign imem_addr = pc;

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            pc <= RESET_PC;
        end else if (!stall_if) begin
            pc <= pc_next;
        end
    end

    // IF/ID Pipeline Register
    logic        ifid_valid;
    logic [31:0] ifid_pc;
    logic [31:0] ifid_pc4;
    logic [31:0] ifid_instr;

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            ifid_valid <= 1'b0;
            ifid_pc    <= RESET_PC;
            ifid_pc4   <= RESET_PC + 32'd4;
            ifid_instr <= RV_NOP;
        end else if (flush_ifid) begin
            ifid_valid <= 1'b0;
            ifid_pc    <= 32'd0;
            ifid_pc4   <= 32'd0;
            ifid_instr <= RV_NOP;
        end else if (!stall_id) begin
            ifid_valid <= 1'b1;
            ifid_pc    <= pc;
            ifid_pc4   <= pc_plus4;
            ifid_instr <= imem_rdata;
        end
    end

    // =========================================================================
    // STAGE 2: Instruction Decode (ID)
    // =========================================================================
    wire [4:0]  id_rs1 = ifid_instr[19:15];
    wire [4:0]  id_rs2 = ifid_instr[24:20];
    wire [4:0]  id_rd  = ifid_instr[11:7];

    logic [3:0]  id_alu_op;
    logic [1:0]  id_alu_src_a;
    logic        id_alu_src_b;
    logic        id_reg_write;
    logic        id_mem_read;
    logic        id_mem_write;
    logic [2:0]  id_funct3;
    logic [1:0]  id_wb_sel;
    logic        id_is_branch;
    logic        id_is_jal;
    logic        id_is_jalr;
    logic        id_uses_rs1;
    logic        id_uses_rs2;
    logic        id_illegal;
    logic [31:0] id_imm;
    logic [31:0] id_rs1_data, id_rs2_data;

    // WB signals declared ahead for regfile writeback
    logic        memwb_valid;
    logic [31:0] memwb_pc;
    logic [31:0] memwb_pc4;
    logic [31:0] memwb_alu_res;
    logic [31:0] memwb_mem_rdata;
    logic [4:0]  memwb_rd;
    logic        memwb_reg_write;
    logic [1:0]  memwb_wb_sel;
    logic [31:0] wb_wdata;

    decoder u_decoder (
        .instr         (ifid_instr),
        .alu_op        (id_alu_op),
        .alu_src_a     (id_alu_src_a),
        .alu_src_b     (id_alu_src_b),
        .reg_write     (id_reg_write),
        .mem_read      (id_mem_read),
        .mem_write     (id_mem_write),
        .funct3        (id_funct3),
        .wb_sel        (id_wb_sel),
        .is_branch     (id_is_branch),
        .is_jal        (id_is_jal),
        .is_jalr       (id_is_jalr),
        .uses_rs1      (id_uses_rs1),
        .uses_rs2      (id_uses_rs2),
        .illegal_instr (id_illegal)
    );

    imm_gen u_imm_gen (
        .instr (ifid_instr),
        .imm   (id_imm)
    );

    regfile u_regfile (
        .clk      (clk),
        .rst_n    (rst_n),
        .rs1_addr (id_rs1),
        .rs2_addr (id_rs2),
        .rs1_data (id_rs1_data),
        .rs2_data (id_rs2_data),
        .wr_en    (memwb_reg_write && memwb_valid),
        .wr_addr  (memwb_rd),
        .wr_data  (wb_wdata)
    );

    // ID/EX Pipeline Register
    logic        idex_valid;
    logic [31:0] idex_pc;
    logic [31:0] idex_pc4;
    logic [31:0] idex_rs1_data;
    logic [31:0] idex_rs2_data;
    logic [31:0] idex_imm;
    logic [4:0]  idex_rs1;
    logic [4:0]  idex_rs2;
    logic [4:0]  idex_rd;
    logic [3:0]  idex_alu_op;
    logic [1:0]  idex_alu_src_a;
    logic        idex_alu_src_b;
    logic        idex_reg_write;
    logic        idex_mem_read;
    logic        idex_mem_write;
    logic [2:0]  idex_funct3;
    logic [1:0]  idex_wb_sel;
    logic        idex_is_branch;
    logic        idex_is_jal;
    logic        idex_is_jalr;
    logic        idex_illegal;

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            idex_valid     <= 1'b0;
            idex_pc        <= 32'd0;
            idex_pc4       <= 32'd0;
            idex_rs1_data  <= 32'd0;
            idex_rs2_data  <= 32'd0;
            idex_imm       <= 32'd0;
            idex_rs1       <= 5'd0;
            idex_rs2       <= 5'd0;
            idex_rd        <= 5'd0;
            idex_alu_op    <= ALU_ADD;
            idex_alu_src_a <= ALUA_RS1;
            idex_alu_src_b <= 1'b0;
            idex_reg_write <= 1'b0;
            idex_mem_read  <= 1'b0;
            idex_mem_write <= 1'b0;
            idex_funct3    <= 3'd0;
            idex_wb_sel    <= WB_ALU;
            idex_is_branch <= 1'b0;
            idex_is_jal    <= 1'b0;
            idex_is_jalr   <= 1'b0;
            idex_illegal   <= 1'b0;
        end else if (flush_idex) begin
            idex_valid     <= 1'b0;
            idex_pc        <= 32'd0;
            idex_pc4       <= 32'd0;
            idex_rs1_data  <= 32'd0;
            idex_rs2_data  <= 32'd0;
            idex_imm       <= 32'd0;
            idex_rs1       <= 5'd0;
            idex_rs2       <= 5'd0;
            idex_rd        <= 5'd0;
            idex_alu_op    <= ALU_ADD;
            idex_alu_src_a <= ALUA_RS1;
            idex_alu_src_b <= 1'b0;
            idex_reg_write <= 1'b0;
            idex_mem_read  <= 1'b0;
            idex_mem_write <= 1'b0;
            idex_funct3    <= 3'd0;
            idex_wb_sel    <= WB_ALU;
            idex_is_branch <= 1'b0;
            idex_is_jal    <= 1'b0;
            idex_is_jalr   <= 1'b0;
            idex_illegal   <= 1'b0;
        end else begin
            idex_valid     <= ifid_valid;
            idex_pc        <= ifid_pc;
            idex_pc4       <= ifid_pc4;
            idex_rs1_data  <= id_rs1_data;
            idex_rs2_data  <= id_rs2_data;
            idex_imm       <= id_imm;
            idex_rs1       <= id_rs1;
            idex_rs2       <= id_rs2;
            idex_rd        <= id_rd;
            idex_alu_op    <= id_alu_op;
            idex_alu_src_a <= id_alu_src_a;
            idex_alu_src_b <= id_alu_src_b;
            idex_reg_write <= ifid_valid && id_reg_write && !id_illegal;
            idex_mem_read  <= ifid_valid && id_mem_read  && !id_illegal;
            idex_mem_write <= ifid_valid && id_mem_write && !id_illegal;
            idex_funct3    <= id_funct3;
            idex_wb_sel    <= id_wb_sel;
            idex_is_branch <= ifid_valid && id_is_branch && !id_illegal;
            idex_is_jal    <= ifid_valid && id_is_jal    && !id_illegal;
            idex_is_jalr   <= ifid_valid && id_is_jalr   && !id_illegal;
            idex_illegal   <= ifid_valid && id_illegal;
        end
    end

    // =========================================================================
    // STAGE 3: Execute (EX)
    // =========================================================================
    logic        exmem_valid;
    logic [31:0] exmem_pc;
    logic [31:0] exmem_pc4;
    logic [31:0] exmem_alu_res;
    logic [31:0] exmem_rs2_data;
    logic [4:0]  exmem_rd;
    logic        exmem_reg_write;
    logic        exmem_mem_read;
    logic        exmem_mem_write;
    logic [2:0]  exmem_funct3;
    logic [1:0]  exmem_wb_sel;

    // Forwarding value from EX/MEM (handles JAL/JALR PC+4 writes too)
    wire [31:0] exmem_fwd_val = (exmem_wb_sel == WB_PC4) ? exmem_pc4 : exmem_alu_res;

    forwarding_unit u_fwd (
        .idex_rs1        (idex_rs1),
        .idex_rs2        (idex_rs2),
        .exmem_reg_write (exmem_reg_write && exmem_valid),
        .exmem_rd        (exmem_rd),
        .memwb_reg_write (memwb_reg_write && memwb_valid),
        .memwb_rd        (memwb_rd),
        .fwd_a           (fwd_a),
        .fwd_b           (fwd_b)
    );

    logic [31:0] ex_rs1_fwd, ex_rs2_fwd;
    always_comb begin
        case (fwd_a)
            FWD_MEM: ex_rs1_fwd = exmem_fwd_val;
            FWD_WB:  ex_rs1_fwd = wb_wdata;
            default: ex_rs1_fwd = idex_rs1_data;
        endcase
        case (fwd_b)
            FWD_MEM: ex_rs2_fwd = exmem_fwd_val;
            FWD_WB:  ex_rs2_fwd = wb_wdata;
            default: ex_rs2_fwd = idex_rs2_data;
        endcase
    end

    logic [31:0] alu_in_a, alu_in_b;
    always_comb begin
        case (idex_alu_src_a)
            ALUA_PC:   alu_in_a = idex_pc;
            ALUA_ZERO: alu_in_a = 32'd0;
            default:   alu_in_a = ex_rs1_fwd;
        endcase
        alu_in_b = idex_alu_src_b ? idex_imm : ex_rs2_fwd;
    end

    logic [31:0] ex_alu_res;
    logic        ex_cmp_eq, ex_cmp_lt, ex_cmp_ltu;

    alu u_alu (
        .a       (alu_in_a),
        .b       (alu_in_b),
        .alu_op  (idex_alu_op),
        .result  (ex_alu_res),
        .cmp_eq  (ex_cmp_eq),
        .cmp_lt  (ex_cmp_lt),
        .cmp_ltu (ex_cmp_ltu)
    );

    // Branch / Jump Resolution
    logic branch_cond_met;
    always_comb begin
        case (idex_funct3)
            3'b000:  branch_cond_met =  ex_cmp_eq;   // BEQ
            3'b001:  branch_cond_met = !ex_cmp_eq;   // BNE
            3'b100:  branch_cond_met =  ex_cmp_lt;   // BLT
            3'b101:  branch_cond_met = !ex_cmp_lt;   // BGE
            3'b110:  branch_cond_met =  ex_cmp_ltu;  // BLTU
            3'b111:  branch_cond_met = !ex_cmp_ltu;  // BGEU
            default: branch_cond_met = 1'b0;
        endcase

        ex_branch_taken = idex_valid &&
                          (idex_is_jal || idex_is_jalr || (idex_is_branch && branch_cond_met));

        if (idex_is_jalr) begin
            ex_branch_target = (ex_rs1_fwd + idex_imm) & 32'hFFFF_FFFE;
        end else begin
            ex_branch_target = idex_pc + idex_imm;
        end
    end

    hazard_unit u_hazard (
        .idex_mem_read   (idex_mem_read && idex_valid),
        .idex_rd         (idex_rd),
        .ifid_rs1        (id_rs1),
        .ifid_rs2        (id_rs2),
        .id_uses_rs1     (id_uses_rs1 && ifid_valid),
        .id_uses_rs2     (id_uses_rs2 && ifid_valid),
        .ex_branch_taken (ex_branch_taken),
        .stall_if        (stall_if),
        .stall_id        (stall_id),
        .flush_ifid      (flush_ifid),
        .flush_idex      (flush_idex)
    );

    // EX/MEM Pipeline Register
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            exmem_valid     <= 1'b0;
            exmem_pc        <= 32'd0;
            exmem_pc4       <= 32'd0;
            exmem_alu_res   <= 32'd0;
            exmem_rs2_data  <= 32'd0;
            exmem_rd        <= 5'd0;
            exmem_reg_write <= 1'b0;
            exmem_mem_read  <= 1'b0;
            exmem_mem_write <= 1'b0;
            exmem_funct3    <= 3'd0;
            exmem_wb_sel    <= WB_ALU;
        end else begin
            exmem_valid     <= idex_valid;
            exmem_pc        <= idex_pc;
            exmem_pc4       <= idex_pc4;
            exmem_alu_res   <= ex_alu_res;
            exmem_rs2_data  <= ex_rs2_fwd;
            exmem_rd        <= idex_rd;
            exmem_reg_write <= idex_reg_write;
            exmem_mem_read  <= idex_mem_read;
            exmem_mem_write <= idex_mem_write;
            exmem_funct3    <= idex_funct3;
            exmem_wb_sel    <= idex_wb_sel;
        end
    end

    // =========================================================================
    // STAGE 4: Memory Access (MEM)
    // =========================================================================
    assign dmem_write  = exmem_mem_write && exmem_valid;
    assign dmem_read   = exmem_mem_read  && exmem_valid;
    assign dmem_funct3 = exmem_funct3;
    assign dmem_addr   = exmem_alu_res;
    assign dmem_wdata  = exmem_rs2_data;

    // MEM/WB Pipeline Register
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            memwb_valid     <= 1'b0;
            memwb_pc        <= 32'd0;
            memwb_pc4       <= 32'd0;
            memwb_alu_res   <= 32'd0;
            memwb_mem_rdata <= 32'd0;
            memwb_rd        <= 5'd0;
            memwb_reg_write <= 1'b0;
            memwb_wb_sel    <= WB_ALU;
        end else begin
            memwb_valid     <= exmem_valid;
            memwb_pc        <= exmem_pc;
            memwb_pc4       <= exmem_pc4;
            memwb_alu_res   <= exmem_alu_res;
            memwb_mem_rdata <= dmem_rdata;
            memwb_rd        <= exmem_rd;
            memwb_reg_write <= exmem_reg_write;
            memwb_wb_sel    <= exmem_wb_sel;
        end
    end

    // =========================================================================
    // STAGE 5: Writeback (WB)
    // =========================================================================
    always_comb begin
        case (memwb_wb_sel)
            WB_MEM:  wb_wdata = memwb_mem_rdata;
            WB_PC4:  wb_wdata = memwb_pc4;
            default: wb_wdata = memwb_alu_res;
        endcase
    end

    assign wb_valid_o      = memwb_valid;
    assign wb_pc_o         = memwb_pc;
    assign wb_rd_o         = memwb_rd;
    assign wb_wdata_o      = wb_wdata;
    assign wb_we_o         = memwb_reg_write && memwb_valid && (memwb_rd != 5'd0);
    assign illegal_instr_o = idex_illegal;

    // =========================================================================
    // Hardware Performance Counters (Cycle, InstRet, Stalls, Flushes)
    // =========================================================================
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            cycle_count   <= 32'd0;
            instret_count <= 32'd0;
            stall_count   <= 32'd0;
            flush_count   <= 32'd0;
        end else begin
            cycle_count <= cycle_count + 32'd1;
            if (memwb_valid)     instret_count <= instret_count + 32'd1;
            if (stall_if)        stall_count   <= stall_count   + 32'd1;
            if (ex_branch_taken) flush_count   <= flush_count   + 32'd1;
        end
    end

endmodule
