# RV32I Instruction & Pipeline Hazard Stress Test
# Exercises:
#  1. EX-to-EX and MEM-to-EX data forwarding chains
#  2. WB-to-ID register-file internal bypass
#  3. Load-use hazard stalling (LW -> ADD, LB -> SUB)
#  4. Sub-word load/store (SB, SH, LB, LBU, LH, LHU)
#  5. Shifts (SLL, SRL, SRA, SLLI, SRLI, SRAI) & logical/compare ops
#  6. LUI, AUIPC, JAL, JALR subroutine call & return, x0 immutability
    addi x0, x0, 123        # x0 must remain 0
    addi t0, x0, 10
    add  t1, t0, t0         # EX-EX forward both rs1 & rs2 -> 20
    add  t2, t1, t0         # EX-EX + MEM-EX forward -> 30
    sub  t3, t2, t1         # -> 10
    add  t4, t3, x0         # WB-ID bypass check -> 10

    # Shift & arithmetic right shift test
    addi s0, x0, -16        # 0xFFFF_FFF0
    srai s1, s0, 2          # -4 (0xFFFF_FFFC)
    srli s2, s0, 2          # 0x3FFF_FFFC
    slli s3, t0, 3          # 80
    slt  s4, s0, t0         # -16 < 10 -> 1
    sltu s5, s0, t0         # 0xFFFFFFF0 < 10 -> 0
    xor  s6, t1, t2         # 20 ^ 30 = 10
    or   s7, t1, t2         # 20 | 30 = 30
    and  s8, t1, t2         # 20 & 30 = 20

    # Sub-word memory & load-use hazard test
    addi t5, x0, -128       # 0xFFFF_FF80 -> low byte 0x80
    sb   t5, 0(x0)          # dmem[0] byte0 = 0x80
    lb   a1, 0(x0)          # load signed byte -> -128
    add  a2, a1, t0         # LOAD-USE STALL! -128 + 10 = -118
    lbu  a3, 0(x0)          # load unsigned byte -> +128
    addi t6, x0, 0x123
    sh   t6, 2(x0)          # halfword at offset 2
    lhu  a4, 2(x0)          # -> 0x0123

    # JAL / JALR subroutine call test
    addi a0, x0, 7
    jal  ra, double_plus_one
    # Expect a0 = 15

    # LUI + AUIPC check
    lui   a5, 0x12345
    auipc a6, 0

    # Final pass code = a0 + a3 + a4 = 15 + 128 + 291 = 434
    add  a7, a0, a3
    add  a7, a7, a4
    sw   a7, 16(x0)
    li   t0, 0x0FFC
    sw   a7, 0(t0)
halt:
    j    halt

double_plus_one:
    add  a0, a0, a0         # 14
    addi a0, a0, 1          # 15
    ret                     # jalr x0, 0(ra)
