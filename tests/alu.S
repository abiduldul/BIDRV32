#include "test.h"
    li   x5, -8
    li   x6, 3
    add  x7, x5, x6;   CHECK 1,  x7, -5
    sub  x7, x5, x6;   CHECK 2,  x7, -11
    and  x7, x5, x6;   CHECK 3,  x7, 0
    or   x7, x5, x6;   CHECK 4,  x7, -5
    xor  x7, x5, x6;   CHECK 5,  x7, -5
    sll  x7, x5, x6;   CHECK 6,  x7, -64
    srl  x7, x5, x6;   CHECK 7,  x7, 0x1fffffff
    sra  x7, x5, x6;   CHECK 8,  x7, -1
    slt  x7, x5, x6;   CHECK 9,  x7, 1
    sltu x7, x5, x6;   CHECK 10, x7, 0
    addi x7, x5, -1;   CHECK 11, x7, -9
    andi x7, x5, 0xf;  CHECK 12, x7, 8
    ori  x7, x6, 0x10; CHECK 13, x7, 0x13
    xori x7, x6, -1;   CHECK 14, x7, -4
    slli x7, x6, 4;    CHECK 15, x7, 48
    srli x7, x5, 28;   CHECK 16, x7, 0xf
    srai x7, x5, 2;    CHECK 17, x7, -2
    slti x7, x5, -7;   CHECK 18, x7, 1
    sltiu x7, x6, -1;  CHECK 19, x7, 1
    lui  x7, 0xabcde;  CHECK 20, x7, 0xabcde000
    addi x0, x6, 5;    CHECK 21, x0, 0
    DONE
