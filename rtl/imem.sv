// =============================================================================
// Module: imem
// Description: Parameterized Instruction Memory (word-aligned, combinational
//              read for single-cycle IF stage + optional hex init / write port).
// =============================================================================
`timescale 1ns / 1ps

module imem #(
    parameter int    MEM_WORDS = 1024,
    parameter string INIT_FILE = ""
) (
    input  logic        clk,
    input  logic        wr_en,
    input  logic [31:0] wr_addr,
    input  logic [31:0] wr_data,
    input  logic [31:0] addr,
    output logic [31:0] rdata
);
    localparam int ADDR_W = $clog2(MEM_WORDS);
    logic [31:0] mem [0:MEM_WORDS-1];

    initial begin
        for (int i = 0; i < MEM_WORDS; i++) begin
            mem[i] = 32'h0000_0013; // NOP
        end
        if (INIT_FILE != "") begin
            $readmemh(INIT_FILE, mem);
        end
    end

    always_ff @(posedge clk) begin
        if (wr_en) begin
            mem[wr_addr[ADDR_W+1:2]] <= wr_data;
        end
    end

    assign rdata = mem[addr[ADDR_W+1:2]];

endmodule
