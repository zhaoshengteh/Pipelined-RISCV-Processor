#!/usr/bin/env python3
"""Two-pass RV32I Assembler supporting all 37 base integer instructions,
ABI register aliases, labels, and common pseudo-instructions.
Outputs Verilog $readmemh-compatible 32-bit hex images.
"""
import re
import sys

REG_MAP = {f"x{i}": i for i in range(32)}
ABI_MAP = {
    "zero": 0, "ra": 1, "sp": 2, "gp": 3, "tp": 4,
    "t0": 5, "t1": 6, "t2": 7, "s0": 8, "fp": 8, "s1": 9,
    "a0": 10, "a1": 11, "a2": 12, "a3": 13, "a4": 14, "a5": 15, "a6": 16, "a7": 17,
    "s2": 18, "s3": 19, "s4": 20, "s5": 21, "s6": 22, "s7": 23,
    "s8": 24, "s9": 25, "s10": 26, "s11": 27,
    "t3": 28, "t4": 29, "t5": 30, "t6": 31,
}
REG_MAP.update(ABI_MAP)


def reg(tok: str) -> int:
    t = tok.strip().lower()
    if t not in REG_MAP:
        raise ValueError(f"Unknown register: {tok}")
    return REG_MAP[t]


def imm_val(tok: str, labels: dict, pc: int) -> int:
    t = tok.strip()
    if t in labels:
        return labels[t] - pc
    return int(t, 0)


def parse_mem_op(tok: str):
    m = re.match(r"^\s*([+-]?(?:0x[0-9a-fA-F]+|\d+))\s*\(\s*(\w+)\s*\)\s*$", tok)
    if not m:
        raise ValueError(f"Bad memory operand: {tok}")
    return int(m.group(1), 0), reg(m.group(2))


def enc_r(funct7, rs2, rs1, funct3, rd, opcode=0x33):
    return ((funct7 & 0x7F) << 25) | ((rs2 & 0x1F) << 20) | ((rs1 & 0x1F) << 15) | \
           ((funct3 & 0x7) << 12) | ((rd & 0x1F) << 7) | (opcode & 0x7F)


def enc_i(imm, rs1, funct3, rd, opcode):
    return ((imm & 0xFFF) << 20) | ((rs1 & 0x1F) << 15) | \
           ((funct3 & 0x7) << 12) | ((rd & 0x1F) << 7) | (opcode & 0x7F)


def enc_s(imm, rs2, rs1, funct3, opcode=0x23):
    imm &= 0xFFF
    return (((imm >> 5) & 0x7F) << 25) | ((rs2 & 0x1F) << 20) | ((rs1 & 0x1F) << 15) | \
           ((funct3 & 0x7) << 12) | ((imm & 0x1F) << 7) | (opcode & 0x7F)


def enc_b(imm, rs2, rs1, funct3, opcode=0x63):
    imm &= 0x1FFF
    b12 = (imm >> 12) & 1
    b11 = (imm >> 11) & 1
    b10_5 = (imm >> 5) & 0x3F
    b4_1 = (imm >> 1) & 0xF
    return (b12 << 31) | (b10_5 << 25) | ((rs2 & 0x1F) << 20) | ((rs1 & 0x1F) << 15) | \
           ((funct3 & 0x7) << 12) | (b4_1 << 8) | (b11 << 7) | (opcode & 0x7F)


def enc_u(imm, rd, opcode):
    return (imm & 0xFFFFF000) | ((rd & 0x1F) << 7) | (opcode & 0x7F)


def enc_j(imm, rd, opcode=0x6F):
    imm &= 0x1FFFFF
    b20 = (imm >> 20) & 1
    b10_1 = (imm >> 1) & 0x3FF
    b11 = (imm >> 11) & 1
    b19_12 = (imm >> 12) & 0xFF
    return (b20 << 31) | (b10_1 << 21) | (b11 << 20) | (b19_12 << 12) | \
           ((rd & 0x1F) << 7) | (opcode & 0x7F)


