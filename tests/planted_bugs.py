#!/usr/bin/env python3
"""Check that the tests can find bugs: plant one bug at a time in a copy of the RTL.

  python3 tests/planted_bugs.py random   <work folder>
  python3 tests/planted_bugs.py archtest <work folder> <archtest build folder>

The archtest build folder must already contain generated tests (make archtest).
"""
import os
import re
import shutil
import subprocess
import sys
from concurrent.futures import ThreadPoolExecutor

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
CPU, DMEM = "rtl/bidrv32.sv", "rtl/dmem.sv"

# (name, file, original text, bugged text)
BUGS = [
    ("JALR keeps bit 0", CPU, "{alu_result[31:1], 1'b0}", "alu_result"),
    ("SRA shifts in zeros", CPU, "$signed(rdata1) >>> alu_b", "rdata1 >> alu_b"),
    ("BLTU compares signed", CPU, "(rdata1 <  rdata2)", "($signed(rdata1) < $signed(rdata2))"),
    ("BGE acts as >", CPU, "$signed(rdata1) >= $signed(rdata2)", "$signed(rdata1) > $signed(rdata2)"),
    ("BGEU acts as >", CPU, "(rdata1 >= rdata2)", "(rdata1 > rdata2)"),
    ("LB not sign-extended", CPU, "{{24{shifted[7]}},  shifted[7:0]}", "{24'b0, shifted[7:0]}"),
    ("LHU sign-extended", CPU, "{16'b0, shifted[15:0]}", "{{16{shifted[15]}}, shifted[15:0]}"),
    ("store offset sign lost", CPU, "imm_s = {{20{instr[31]}}", "imm_s = {20'b0"),
    ("branch offset bit 11 lost", CPU, "instr[31], instr[7], instr[30:25]", "instr[31], 1'b0, instr[30:25]"),
    ("branch offset sign lost", CPU, "imm_b = {{19{instr[31]}}, instr[31]", "imm_b = {19'b0, 1'b0"),
    ("JAL offset bit 11 lost", CPU, "instr[19:12], instr[20]", "instr[19:12], 1'b0"),
    ("SH writes one byte", CPU, "4'b0011 << offset", "4'b0001 << offset"),
    ("byte 3 never written", DMEM, "i < 4", "i < 3"),
    ("x0 can be changed", CPU, "(rs1 == 5'd0) ? 32'b0 : regs[rs1]", "regs[rs1]"),
    ("link register gets pc", CPU, "wd = pc_plus4;", "wd = pc;"),
    ("AUIPC ignores pc", CPU, "wd = pc + imm_u", "wd = imm_u"),
    ("ADDI bit 30 acts as SUB", CPU, "(funct3 == 3'b101) && funct7[5]", "funct7[5]"),
    ("FENCE traps", CPU, "OP_FENCE:  ;", "OP_FENCE:  illegal = 1'b1;"),
    # Trap behaviour
    ("register written during trap", CPU, "reg_we && !trap &&", "reg_we &&"),
    ("store during trap", CPU, "!mem_write || trap ||", "!mem_write ||"),
    ("pc moves after trap", CPU, "else if (!trap) pc", "else pc"),
    ("ECALL and EBREAK ignored", CPU, "OP_SYSTEM: illegal = 1'b1", "OP_SYSTEM: illegal = 1'b0"),
    ("illegal funct7 accepted", CPU, "illegal = !(funct7 == 7'b0000000 ||", "illegal = 1'b0 && !(funct7 == 7'b0000000 ||"),
    ("misaligned halfword accepted", CPU, "funct3[1:0] == 2'b01 && offset[0]", "1'b0"),
    ("misaligned jump accepted", CPU, "(pc_next[1:0] != 2'b00)", "1'b0"),
]


def check(job):
    index, (name, file, old, new), mode, work, elfs = job
    copy = os.path.join(work, str(index))
    os.makedirs(copy + "/build")
    for folder in ("rtl", "tb", "tests"):
        shutil.copytree(f"{ROOT}/{folder}", f"{copy}/{folder}")
    text = open(f"{copy}/{file}").read()
    if text.count(old) < 1:
        return name, None, "bug could not be planted: the RTL text has changed"
    text = text.replace(old, new, 1)
    if name.startswith("x0"):
        text = text.replace("&& (rd != 5'd0)", "")
    open(f"{copy}/{file}", "w").write(text)

    if mode == "random":
        subprocess.run("iverilog -g2012 -s tb_top -o build/sim.vvp rtl/*.sv tb/*.sv", shell=True, cwd=copy,
                       check=True, stderr=subprocess.DEVNULL)
        cmd = [sys.executable, "tests/random_compare.py", "build/sim.vvp", "build", "500"]
    else:
        os.symlink(f"{elfs}/bidrv32-rv32i", f"{copy}/build/bidrv32-rv32i")
        open(f"{copy}/build/generated", "w").close()
        cmd = ["tests/archtest/run.sh", f"{ROOT}/../riscv-arch-test", "build"]
    run = subprocess.run(cmd, cwd=copy, capture_output=True, text=True)
    found = re.findall(r"^FAIL:? +(.+)", run.stdout, re.M)
    if not found and run.returncode:
        return name, None, "test did not run: " + run.stderr[-200:]
    detail = f"{len(found)} test(s): " + ", ".join(f.split()[0] for f in found[:3]) if mode == "archtest" else \
        (found[0].split(",")[0] if found else "")
    return name, bool(found), detail


def main():
    mode, work = sys.argv[1], os.path.abspath(sys.argv[2])
    elfs = os.path.abspath(sys.argv[3]) if mode == "archtest" else None
    os.makedirs(work)                                  # must be new, nothing is overwritten
    jobs = [(i, bug, mode, work, elfs) for i, bug in enumerate(BUGS)]
    caught = errors = 0
    with ThreadPoolExecutor(3) as pool:
        for name, found, detail in pool.map(check, jobs):
            print(f"{'ERROR' if found is None else 'caught' if found else 'MISSED':7} {name:30} {detail}", flush=True)
            caught += found is True
            errors += found is None
    print(f"caught {caught} of {len(BUGS)}")
    sys.exit(errors > 0)


if __name__ == "__main__":
    main()
