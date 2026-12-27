"""Runs a program on the pipelined processor, for many networks, in a simulation with Verilator or Icarus Verilog."""
import os
import random
import subprocess
import sys
import tempfile
from concurrent.futures import ThreadPoolExecutor
from dataclasses import dataclass
from pathlib import Path

from networks import WORDS, Network

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT / "tools"))
from assemble import assemble  # noqa: E402

TOP, TESTBENCH = "BELLMAN_FORD_TB", "bellman_ford/BELLMAN_FORD_TB.sv"
HALT = 0x1000FFFF  # a branch to itself, which ends a program
LIMIT = 200_000  # clock cycles for one network


@dataclass
class Run:
    finished: bool
    cycles: int
    before: list[int]
    after: list[int]


def build(folder: Path, simulator: str) -> list[str]:
    """Compiles the processor. Returns the command that simulates it."""
    sources = [*(str(path.relative_to(ROOT)) for path in sorted((ROOT / "rtl").glob("*.sv"))), TESTBENCH]
    if simulator == "verilator":
        command = ["verilator", "--binary", "--timing", "-O3", "--build-jobs", "4", "-DSIMULATION", "-Wno-fatal", "-Wno-lint",
                   "--top-module", TOP, "--Mdir", str(folder), *sources]
        run = [str(folder / f"V{TOP}")]
    else:
        command = ["iverilog", "-g2012", "-DSIMULATION", "-o", str(folder / TOP), "-s", TOP, *sources]
        run = ["vvp", "-n", str(folder / TOP)]
    done = subprocess.run(command, cwd=ROOT, capture_output=True, text=True)
    if done.returncode:
        raise SystemExit(f"{command[0]} failed:\n{done.stderr[-3000:]}")
    return run


def simulate(command: list[str], source: str, networks: list[Network], seed: int = 1) -> list[Run]:
    """Assembles a program, and runs it once for each network. Several simulations share the work."""
    code = [word for word, _ in assemble(source)]
    code += [HALT] * (WORDS - len(code))
    junk = random.Random(seed)
    before = [network.memory(junk) for network in networks]
    share = -(-len(before) // (os.cpu_count() or 1))
    parts = [before[i:i + share] for i in range(0, len(before), share)]
    with ThreadPoolExecutor(len(parts)) as pool:
        return [run for runs in pool.map(lambda part: simulate_part(command, code, part), parts) for run in runs]


def simulate_part(command: list[str], code: list[int], before: list[list[int]]) -> list[Run]:
    with tempfile.TemporaryDirectory() as scratch:
        files = {name: Path(scratch) / name for name in ("code", "networks", "out")}
        files["code"].write_text("\n".join(f"{word:08x}" for word in code))
        files["networks"].write_text("\n".join(" ".join(f"{word:08x}" for word in memory) for memory in before))
        done = subprocess.run([*command, *(f"+{name}={path}" for name, path in files.items()), f"+count={len(before)}",
                               f"+limit={LIMIT}"], cwd=ROOT, capture_output=True, text=True)
        if "DONE" not in done.stdout:
            raise SystemExit(f"the simulation failed:\n{(done.stdout + done.stderr)[-3000:]}")
        lines = files["out"].read_text().splitlines()
    runs = []
    for memory, line in zip(before, lines, strict=True):
        finished, cycles, *words = line.split()
        # a word that still has x bits, which only Icarus shows, can't be right
        after = [int(word, 16) if "x" not in word else -1 for word in words]
        runs.append(Run(finished == "1", int(cycles), memory, after))
    return runs


def faults(network: Network, run: Run, answer: list[int]) -> list[str]:
    """What is wrong with one run, in words. An empty list is a right one."""
    if not run.finished:
        return [f"The program had not ended after {LIMIT} clock cycles."]
    found = [f"Word {router} (router {router}) is {signed(run.after[router])}, but {right} is right."
             for router, right in enumerate(answer, 1) if run.after[router] != right]
    changed = network.changed(run.before, run.after)
    if changed:
        found.append(f"The program changed words of the network, which it must only read: {changed}")
    return found


def signed(word: int) -> int:
    return word - 2 ** 32 if word >= 2 ** 31 else word
