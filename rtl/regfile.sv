// =============================================================================
// Module: regfile
// Description: 32 x 32-bit RV32I Register File with x0 hardwired to zero and
//              internal WB-to-ID write-first forwarding bypass.
// =============================================================================
`timescale 1ns / 1ps

module regfile (
    input  logic        clk,
    input  logic        rst_n,

    input  logic [4:0]  rs1_addr,
    input  logic [4:0]  rs2_addr,
    output logic [31:0] rs1_data,
    output logic [31:0] rs2_data,

    input  logic        wr_en,
    input  logic [4:0]  wr_addr,
    input  logic [31:0] wr_data
);
    logic [31:0] regs [1:31];

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            for (int i = 1; i < 32; i++) begin
                regs[i] <= 32'd0;
            end
        end else if (wr_en && (wr_addr != 5'd0)) begin
            regs[wr_addr] <= wr_data;
        end
    end

    // Combinational read with same-cycle write-first bypass
    always_comb begin
        if (rs1_addr == 5'd0)
            rs1_data = 32'd0;
        else if (wr_en && (wr_addr == rs1_addr))
            rs1_data = wr_data;
        else
            rs1_data = regs[rs1_addr];

        if (rs2_addr == 5'd0)
            rs2_data = 32'd0;
        else if (wr_en && (wr_addr == rs2_addr))
            rs2_data = wr_data;
        else
            rs2_data = regs[rs2_addr];
    end

endmodule