def expand_pseudos(lines):
    out = []
    for raw in lines:
        line = raw.split("#")[0].split("//")[0].strip()
        if not line:
            continue
        while ":" in line:
            lbl, rest = line.split(":", 1)
            out.append(lbl.strip() + ":")
            line = rest.strip()
        if not line:
            continue
        parts = line.split(None, 1)
        op = parts[0].lower()
        args = [a.strip() for a in parts[1].split(",")] if len(parts) > 1 else []
        if op == "nop":
            out.append("addi x0, x0, 0")
        elif op == "mv":
            out.append(f"addi {args[0]}, {args[1]}, 0")
        elif op == "j":
            out.append(f"jal x0, {args[0]}")
        elif op == "ret":
            out.append("jalr x0, 0(ra)")
        elif op == "li":
            val = int(args[1], 0)
            if -2048 <= val <= 2047:
                out.append(f"addi {args[0]}, x0, {val}")
            else:
                lo = val & 0xFFF
                if lo >= 0x800:
                    lo -= 0x1000
                hi = (val - lo) & 0xFFFFFFFF
                out.append(f"lui {args[0]}, {hi >> 12}")
                if lo != 0:
                    out.append(f"addi {args[0]}, {args[0]}, {lo}")
        else:
            out.append(line)
    return out


def assemble(src_text: str):
    lines = expand_pseudos(src_text.splitlines())
    labels = {}
    instrs = []
    pc = 0
    for line in lines:
        if line.endswith(":"):
            labels[line[:-1].strip()] = pc
        else:
            instrs.append((pc, line))
            pc += 4

    words = []
    r_ops = {
        "add": (0x00, 0), "sub": (0x20, 0), "sll": (0x00, 1), "slt": (0x00, 2),
        "sltu": (0x00, 3), "xor": (0x00, 4), "srl": (0x00, 5), "sra": (0x20, 5),
        "or": (0x00, 6), "and": (0x00, 7),
    }
    i_ops = {
        "addi": 0, "slti": 2, "sltiu": 3, "xori": 4, "ori": 6, "andi": 7,
    }
    l_ops = {"lb": 0, "lh": 1, "lw": 2, "lbu": 4, "lhu": 5}
    s_ops = {"sb": 0, "sh": 1, "sw": 2}
    b_ops = {"beq": 0, "bne": 1, "blt": 4, "bge": 5, "bltu": 6, "bgeu": 7}

    for pc, line in instrs:
        parts = line.split(None, 1)
        op = parts[0].lower()
        args = [a.strip() for a in parts[1].split(",")] if len(parts) > 1 else []
        if op in r_ops:
            f7, f3 = r_ops[op]
            w = enc_r(f7, reg(args[2]), reg(args[1]), f3, reg(args[0]))
        elif op in i_ops:
            w = enc_i(imm_val(args[2], labels, pc), reg(args[1]), i_ops[op], reg(args[0]), 0x13)
        elif op in ("slli", "srli", "srai"):
            shamt = int(args[2], 0) & 0x1F
            f7 = 0x20 if op == "srai" else 0x00
            f3 = 1 if op == "slli" else 5
            w = enc_i((f7 << 5) | shamt, reg(args[1]), f3, reg(args[0]), 0x13)
        elif op in l_ops:
            off, base = parse_mem_op(args[1])
            w = enc_i(off, base, l_ops[op], reg(args[0]), 0x03)
        elif op in s_ops:
            off, base = parse_mem_op(args[1])
            w = enc_s(off, reg(args[0]), base, s_ops[op])
        elif op in b_ops:
            off = imm_val(args[2], labels, pc)
            w = enc_b(off, reg(args[1]), reg(args[0]), b_ops[op])
        elif op == "lui":
            w = enc_u(int(args[1], 0) << 12, reg(args[0]), 0x37)
        elif op == "auipc":
            w = enc_u(int(args[1], 0) << 12, reg(args[0]), 0x17)
        elif op == "jal":
            off = imm_val(args[1], labels, pc)
            w = enc_j(off, reg(args[0]))
        elif op == "jalr":
            if "(" in args[1]:
                off, base = parse_mem_op(args[1])
            else:
                base = reg(args[1])
                off = int(args[2], 0)
            w = enc_i(off, base, 0, reg(args[0]), 0x67)
        else:
            raise ValueError(f"Unsupported instruction at PC=0x{pc:x}: {line}")
        words.append(w & 0xFFFFFFFF)
    return words


def main():
    if len(sys.argv) != 3:
        print("Usage: rv32i_asm.py <input.s> <output.hex>")
        sys.exit(1)
    with open(sys.argv[1], "r", encoding="utf-8") as f:
        words = assemble(f.read())
    with open(sys.argv[2], "w", encoding="utf-8") as f:
        for w in words:
            f.write(f"{w:08x}\n")
    print(f"Assembled {len(words)} instructions -> {sys.argv[2]}")


if __name__ == "__main__":
    main()
