# Bubble Sort Benchmark (RV32I)
# Sorts an 8-element unsorted signed array in ascending order in DMEM [0..28].
# Input:  [42, -5, 17, 0, 99, -12, 8, 23]
# Output: [-12, -5, 0, 8, 17, 23, 42, 99]
    addi t0, x0, 42
    sw   t0, 0(x0)
    addi t0, x0, -5
    sw   t0, 4(x0)
    addi t0, x0, 17
    sw   t0, 8(x0)
    sw   x0, 12(x0)
    addi t0, x0, 99
    sw   t0, 16(x0)
    addi t0, x0, -12
    sw   t0, 20(x0)
    addi t0, x0, 8
    sw   t0, 24(x0)
    addi t0, x0, 23
    sw   t0, 28(x0)

    addi s0, x0, 7          # outer = n - 1 = 7
outer_loop:
    addi s1, x0, 0          # j = 0
inner_loop:
    slli t1, s1, 2          # byte_offset = j * 4
    lw   t2, 0(t1)          # a = arr[j]
    lw   t3, 4(t1)          # b = arr[j+1]
    bge  t3, t2, no_swap    # if b >= a, skip swap (signed comparison!)
    sw   t3, 0(t1)          # arr[j]   = b
    sw   t2, 4(t1)          # arr[j+1] = a
no_swap:
    addi s1, s1, 1
    blt  s1, s0, inner_loop
    addi s0, s0, -1
    bgt_chk:
    blt  x0, s0, outer_loop

    # Verify sorted checksum: arr[0] + arr[7] = -12 + 99 = 87
    lw   t4, 0(x0)
    lw   t5, 28(x0)
    add  a0, t4, t5
    li   t6, 0x0FFC
    sw   a0, 0(t6)
done:
    j    done
