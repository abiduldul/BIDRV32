# BIDRV32

BIDRV32 is a 32-bit RISC-V CPU written in SystemVerilog. It uses a single-cycle design, so every instruction completes in one clock. It complies with the RISC-V RV32I instruction set architecture (ISA). It passes all 39 RV32I tests in riscv-arch-test, RISC-V International's official architectural test suite. These tests check each instruction against Sail, the official RISC-V reference model. The CPU also passes:
- 41 instruction tests from riscv-tests.
- 10,000 random programs (4 million instructions), compared with a separate Python model after every instruction.
- 8 compiled C programs, including Dhrystone.
- a self-test on a real FPGA board at 50 MHz.

## Specifications

| | |
|---|---|
| Instruction set | Base RV32I, 32 registers × 32 bits |
| Architecture | Single-cycle, no pipeline, separate instruction and data memories |
| Cycles per instruction (CPI) | 1, for every instruction |
| Performance | 1.55 DMIPS/MHz (Dhrystone 2.1), about 78 DMIPS at 50 MHz |
| Reset address | `0x0000_0000` |
| Reset | `rstn`, asynchronous, active low |
| Byte order | Little-endian |

### FPGA results

Measured after place and route in Vivado 2025.1, with 4 KB of instruction memory and 4 KB of data memory. These figures come from Vivado's analysis. The CPU has been run at 50 MHz on the board.

| | XC7Z020-1 (Z7-Lite 7020) |
|---|---|
| Maximum frequency | **51.3 MHz** (19.5 ns) |
| LUTs, CPU only | 1,581 |
| LUTs, CPU + memories | 2,673 (5%) |
| Flip-flops | 1,024 (1%) |
| Block RAM / DSP | 0 / 0  |
| Estimated total chip power | 0.14 W |
| - of which dynamic power | 0.04 W |

## Interface

| Signal | Direction | Description |
|---|---|---|
| `clk`, `rstn` | in | Clock and reset |
| `pc[31:0]` | out | Instruction address |
| `instr[31:0]` | in | Instruction at address `pc` |
| `dmem_addr[31:0]` | out | Data address (in bytes) |
| `dmem_wdata[31:0]`, `dmem_wstrb[3:0]` | out | Write data, with one `wstrb` bit per byte; `0000` = no write |
| `dmem_rdata[31:0]` | in | Read data |
| `trap` | out | CPU has stopped and stays stopped until reset |

`trap` goes high on `ECALL`, `EBREAK`, an illegal instruction, a misaligned data access, or a jump to an address that is not a multiple of 4. The instruction that causes it does not change any register or memory.

## Usage

Simulation requires `iverilog`, `python3`, and `riscv32-unknown-elf-gcc`. The `timing` and `z7lite` commands also need Vivado. `compliance`, `bench`, and `archtest` use external test suites; see the [setup steps](tests/README.md).

**Check that the CPU is correct** (simulation)

| Command | What it does |
|---|---|
| `make test` | Runs three short assembly programs: `alu` (arithmetic, logic, shifts), `branch` (branches, loops, function calls), and `mem` (byte, halfword, and word access). Prints `PASS`, or the number of the check that failed. |
| `make random` | Generates 500 random programs, runs them on the CPU and on a Python model, and compares every instruction. It also checks that the CPU stops correctly on errors. Use `RUNS=5000` for more programs and `SEED=1000` for different ones. |
| `make compliance` | Runs the `riscv-tests` rv32ui programs, one for nearly every instruction. |
| `make archtest` | Runs the 39 official RISC-V architectural tests for RV32I. The expected results come from Sail, the RISC-V reference model. |
| `make planted-bugs` | Tests the tests: puts 25 bugs, one at a time, into a copy of the RTL and reports which ones are caught. Your RTL is not changed. Add `MODE=archtest` to check the architectural tests instead of the random tests (run `make archtest` first). |

**Measure performance and debug**

| Command | What it does |
|---|---|
| `make bench` | Compiles 8 C programs, such as sorting, multiplication, and Dhrystone, runs them in simulation, checks their results, and reports the clock cycles and DMIPS/MHz. |
| `make sim PROG=branch` | Runs one program (`alu`, `branch`, or `mem`) and records every signal in `build/wave.vcd`. |
| `make wave PROG=branch` | Same as `make sim`, then opens the waveform in GTKWave. |
| `make timing` | Places and routes the CPU in Vivado, then reports the maximum frequency. Area, power, and the longest path are saved as `.rpt` files in `build/<part>/`. Takes several minutes. Use `PART=` to choose another chip. |

**Run on the Z7-Lite 7020 board**

| Command | What it does |
|---|---|
| `make z7lite-sim` | Simulates the complete board design, including the reset button and LEDs. |
| `make z7lite` | Builds `build/z7lite/z7lite.bit`, which runs the `alu`, `branch`, and `mem` tests on the CPU at 50 MHz. It stops if timing is not met. |
| `make z7lite-program` | Loads the bitstream onto the board over USB JTAG. `PL_LED1` on and `PL_LED2` blinking means all tests passed; `PL_LED2` on without blinking means a test failed. The board loses the bitstream when it is powered off, so load it again each time. |

`make clean` deletes the `build/` folder, and `make help` lists the commands.

**RISC-V conformance:** passes all 39 RV32I tests in the RISC-V architectural test suite (`riscv-arch-test`, commit `fb087eb`), run in simulation on 31 December 2026. This is a self-run result, not an official RISC-V certification.

**Not yet verified:** C programs and random tests on the board, a board with the XC7S25, and measured power.

## Limitations

- No CSRs, interrupts, timer, or privilege modes.
- No hardware multiply or divide (M extension); the compiler uses software routines instead.
- `FENCE` is treated as a NOP.
- Misaligned data accesses are not supported.

## Folder contents

| Folder | Contents |
|---|---|
| `rtl/` | `bidrv32.sv` (CPU), `irom.sv`, `dmem.sv` |
| `tb/` | Main testbench |
| `tests/` | Test programs, random tests, `archtest/`, `compliance/`, `bench/` |
| `fpga/` | Vivado measurements and the `z7lite/` board design |
