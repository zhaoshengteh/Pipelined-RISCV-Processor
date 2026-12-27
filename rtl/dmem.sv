// =============================================================================
// Module: dmem
// Description: Parameterized 32-bit Data Memory supporting byte, halfword, and
//              word loads/stores (LB, LH, LW, LBU, LHU, SB, SH, SW) in
//              little-endian format.
// =============================================================================
`timescale 1ns / 1ps

module dmem #(
    parameter int    MEM_WORDS = 1024,
    parameter string INIT_FILE = ""
) (
    input  logic        clk,
    input  logic        mem_write,
    input  logic [2:0]  funct3,
    input  logic [31:0] addr,
    input  logic [31:0] wdata,
    output logic [31:0] rdata
);
    localparam int ADDR_W = $clog2(MEM_WORDS);
    logic [31:0] mem [0:MEM_WORDS-1];

    wire [ADDR_W-1:0] word_idx = addr[ADDR_W+1:2];
    wire [1:0]        byte_off = addr[1:0];
    wire [31:0]       raw_word = mem[word_idx];

    initial begin
        for (int i = 0; i < MEM_WORDS; i++) begin
            mem[i] = 32'd0;
        end
        if (INIT_FILE != "") begin
            $readmemh(INIT_FILE, mem);
        end
    end

    // Synchronous write with byte/halfword/word lane selection
    always_ff @(posedge clk) begin
        if (mem_write) begin
            case (funct3)
                3'b000: begin // SB
                    case (byte_off)
                        2'd0: mem[word_idx][7:0]   <= wdata[7:0];
                        2'd1: mem[word_idx][15:8]  <= wdata[7:0];
                        2'd2: mem[word_idx][23:16] <= wdata[7:0];
                        2'd3: mem[word_idx][31:24] <= wdata[7:0];
                    endcase
                end
                3'b001: begin // SH
                    if (byte_off[1] == 1'b0)
                        mem[word_idx][15:0]  <= wdata[15:0];
                    else
                        mem[word_idx][31:16] <= wdata[15:0];
                end
                3'b010: begin // SW
                    mem[word_idx] <= wdata;
                end
                default: ;
            endcase
        end
    end

    // Combinational read with sign/zero extension
    logic [7:0]  sel_byte;
    logic [15:0] sel_half;

    always_comb begin
        case (byte_off)
            2'd0: sel_byte = raw_word[7:0];
            2'd1: sel_byte = raw_word[15:8];
            2'd2: sel_byte = raw_word[23:16];
            2'd3: sel_byte = raw_word[31:24];
        endcase
        sel_half = byte_off[1] ? raw_word[31:16] : raw_word[15:0];

        case (funct3)
            3'b000:  rdata = {{24{sel_byte[7]}}, sel_byte};  // LB
            3'b001:  rdata = {{16{sel_half[15]}}, sel_half}; // LH
            3'b010:  rdata = raw_word;                       // LW
            3'b100:  rdata = {24'd0, sel_byte};              // LBU
            3'b101:  rdata = {16'd0, sel_half};              // LHU
            default: rdata = raw_word;
        endcase
    end

endmodule
