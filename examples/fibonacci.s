# Fibonacci Sequence Benchmark (RV32I)
# Computes F(0)..F(15) in data memory [0x00..0x3C] and returns F(15) = 610 in a0 & halt_code.
    addi x1, x0, 0          # a = F(0) = 0
    addi x2, x0, 1          # b = F(1) = 1
    addi x3, x0, 0          # i = 0
    addi x4, x0, 16         # N = 16 entries (F0..F15)
    addi x5, x0, 0          # base dmem addr = 0

loop:
    sw   x1, 0(x5)          # dmem[i] = a
    add  x6, x1, x2         # next = a + b
    mv   x1, x2             # a = b
    mv   x2, x6             # b = next
    addi x5, x5, 4          # ptr += 4
    addi x3, x3, 1          # i += 1
    blt  x3, x4, loop       # while i < 16

    lw   a0, 60(x0)         # a0 = F(15) = 610 (0x262)
    li   t0, 0x0FFC
    sw   a0, 0(t0)          # Signal halt with result F(15)
done:
    j    done
