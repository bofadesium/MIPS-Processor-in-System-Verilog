#!/usr/bin/env python3
"""Runs the testbenches with Icarus Verilog.

    tools/run_tests.py              all of them
    tools/run_tests.py ALU CONTROL  only these
"""
import argparse
import os
import re
import subprocess
import sys
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
TIMEOUT = 100  # seconds
SEEDS = range(1, 9)


WHOLE = ("TOP_LEVEL", "PIPELINE")  # these testbenches need every module


def testbenches(root=ROOT):
    return sorted(path.stem.removesuffix("_TB") for path in (root / "tb").glob("*_TB.sv"))


def compile_testbench(name, root=ROOT):
    """Returns (program, errors)."""
    program = root / "build" / f"{name}.vvp"
    program.parent.mkdir(parents=True, exist_ok=True)
    # a module's testbench only gets that module, so an error elsewhere can't fail it
    sources = sorted((root / "rtl").glob("*.sv")) if name in WHOLE else [root / "rtl" / f"{name}.sv"]
    command = ["iverilog", "-g2012", "-DSIMULATION", "-o", program, "-s", f"{name}_TB", *sources, root / "tb" / f"{name}_TB.sv"]
    compiled = subprocess.run([str(part).replace(f"{root}/", "") for part in command], cwd=root, capture_output=True, text=True)
    return program, compiled.stderr if compiled.returncode else ""


def simulate(program, arguments=(), root=ROOT, timeout=TIMEOUT):
    """Returns (passed, output)."""
    try:
        run = subprocess.run(["vvp", "-n", program, *arguments], cwd=root, capture_output=True, text=True, timeout=timeout)
    except subprocess.TimeoutExpired:
        return False, f"no result after {timeout} seconds"
    output = "\n".join(line for line in run.stdout.splitlines() if "$finish called" not in line)
    return bool(re.search(r"^PASS: ", output, re.M)) and "FAIL" not in output, output


def run(names, root=ROOT):
    """Runs several testbenches at the same time. root can be a changed copy of the project.
    Returns a list of (name, passed, output)."""
    # the random programs are split over several processes, each with its own seed
    jobs = [(name, (f"+seed={seed}",)) for name in names for seed in (SEEDS if name == "PIPELINE" else (1,))]
    with ThreadPoolExecutor(os.cpu_count()) as pool:
        compiled = dict(zip(names, pool.map(lambda name: compile_testbench(name, root), names)))

        def job(item):
            program, errors = compiled[item[0]]
            return (False, "does not compile:\n" + errors) if errors else simulate(program, item[1], root)

        return [(name, *result) for (name, _), result in zip(jobs, pool.map(job, jobs))]


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("names", nargs="*", metavar="NAME")
    results = run(parser.parse_args().names or testbenches())

    failed = 0
    for name, passed, output in results:
        failed += not passed
        lines = output.strip().splitlines() or ["no output"]
        shown = [line for line in lines if line.startswith(("PASS", "CYCLES"))] if passed else lines
        print(f"{'ok  ' if passed else 'FAIL'} {name:20} {shown[-1]}")
        for line in shown[:-1]:
            print(f"       {line}")
    print(f"\n{len(results) - failed} of {len(results)} runs pass")
    sys.exit(bool(failed))


if __name__ == "__main__":
    main()
