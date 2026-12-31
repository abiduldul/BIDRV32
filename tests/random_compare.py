#!/usr/bin/env python3
"""Uji acak: jalankan program acak di RTL dan di model Python, bandingkan TIAP instruksi.

  python3 tests/random_compare.py <sim.vvp> <folder build> [jumlah program] [seed awal]

Tiga bagian:
  Model    - penerjemah RV32I yang ditulis terpisah dari RTL, dari definisi instruksi.
  Generator- membuat program acak yang pasti berakhir (loop memakai register pencacah).
  Cakupan  - mencatat apa saja yang benar-benar dijalankan. Uji GAGAL bila ada yang terlewat.
"""
import random
import subprocess
import sys

M = 0xFFFFFFFF
WORDS = 1024                # ukuran irom dan dmem di testbench (word)
MAX_STEPS = 15000           # testbench berhenti di 20000 siklus
SPECIAL = [0, 1, 2, M, M - 1, 0x80000000, 0x7FFFFFFF, 0x80000001, 0xFFFF8000, 0x8000, 0xFF, 0x80]


def sext(v, bits):
    return ((v & ((1 << bits) - 1)) ^ (1 << (bits - 1))) - (1 << (bits - 1))


# ───────────── Penyusun instruksi ─────────────
def r_type(f7, rs2, rs1, f3, rd, op=0x33):
    return f7 << 25 | rs2 << 20 | rs1 << 15 | f3 << 12 | rd << 7 | op


def i_type(imm, rs1, f3, rd, op=0x13):
    return (imm & 0xFFF) << 20 | rs1 << 15 | f3 << 12 | rd << 7 | op


def s_type(imm, rs2, rs1, f3):
    return ((imm >> 5) & 0x7F) << 25 | rs2 << 20 | rs1 << 15 | f3 << 12 | (imm & 0x1F) << 7 | 0x23


def b_type(imm, rs2, rs1, f3):
    return (((imm >> 12) & 1) << 31 | ((imm >> 5) & 0x3F) << 25 | rs2 << 20 | rs1 << 15 |
            f3 << 12 | ((imm >> 1) & 0xF) << 8 | ((imm >> 11) & 1) << 7 | 0x63)


def jal(imm, rd):
    return (((imm >> 20) & 1) << 31 | ((imm >> 1) & 0x3FF) << 21 | ((imm >> 11) & 1) << 20 |
            ((imm >> 12) & 0xFF) << 12 | rd << 7 | 0x6F)


def jalr(imm, rs1, rd):
    return i_type(imm, rs1, 0, rd, 0x67)


def auipc(hi, rd):
    return hi << 12 | rd << 7 | 0x17


def li(rd, val):
    """Muat konstanta 32 bit: lui + addi."""
    return [((val + 0x800) & 0xFFFFF000) | rd << 7 | 0x37, i_type(val, rd, 0, rd)]


# ───────────── Model ─────────────
R_NAMES = {(0, 0): "add", (0, 32): "sub", (1, 0): "sll", (2, 0): "slt", (3, 0): "sltu", (4, 0): "xor",
           (5, 0): "srl", (5, 32): "sra", (6, 0): "or", (7, 0): "and"}
LOADS = {0: "lb", 1: "lh", 2: "lw", 4: "lbu", 5: "lhu"}
STORES = {0: "sb", 1: "sh", 2: "sw"}
BRANCHES = {0: "beq", 1: "bne", 4: "blt", 5: "bge", 6: "bltu", 7: "bgeu"}


def alu(name, a, b):
    sh = b & 31
    return {
        "add": lambda: a + b, "sub": lambda: a - b, "sll": lambda: a << sh,
        "slt": lambda: int(sext(a, 32) < sext(b, 32)), "sltu": lambda: int(a < b),
        "xor": lambda: a ^ b, "srl": lambda: a >> sh, "sra": lambda: sext(a, 32) >> sh,
        "or": lambda: a | b, "and": lambda: a & b,
    }[name]() & M


class Trap(Exception):
    pass


