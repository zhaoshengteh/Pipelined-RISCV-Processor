# Technical Interview Guide — Pipelined RISC-V Processor (RV32I)

## 1. Architecture Overview & Design Motivation
This processor implements the classic 5-stage in-order RISC-V pipeline (`IF -> ID -> EX -> MEM -> WB`) supporting all 37 base integer RV32I instructions. Designing the core from first principles demonstrates deep mastery of datapath partitioning, hazard mitigation, forwarding priority, control-flow squashing, and golden-model architectural verification.

## 2. How Each Major Module Works
- **`riscv_core.sv`**: Connects the five stages separated by explicit pipeline registers (`IF/ID`, `ID/EX`, `EX/MEM`, `MEM/WB`), plus hardware performance counters (`cycle_count`, `instret_count`, `stall_count`, `flush_count`).
- **`decoder.sv` & `imm_gen.sv`**: Decode all 9 base RV32I opcode groups and sign-extend all 5 RISC-V immediate formats (I, S, B, U, J). Also output `uses_rs1`, `uses_rs2` (preventing false load-use stalls on instructions like `LUI` or `JAL` whose bitfields overlap `rs1`/`rs2`) and `illegal_instr`.
- **`regfile.sv`**: 31×32-bit registers (`x0` hardwired to 0) with synchronous writes and combinational reads implementing **same-cycle WB-to-ID write-first bypass**, eliminating structural register-file hazards between WB and ID.
- **`alu.sv`**: Executes all 10 RV32I ALU operations (`ADD, SUB, SLL, SLT, SLTU, XOR, SRL, SRA, OR, AND`) plus `PASSB` (for `LUI`), and outputs `cmp_eq`, `cmp_lt` (signed), and `cmp_ltu` (unsigned) for EX-stage branch resolution.
- **`forwarding_unit.sv`**: Resolves EX-to-EX (`FWD_MEM`, higher priority) and MEM-to-EX (`FWD_WB`) RAW hazards. Also forwards `exmem_pc4` when a preceding `JAL`/`JALR` writes a link register used immediately by the next instruction.
- **`hazard_unit.sv`**:
  - **Load-Use Stall**: When `ID/EX` is a load (`idex_mem_read`) writing `idex_rd != 0` and the instruction in `ID` actually reads that register (`id_uses_rs1`/`id_uses_rs2`), stalls `PC` and `IF/ID` for 1 cycle and flushes `ID/EX` to a NOP bubble.
  - **Branch/Jump Flush**: Static predict-not-taken. When `ex_branch_taken` fires in EX, overrides any younger stall and flushes both `IF/ID` and `ID/EX` (2-cycle taken-branch penalty).
- **`dmem.sv`**: Little-endian byte-addressable memory supporting `SB/SH/SW` byte-lane writes and sign/zero-extended `LB/LH/LW/LBU/LHU` loads.

## 3. Architectural Limitations (Honest Scope)
- **Supported**: All 37 base RV32I integer instructions (`LUI, AUIPC, JAL, JALR, BEQ, BNE, BLT, BGE, BLTU, BGEU, LB, LH, LW, LBU, LHU, SB, SH, SW, ADDI, SLTI, SLTIU, XORI, ORI, ANDI, SLLI, SRLI, SRAI, ADD, SUB, SLL, SLT, SLTU, XOR, SRL, SRA, OR, AND`).
- **Not Implemented**: `FENCE`/`FENCE.I`, `ECALL`/`EBREAK`, `Zicsr` CSRs, traps/interrupts, misaligned multi-cycle accesses, and `M/A/F/D/C` extensions.

