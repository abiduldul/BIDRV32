// RVMODEL macros for BIDRV32. The memory map is implemented by tb_archtest.sv:
//   0x1000_0000  write: print one character
//   0x2000_0000  write: 1 = test passed, 2 = test failed
// STANDARD_SM_SUPPORTED is not defined because BIDRV32 has no CSRs.
#ifndef _RVMODEL_MACROS_H
#define _RVMODEL_MACROS_H

#define RVMODEL_DATA_SECTION

#define RVMODEL_HALT_PASS   \
  li   x1, 1               ;\
  li   t0, 0x20000000      ;\
  sw   x1, 0(t0)           ;\
  ecall                    ;

#define RVMODEL_HALT_FAIL   \
  li   x1, 2               ;\
  li   t0, 0x20000000      ;\
  sw   x1, 0(t0)           ;\
  ecall                    ;

#define RVMODEL_IO_WRITE_STR(_R1, _R2, _R3, _STR_PTR) \
1:                           ;                        \
  lbu  _R1, 0(_STR_PTR)      ;                        \
  beqz _R1, 3f               ;                        \
  li   _R2, 0x10000000       ;                        \
  sw   _R1, 0(_R2)           ;                        \
  addi _STR_PTR, _STR_PTR, 1 ;                        \
  j 1b                       ;                        \
3:

// Required by the framework even though BIDRV32 has no interrupts.
#define RVMODEL_INTERRUPT_LATENCY 10
#define RVMODEL_TIMER_INT_SOON_DELAY 10000

#endif
