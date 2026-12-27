# Resume Bullet Points — Pipelined RISC-V Processor (RV32I)

- Architected and implemented a synthesizable 5-stage pipelined 32-bit RV32I processor in SystemVerilog supporting all 37 base integer instructions, EX/MEM and MEM/WB data forwarding, WB-to-ID register bypass, load-use hazard stalling, branch/jump flushing, and hardware CPI counters.
- Built a Python two-pass RV32I assembler and Golden Instruction Set Simulator (ISS) co-simulation regression verifying all 32 architectural registers and data memory bit-for-bit across Fibonacci (CPI 1.273), Array Summation (CPI 1.485), Signed Bubble Sort (CPI 1.477), and Hazard Stress (CPI 1.222) benchmarks with zero Verilator `-Wall` lint warnings.
- Synthesized, placed, and timing-closed `riscv_core` in Intel Quartus Prime 18.1 on Cyclone IV E (`EP4CE115F29C7`), fitting in 3,198 logic elements (3% utilization) and 1,723 registers at 60.54 MHz restricted Fmax (+3.481 ns setup slack at 50 MHz).