class Model:
    def __init__(self, code, data, cov):
        self.code, self.mem, self.cov = code, bytearray(data), cov
        self.x, self.pc = [0] * 32, 0

    def step(self):
        """Jalankan satu instruksi. Kembalikan efeknya, atau lempar Trap tanpa mengubah state."""
        w, pc, x, hit = self.code[self.pc // 4], self.pc, self.x, self.cov.add
        op, rd, f3, rs1, rs2, f7 = w & 127, w >> 7 & 31, w >> 12 & 7, w >> 15 & 31, w >> 20 & 31, w >> 25
        a, b = x[rs1], x[rs2]
        imm_i = sext(w >> 20, 12)
        nxt, res, addr, store = pc + 4, None, None, None

        if op == 0x33 or op == 0x13:
            is_reg = op == 0x33
            name = R_NAMES.get((f3, f7 if is_reg or f3 in (1, 5) else 0))
            if name is None:
                raise Trap("illegal alu")
            res = alu(name, a, b if is_reg else imm_i & M)
            hit(name if is_reg else name + "i")
            if f3 in (1, 5):
                hit(f"{name} geser {(b if is_reg else rs2) & 31}")
        elif op == 0x37 or op == 0x17:
            res = (w & 0xFFFFF000) + (pc if op == 0x17 else 0)
            hit("lui" if op == 0x37 else "auipc")
        elif op == 0x03 or op == 0x23:
            load = op == 0x03
            name = (LOADS if load else STORES).get(f3)
            if name is None:
                raise Trap("illegal load" if load else "illegal store")
            off = imm_i if load else sext(f7 << 5 | rd, 12)
            size = 1 << (f3 & 3)
            addr = (a + off) & M
            if addr % size:
                raise Trap(f"misaligned {name}")
            hit(f"{name} byte {addr & 3} offset {'-' if off < 0 else '+'}")
            m = addr % len(self.mem)
            if load:
                v = int.from_bytes(self.mem[m:m + size], "little")
                res = sext(v, 8 * size) if f3 < 4 else v
                if rd and rd == rs1:
                    hit("load rd=rs1")
            else:
                store = (b & ((1 << 8 * size) - 1), size)
                self.mem[m:m + size] = store[0].to_bytes(size, "little")
        elif op == 0x63:
            name = BRANCHES.get(f3)
            if name is None:
                raise Trap("illegal branch")
            off = sext((w >> 31) << 12 | (w >> 7 & 1) << 11 | (w >> 25 & 63) << 5 | (w >> 8 & 15) << 1, 13)
            sa, sb = sext(a, 32), sext(b, 32)
            if {"beq": a == b, "bne": a != b, "blt": sa < sb, "bge": sa >= sb,
                    "bltu": a < b, "bgeu": a >= b}[name]:
                nxt = pc + off
                if nxt % 4:
                    raise Trap("misaligned branch")
                hit(f"{name} diambil {'mundur' if off < 0 else 'maju'}")
                if abs(off) >= 2048:
                    hit(f"branch jauh {'mundur' if off < 0 else 'maju'}")
            else:
                hit(f"{name} tidak diambil")
                if off % 4:
                    hit("branch tidak sejajar, tidak diambil")
            if a == b:
                hit(f"{name} nilai sama")
        elif op == 0x6F:
            off = sext((w >> 31) << 20 | (w >> 12 & 255) << 12 | (w >> 20 & 1) << 11 | (w >> 21 & 1023) << 1, 21)
            nxt, res = pc + off, pc + 4
            if nxt % 4:
                raise Trap("misaligned jal")
            hit(f"jal {'mundur' if off < 0 else 'maju'}")
            if abs(off) >= 2048:
                hit(f"jal jauh {'mundur' if off < 0 else 'maju'}")
        elif op == 0x67:
            if f3:
                raise Trap("illegal jalr")
            t = (a + imm_i) & M
            nxt, res = t & ~1, pc + 4
            if nxt % 4:
                raise Trap("misaligned jalr")
            hit(f"jalr {'mundur' if nxt < pc else 'maju'}")
            hit(f"jalr offset {'-' if imm_i < 0 else '+'}")
            if t & 1:
                hit("jalr alamat ganjil")
            if rd and rd == rs1:
                hit("jalr rd=rs1")
        elif op == 0x0F and f3 == 0:
            hit("fence")
        elif w == 0x73:
            raise Trap("ecall")
        elif w == 0x00100073:
            raise Trap("ebreak")
        elif op == 0x73:
            raise Trap("illegal system")
        else:
            raise Trap("illegal opcode")

        if res is not None:
            res &= M
            hit("tulis x0" if rd == 0 else f"rd x{rd}")
            if rd:
                x[rd] = res
        self.pc = nxt & M
        write = (rd, res) if res is not None and rd else None
        return pc, w, write, addr, store


# ───────────── Generator ─────────────
class Generator:
    """Semua blok memakai alamat relatif PC, jadi bisa disusun dan disarangkan bebas."""

    def __init__(self, rng):
        self.rng = rng
        regs = list(range(1, 32))
        rng.shuffle(regs)
        # Dipilih acak tiap program supaya semua register mendapat semua peran.
        self.base, self.tmp, *self.pool = regs[:6]
        self.free = [0] + regs[6:]             # boleh ditulis instruksi biasa
        self.base_val = 0x800 + rng.randrange(-8, 9)

    def rd(self):
        return self.rng.choice(self.free)

    def rs_pair(self):
        a = self.rng.randrange(32)
        return a, a if self.rng.random() < 0.1 else self.rng.randrange(32)

    def mem_op(self, base, base_val, rd=None):
        """Satu load/store sejajar di mana saja dalam 4 KB."""
        rng = self.rng
        load = rd is not None or rng.random() < 0.5
        f3 = rng.choice(list(LOADS if load else STORES))
        size = 1 << (f3 & 3)
        # sebagian besar di area sempit agar store dan load saling bertemu
        lo, hi = (0x7E0, 0x820) if rng.random() < 0.6 else (0, 4 * WORDS)
        while True:
            addr = rng.randrange(lo, hi, size)
            if -2048 <= addr - base_val <= 2047:
                break
        if load:
            return i_type(addr - base_val, base, f3, self.rd() if rd is None else rd, 0x03)
        return s_type(addr - base_val, rng.randrange(32), base, f3)

    def plain(self):
        """Satu instruksi yang tidak mengubah alur program."""
        rng = self.rng
        kind = rng.choices(["reg", "imm", "mem", "lui", "auipc", "fence", "skew"], [6, 6, 6, 1, 1, .3, .3])[0]
        rs1, rs2 = self.rs_pair()
        if kind == "reg":
            f3, f7 = rng.choice(list(R_NAMES))
            return r_type(f7, rs2, rs1, f3, self.rd())
        if kind == "imm":
            f3 = rng.randrange(8)
            imm = rng.choice([0, 1, -1, -2048, 2047, rng.getrandbits(12)])
            if f3 in (1, 5):
                imm = rng.randrange(32) | (rng.randrange(2) << 10 if f3 == 5 else 0)
            return i_type(imm, rs1, f3, self.rd())
        if kind == "mem":
            return self.mem_op(self.base, self.base_val)
        if kind == "lui":
            return rng.getrandbits(20) << 12 | self.rd() << 7 | 0x37
        if kind == "auipc":
            return auipc(rng.getrandbits(20), self.rd())
        if kind == "fence":
            return 0x0FF0000F
        # target tidak sejajar, tetapi tidak pernah diambil: tidak boleh trap
        return b_type(rng.choice([-6, 6, 10]), rs1, rs1, rng.choice([1, 4, 6]))

    def body(self, pool, n):
        out = []
        for _ in range(n):
            out += self.block(pool) if self.rng.random() < 0.3 else [self.plain()]
        return out

    def jump_via_jalr(self, dist, rd):
        """Lompat sejauh dist byte dari awal blok ini, lewat auipc + addi + jalr."""
        off = self.rng.randrange(-2000, 2000)
        if not -2048 <= dist - off <= 2047:
            off = dist // 2
        odd = 1 if (off % 2 == 0 and self.rng.random() < 0.5) else 0
        return [auipc(0, self.tmp), i_type(dist - off, self.tmp, 0, self.tmp), jalr(off + odd, self.tmp, rd)]

    def loop(self, reg, body, count):
        """Loop mundur; keenam jenis branch bisa menjadi penutupnya."""
        kind, t = self.rng.choice(list(BRANCHES.values())), self.tmp
        dec = i_type(-1, reg, 0, reg)
        start, tail = count, [dec]
        if kind == "bne":
            args = (0, reg, 1)
        elif kind == "blt":
            args = (reg, 0, 4)                         # 0 < reg
        elif kind == "bltu":
            args = (reg, 0, 6)
        elif kind == "bge":
            start, args = count - 1, (0, reg, 5)       # reg >= 0
        elif kind == "beq":
            tail, args = [dec, i_type(1, reg, 2, t)], (0, t, 0)    # t = reg < 1
        else:
            tail, args = [dec, i_type(1, reg, 3, t)], (t, 0, 7)    # 0 >= t
        dist = -4 * (len(body) + len(tail))
        return [i_type(start, 0, 0, reg)] + body + tail + [b_type(dist, *args)]

    def block(self, pool):
        rng = self.rng
        kinds = ["branch", "branch", "jal", "jalr", "addr"] + (["loop", "call"] if pool else [])
        kind = rng.choice(kinds)
        if kind == "addr":                             # load dengan rd = rs1
            val = rng.randrange(0, 4 * WORDS)
            return li(self.tmp, val) + [self.mem_op(self.tmp, val, rd=self.tmp)]
        if kind == "loop":
            return self.loop(pool[0], self.body(pool[1:], rng.randrange(1, 7)), rng.randrange(1, 5))
        if kind == "call":
            ra, fn = pool[0], self.body(pool[1:], rng.randrange(1, 6))
            fn.append(jalr(rng.randrange(2), ra, 0))   # ret, kadang dengan offset ganjil
            return [jal(4 * len(fn) + 4, 0)] + fn + self.call(-4 * len(fn), ra)
        skipped = self.body(pool, rng.randrange(1, 5))
        dist = 4 * len(skipped)
        if kind == "branch":
            rs1, rs2 = self.rs_pair()
            return [b_type(dist + 4, rs2, rs1, rng.choice(list(BRANCHES)))] + skipped
        if kind == "jal":
            return [jal(dist + 4, self.rd())] + skipped
        return self.jump_via_jalr(dist + 12, rng.choice([self.rd(), self.tmp])) + skipped

    def call(self, dist, ra):
        return [jal(dist, ra)] if self.rng.random() < 0.5 else self.jump_via_jalr(dist, ra)

    def ending(self):
        """Instruksi yang harus menghentikan CPU."""
        rng = self.rng
        rs1, rs2, rd = rng.randrange(32), rng.randrange(32), rng.randrange(1, 32)
        kind = rng.choice(["ecall", "ebreak", "illegal", "illegal", "mem", "mem", "jump", "jump"])
        if kind == "ecall":
            return [0x73]
        if kind == "ebreak":
            return [0x00100073]
        if kind == "illegal":
            return [rng.choice([
                r_type(rng.choice([1, 2, 16, 64, 33]), rs2, rs1, rng.randrange(8), rd),   # termasuk MUL/DIV
                r_type(32, rs2, rs1, rng.choice([1, 2, 3, 4, 6, 7]), rd),
                r_type(rng.choice([1, 32, 64]), rs2, rs1, 1, rd, 0x13),                   # SLLI
                r_type(rng.choice([1, 33, 64]), rs2, rs1, 5, rd, 0x13),                   # SRLI/SRAI
                i_type(0, self.base, rng.choice([3, 6, 7]), rd, 0x03),
                s_type(0, rs2, self.base, rng.randrange(3, 8)),
                b_type(8, rs1, rs1, rng.choice([2, 3])),
                i_type(0, rs1, rng.randrange(1, 8), rd, 0x67),
                i_type(rng.choice([0x300, 0xC00]), rs1, rng.choice([1, 2, 3, 5, 6, 7]), rd, 0x73),  # CSR
                0, M, 0x00000001, r_type(0, rs2, rs1, 0, rd, rng.choice([0x07, 0x2F, 0x3B, 0x53, 0x0B, 0x32])),
            ])]
        if kind == "mem":
            f3 = rng.choice([1, 2, 5, 9, 10])          # 9, 10 = SH, SW
            size = 1 << (f3 & 3)
            off = 16 - self.base_val % 4 + rng.randrange(1, size)
            return [s_type(off, rs2, self.base, f3 - 8) if f3 > 7 else i_type(off, self.base, f3, rd, 0x03)]
        return rng.choice([
            [jal(rng.choice([6, -6, 10]), rd)],
            [b_type(rng.choice([6, -6, 10]), rs1, rs1, rng.choice([0, 5, 7]))],
            [auipc(0, self.tmp), jalr(rng.choice([10, 11, -6]), self.tmp, rd)],
        ])

    def program(self):
        rng, code = self.rng, []
        for r in range(1, 32):
            code += li(r, rng.choice(SPECIAL) if rng.random() < 0.5 else rng.getrandbits(32))
        code += li(self.base, self.base_val)
        size = rng.randrange(150, 800)
        far = rng.random() < 0.3                       # sebagian program menguji lompatan > 2 KB

        ra, cnt = self.pool[0], self.pool[1]
        fn = self.body([], 4) + [jalr(0, ra, 0)]       # fungsi di awal, dipanggil lagi dari ujung program
        code.append(jal(4 * len(fn) + 4, 0))
        fn_at = 4 * len(code)
        code += fn
        if far:
            filler = [self.plain() for _ in range(520)]
            skip = 4 * len(filler) + 4
            how = rng.randrange(3)
            if how == 0:
                code += [b_type(skip, 0, 0, rng.choice([0, 5, 7]))] + filler
            elif how == 1:
                code += [jal(skip, self.rd())] + filler
            else:
                code += self.loop(cnt, filler, 2)
            size = 0
        while len(code) < size:
            code += self.block(self.pool) if rng.random() < 0.4 else [self.plain()]
        code += self.call(fn_at - 4 * len(code), ra) if fn_at - 4 * len(code) > -3900 else []
        code += self.ending()
        # Bila CPU salah meneruskan setelah trap, instruksi ini mengubah state dan ketahuan.
        code += [i_type(1, r, 0, r) for r in range(1, 9)]
        return code


# ───────────── Cakupan yang wajib tercapai ─────────────
def required():
    need = {"lui", "auipc", "fence", "tulis x0", "load rd=rs1", "jalr rd=rs1", "jalr alamat ganjil",
            "jalr maju", "jalr mundur", "jalr offset +", "jalr offset -", "jal maju", "jal mundur",
            "jal jauh maju", "jal jauh mundur", "branch jauh maju", "branch jauh mundur",
            "branch tidak sejajar, tidak diambil"}
    need |= set(R_NAMES.values()) | {n + "i" for n in R_NAMES.values() if n != "sub"}
    need |= {f"rd x{r}" for r in range(1, 32)}
    need |= {f"{n} geser {s}" for n in ("sll", "srl", "sra") for s in range(32)}
    for f3, n in list(LOADS.items()) + list(STORES.items()):
        need |= {f"{n} byte {b} offset {s}" for b in range(0, 4, 1 << (f3 & 3)) for s in "+-"}
    for n in BRANCHES.values():
        need |= {f"{n} diambil maju", f"{n} diambil mundur", f"{n} tidak diambil", f"{n} nilai sama"}
    need |= {"trap " + t for t in (
        "ecall", "ebreak", "illegal alu", "illegal load", "illegal store", "illegal branch", "illegal jalr",
        "illegal system", "illegal opcode", "misaligned lh", "misaligned lhu", "misaligned lw", "misaligned sh",
        "misaligned sw", "misaligned jal", "misaligned jalr", "misaligned branch")}
    return need


# ───────────── Perbandingan ─────────────
def expected_run(code, data, cov):
    """Jalankan model. Kembalikan (jejak, model, sebab trap)."""
    model, trace = Model(code, data, cov), []
    while len(trace) < MAX_STEPS:
        try:
            trace.append(model.step())
        except Trap as t:
            cov.add(f"trap {t}")
            return trace, model, str(t)
    return None


def describe(entry):
    pc, instr, write, addr, store = entry
    s = f"pc={pc:08x} instr={instr:08x}"
    if write:
        s += f" x{write[0]}={write[1]:08x}"
    if addr is not None:
        s += f" alamat={addr:08x}"
    if store:
        s += f" tulis={store[0]:0{2 * store[1]}x}"
    return s


def parse_step(p):
    """Baris T dari testbench -> bentuk yang sama dengan Model.step()."""
    pc, instr, we, rd, wd, is_load, strb, addr, wdata = p
    write = (int(rd), int(wd, 16)) if we == "1" and rd != "0" else None
    strb, store, a = int(strb, 2), None, None
    if strb:
        lane = (strb & -strb).bit_length() - 1
        size = bin(strb).count("1")
        a = int(addr, 16)
        if strb != ((1 << size) - 1) << lane or a % 4 != lane:
            raise ValueError(f"wstrb {strb:04b} tidak cocok dengan alamat {addr}")
        store = (int(wdata, 16) >> 8 * lane & ((1 << 8 * size) - 1), size)
    elif is_load == "1":
        a = int(addr, 16)
    return int(pc, 16), int(instr, 16), write, a, store


def compare(out, trace, model):
    """Kembalikan pesan perbedaan pertama, atau None bila sama."""
    steps, regs, mem, final = [], {}, {}, None
    for line in out.splitlines():
        p = line.split()
        if not p:
            continue
        if p[0] == "T":
            steps.append(p[1:])
        elif p[0] == "REG":
            regs[int(p[1])] = p[2]
        elif p[0] == "MEM":
            mem[int(p[1])] = p[2]
        elif p[0] == "END":
            final = p[1:]
    for i, want in enumerate(trace):
        if i >= len(steps):
            return f"RTL berhenti setelah {i} instruksi, seharusnya {describe(want)}"
        try:
            got = parse_step(steps[i])
        except ValueError as e:                        # termasuk nilai X
            return f"instruksi ke-{i}: {e}\n    model {describe(want)}"
        if got != want:
            return f"instruksi ke-{i}:\n    RTL   {describe(got)}\n    model {describe(want)}"
    if len(steps) > len(trace):
        return f"RTL terus berjalan setelah pc={model.pc:08x}, seharusnya trap"
    if final != ["1", f"{model.pc:08x}"]:
        return f"trap/pc akhir RTL={final}, model pc={model.pc:08x}"
    for i in range(32):
        if regs.get(i) != f"{model.x[i]:08x}":
            return f"akhir: x{i} RTL={regs.get(i)} model={model.x[i]:08x}"
    for i in range(WORDS):
        want = f"{int.from_bytes(model.mem[4 * i:4 * i + 4], 'little'):08x}"
        if mem.get(i) != want:
            return f"akhir: mem[{4 * i:03x}] RTL={mem.get(i)} model={want}"
    return None


def write_hex(path, words):
    with open(path, "w") as f:
        f.writelines(f"{w:08x}\n" for w in words)


def main():
    sim, build = sys.argv[1], sys.argv[2]
    runs = int(sys.argv[3]) if len(sys.argv) > 3 else 500
    first = int(sys.argv[4]) if len(sys.argv) > 4 else 0
    cov, total = set(), 0
    prog, data_file = f"{build}/random.hex", f"{build}/random_data.hex"

    for seed in range(first, first + runs):
        rng = random.Random(seed)
        while True:                                    # buang program yang terlalu panjang
            code = Generator(rng).program()
            code += [0] * (WORDS - len(code))          # sisa irom = instruksi ilegal
            data = rng.randbytes(4 * WORDS)
            local = set()
            result = expected_run(code, data, local) if len(code) == WORDS else None
            if result:
                break
        trace, model, _ = result
        cov |= local
        total += len(trace)
        write_hex(prog, code)
        write_hex(data_file, [int.from_bytes(data[i:i + 4], "little") for i in range(0, len(data), 4)])
        out = subprocess.run(["vvp", sim, f"+hex={prog}", f"+data={data_file}", "+trace"],
                             capture_output=True, text=True, check=True).stdout
        error = compare(out, trace, model)
        if error:
            print(f"FAIL: seed {seed}, {error}")
            print(f"  ulangi: python3 tests/random_compare.py {sim} {build} 1 {seed}")
            sys.exit(1)

    print(f"PASS: {runs} program acak, {total} instruksi, semuanya cocok dengan model")
    need = required()
    missing = sorted(need - cov)
    print(f"Cakupan: {len(need) - len(missing)}/{len(need)}")
    if missing:
        print("  belum tercakup: " + ", ".join(missing))
        if runs >= 500:
            sys.exit("FAIL: cakupan tidak lengkap")


if __name__ == "__main__":
    main()
