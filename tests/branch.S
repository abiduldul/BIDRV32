#include "test.h"
    li   x5, -1
    li   x6, 1
    li   a0, 1;  beq  x5, x6, fail
    li   a0, 2;  bne  x5, x5, fail
    li   a0, 3;  blt  x6, x5, fail
    li   a0, 4;  bge  x5, x6, fail
    li   a0, 5;  bltu x5, x6, fail      # -1 dibaca unsigned sangat besar
    li   a0, 6;  bgeu x6, x5, fail
    li   a0, 7;  beq  x5, x5, 1f; j fail
1:  li   a0, 8;  blt  x5, x6, 2f; j fail
2:  li   a0, 9;  bgeu x5, x6, 3f; j fail
3:
    # loop mundur: 1+2+...+10
    li   x7, 0
    li   x8, 10
4:  add  x7, x7, x8
    addi x8, x8, -1
    bnez x8, 4b
    CHECK 10, x7, 55

    # panggil fungsi (jal) dan kembali (jalr)
    li   x9, 20
    jal  ra, double
    CHECK 11, x9, 40

    # auipc: dua auipc berurutan berselisih 4
    auipc x10, 0
    auipc x11, 0
    sub  x12, x11, x10
    CHECK 12, x12, 4

    # jalr ke alamat ganjil: bit 0 harus dibuang, tanpa trap
    la   x13, 5f
    li   a0, 13
    jalr x0, 1(x13)
    j    fail
5:
    DONE
double:
    add  x9, x9, x9
    ret
