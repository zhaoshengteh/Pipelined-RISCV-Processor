# Pipelined 32-bit RISC-V Processor (RV32I)

A ground-up, synthesizable **5-stage pipelined 32-bit RV32I processor** (`IF -> ID -> EX -> MEM -> WB`) written in SystemVerilog with full EX/MEM and MEM/WB data forwarding, WB-to-ID register-file bypass, load-use hazard stalling, taken-branch/jump flushing, hardware CPI performance counters, a custom two-pass Python RV32I assembler, and a bit-exact Python Golden Instruction Set Simulator (ISS).

## Engineering Problem Solved
Building a pipelined CPU requires resolving data dependencies (`RAW` hazards across ALU and load instructions) and control hazards (branches/jumps) without sacrificing clock frequency or corrupting architectural state. This project demonstrates complete microarchitectural design, RTL implementation, automated golden-model co-simulation, CPI profiling, and FPGA timing closure on Cyclone IV E.

## Key Features
- **37 Base RV32I Integer Instructions**: Complete arithmetic, logical, shift, compare, upper-immediate, byte/halfword/word load/store, conditional branch, and jump (`JAL`/`JALR`) support.
- **Full Hazard & Forwarding Architecture**:
  - `EX/MEM -> EX` and `MEM/WB -> EX` data forwarding (with `EX/MEM` priority and `JAL`/`JALR` `PC+4` link forwarding).
  - Same-cycle `WB -> ID` write-first register-file bypass with strict `x0 == 0` enforcement.
  - 1-cycle load-use hazard stall (inserting NOP bubble in EX) with `uses_rs1`/`uses_rs2` filtering to prevent false stalls.
  - Static predict-not-taken branch resolution in EX with 2-cycle `IF/ID + ID/EX` flush (overriding younger stalls).
- **Hardware Performance Counters**: Cycle counter (`cycle_count`), retired instruction counter (`instret_count`), load-use stall counter (`stall_count`), and taken-branch flush counter (`flush_count`).
- **End-to-End Python Toolchain**: Two-pass assembler (`models/rv32i_asm.py`) + Golden ISS (`models/rv32i_iss.py`) verifying all 32 architectural registers and 64 data-memory words bit-for-bit against RTL simulation.

## Processor Architecture

```mermaid
flowchart LR
    subgraph IF["1. Instruction Fetch"]
        PC["PC Reg"] --> IMEM["IMEM"]
        PC --> ADD4["+4"]
    end
    IF --> IFID["IF/ID Reg"]
    subgraph ID["2. Instruction Decode"]
        DEC["Decoder & ImmGen"]
        RF["32x32 RegFile<br/>(WB->ID Bypass)"]
    end
    IFID --> ID
    ID --> IDEX["ID/EX Reg"]
    subgraph EX["3. Execute"]
        FMUX["Forwarding Muxes<br/>(EX/MEM & MEM/WB)"]
        ALU["32-bit ALU &<br/>Branch Unit"]
        FMUX --> ALU
    end
    IDEX --> EX
    EX --> EXMEM["EX/MEM Reg"]
    subgraph MEM["4. Memory Access"]
        DMEM["Byte/Half/Word<br/>DMEM"]
    end
    EXMEM --> MEM
    MEM --> MEMWB["MEM/WB Reg"]
    subgraph WB["5. Writeback"]
        WBMUX["WB Mux<br/>(ALU / MEM / PC+4)"]
    end
    MEMWB --> WB
    WB -.->|Writeback| RF
    EXMEM -.->|FWD_MEM| FMUX
    WB -.->|FWD_WB| FMUX
    HAZ["Hazard Unit<br/>(Stall IF/ID, Flush ID/EX)"] -.-> IF
    HAZ -.-> IFID
    HAZ -.-> IDEX
```

### Pipeline Hazard Timing Diagram (Load-Use Stall & Branch Flush)
```text
Cycle :  1    2    3    4    5    6    7    8
LW x3 : IF   ID   EX   MEM  WB
ADD x4:      IF   ID  [BUB] EX   MEM  WB      <-- 1-cycle load-use stall + MEM/WB->EX forward
SUB x5:           IF  [ST]  ID   EX   MEM  WB
BEQ   :                     IF   ID   EX  (Taken -> Flush IF/ID & ID/EX)
WRONG1:                          IF  [FL]
WRONG2:                              [FL]
TARGET:                               IF   ID   EX   MEM  WB
```

