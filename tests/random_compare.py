#!/usr/bin/env python3
"""Uji acak: jalankan program acak di RTL dan di model Python, lalu bandingkan register.

Model di bawah ditulis terpisah dari RTL, langsung dari definisi instruksi RV32I.
"""
import random
import subprocess
import sys

M = 0xFFFFFFFF
BASE = 0x200  # x31 menunjuk ke sini untuk load/store


def sext(v, bits):
    return ((v & ((1 << bits) - 1)) ^ (1 << (bits - 1))) - (1 << (bits - 1))


def r_type(f7, rs2, rs1, f3, rd, op):
    return f7 << 25 | rs2 << 20 | rs1 << 15 | f3 << 12 | rd << 7 | op


def i_type(imm, rs1, f3, rd, op):
    return (imm & 0xFFF) << 20 | rs1 << 15 | f3 << 12 | rd << 7 | op


def s_type(imm, rs2, rs1, f3):
    return ((imm >> 5) & 0x7F) << 25 | rs2 << 20 | rs1 << 15 | f3 << 12 | (imm & 0x1F) << 7 | 0x23


def b_type(imm, rs2, rs1, f3):
    return (((imm >> 12) & 1) << 31 | ((imm >> 5) & 0x3F) << 25 | rs2 << 20 | rs1 << 15 |
            f3 << 12 | ((imm >> 1) & 0xF) << 8 | ((imm >> 11) & 1) << 7 | 0x63)


def alu(f3, alt, a, b):
    sh = b & 31
    return [
        lambda: a - b if alt else a + b,
        lambda: a << sh,
        lambda: int(sext(a, 32) < sext(b, 32)),
        lambda: int(a < b),
        lambda: a ^ b,
        lambda: sext(a, 32) >> sh if alt else a >> sh,
        lambda: a | b,
        lambda: a & b,
    ][f3]() & M


def make_program(rng):
    """Kembalikan (kode, register akhir menurut model)."""
    x = [0] * 32
    mem = bytearray(4096)
    code = []

    def put(rd, val):
        if rd:
            x[rd] = val & M

    # isi awal: x1..x30 acak (lui + addi), x31 = BASE, memori di sekitar BASE = 0
    for rd in range(1, 31):
        hi, lo = rng.getrandbits(20), rng.getrandbits(12)
        code.append(hi << 12 | rd << 7 | 0x37)
        code.append(i_type(lo, rd, 0, rd, 0x13))
        put(rd, (hi << 12) + sext(lo, 12))
    code.append(i_type(BASE, 0, 0, 31, 0x13))
    x[31] = BASE
    for off in range(0, 64, 4):
        code.append(s_type(off, 0, 31, 2))

    for _ in range(300):
        kind = rng.choice(["reg", "imm", "load", "store", "branch", "lui", "auipc", "jal"])
        rd, rs1, rs2 = rng.randrange(31), rng.randrange(32), rng.randrange(32)
        pc = 4 * len(code)
        if kind == "reg":
            f3 = rng.randrange(8)
            alt = rng.randrange(2) if f3 in (0, 5) else 0
            code.append(r_type(alt << 5, rs2, rs1, f3, rd, 0x33))
            put(rd, alu(f3, alt, x[rs1], x[rs2]))
        elif kind == "imm":
            f3 = rng.randrange(8)
            alt = 0
            if f3 in (1, 5):
                alt = rng.randrange(2) if f3 == 5 else 0
                imm = alt << 10 | rng.randrange(32)
            else:
                imm = rng.getrandbits(12)
            code.append(i_type(imm, rs1, f3, rd, 0x13))
            put(rd, alu(f3, alt, x[rs1], sext(imm, 12) & M))
        elif kind in ("load", "store"):
            f3 = rng.choice([0, 1, 2, 4, 5] if kind == "load" else [0, 1, 2])
            size = 1 << (f3 & 3)
            off = rng.randrange(0, 64, size)
            addr = BASE + off
            if kind == "load":
                code.append(i_type(off, 31, f3, rd, 0x03))
                v = int.from_bytes(mem[addr:addr + size], "little")
                put(rd, sext(v, 8 * size) if f3 < 4 else v)
            else:
                code.append(s_type(off, rs2, 31, f3))
                mem[addr:addr + size] = (x[rs2] & ((1 << 8 * size) - 1)).to_bytes(size, "little")
        elif kind == "branch":
            f3 = rng.choice([0, 1, 4, 5, 6, 7])
            a, b = x[rs1], x[rs2]
            taken = {0: a == b, 1: a != b, 4: sext(a, 32) < sext(b, 32),
                     5: sext(a, 32) >= sext(b, 32), 6: a < b, 7: a >= b}[f3]
            code.append(b_type(8, rs2, rs1, f3))       # lompati satu instruksi
            code.append(i_type(1, rd, 0, rd, 0x13))    # addi rd, rd, 1
            if not taken:
                put(rd, x[rd] + 1)
        elif kind in ("lui", "auipc"):
            hi = rng.getrandbits(20)
            code.append(hi << 12 | rd << 7 | (0x37 if kind == "lui" else 0x17))
            put(rd, (hi << 12) + (pc if kind == "auipc" else 0))
        else:  # jal maju, melompati satu instruksi
            code.append(0x0080006F | rd << 7)
            code.append(i_type(1, 0, 0, 30, 0x13))     # tidak boleh dijalankan
            put(rd, pc + 4)

    code.append(i_type(0, 0, 0, 10, 0x13))             # a0 = 0
    x[10] = 0
    code.append(0x73)                                  # ecall
    return code, x


def main():
    sim, build = sys.argv[1], sys.argv[2]
    runs = 200
    for seed in range(runs):
        code, expected = make_program(random.Random(seed))
        assert len(code) <= 1024, "program melebihi ukuran irom"
        path = f"{build}/random.hex"
        with open(path, "w") as f:
            f.writelines(f"{w:08x}\n" for w in code)
        out = subprocess.run(["vvp", sim, f"+hex={path}", "+dump"],
                             capture_output=True, text=True, check=True).stdout
        got = {int(p[1]): int(p[2], 16) for p in (l.split() for l in out.splitlines())
               if p and p[0] == "REG"}
        bad = [i for i in range(32) if got.get(i) != expected[i]]
        if "PASS" not in out or bad:
            print(out.splitlines()[0] if out else "tanpa keluaran")
            for i in bad:
                print(f"  seed {seed}: x{i} RTL={got.get(i)} model={expected[i]}")
            sys.exit(1)
    print(f"PASS: {runs} program acak cocok dengan model")


if __name__ == "__main__":
    main()
