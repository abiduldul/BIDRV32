#define ecall j 100f

#define fail fail_alu
#include "../../tests/alu.S"
#undef fail
100: bnez a0, bad
    .purgem CHECK
    .purgem DONE

#define fail fail_branch
#include "../../tests/branch.S"
#undef fail
100: bnez a0, bad
    .purgem CHECK
    .purgem DONE

#define fail fail_mem
#include "../../tests/mem.S"
#undef fail
100: bnez a0, bad

    li   t1, 1
    j    report
bad:
    li   t1, 2
report:
    li   t0, 0x10000000
    sw   t1, 0(t0)
#undef ecall
    ecall
