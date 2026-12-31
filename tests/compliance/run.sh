#!/usr/bin/env bash
# Jalankan rv32ui dari riscv-tests pada BIDRV32.
#   tests/compliance/run.sh [folder riscv-tests] [folder build]
set -euo pipefail

ROOT=$(cd "$(dirname "$0")/../.." && pwd)
SUITE=${1:-$ROOT/../riscv-tests}
BUILD=${2:-$ROOT/build/compliance}
CROSS=${CROSS:-riscv32-unknown-elf-}
HERE=$ROOT/tests/compliance

[ -d "$SUITE/isa/rv32ui" ] || { echo "riscv-tests tidak ditemukan di $SUITE"; exit 1; }
mkdir -p "$BUILD"
iverilog -g2012 -s tb_compliance -o "$BUILD/tb.vvp" "$ROOT"/rtl/*.sv "$HERE/tb_compliance.sv" \
    2> >(grep -v 'sorry: constant selects' >&2)

pass=0; fail=0; skip=0
for src in "$SUITE"/isa/rv32ui/*.S; do
    t=$(basename "$src" .S)
    # Di luar RV32I dasar pada core ini, jadi tidak dijalankan:
    case $t in
        fence_i) echo "SKIP  $t: ekstensi Zifencei (kode mengubah dirinya sendiri)"; skip=$((skip+1)); continue ;;
        ma_data) echo "SKIP  $t: akses tidak sejajar (core ini sengaja trap)";      skip=$((skip+1)); continue ;;
    esac
    "${CROSS}gcc" -march=rv32i -mabi=ilp32 -nostdlib -nostartfiles -static \
        -I"$HERE" -I"$SUITE/isa/macros/scalar" -T"$HERE/link.ld" \
        -Wl,--no-relax -Wl,--no-warn-rwx-segments -o "$BUILD/$t.elf" "$src"
    "${CROSS}objcopy" -O binary "$BUILD/$t.elf" "$BUILD/$t.bin"
    od -An -tx4 -v -w4 "$BUILD/$t.bin" > "$BUILD/$t.hex"
    out=$(vvp "$BUILD/tb.vvp" +hex="$BUILD/$t.hex" 2>/dev/null | grep -E '^(PASS|FAIL)' || echo "FAIL: tanpa keluaran")
    printf '%-6s%-8s %s\n' "${out%% *}" "$t" "${out#* }"
    if [[ $out == PASS* ]]; then pass=$((pass+1)); else fail=$((fail+1)); fi
done

echo "lulus $pass, gagal $fail, dilewati $skip"
[ "$fail" -eq 0 ] && [ "$pass" -gt 0 ]
