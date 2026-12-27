// =============================================================================
// Testbench: tb_units
// Description: Self-checking unit tests for ALU, regfile, decoder,
//              forwarding_unit, and hazard_unit.
// =============================================================================
`timescale 1ns / 1ps

module tb_units;
    `include "../rtl/rv32i_defs.svh"

    logic clk = 1'b0;
    logic rst_n = 1'b0;
    always #5 clk = ~clk;

    int pass_cnt = 0;
    int fail_cnt = 0;

    // 1. ALU under test
    logic [31:0] alu_a, alu_b, alu_res;
    logic [3:0]  alu_op;
    logic        cmp_eq, cmp_lt, cmp_ltu;
    alu u_alu (.a(alu_a), .b(alu_b), .alu_op(alu_op), .result(alu_res), .cmp_eq(cmp_eq), .cmp_lt(cmp_lt), .cmp_ltu(cmp_ltu));

    // 2. Register file under test
    logic [4:0]  rf_rs1, rf_rs2, rf_rd;
    logic        rf_we;
    logic [31:0] rf_wd, rf_d1, rf_d2;
    regfile u_rf (.clk(clk), .rst_n(rst_n), .rs1_addr(rf_rs1), .rs2_addr(rf_rs2),
                  .rs1_data(rf_d1), .rs2_data(rf_d2), .wr_en(rf_we), .wr_addr(rf_rd), .wr_data(rf_wd));

    // 3. Forwarding unit under test
    logic [4:0] f_rs1, f_rs2, f_em_rd, f_mw_rd;
    logic       f_em_we, f_mw_we;
    logic [1:0] fwd_a, fwd_b;
    forwarding_unit u_fwd (.idex_rs1(f_rs1), .idex_rs2(f_rs2), .exmem_reg_write(f_em_we), .exmem_rd(f_em_rd),
                           .memwb_reg_write(f_mw_we), .memwb_rd(f_mw_rd), .fwd_a(fwd_a), .fwd_b(fwd_b));

    // 4. Hazard unit under test
    logic       h_mem_rd, h_u1, h_u2, h_br;
    logic [4:0] h_rd, h_rs1, h_rs2;
    logic       st_if, st_id, fl_ifid, fl_idex;
    hazard_unit u_haz (.idex_mem_read(h_mem_rd), .idex_rd(h_rd), .ifid_rs1(h_rs1), .ifid_rs2(h_rs2),
                       .id_uses_rs1(h_u1), .id_uses_rs2(h_u2), .ex_branch_taken(h_br),
                       .stall_if(st_if), .stall_id(st_id), .flush_ifid(fl_ifid), .flush_idex(fl_idex));

    task automatic check32(input string name, input logic [31:0] got, input logic [31:0] exp);
        if (got === exp) pass_cnt++;
        else begin $display("FAIL [%s]: got=0x%08h exp=0x%08h", name, got, exp); fail_cnt++; end
    endtask

    initial begin
        // ALU Tests
        alu_a = 32'd15; alu_b = 32'd27; alu_op = ALU_ADD; #1; check32("ALU_ADD", alu_res, 32'd42);
        alu_a = 32'd10; alu_b = 32'd25; alu_op = ALU_SUB; #1; check32("ALU_SUB", alu_res, 32'hFFFF_FFF1);
        alu_a = 32'hFFFF_FFF0; alu_b = 32'd2; alu_op = ALU_SRA; #1; check32("ALU_SRA", alu_res, 32'hFFFF_FFFC);
        alu_a = 32'hFFFF_FFF0; alu_b = 32'd2; alu_op = ALU_SRL; #1; check32("ALU_SRL", alu_res, 32'h3FFF_FFFC);
        alu_a = 32'hFFFF_FFFF; alu_b = 32'd1; alu_op = ALU_SLT; #1; check32("ALU_SLT", alu_res, 32'd1);
        alu_a = 32'hFFFF_FFFF; alu_b = 32'd1; alu_op = ALU_SLTU; #1; check32("ALU_SLTU", alu_res, 32'd0);
        alu_a = 32'hAA55_00FF; alu_b = 32'h0F0F_F0F0; alu_op = ALU_XOR; #1; check32("ALU_XOR", alu_res, 32'hA55A_F00F);

        // Register File Tests (x0 immutability + write-first bypass)
        rf_we = 1'b0; rf_rd = 5'd0; rf_wd = 32'd0; rf_rs1 = 5'd0; rf_rs2 = 5'd0;
        repeat (2) @(posedge clk);
        rst_n = 1'b1;
        @(negedge clk);
        rf_we = 1'b1; rf_rd = 5'd0; rf_wd = 32'hDEAD_BEEF; rf_rs1 = 5'd0; #1;
        check32("RF_X0_BYPASS", rf_d1, 32'd0);
        @(posedge clk); @(negedge clk);
        rf_we = 1'b0; #1;
        check32("RF_X0_STORED", rf_d1, 32'd0);

        rf_we = 1'b1; rf_rd = 5'd5; rf_wd = 32'hCAFE_BABE; rf_rs1 = 5'd5; #1;
        check32("RF_WB_ID_BYPASS", rf_d1, 32'hCAFE_BABE);
        @(posedge clk); @(negedge clk);
        rf_we = 1'b0; #1;
        check32("RF_STORED_X5", rf_d1, 32'hCAFE_BABE);

        // Forwarding priority test (EX/MEM must beat MEM/WB)
        f_rs1 = 5'd3; f_rs2 = 5'd4;
        f_em_we = 1'b1; f_em_rd = 5'd3;
        f_mw_we = 1'b1; f_mw_rd = 5'd3;
        #1;
        if (fwd_a === FWD_MEM && fwd_b === FWD_NONE) pass_cnt++;
        else begin $display("FAIL [FWD_PRIO]"); fail_cnt++; end

        // Hazard detection: Load-use stall vs Branch flush priority
        h_mem_rd = 1'b1; h_rd = 5'd7; h_rs1 = 5'd7; h_rs2 = 5'd0; h_u1 = 1'b1; h_u2 = 1'b0; h_br = 1'b0; #1;
        if (st_if && st_id && !fl_ifid && fl_idex) pass_cnt++;
        else begin $display("FAIL [HAZ_LOAD_USE]"); fail_cnt++; end

        h_br = 1'b1; #1;
        if (!st_if && !st_id && fl_ifid && fl_idex) pass_cnt++;
        else begin $display("FAIL [HAZ_BR_OVERRIDE]"); fail_cnt++; end

        $display("=============================================");
        $display("TB_UNITS RESULT: PASS=%0d, FAIL=%0d", pass_cnt, fail_cnt);
        $display("=============================================");
        if (fail_cnt != 0) $fatal(1, "TB_UNITS FAILED");
        $finish;
    end
endmodule
