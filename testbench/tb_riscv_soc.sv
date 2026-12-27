// =============================================================================
// Testbench: tb_riscv_soc
// Description: Full processor testbench supporting dynamic program loading via
//              +HEX=<file> and architectural state dump via +DUMP=<file> for
//              automated golden ISS comparison and CPI measurement.
// =============================================================================
`timescale 1ns / 1ps

module tb_riscv_soc;
    logic        clk = 1'b0;
    logic        rst_n;
    always #10 clk = ~clk; // 50 MHz

    logic        halted;
    logic [31:0] halt_code;
    logic [31:0] cycle_count, instret_count, stall_count, flush_count;
    logic        wb_valid_o, wb_we_o, illegal_instr_o;
    logic [31:0] wb_pc_o, wb_wdata_o;
    logic [4:0]  wb_rd_o;

    riscv_soc_top #(
        .IMEM_WORDS (512),
        .DMEM_WORDS (512)
    ) u_soc (
        .clk             (clk),
        .rst_n           (rst_n),
        .imem_wr_en      (1'b0),
        .imem_wr_addr    (32'd0),
        .imem_wr_data    (32'd0),
        .halted          (halted),
        .halt_code       (halt_code),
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

    string hex_file  = "results/fibonacci.hex";
    string dump_file = "results/rtl_dump.txt";
    string vcd_file  = "";

    initial begin
        int fd;
        int cyc;

        void'($value$plusargs("HEX=%s", hex_file));
        void'($value$plusargs("DUMP=%s", dump_file));
        if ($value$plusargs("VCD=%s", vcd_file)) begin
            $dumpfile(vcd_file);
            $dumpvars(0, tb_riscv_soc);
        end

        // Load program hex into instruction memory
        $readmemh(hex_file, u_soc.u_imem.mem);

        rst_n = 1'b0;
        repeat (5) @(posedge clk);
        rst_n = 1'b1;

        cyc = 0;
        while (!halted && cyc < 5000) begin
            @(posedge clk);
            if (illegal_instr_o) begin
                $fatal(1, "ILLEGAL INSTRUCTION DETECTED at cycle %0d!", cyc);
            end
            cyc++;
        end

        if (!halted) begin
            $fatal(1, "TIMEOUT: Program %s did not halt within 5000 cycles!", hex_file);
        end

        // Capture exact cycle & instret at halt (flush remaining WB write)
        begin
            logic [31:0] snap_cycles, snap_instret, snap_stalls, snap_flushes;
            snap_cycles  = cycle_count;
            snap_instret = instret_count + 32'd1; // Include halting SW retiring in WB next cycle
            snap_stalls  = stall_count;
            snap_flushes = flush_count;
            @(posedge clk); // Let any prior WB commit cleanly

            fd = $fopen(dump_file, "w");
            $fwrite(fd, "HALT_CODE %08x\n", halt_code);
            $fwrite(fd, "CYCLES %0d\n", snap_cycles);
            $fwrite(fd, "INSTRET %0d\n", snap_instret);
            $fwrite(fd, "STALLS %0d\n", snap_stalls);
            $fwrite(fd, "FLUSHES %0d\n", snap_flushes);
            $fwrite(fd, "REG 0 00000000\n");
            for (int i = 1; i < 32; i++) begin
                $fwrite(fd, "REG %0d %08x\n", i, u_soc.u_core.u_regfile.regs[i]);
            end
            for (int i = 0; i < 64; i++) begin
                $fwrite(fd, "DMEM %0d %08x\n", i, u_soc.u_dmem.mem[i]);
            end
            $fclose(fd);

            $display("[TB_RISCV] Program=%s HALT_CODE=%0d (0x%08x) Cycles=%0d InstRet=%0d Stalls=%0d Flushes=%0d CPI=%.3f",
                     hex_file, halt_code, halt_code, snap_cycles, snap_instret, snap_stalls, snap_flushes,
                     real'(snap_cycles) / real'(snap_instret));
        end
        $finish;
    end
endmodule