## Module Hierarchy
```text
riscv_soc_top
├── imem                 (Instruction memory, $readmemh loadable)
├── dmem                 (Byte/halfword/word little-endian data memory)
└── riscv_core
    ├── decoder          (RV32I control + uses_rs1/rs2 + illegal_instr)
    ├── imm_gen          (I/S/B/U/J immediate sign-extender)
    ├── regfile          (32x32 register file with x0=0 & WB->ID bypass)
    ├── alu              (32-bit ALU + signed/unsigned comparators)
    ├── forwarding_unit  (EX/MEM & MEM/WB forwarding priority)
    └── hazard_unit      (Load-use stall & branch/jump flush controller)
```

## RV32I Instruction Support Table

| Category | Supported Instructions (37 Total) | Status |
|---|---|---|
| R-Type ALU | `ADD`, `SUB`, `SLL`, `SLT`, `SLTU`, `XOR`, `SRL`, `SRA`, `OR`, `AND` | **Implemented & Verified** |
| I-Type ALU | `ADDI`, `SLTI`, `SLTIU`, `XORI`, `ORI`, `ANDI`, `SLLI`, `SRLI`, `SRAI` | **Implemented & Verified** |
| Upper Immediate | `LUI`, `AUIPC` | **Implemented & Verified** |
| Loads | `LB`, `LH`, `LW`, `LBU`, `LHU` | **Implemented & Verified** |
| Stores | `SB`, `SH`, `SW` | **Implemented & Verified** |
| Branches | `BEQ`, `BNE`, `BLT`, `BGE`, `BLTU`, `BGEU` | **Implemented & Verified** |
| Jumps | `JAL`, `JALR` | **Implemented & Verified** |
| System / Memory Ordering | `FENCE`, `FENCE.I`, `ECALL`, `EBREAK`, `CSR*` (Zicsr) | **Not Implemented** (flagged as `illegal_instr`) |
| Extensions | `M`, `A`, `F`, `D`, `C`, Privileged Traps/Interrupts | **Not Implemented** |

## Verification Methodology & Measured Benchmark Results
1. **Unit Verification (`testbench/tb_units.sv`)**: Directed checks on `alu`, `regfile` (`x0` immutability & WB-ID bypass), `forwarding_unit` priority, and `hazard_unit` branch-overrides-stall logic (**14/14 PASS**).
2. **Golden ISS Co-Simulation (`verification/run_regression.py`)**: Assembles 4 real RV32I assembly benchmarks, executes them on both the Python Golden ISS and the RTL core in Icarus Verilog, and compares **all 32 architectural registers, 64 DMEM words, and halt result bit-for-bit**:

| Benchmark Program | Expected Result | RTL vs. Golden ISS | Cycles | Instructions Retired | Load-Use Stalls | Branch Flushes | Measured CPI |
|---|---|---|---|---|---|---|---|
| `examples/fibonacci.s` (`F(15)`) | `610` (`0x262`) | **PASS (100% bit-exact)** | 154 | 121 | 0 | 16 | **1.273** |
| `examples/array_sum.s` (10 elements) | `550` (`0x226`) | **PASS (100% bit-exact)** | 150 | 101 | 10 | 19 | **1.485** |
| `examples/bubble_sort.s` (8 signed ints) | `87` (`-12+99`) | **PASS (100% bit-exact)** | 353 | 239 | 29 | 42 | **1.477** |
| `examples/hazard_stress.s` (all hazards) | `434` (`0x1B2`) | **PASS (100% bit-exact)** | 44 | 36 | 1 | 3 | **1.222** |

![RV32I Benchmark CPI & Hazard Overhead](docs/cpi_breakdown.png)

## Validation Status

