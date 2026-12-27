#!/usr/bin/env python3
"""Assembles a program for this processor.

    tools/assemble.py programs/bubble_sort.asm --data programs/bubble_sort_data.txt

Writes NAME.hex and NAME_data.hex next to the program, for $readmemh, and NAME_switches.md, which lists what to set on the
16 switches to enter the same words by hand.
"""
import argparse
import re
from pathlib import Path

NAMES = ("zero at v0 v1 a0 a1 a2 a3 t0 t1 t2 t3 t4 t5 t6 t7 s0 s1 s2 s3 s4 s5 s6 s7 t8 t9 k0 k1 gp sp fp ra").split()
REGISTERS = {f"${name}": number for number, name in enumerate(NAMES)}
REGISTERS.update({f"${number}": number for number in range(32)})
R_TYPE = {"add": 0x20, "sub": 0x22, "slt": 0x2A}
I_TYPE = {"addi": 0x08, "beq": 0x04, "bne": 0x05, "lw": 0x23, "sw": 0x2B}
WORDS = 256


def immediate(text):
    value = int(text, 0)
    if not -0x8000 <= value <= 0x7FFF:
        raise ValueError(f"{text} does not fit in 16 bits")
    return value & 0xFFFF


def encode(name, operands, address, labels):
    """One instruction as a 32-bit number. address counts words."""
    if name in R_TYPE:
        rd, rs, rt = (REGISTERS[o] for o in operands)
        return rs << 21 | rt << 16 | rd << 11 | R_TYPE[name]
    if name == "addi":
        rt, rs = REGISTERS[operands[0]], REGISTERS[operands[1]]
        low = immediate(operands[2])
    elif name in ("beq", "bne"):
        rs, rt = REGISTERS[operands[0]], REGISTERS[operands[1]]
        low = immediate(str(labels[operands[2]] - address - 1))
    elif name in ("lw", "sw"):
        rt = REGISTERS[operands[0]]
        offset, base = re.fullmatch(r"(-?\w+)\((\$\w+)\)", operands[1]).groups()
        rs, low = REGISTERS[base], immediate(offset)
    else:
        raise ValueError(f"unknown instruction {name}")
    return I_TYPE[name] << 26 | rs << 21 | rt << 16 | low


def assemble(source):
    """Returns (word, text) for each instruction."""
    labels, lines = {}, []
    for number, line in enumerate(source.splitlines(), 1):
        line = line.split("#")[0].strip()
        while match := re.match(r"(\w+):\s*", line):
            labels[match[1]] = len(lines)
            line = line[match.end():]
        if line:
            lines.append((number, line))
    if len(lines) > WORDS:
        raise SystemExit(f"the program has {len(lines)} instructions, and the memory holds {WORDS}")
    program = []
    for address, (number, line) in enumerate(lines):
        name, _, rest = line.partition(" ")
        try:
            word = encode(name, [o.strip() for o in rest.split(",")], address, labels)
        except (ValueError, KeyError, AttributeError) as error:
            raise SystemExit(f"line {number}: {line}: {error}") from error
        program.append((word, re.sub(r"\s+", " ", line)))
    return program


def read_data(text):
    numbers = [int(n, 0) for line in text.splitlines() for n in line.split("#")[0].split()]
    if len(numbers) > WORDS:
        raise SystemExit(f"{len(numbers)} data words do not fit in {WORDS}")
    return [(n & 0xFFFFFFFF, str(n)) for n in numbers]


def write_hex(path, words):
    path.write_text("".join(f"{word:08x} // {text}\n" for word, text in words))


def sheet(title, words):
    rows = [f"## {title}\n", "| Address | Upper half, SW15 to SW0 | Lower half, SW15 to SW0 | Word | Meaning |", "|---|---|---|---|---|"]
    for address, (word, text) in enumerate(words):
        halves = []
        for half in (word >> 16, word & 0xFFFF):
            bits = f"{half:016b}"
            halves.append("`" + " ".join(bits[i:i + 4] for i in range(0, 16, 4)) + "`")
        rows.append(f"| {address:02X} | {halves[0]} | {halves[1]} | `{word:08X}` | `{text}` |")
    return "\n".join(rows) + "\n"


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("program", type=Path)
    parser.add_argument("--data", type=Path)
    args = parser.parse_args()

    program = assemble(args.program.read_text())
    write_hex(args.program.with_suffix(".hex"), program)
    page = [f"# Entering {args.program.name} with the switches\n", "Press KEY1 after each half.\n", sheet("Instructions: SW17 up, SW16 down", program)]
    if args.data:
        data = read_data(args.data.read_text())
        write_hex(args.data.with_suffix(".hex"), data)
        page.append(sheet("Data: SW17 up, SW16 up", data))
    args.program.with_name(args.program.stem + "_switches.md").write_text("\n".join(page))
    print(f"{len(program)} instructions")


if __name__ == "__main__":
    main()
