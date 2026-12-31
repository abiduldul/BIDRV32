// Pengganti util.h milik riscv-tests/benchmarks: tanpa CSR dan tanpa ekstensi A.
// Alamat 0x1000_0000 ke atas ditangani testbench (tb_bench.sv).
#ifndef BIDRV32_BENCH_UTIL_H
#define BIDRV32_BENCH_UTIL_H
#include <stdint.h>

#define MMIO_PUTC   (*(volatile uint32_t *)0x10000000)   // tulis: cetak satu karakter
#define MMIO_CYCLE  (*(volatile uint32_t *)0x10000004)   // baca: jumlah siklus sejak reset
#define MMIO_STATS  (*(volatile uint32_t *)0x10000008)   // tulis 1/0: mulai/berhenti mengukur

#define read_csr(reg) MMIO_CYCLE                         // satu-satunya CSR yang dibaca: mcycle

#define static_assert(cond) _Static_assert(cond, #cond)   // rsort memakai bentuk satu argumen

void setStats(int enable);
int printf(const char *fmt, ...);

static inline int verify(int n, const volatile int *test, const int *ref)
{
    for (int i = 0; i < n; i++)
        if (test[i] != ref[i]) return i + 1;
    return 0;
}
#endif