| Check | Tool / Target | Status | Details |
|---|---|---|---|
| Unit & ISS Co-Simulation | Icarus Verilog (`-g2012 -Wall`) + Python ISS | **PASS** | 14/14 unit + 4/4 full programs (32 regs + 64 DMEM words each) |
| RTL Lint | Verilator (`--lint-only -Wall`) | **PASS** | 0 errors, 0 warnings on `riscv_core` |
| Open-Source Synthesis | Yosys (`synth`) | **PASS** | Clean synthesis of `riscv_core` |
| FPGA Synthesis & P&R | Intel Quartus Prime Lite 18.1 (`EP4CE115F29C7`) | **PASS** | 3,198 LEs (3%), 1,723 FFs, 0 DSP, 0 errors |
| Static Timing Analysis | Quartus TimeQuest (Slow 1200mV 85C) | **PASS** | WNS = +3.481 ns @ 50 MHz, **Fmax = 60.54 MHz** (65.45 MHz @ 0C) |
| Vivado Synthesis (Artix-7) | AMD Vivado (`scripts/synth_vivado.tcl`) | **NOT RUN** | Reproducible script provided; Vivado not installed on host |
| Physical Board Hardware | DE2-115 / Arty A7 | **NOT APPLICABLE** | No physical FPGA board connected |

## Synthesis & Timing Results (`riscv_core` — Intel Quartus Prime 18.1)
Target: **Intel Cyclone IV E `EP4CE115F29C7`** (50.0 MHz constraint, `constraints/cyclone4e.sdc`)

| Metric | Measured Result | Utilization |
|---|---|---|
| Total Logic Elements | **3,198** / 114,480 | 3% |
| Combinational Functions | **3,063** / 114,480 | 3% |
| Dedicated Logic Registers | **1,723** / 114,480 | 2% |
| Worst Setup Slack (Slow 85C @ 50 MHz) | **+3.481 ns** (TNS = 0.000 ns) | PASS |
| Worst Hold Slack (Slow 85C / Fast 0C) | **+0.403 ns / +0.182 ns** | PASS |
| Restricted Fmax (Slow 85C / Slow 0C) | **60.54 MHz / 65.45 MHz** | 1.21x target |

## Engineering Trade-Offs
- **EX-Stage Branch Resolution vs. ID-Stage Resolution**: Resolving branches in EX incurs a 2-cycle taken-branch penalty (raising `bubble_sort` CPI to `1.477`), but avoids adding a second comparator, forwarding network, and load-to-branch stall paths in ID, keeping timing clean at `60.54 MHz` on Cyclone IV E.
- **Distributed Register File (`regfile.sv`)**: Implementing 31×32 registers in logic registers gives dual combinational read ports + same-cycle WB bypass with zero BRAM read latency, at the cost of ~1,000 FFs.

## Repository Structure
```text
Pipelined-RISCV-Processor/
├── .github/workflows/ci.yml    # Automated lint, co-sim & Yosys CI
├── constraints/                # Quartus SDC & Vivado XDC constraints
├── docs/
│   ├── interview-guide.md      # Architecture deep dive & 15 Q&As
│   └── resume-bullets.md
├── examples/                   # RV32I assembly benchmarks (.s)
├── models/
│   ├── rv32i_asm.py            # Two-pass RV32I assembler
│   └── rv32i_iss.py            # Golden architectural RV32I ISS
├── reports/                    # Actual Quartus Map/Fit/STA & Yosys reports
├── rtl/                        # Synthesizable SystemVerilog core & memories
├── scripts/                    # Quartus & Vivado Tcl synthesis scripts
├── testbench/                  # Unit & SoC simulation testbenches
├── verification/
│   └── run_regression.py       # Automated ISS-vs-RTL co-simulation harness
├── LICENSE
├── Makefile
└── README.md
```

## Installation & Reproduction
```bash
# Run Verilator lint + unit tests + all 4 Golden-ISS co-simulation benchmarks
make all

# Run Yosys synthesis stats
make yosys

# Run Quartus Prime 18.1 synthesis, P&R, and TimeQuest timing analysis
quartus_sh -t scripts/synth_quartus.tcl
```

## Known Limitations & Future Improvements
- **Limitations**: Does not implement `Zicsr`, `ECALL`/`EBREAK`, traps/interrupts, misaligned multi-cycle memory accesses, or `M/A/F/C` extensions. Combinational `imem`/`dmem` reads assume small local memories rather than registered synchronous BRAM.
- **Future Improvements**: Add a 2-bit BTB branch predictor to reduce `bubble_sort` CPI toward ~1.15, add an RV32M pipelined multiplier/divider, and wrap memory ports with AXI4-Lite / Wishbone bus masters.

## Skills Demonstrated
- Computer architecture and 5-stage pipeline microarchitecture
- Data forwarding, load-use hazard detection, and speculative flush control
- RISC-V ISA encoding, assembler development, and golden ISS co-simulation
- CPI performance profiling and FPGA static timing closure
