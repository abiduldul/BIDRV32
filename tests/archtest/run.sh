#!/usr/bin/env bash
# Run the RISC-V architectural tests (riscv-arch-test, ACT4) for RV32I on BIDRV32.
#   tests/archtest/run.sh [riscv-arch-test folder] [build folder]
# The Sail reference model computes the expected results; each test checks itself.
# Tests are generated only once per build folder. Delete the folder to regenerate them.
set -euo pipefail

ROOT=$(cd "$(dirname "$0")/../.." && pwd)
export HERE=$ROOT/tests/archtest
SUITE=$(cd "${1:-$ROOT/../riscv-arch-test}" && pwd) || { echo "riscv-arch-test not found"; exit 1; }
mkdir -p "${2:-$ROOT/build/archtest}"
export BUILD; BUILD=$(cd "${2:-$ROOT/build/archtest}" && pwd)
ELFS=$BUILD/bidrv32-rv32i/elfs
EXPECTED=39         # RV32I tests in tests/rv32i/I

if [ ! -f "$BUILD/generated" ]; then
    (cd "$SUITE" && PATH=$SUITE/tools/bin:$PATH .venv/bin/act "$HERE/test_config.yaml" -w "$BUILD" -j 4) \
        > "$BUILD/generate.log" 2>&1 || { tail -20 "$BUILD/generate.log"; exit 1; }
    touch "$BUILD/generated"
fi

iverilog -g2012 -s tb_archtest -o "$BUILD/tb.vvp" "$ROOT"/rtl/*.sv "$HERE/tb_archtest.sv" \
    2> >(grep -v 'sorry: constant selects' >&2)

run_one() {
    local out=$BUILD/run/$(basename "$1" .elf)
    riscv32-unknown-elf-objcopy -O binary "$1" "$out.bin"
    truncate -s %4 "$out.bin"
    od -An -tx4 -v -w4 "$out.bin" > "$out.hex"
    timeout 10 vvp "$BUILD/tb.vvp" +hex="$out.hex" > "$out.log" 2>/dev/null || true
    rm -f "$out.bin" "$out.hex"
}
export -f run_one
rm -rf "$BUILD/run"; mkdir -p "$BUILD/run"
find "$ELFS" -name '*.elf' -print0 | xargs -0 -P 4 -I{} bash -c 'run_one {}'

pass=0; fail=0
for log in "$BUILD"/run/*.log; do
    t=$(basename "$log" .log)
    # Both the test's own report and the testbench must agree.
    if grep -aq 'RVCP-SUMMARY: TEST PASSED' "$log" && grep -aq '^RESULT PASS' "$log" \
        && ! grep -aq 'RESULT FAIL' "$log"; then
        printf 'PASS  %-12s %s\n' "$t" "$(grep -a '^RESULT PASS' "$log" | sed 's/RESULT PASS //')"
        pass=$((pass+1))
    else
        printf 'FAIL  %-12s %s\n' "$t" "$(grep -a 'RESULT FAIL' "$log" | head -1)"
        fail=$((fail+1))
    fi
done
echo "passed $pass, failed $fail, expected $EXPECTED"
[ "$fail" -eq 0 ] && [ "$pass" -eq "$EXPECTED" ]
