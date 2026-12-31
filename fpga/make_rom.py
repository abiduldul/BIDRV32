#!/usr/bin/env python3
"""Tulis rom.hex: 1024 instruksi dari program uji acak (semua jenis instruksi)."""
import os
import random
import sys

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "tests"))
from random_compare import WORDS, Generator, write_hex  # noqa: E402

code, seed = [], 0
while len(code) < WORDS:
    code += Generator(random.Random(seed)).program()[64:]   # tanpa inisialisasi register
    seed += 1
write_hex(sys.argv[1], code[:WORDS])
