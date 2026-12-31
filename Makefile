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

.PHONY: all sim wave test random compliance clean help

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

# Bandingkan dengan model referensi memakai program acak
random: $(SIM_BIN)
	python3 tests/random_compare.py $(SIM_BIN) $(BUILD_DIR)

# Uji resmi riscv-tests (rv32ui)
RISCV_TESTS ?= ../riscv-tests
compliance:
	CROSS=$(CROSS) tests/compliance/run.sh $(RISCV_TESTS) $(abspath $(BUILD_DIR))/compliance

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
	@echo "  make clean  - remove build/ directory"
	@echo "  make help   - show this message"