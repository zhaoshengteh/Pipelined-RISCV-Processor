# Array Summation Benchmark (RV32I)
# Initializes array of 10 integers in DMEM, sums them using load-use intensive loop,
# verifies sum = 10+20+...+100 = 550 (0x226) and writes to halt_code.
    addi s0, x0, 0          # base ptr = 0
    addi t0, x0, 1          # idx = 1
    addi t1, x0, 11         # limit = 11
    addi t2, x0, 10         # val = 10

init_loop:
    sw   t2, 0(s0)          # arr[idx-1] = val
    addi t2, t2, 10         # val += 10
    addi s0, s0, 4          # ptr += 4
    addi t0, t0, 1          # idx++
    blt  t0, t1, init_loop

    # Sum loop (exercises load-use hazard stall!)
    addi s0, x0, 0          # ptr = 0
    addi s1, x0, 40         # end ptr = 40 (10 words)
    addi a0, x0, 0          # sum = 0

sum_loop:
    lw   t3, 0(s0)          # load arr[i]
    add  a0, a0, t3         # immediate load-use dependency -> 1-cycle stall!
    addi s0, s0, 4
    blt  s0, s1, sum_loop

    sw   a0, 40(x0)         # store total sum at dmem[10]
    li   t4, 0x0FFC
    sw   a0, 0(t4)          # halt with 550
halt:
    j    halt
