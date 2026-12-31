# BIDRV32 verification

| Command | What it checks | Result on 31 December 2026 |
|---|---|---|
| `make test` | Directed tests: `alu`, `branch`, `mem` | 3 passed |
| `make random` | Random programs compared with a Python model | 10,000 programs (4 million instructions) match |
| `make compliance` | Official `riscv-tests` rv32ui suite, commit `7cd98fb` | 41 passed, 0 failed, 2 skipped |
| `make archtest` | RISC-V architectural tests for RV32I (`riscv-arch-test`, commit `fb087eb`) | 39 passed, 0 failed |
| `make bench` | 8 C programs from `riscv-tests/benchmarks`, including Dhrystone | 8 passed |
| `make z7lite-sim` | Z7-Lite board design, including a reset in the middle of a program | passed |
| `make z7lite` | `alu`, `branch`, and `mem` tests on the Z7-Lite board at 50 MHz | passed |

## Random tests (`make random`)

`random_compare.py` generates random programs, runs them on both the RTL and a Python model, and compares:

- **after every instruction:** the PC, the register written, the memory address, and the data stored;
- **at the end:** all 32 registers, the full 4 KB data memory, and the PC at the `trap`. The CPU gets 3 extra clocks to confirm that it has really stopped.

The programs include every RV32I instruction, nested backward loops, function calls, `JALR` (including odd addresses), negative offsets, jumps longer than 2 KB, and 17 kinds of `trap` ending (`ECALL`, `EBREAK`, illegal, misaligned).

The script tracks 245 conditions that must occur. With 500 programs (the default) or more, the test **fails** if any of them is missed.

    make random RUNS=5000 SEED=1000

On a failure, the script shows the first instruction that differs and the command to repeat that seed.

To check the test itself, `make planted-bugs` plants 25 bugs, one at a time, in a copy of the RTL. The random tests catch all 25.

## Architectural tests (`make archtest`)

[riscv-arch-test](https://github.com/riscv/riscv-arch-test) is RISC-V International's own test suite. Its Sail reference model computes the correct results, and every test checks the CPU against them. BIDRV32 passes all 39 tests in the `I` group, the only group required for the RVI20 (base integer) profile.

One-time setup, from this repository's folder. It needs Python 3.11 or newer and about 1 GB of disk space:

    git clone --depth 1 https://github.com/riscv/riscv-arch-test ../riscv-arch-test
    cd ../riscv-arch-test
    python3 -m venv .venv
    .venv/bin/pip install -e ./framework -e ./generators/testgen -e ./generators/coverage
    mkdir tools
    curl -L https://github.com/riscv/sail-riscv/releases/download/0.17.1/sail-riscv-Linux-x86_64.tar.gz | tar xz -C tools --strip-components=1

`archtest/` holds the BIDRV32 configuration: RV32I only, no CSRs, and misaligned accesses not supported. The privileged tests are switched off because the CPU has no privilege modes.

With `make planted-bugs MODE=archtest`, these tests catch 19 of the 25 planted bugs. The 6 they miss are all in how the CPU stops on an error (`trap`), which this test group does not check. The random tests cover that behaviour.

## Official tests (`make compliance`)

These need `riscv-tests` next to this repository's folder:

    git clone https://github.com/riscv-software-src/riscv-tests ../riscv-tests

`compliance/riscv_test.h` replaces the official test environment, which uses CSRs. Two tests are skipped:

- `fence_i`: tests the Zifencei extension, which is not part of base RV32I. The instruction memory here cannot be written.
- `ma_data`: expects misaligned accesses to work, but this core deliberately raises `trap`.
