#!/usr/bin/env python3
"""Checks the proof, runs the assembly program on the processor for many random networks, and compares every answer with the
proven reference.

    bellman_ford/check.py                                        10,000 networks in Verilator
    bellman_ford/check.py --simulator iverilog --networks 100    fewer, in Icarus Verilog
"""
import argparse
import sys
import tempfile
from pathlib import Path

import processor
import reference
from networks import FAR, networks


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("program", nargs="?", type=Path, default=processor.ROOT / "programs" / "bellman_ford.asm")
    parser.add_argument("--networks", type=int, default=10_000)
    parser.add_argument("--seed", type=int, default=1)
    parser.add_argument("--simulator", choices=("verilator", "iverilog"), default="verilator")
    args = parser.parse_args()

    print("proof:", reference.check_proof())
    tried = networks(args.networks, args.seed)
    right = reference.answers(tried)
    with tempfile.TemporaryDirectory() as scratch:
        runs = processor.simulate(processor.build(Path(scratch), args.simulator), args.program.read_text(), tried, args.seed)
    wrong = 0
    for number, (network, run, answer) in enumerate(zip(tried, runs, right)):
        found = processor.faults(network, run, answer)
        wrong += bool(found)
        if found and wrong <= 3:
            print(f"network {number}: {network}\n  " + "\n  ".join(found))
    costs = [cost for answer in right for cost in answer]
    cycles = [run.cycles for run in runs]
    print(f"{len(tried)} networks with {sum(len(network.links) for network in tried):,} links. Of {len(costs):,} answers, "
          f"{costs.count(FAR):,} are \"no route\".")
    print(f"clock cycles for one network: {sum(cycles) / len(cycles):,.0f} on average, {max(cycles):,} at most")
    print(f"FAIL: {wrong} networks are wrong" if wrong else "PASS: the processor agrees with the proven reference on all of them")
    sys.exit(bool(wrong))


if __name__ == "__main__":
    main()
