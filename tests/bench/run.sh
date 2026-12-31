#!/usr/bin/env bash
# Jalankan program C dari riscv-tests/benchmarks pada BIDRV32.
#   tests/bench/run.sh [folder riscv-tests] [folder build]
set -euo pipefail

ROOT=$(cd "$(dirname "$0")/../.." && pwd)
SUITE=${1:-$ROOT/../riscv-tests}/benchmarks
BUILD=${2:-$ROOT/build/bench}
CROSS=${CROSS:-riscv32-unknown-elf-}
HERE=$ROOT/tests/bench
RUNS=500        # NUMBER_OF_RUNS di dhrystone.h
CFLAGS="-march=rv32i -mabi=ilp32 -O2 -static -std=gnu99 -fno-common -fno-builtin-printf -DPREALLOCATE=1
        -fno-tree-loop-distribute-patterns -w -nostartfiles
        -Wno-implicit-int -Wno-implicit-function-declaration"

[ -d "$SUITE" ] || { echo "riscv-tests tidak ditemukan di $SUITE"; exit 1; }
mkdir -p "$BUILD"
iverilog -g2012 -s tb_bench -o "$BUILD/tb.vvp" "$ROOT"/rtl/*.sv "$HERE/tb_bench.sv" \
    2> >(grep -v 'sorry: constant selects' >&2)

run_one() {
    local t=$1 result c
    # shellcheck disable=SC2086
    "${CROSS}gcc" $CFLAGS -iquote "$HERE" -I"$HERE" -T"$HERE/link.ld" -Wl,--wrap=debug_printf \
        -Wl,--no-warn-rwx-segments -o "$BUILD/$t.elf" "$HERE/start.S" "$HERE/support.c" "$SUITE/$t"/*.c
    "${CROSS}objcopy" -O binary "$BUILD/$t.elf" "$BUILD/$t.bin"
    truncate -s %4 "$BUILD/$t.bin"
    od -An -tx4 -v -w4 "$BUILD/$t.bin" > "$BUILD/$t.hex"
    vvp "$BUILD/tb.vvp" +hex="$BUILD/$t.hex" 2>/dev/null > "$BUILD/$t.log"
    result=$(grep -aE '^(PASS|FAIL)' "$BUILD/$t.log" || echo "FAIL tanpa keluaran")
    if [ "$t" = dhrystone ] && [[ $result == PASS* ]]; then
        # Bandingkan tiap nilai akhir dengan baris "should be" sesudahnya.
        awk -v runs=$RUNS '
            /should be:/ { sub(/.*should be: */, ""); if ($0 == "Number_Of_Runs + 10") $0 = runs + 10
                           if ($0 !~ /implementation/) { n++; if ($0 != v) { print "  salah: " v " != " $0; bad = 1 } } next }
            { v = $0; sub(/^[^:]*: */, "", v) }
            END { exit bad || n != 20 }' "$BUILD/$t.log" || result="FAIL nilai akhir Dhrystone salah"
    fi
    printf '%-10s %s\n' "$t" "$result"
    [[ $result == PASS* ]] || return 1
    if [ "$t" = dhrystone ] && [[ $result == PASS* ]]; then
        c=${result#*terukur=}; c=${c%% *}
        awk -v c="$c" -v r=$RUNS 'BEGIN { printf "Dhrystone 2.1: %.1f siklus per putaran, %.3f DMIPS/MHz\n", c/r, 1e6*r/c/1757 }'
    fi
}

# Empat program sekaligus; keluaran ditampilkan berurutan setelah semuanya selesai.
TESTS="median memcpy multiply qsort rsort towers vvadd dhrystone"
export -f run_one
export SUITE BUILD CROSS HERE RUNS CFLAGS
rc=0
printf '%s\n' $TESTS | xargs -P 4 -I{} bash -c 'set -eo pipefail; run_one {} > "$BUILD/{}.out" 2>&1' || rc=1
for t in $TESTS; do cat "$BUILD/$t.out"; done
exit $rc
