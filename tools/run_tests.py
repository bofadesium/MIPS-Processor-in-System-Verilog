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


def testbenches():
    return sorted(path.stem.removesuffix("_TB") for path in (ROOT / "tb").glob("*_TB.sv"))


def compile_testbench(name, rtl=ROOT / "rtl", build=ROOT / "build"):
    """Returns (program, errors). rtl can be another folder with changed modules."""
    build.mkdir(parents=True, exist_ok=True)
    program = build / f"{name}.vvp"
    # a module's testbench only needs that module, so an error elsewhere can't fail it
    module = Path(rtl) / f"{name}.sv"
    whole = name in ("TOP_LEVEL", "PIPELINE")
    sources = sorted(Path(rtl).glob("*.sv")) if whole else [module]
    command = ["iverilog", "-g2012", "-DSIMULATION", "-o", program, "-s", f"{name}_TB"]
    compiled = subprocess.run([*command, *sources, ROOT / "tb" / f"{name}_TB.sv"], cwd=ROOT, capture_output=True, text=True)
    return program, compiled.stderr if compiled.returncode else ""


def simulate(program, arguments=(), timeout=TIMEOUT):
    """Returns (passed, output)."""
    try:
        run = subprocess.run(["vvp", "-n", program, *arguments], cwd=ROOT, capture_output=True, text=True, timeout=timeout)
    except subprocess.TimeoutExpired:
        return False, f"no result after {timeout} seconds"
    output = "\n".join(line for line in run.stdout.splitlines() if "$finish called" not in line)
    return bool(re.search(r"^PASS: ", output, re.M)) and "FAIL" not in output, output


def run(names, rtl=ROOT / "rtl", build=ROOT / "build"):
    """Runs several testbenches at the same time. Returns a list of (name, passed, output)."""
    # the random programs are split over several processes, each with its own seed
    jobs = [(name, (f"+seed={seed}",)) for name in names for seed in (SEEDS if name == "PIPELINE" else (1,))]
    with ThreadPoolExecutor(os.cpu_count()) as pool:
        compiled = dict(zip(names, pool.map(lambda name: compile_testbench(name, rtl, build), names)))

        def job(item):
            program, errors = compiled[item[0]]
            return (False, "does not compile:\n" + errors) if errors else simulate(program, item[1])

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
