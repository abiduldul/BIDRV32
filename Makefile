# ───────────────────────────────────────────────
# Project: bidrv32 CPU simulation
# Tools:   iverilog, vvp, gtkwave
# ───────────────────────────────────────────────

# Directories
RTL_DIR    := rtl
TB_DIR     := tb
BUILD_DIR  := build

# Source files
RTL_SRCS   := $(wildcard $(RTL_DIR)/*.sv)
TB_SRCS    := $(wildcard $(TB_DIR)/*.sv)
ALL_SRCS   := $(RTL_SRCS) $(TB_SRCS)

# Top-level testbench module name (must match `module tb_top;` in your TB)
TOP        := tb_top

# Outputs
SIM_BIN    := $(BUILD_DIR)/sim.vvp
WAVE_FILE  := $(BUILD_DIR)/wave.vcd

# iverilog flags
#   -g2012  → enable SystemVerilog 2012 syntax (needed for `logic`, `always_ff`, etc.)
#   -Wall   → show all warnings
#   -s TOP  → specify top module
IVERILOG_FLAGS := -g2012 -Wall -s $(TOP)

# ───────────────────────────────────────────────
# Targets
# ───────────────────────────────────────────────

.PHONY: all sim wave test random compliance archtest planted-bugs bench timing z7lite z7lite-sim z7lite-program clean help

# Program yang dijalankan 'make sim' (mis. make sim PROG=mem)
PROG       ?= alu
TESTS      := alu branch mem
CROSS      ?= riscv32-unknown-elf-

# Default: compile + run + open waves
all: wave

# Assembly -> ELF -> hex (satu word per baris)
$(BUILD_DIR)/%.hex: tests/%.S tests/test.h | $(BUILD_DIR)
	$(CROSS)gcc -march=rv32i -mabi=ilp32 -nostdlib -Wl,-Ttext=0,-e,0 -Itests -o $(BUILD_DIR)/$*.elf $<
	$(CROSS)objcopy -O binary $(BUILD_DIR)/$*.elf $(BUILD_DIR)/$*.bin
	od -An -tx4 -v -w4 $(BUILD_DIR)/$*.bin > $@

# Jalankan semua program uji
test: $(SIM_BIN) $(TESTS:%=$(BUILD_DIR)/%.hex)
	@for t in $(TESTS); do printf '%-8s ' $$t; vvp $(SIM_BIN) +hex=$(BUILD_DIR)/$$t.hex | tee $(BUILD_DIR)/$$t.log; done
	@! grep -q FAIL $(TESTS:%=$(BUILD_DIR)/%.log)

# Bandingkan tiap instruksi dengan model referensi (mis. make random RUNS=5000 SEED=1000)
RUNS       ?= 500
SEED       ?= 0
random: $(SIM_BIN)
	python3 tests/random_compare.py $(SIM_BIN) $(BUILD_DIR) $(RUNS) $(SEED)

# Uji resmi riscv-tests (rv32ui)
RISCV_TESTS ?= ../riscv-tests
compliance:
	CROSS=$(CROSS) tests/compliance/run.sh $(RISCV_TESTS) $(abspath $(BUILD_DIR))/compliance

# RISC-V architectural tests (riscv-arch-test, RV32I)
ARCH_TEST  ?= ../riscv-arch-test
archtest:
	tests/archtest/run.sh $(ARCH_TEST) $(abspath $(BUILD_DIR))/archtest

# Plant 25 bugs one at a time and check that the tests notice (MODE=random or archtest)
MODE       ?= random
planted-bugs:
	rm -rf $(BUILD_DIR)/planted-$(MODE)
	python3 tests/planted_bugs.py $(MODE) $(BUILD_DIR)/planted-$(MODE) $(abspath $(BUILD_DIR))/archtest

# Program C dari riscv-tests/benchmarks, termasuk Dhrystone
bench:
	CROSS=$(CROSS) tests/bench/run.sh $(RISCV_TESTS) $(abspath $(BUILD_DIR))/bench

# Luas, frekuensi, dan daya di Vivado (lama; mis. make timing PART=xc7s25csga225-1)
PART       ?= xc7z020clg400-1
PERIOD     ?= 18
timing:
	mkdir -p $(BUILD_DIR)/$(PART)
	python3 fpga/make_rom.py $(BUILD_DIR)/$(PART)/rom.hex
	cd $(BUILD_DIR)/$(PART) && vivado -mode batch -source $(CURDIR)/fpga/timing.tcl -tclargs $(CURDIR) $(PART) $(PERIOD) > vivado.out
	grep -E '^(HASIL|LOLOS|GAGAL)' $(BUILD_DIR)/$(PART)/vivado.out

# Papan Microphase Z7-Lite 7020: uji mandiri dengan hasil di LED
Z7        := $(BUILD_DIR)/z7lite
$(Z7)/selftest.hex: fpga/z7lite/selftest.S $(wildcard tests/*.S) tests/test.h
	mkdir -p $(Z7)
	$(CROSS)gcc -march=rv32i -mabi=ilp32 -nostdlib -Wl,-Ttext=0,-e,0 -o $(Z7)/selftest.elf $<
	$(CROSS)objcopy -O binary $(Z7)/selftest.elf $(Z7)/selftest.bin
	od -An -tx4 -v -w4 $(Z7)/selftest.bin > $@

z7lite-sim: $(Z7)/selftest.hex
	iverilog -g2012 -s tb_z7lite -o $(Z7)/tb.vvp $(RTL_SRCS) fpga/z7lite/z7lite_top.sv fpga/z7lite/tb_z7lite.sv
	cd $(Z7) && vvp tb.vvp | tee sim.log && grep -q PASS sim.log

z7lite: $(Z7)/selftest.hex
	cd $(Z7) && vivado -mode batch -source $(CURDIR)/fpga/z7lite/build.tcl -tclargs $(CURDIR) > vivado.out
	grep -E '^(HASIL|LOLOS|GAGAL)' $(Z7)/vivado.out

z7lite-program:
	vivado -mode batch -nojournal -nolog -source fpga/z7lite/program.tcl -tclargs $(Z7)/z7lite.bit

# Create build directory if it doesn't exist
$(BUILD_DIR):
	mkdir -p $(BUILD_DIR)

# Compile: combine all .sv files into a single simulation binary
$(SIM_BIN): $(ALL_SRCS) | $(BUILD_DIR)
	@echo "▶ Compiling with iverilog..."
	iverilog $(IVERILOG_FLAGS) -o $@ $(ALL_SRCS)
	@echo "✓ Compilation done: $@"

# Simulate: run the compiled binary, which dumps wave.vcd
sim: $(SIM_BIN) $(BUILD_DIR)/$(PROG).hex
	@echo "▶ Running simulation..."
	cd $(BUILD_DIR) && vvp $(notdir $(SIM_BIN)) +hex=$(PROG).hex +wave
	@echo "✓ Simulation done. Waveform: $(WAVE_FILE)"

# View waves: open the generated VCD in GTKWave
wave: sim
	@echo "▶ Opening GTKWave..."
	gtkwave $(WAVE_FILE) &

# Clean: remove all generated files
clean:
	@echo "▶ Cleaning..."
	rm -rf $(BUILD_DIR)
	@echo "✓ Done"

# Help
help:
	@echo "Available targets:"
	@echo "  make        - compile, simulate, and open GTKWave (default)"
	@echo "  make sim    - compile and simulate (no GUI), PROG=alu|branch|mem"
	@echo "  make test   - jalankan semua program uji"
	@echo "  make random - bandingkan dengan model referensi"
	@echo "  make wave   - same as default"
	@echo "  make compliance - uji resmi riscv-tests (rv32ui)"
	@echo "  make archtest - RISC-V architectural tests (riscv-arch-test, RV32I)"
	@echo "  make planted-bugs - check that the tests can find bugs, MODE=random|archtest"
	@echo "  make bench  - program C dan Dhrystone"
	@echo "  make timing - luas, frekuensi, dan daya di Vivado, PART=..."
	@echo "  make z7lite - bitstream papan Z7-Lite 7020 (z7lite-sim, z7lite-program)"
	@echo "  make clean  - remove build/ directory"
	@echo "  make help   - show this message"