#!/usr/bin/env python3
"""Automated RV32I regression suite:
1. Assembles all example assembly benchmarks into .hex binaries.
2. Runs the Python Golden ISS model.
3. Simulates the RTL processor in Icarus Verilog.
4. Compares all 32 architectural registers, 64 DMEM words, and halt code bit-for-bit.
5. Prints a summary CPI & hazard metrics table and saves results/regression_summary.json.
"""
import json
import os
import subprocess
import sys

sys.path.insert(0, os.path.join(os.path.dirname(__file__), "..", "models"))
from rv32i_asm import assemble
from rv32i_iss import RV32IISS

PROGRAMS = [
    ("fibonacci",     "examples/fibonacci.s",     610),
    ("array_sum",     "examples/array_sum.s",     550),
    ("bubble_sort",   "examples/bubble_sort.s",   87),
    ("hazard_stress", "examples/hazard_stress.s", 434),
]


def parse_rtl_dump(path):
    res = {"regs": [0] * 32, "dmem_words": [0] * 64}
    with open(path, "r", encoding="utf-8") as f:
        for line in f:
            parts = line.strip().split()
            if not parts:
                continue
            tag = parts[0]
            if tag == "HALT_CODE":
                res["halt_code"] = int(parts[1], 16)
            elif tag in ("CYCLES", "INSTRET", "STALLS", "FLUSHES"):
                res[tag.lower()] = int(parts[1])
            elif tag == "REG":
                res["regs"][int(parts[1])] = int(parts[2], 16)
            elif tag == "DMEM":
                res["dmem_words"][int(parts[1])] = int(parts[2], 16)
    return res


def main():
    os.makedirs("results", exist_ok=True)
    rtl_files = [
        "rtl/regfile.sv", "rtl/imm_gen.sv", "rtl/alu.sv", "rtl/decoder.sv",
        "rtl/forwarding_unit.sv", "rtl/hazard_unit.sv", "rtl/imem.sv",
        "rtl/dmem.sv", "rtl/riscv_core.sv", "rtl/riscv_soc_top.sv",
    ]

    # Compile unit testbench
    subprocess.run(
        ["iverilog", "-g2012", "-Wall", "-Irtl", "-o", "results/tb_units.vvp",
         "rtl/alu.sv", "rtl/regfile.sv", "rtl/forwarding_unit.sv", "rtl/hazard_unit.sv",
         "testbench/tb_units.sv"],
        check=True
    )
    subprocess.run(["vvp", "results/tb_units.vvp"], check=True)

    # Compile SoC testbench
    subprocess.run(
        ["iverilog", "-g2012", "-Wall", "-Irtl", "-o", "results/tb_riscv_soc.vvp",
         *rtl_files, "testbench/tb_riscv_soc.sv"],
        check=True
    )

    summary = []
    all_pass = True

    for name, src_path, exp_halt in PROGRAMS:
        with open(src_path, "r", encoding="utf-8") as f:
            words = assemble(f.read())

        hex_path = f"results/{name}.hex"
        dump_path = f"results/{name}_rtl.txt"
        with open(hex_path, "w", encoding="utf-8") as f:
            for w in words:
                f.write(f"{w:08x}\n")

        # Golden ISS execution
        iss = RV32IISS(words)
        gold = iss.run()
        assert gold["halted"], f"ISS did not halt on {name}"
        assert gold["halt_code"] == exp_halt, f"ISS halt mismatch on {name}: {gold['halt_code']} != {exp_halt}"

        # RTL simulation
        vcd_arg = [f"+VCD=results/{name}.vcd"] if name == "fibonacci" else []
        subprocess.run(
            ["vvp", "results/tb_riscv_soc.vvp", f"+HEX={hex_path}", f"+DUMP={dump_path}", *vcd_arg],
            check=True
        )
        rtl = parse_rtl_dump(dump_path)

        # Bit-exact architectural comparison (all 32 regs + 64 DMEM words + halt_code)
        mismatches = []
        if rtl["halt_code"] != gold["halt_code"]:
            mismatches.append(f"HALT_CODE rtl=0x{rtl['halt_code']:08x} gold=0x{gold['halt_code']:08x}")
        for r in range(32):
            if rtl["regs"][r] != gold["regs"][r]:
                mismatches.append(f"x{r}: rtl=0x{rtl['regs'][r]:08x} gold=0x{gold['regs'][r]:08x}")
        for m in range(64):
            if rtl["dmem_words"][m] != gold["dmem_words"][m]:
                mismatches.append(f"DMEM[{m}]: rtl=0x{rtl['dmem_words'][m]:08x} gold=0x{gold['dmem_words'][m]:08x}")

        status = "PASS" if not mismatches else "FAIL"
        if mismatches:
            all_pass = False
            print(f"FAIL [{name}]: {mismatches[:5]}")
        else:
            print(f"PASS [{name}]: All 32 regs + 64 DMEM words match Golden ISS bit-for-bit!")

        cpi = rtl["cycles"] / max(rtl["instret"], 1)
        summary.append({
            "program": name,
            "status": status,
            "halt_code": rtl["halt_code"],
            "cycles": rtl["cycles"],
            "instret": rtl["instret"],
            "stalls": rtl["stalls"],
            "flushes": rtl["flushes"],
            "cpi": round(cpi, 3),
        })

    with open("results/regression_summary.json", "w", encoding="utf-8") as f:
        json.dump(summary, f, indent=2)

    print("\n=== RV32I REGRESSION SUMMARY ===")
    print(f"{'Program':<15} {'Status':<6} {'Result':>8} {'Cycles':>8} {'InstRet':>8} {'Stalls':>7} {'Flushes':>8} {'CPI':>7}")
    for row in summary:
        print(f"{row['program']:<15} {row['status']:<6} {row['halt_code']:>8} {row['cycles']:>8} "
              f"{row['instret']:>8} {row['stalls']:>7} {row['flushes']:>8} {row['cpi']:>7.3f}")

    if not all_pass:
        sys.exit(1)


if __name__ == "__main__":
    main()
