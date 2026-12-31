// Environment minimal untuk riscv-tests (rv32ui) di BIDRV32.
// Environment resmi (riscv-test-env) memakai CSR, yang belum ada di core ini.
// Uji selesai dengan ECALL: a0 = 0 lulus, a0 ganjil = (nomor uji << 1) | 1.
#ifndef BIDRV32_RISCV_TEST_H
#define BIDRV32_RISCV_TEST_H

#define TESTNUM gp

#define RVTEST_RV32U
#define RVTEST_RV64U

#define RVTEST_CODE_BEGIN   .section .text.init; .globl _start; _start: li TESTNUM, 0;
#define RVTEST_CODE_END     unimp

#define RVTEST_PASS         li a0, 0; ecall
#define RVTEST_FAIL         slli a0, TESTNUM, 1; ori a0, a0, 1; ecall

#define RVTEST_DATA_BEGIN   .align 4;
#define RVTEST_DATA_END     .align 4;

#endif
