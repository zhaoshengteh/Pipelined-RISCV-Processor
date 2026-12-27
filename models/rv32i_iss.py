#!/usr/bin/env python3
"""Golden Architectural RV32I Instruction Set Simulator (ISS).
Executes assembled 32-bit hex binaries and checks architectural register
and data-memory state against RTL simulation dumps.
"""
import json
import sys


def sext(val: int, bits: int) -> int:
    sign = 1 << (bits - 1)
    return (val & (sign - 1)) - (val & sign)


def u32(val: int) -> int:
    return val & 0xFFFFFFFF


class RV32IISS:
    def __init__(self, imem_words, dmem_words=512):
        self.imem = list(imem_words)
        self.dmem = bytearray(dmem_words * 4)
        self.regs = [0] * 32
        self.pc = 0
        self.instret = 0
        self.halted = False
        self.halt_code = 0

    def load_word(self, addr):
        return int.from_bytes(self.dmem[addr:addr + 4], "little")

    def store_word(self, addr, val):
        self.dmem[addr:addr + 4] = u32(val).to_bytes(4, "little")

    def step(self):
        idx = self.pc >> 2
        instr = self.imem[idx] if idx < len(self.imem) else 0x00000013
        opcode = instr & 0x7F
        rd = (instr >> 7) & 0x1F
        f3 = (instr >> 12) & 0x7
        rs1 = (instr >> 15) & 0x1F
        rs2 = (instr >> 20) & 0x1F
        f7 = (instr >> 25) & 0x7F

        v1 = self.regs[rs1]
        v2 = self.regs[rs2]
        next_pc = u32(self.pc + 4)

        if opcode == 0x37:  # LUI
            self.regs[rd] = instr & 0xFFFFF000
        elif opcode == 0x17:  # AUIPC
            self.regs[rd] = u32(self.pc + (instr & 0xFFFFF000))
        elif opcode == 0x6F:  # JAL
            imm = (((instr >> 31) & 1) << 20) | (((instr >> 12) & 0xFF) << 12) | \
                  (((instr >> 20) & 1) << 11) | (((instr >> 21) & 0x3FF) << 1)
            imm = sext(imm, 21)
            self.regs[rd] = next_pc
            next_pc = u32(self.pc + imm)
        elif opcode == 0x67:  # JALR
            imm = sext(instr >> 20, 12)
            self.regs[rd] = next_pc
            next_pc = u32(v1 + imm) & 0xFFFFFFFE
        elif opcode == 0x63:  # BRANCH
            imm = (((instr >> 31) & 1) << 12) | (((instr >> 7) & 1) << 11) | \
                  (((instr >> 25) & 0x3F) << 5) | (((instr >> 8) & 0xF) << 1)
            imm = sext(imm, 13)
            taken = False
            if f3 == 0: taken = (v1 == v2)
            elif f3 == 1: taken = (v1 != v2)
            elif f3 == 4: taken = (sext(v1, 32) < sext(v2, 32))
            elif f3 == 5: taken = (sext(v1, 32) >= sext(v2, 32))
            elif f3 == 6: taken = (v1 < v2)
            elif f3 == 7: taken = (v1 >= v2)
            if taken:
                next_pc = u32(self.pc + imm)
        elif opcode == 0x03:  # LOAD
            imm = sext(instr >> 20, 12)
            addr = u32(v1 + imm)
            if f3 == 0:   self.regs[rd] = u32(sext(self.dmem[addr], 8))
            elif f3 == 1: self.regs[rd] = u32(sext(int.from_bytes(self.dmem[addr:addr+2], "little"), 16))
            elif f3 == 2: self.regs[rd] = self.load_word(addr)
            elif f3 == 4: self.regs[rd] = self.dmem[addr]
            elif f3 == 5: self.regs[rd] = int.from_bytes(self.dmem[addr:addr+2], "little")
        elif opcode == 0x23:  # STORE
            imm = sext(((instr >> 25) << 5) | ((instr >> 7) & 0x1F), 12)
            addr = u32(v1 + imm)
            if addr == 0x00000FFC:
                self.halted = True
                self.halt_code = v2
            else:
                if f3 == 0:   self.dmem[addr] = v2 & 0xFF
                elif f3 == 1: self.dmem[addr:addr+2] = (v2 & 0xFFFF).to_bytes(2, "little")
                elif f3 == 2: self.store_word(addr, v2)
        elif opcode == 0x13:  # OP-IMM
            imm = sext(instr >> 20, 12)
            sh = (instr >> 20) & 0x1F
            if f3 == 0:   self.regs[rd] = u32(v1 + imm)
            elif f3 == 2: self.regs[rd] = 1 if sext(v1, 32) < imm else 0
            elif f3 == 3: self.regs[rd] = 1 if v1 < u32(imm) else 0
            elif f3 == 4: self.regs[rd] = u32(v1 ^ u32(imm))
            elif f3 == 6: self.regs[rd] = u32(v1 | u32(imm))
            elif f3 == 7: self.regs[rd] = u32(v1 & u32(imm))
            elif f3 == 1: self.regs[rd] = u32(v1 << sh)
            elif f3 == 5:
                if f7 == 0x20: self.regs[rd] = u32(sext(v1, 32) >> sh)
                else:          self.regs[rd] = u32(v1 >> sh)
        elif opcode == 0x33:  # OP
            sh = v2 & 0x1F
            if f3 == 0 and f7 == 0x00:   self.regs[rd] = u32(v1 + v2)
            elif f3 == 0 and f7 == 0x20: self.regs[rd] = u32(v1 - v2)
            elif f3 == 1:                self.regs[rd] = u32(v1 << sh)
            elif f3 == 2:                self.regs[rd] = 1 if sext(v1, 32) < sext(v2, 32) else 0
            elif f3 == 3:                self.regs[rd] = 1 if v1 < v2 else 0
            elif f3 == 4:                self.regs[rd] = u32(v1 ^ v2)
            elif f3 == 5 and f7 == 0x00: self.regs[rd] = u32(v1 >> sh)
            elif f3 == 5 and f7 == 0x20: self.regs[rd] = u32(sext(v1, 32) >> sh)
            elif f3 == 6:                self.regs[rd] = u32(v1 | v2)
            elif f3 == 7:                self.regs[rd] = u32(v1 & v2)
        else:
            raise ValueError(f"Illegal instruction 0x{instr:08x} at PC=0x{self.pc:08x}")

        self.regs[0] = 0
        self.pc = next_pc
        self.instret += 1

    def run(self, max_steps=10000):
        while not self.halted and self.instret < max_steps:
            self.step()
        return {
            "halted": self.halted,
            "halt_code": self.halt_code,
            "instret": self.instret,
            "regs": list(self.regs),
            "dmem_words": [self.load_word(i * 4) for i in range(64)],
        }


def run_hex_file(hex_path):
    with open(hex_path, "r", encoding="utf-8") as f:
        words = [int(line.strip(), 16) for line in f if line.strip()]
    iss = RV32IISS(words)
    return iss.run()


if __name__ == "__main__":
    if len(sys.argv) < 2:
        print("Usage: rv32i_iss.py <program.hex> [out.json]")
        sys.exit(1)
    res = run_hex_file(sys.argv[1])
    if len(sys.argv) >= 3:
        with open(sys.argv[2], "w", encoding="utf-8") as f:
            json.dump(res, f, indent=2)
    else:
        print(json.dumps(res, indent=2))