## 4. Real Bugs Caught & Fixed During Development
1. **Async Reset Mixed with Sync Flush in `always_ff`**: Initially wrote `if (!rst_n || flush_idex)` inside `always_ff @(posedge clk or negedge rst_n)` for the `ID/EX` pipeline register. Both Yosys (`Multiple edge sensitive events`) and Intel Quartus Prime (`Error 10200`) rejected it because `flush_idex` is a synchronous control signal, not an async reset. Fixed by separating `if (!rst_n)` from `else if (flush_idex)`.
2. **Module-Scoped Header Guard Pitfall**: Putting `` `ifndef RV32I_DEFS_SVH `` inside an included `localparam` header caused only the first compiled module to receive the definitions. Removing the guard (while keeping `localparam` module-scoped) resolved elaboration across Icarus Verilog, Verilator, Yosys, and Quartus simultaneously.

## 5. Technical Interview Questions & Detailed Answers

1. **Why can't forwarding eliminate a load-use hazard in a classic 5-stage pipeline?**
   Because a load's data is only returned at the end of the **MEM** stage, whereas the immediately following dependent instruction needs that operand at the start of **EX** (the exact same cycle the load is in MEM). You cannot forward backward in time, so you must insert a 1-cycle stall bubble and then forward from `MEM/WB` to `EX`.

2. **Why does `EX/MEM` forwarding have higher priority than `MEM/WB` forwarding?**
   In a sequence like `add x1, x2, x3; add x1, x1, x4; add x5, x1, x6`, both `EX/MEM` and `MEM/WB` write to `x1`. The instruction in `EX/MEM` is newer (closer in program order) and holds the architectural value required by the instruction in `EX`.

3. **What happens if a load-use hazard occurs in ID at the exact same cycle an older branch in EX is taken?**
   The taken branch in EX must **override** the load-use stall! The younger instruction in ID is on the wrong path anyway and is about to be flushed. If `stall_if` were allowed to assert during `ex_branch_taken`, the PC would fail to update to `ex_branch_target` and fetch would hang or jump to the wrong PC.

4. **How do you prevent false load-use stalls on instructions that don't actually read `rs1` or `rs2`?**
   For `LUI` or `JAL`, bits `[19:15]` and `[24:20]` hold immediate payload bits, not register indices. `decoder.sv` explicitly generates `uses_rs1` and `uses_rs2` so `hazard_unit` only stalls when the consumer truly reads the matching register.

5. **Why does `regfile.sv` need internal WB-to-ID write-first forwarding?**
   When instruction `i` is in WB writing `x5` and instruction `i+3` is in ID reading `x5` on the same clock edge, standard synchronous register-file writes wouldn't appear until the next cycle. Combinational bypass (`wr_en && wr_addr == rs_addr`) delivers the fresh WB value to ID in the same cycle.

6. **How is `x0` immutability enforced across the entire pipeline?**
   Three places: (a) `regfile.sv` ignores writes to `wr_addr == 0` and always reads `0` for `raddr == 0`; (b) `forwarding_unit.sv` checks `rd != 5'd0` so a dummy write like `addi x0, x0, 123` is never forwarded as `123` to a subsequent instruction; (c) `hazard_unit.sv` checks `idex_rd != 5'd0` so `lw x0, 0(sp)` never triggers a bogus stall.

7. **Why did `array_sum` (CPI 1.485) have a higher CPI than `fibonacci` (CPI 1.273)?**
   `fibonacci` keeps `a` and `b` in registers (0 load-use stalls; only 16 taken-branch flushes × 2 cycles). `array_sum` executes `lw t3, 0(s0); add a0, a0, t3` inside its loop, incurring 10 load-use stalls plus 19 taken-branch flushes.

8. **How could you reduce the 2-cycle taken-branch penalty?**
   Either (a) move branch comparison into the ID stage (reduces penalty to 1 cycle, at the cost of a longer ID critical path and extra ID-stage forwarding/load-branch stalls), or (b) add a 2-bit Branch Target Buffer (BTB) / backward-taken-forward-not-taken (BTFNT) predictor in IF.

9. **Explain why `JALR` masks bit 0 of the target address (`& 32'hFFFF_FFFE`).**
   Per the RISC-V Unprivileged ISA Specification, `JALR` sets the LSB of `rs1 + imm` to 0 to guarantee at least 2-byte alignment (supporting compressed RVC extensions and preventing odd-byte PCs).

10. **Why is `exmem_fwd_val` muxed between `exmem_alu_res` and `exmem_pc4`?**
    `JAL` and `JALR` write `PC + 4` to `rd` (`WB_PC4`), while their ALU computes the jump target. If the instruction immediately following a `JAL` (at the target) reads `ra`, forwarding `exmem_alu_res` would pass the wrong value; muxing `exmem_pc4` ensures architectural correctness.

11. **Why is `dmem` written synchronously on `posedge clk` while read combinationally in this educational core?**
    Combinational read allows single-cycle MEM latency so data arrives cleanly at the `MEM/WB` register without adding a 6th pipeline stage. For large on-chip FPGA BRAMs (which require registered read addresses), you would either clock BRAM on the negative edge, register the ALU address into BRAM before MEM, or add a dedicated MEM2 stage.

12. **What is the difference between `SRL` and `SRA` in Verilog/SystemVerilog?**
    `SRL` (`>>`) performs logical right shift filling MSBs with zeros. `SRA` (`>>>`) performs arithmetic right shift replicating the sign bit—**only when the left operand is explicitly `$signed(a)`**! Forgetting `$signed()` makes `>>>` behave identically to `>>`, a classic RTL bug.

13. **How does your verification strategy prove architectural correctness beyond checking a single return value?**
    `verification/run_regression.py` runs an independent Python Golden RV32I ISS on the exact same `.hex` machine code, simulates the RTL core in Icarus Verilog, and compares **all 32 registers, all 64 DMEM words, and the halt code bit-for-bit** across Fibonacci, Array Sum, Bubble Sort, and Hazard Stress benchmarks.

14. **Why does `riscv_core` typically have a lower Fmax than a simple peripheral like UART?**
    The EX stage critical path passes through forwarding muxes -> ALU operand mux -> 32-bit adder/shifter/comparator -> branch resolution -> PC mux, plus the combinational register file read/decoder path in ID. Deepening the pipeline or registering BRAM outputs raises Fmax.

15. **How would you add a single-cycle `MUL` instruction from the RV32M extension?**
    Add a 32×32 signed/unsigned multiplier in EX (mapping to four 18×18 FPGA DSP blocks), or a 2-stage pipelined multiplier with a 1-cycle stall on back-to-back dependent consumers to avoid degrading Fmax.
