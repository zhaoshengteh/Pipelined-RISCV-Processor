// =============================================================================
// Module: riscv_soc_top
// Description: Top-level RV32I Pipelined Processor SoC integrating riscv_core,
//              instruction memory, data memory, and memory-mapped halt/output
//              register at address 0x0000_0FFC for benchmark termination.
// =============================================================================
`timescale 1ns / 1ps

module riscv_soc_top #(
    parameter int    IMEM_WORDS = 512,
    parameter int    DMEM_WORDS = 512,
    parameter string IMEM_INIT  = ""
) (
    input  logic        clk,
    input  logic        rst_n,

    // Optional instruction load port
    input  logic        imem_wr_en,
    input  logic [31:0] imem_wr_addr,
    input  logic [31:0] imem_wr_data,

    // Status & performance outputs
    output logic        halted,
    output logic [31:0] halt_code,
    output logic [31:0] cycle_count,
    output logic [31:0] instret_count,
    output logic [31:0] stall_count,
    output logic [31:0] flush_count,
    output logic        wb_valid_o,
    output logic [31:0] wb_pc_o,
    output logic [4:0]  wb_rd_o,
    output logic [31:0] wb_wdata_o,
    output logic        wb_we_o,
    output logic        illegal_instr_o
);
    logic [31:0] imem_addr, imem_rdata;
    logic        dmem_write, dmem_read;
    logic [2:0]  dmem_funct3;
    logic [31:0] dmem_addr, dmem_wdata, dmem_rdata;

    wire is_halt_write = dmem_write && (dmem_addr == 32'h0000_0FFC);

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            halted    <= 1'b0;
            halt_code <= 32'd0;
        end else if (is_halt_write) begin
            halted    <= 1'b1;
            halt_code <= dmem_wdata;
        end
    end

    imem #(
        .MEM_WORDS (IMEM_WORDS),
        .INIT_FILE (IMEM_INIT)
    ) u_imem (
        .clk     (clk),
        .wr_en   (imem_wr_en),
        .wr_addr (imem_wr_addr),
        .wr_data (imem_wr_data),
        .addr    (imem_addr),
        .rdata   (imem_rdata)
    );

    dmem #(
        .MEM_WORDS (DMEM_WORDS)
    ) u_dmem (
        .clk       (clk),
        .mem_write (dmem_write && !is_halt_write),
        .funct3    (dmem_funct3),
        .addr      (dmem_addr),
        .wdata     (dmem_wdata),
        .rdata     (dmem_rdata)
    );

    riscv_core u_core (
        .clk             (clk),
        .rst_n           (rst_n),
        .imem_addr       (imem_addr),
        .imem_rdata      (imem_rdata),
        .dmem_write      (dmem_write),
        .dmem_read       (dmem_read),
        .dmem_funct3     (dmem_funct3),
        .dmem_addr       (dmem_addr),
        .dmem_wdata      (dmem_wdata),
        .dmem_rdata      (dmem_rdata),
        .cycle_count     (cycle_count),
        .instret_count   (instret_count),
        .stall_count     (stall_count),
        .flush_count     (flush_count),
        .wb_valid_o      (wb_valid_o),
        .wb_pc_o         (wb_pc_o),
        .wb_rd_o         (wb_rd_o),
        .wb_wdata_o      (wb_wdata_o),
        .wb_we_o         (wb_we_o),
        .illegal_instr_o (illegal_instr_o)
    );

endmodule
