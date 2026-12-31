# Awal program C: siapkan stack dan global pointer, nolkan .bss, panggil main.
# Nilai kembali main tetap di a0; ECALL mengakhiri simulasi (0 = lulus).
    .section .text.init
    .globl _start
_start:
    .option push
    .option norelax
    la   gp, __global_pointer$
    .option pop
    la   sp, __stack_top
    la   t0, __bss_start
    la   t1, __bss_end
1:  bgeu t0, t1, 2f
    sw   x0, 0(t0)
    addi t0, t0, 4
    j    1b
2:  li   a0, 0
    li   a1, 0
    call main
    ecall
