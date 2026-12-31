#include "test.h"
    li   x5, 0x100
    li   x6, 0x8899aabb
    sw   x6, 0(x5)
    lw   x7, 0(x5);   CHECK 1, x7, 0x8899aabb
    lb   x7, 0(x5);   CHECK 2, x7, 0xffffffbb
    lbu  x7, 1(x5);   CHECK 3, x7, 0xaa
    lb   x7, 3(x5);   CHECK 4, x7, 0xffffff88
    lh   x7, 0(x5);   CHECK 5, x7, 0xffffaabb
    lhu  x7, 2(x5);   CHECK 6, x7, 0x8899
    sw   x0, 4(x5)
    li   x6, 0x11
    sb   x6, 5(x5)
    lw   x7, 4(x5);   CHECK 7, x7, 0x00001100
    li   x6, 0x2233
    sh   x6, 6(x5)
    lw   x7, 4(x5);   CHECK 8, x7, 0x22331100
    lw   x7, -4(x5)
    sw   x6, -4(x5)
    lw   x7, -4(x5);  CHECK 9, x7, 0x2233
    DONE
