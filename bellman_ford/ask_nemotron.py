#!/usr/bin/env python3
"""Has NVIDIA Nemotron 3.5 Super VL write Bellman-Ford in assembly, until the processor gets every network right.

    bellman_ford/ask_nemotron.py                 one conversation, writes programs/bellman_ford.asm
    bellman_ford/ask_nemotron.py --runs 5        five conversations, and the fastest right program

Each program runs on the processor in a simulation. If an answer is wrong, Nemotron gets the smallest network that fails.
"""
import argparse
import json
import re
import sys
import tempfile
import time
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

import processor
import reference
from networks import FAR, LINK_COUNT, LINKS, MAX_COST, MAX_LINKS, MAX_ROUTERS, Network, networks

sys.path.insert(0, str(processor.ROOT / "tools"))
from nemotron import MODEL, Nemotron  # noqa: E402

PROGRAM = processor.ROOT / "programs" / "bellman_ford.asm"
RECORD = Path(__file__).resolve().parent / "nemotron_runs.json"
TRIES = 6
TRIAL, TRIAL_SEED = 300, 1000  # the random networks here differ from those of check.py

PROMPT = f"""Write the Bellman-Ford algorithm in assembly for a small MIPS processor. It finds the cheapest route from router 1 to
every router in a computer network.

The processor has only these instructions:
  add $d, $s, $t     sub $d, $s, $t     slt $d, $s, $t   ($d is 1 if $s < $t as signed numbers, otherwise 0)
  addi $t, $s, number     lw $t, number($s)     sw $t, number($s)     beq $s, $t, label     bne $s, $t, label
There is nothing else: no li, move, sll, mul, j, blt, bge or nop, and no .data, .text or other directives. A number is
between -32768 and 32767. There is no delay slot, and no instruction has to wait for another one. Registers have the usual names
($zero, $t0 to $t9, $s0 to $s7, $a0 to $a3, $v0, $v1). Labels end with a colon, and comments start with #.
The program can have up to 256 instructions, and starts at the first one.

The data memory has 256 words of 32 bits. lw and sw take byte addresses, so word w is at address 4 * w:
  word 0           n, the number of routers, from 2 to {MAX_ROUTERS}. Routers are numbered from 1 to n.
  words 1 to n     your answer: word r is the cheapest cost from router 1 to router r, or {FAR} if no route leads there
  word {LINK_COUNT}          m, the number of links, from 0 to {MAX_LINKS}
  from word {LINKS} on  three words for each link: from, to, cost. A link leads one way, from router "from" to router "to".
                   The cost is from 0 to {MAX_COST}.
Words 1 to n hold random numbers before the program runs. The program must not change word 0 or any word from {LINK_COUNT} on.

What it has to do: set the cost of router 1 to 0 and all others to {FAR}. Then go n - 1 times over all links, and for each link
set cost[to] to cost[from] + the link's cost if that is less. A link from a router that is still at {FAR} never gives less,
so it needs no special case.

The program ends with a branch to itself: done: beq $zero, $zero, done

Reply with the whole program in one ```asm block."""


class Rejected(Exception):
    """An answer without a program that can run."""


def program(answer: str) -> str:
    blocks = re.findall(r"```\w*[ \t]*\n(.*?)```", answer, re.S)
    if not blocks:
        raise Rejected("There is no ```asm block in the answer.")
    source = blocks[-1].rstrip() + "\n"
    try:
        processor.assemble(source)
    except SystemExit as error:  # how tools/assemble.py says what is wrong
        raise Rejected(f"The program doesn't assemble. {error}") from None
    return source


def shown(network: Network) -> str:
    links = ", ".join(f"{a} to {b} for {cost}" for a, b, cost in network.links) or "none"
    return f"n = {network.routers}, m = {len(network.links)}, links in this order: {links}"


def trial(command: list[str], source: str, trials: list[Network], right: list[list[int]]) -> tuple[int, str, int]:
    """How many networks fail, what to say about the smallest of them, and the clock cycles for a network on average."""
    failed, runs = [], processor.simulate(command, source, trials)
    cycles = round(sum(run.cycles for run in runs) / len(runs))
    for network, run, answer in zip(trials, runs, right):
        found = processor.faults(network, run, answer)
        if found:
            failed.append((len(network.links), network.routers, shown(network), found))
    if not failed:
        return 0, "", cycles
    _, _, network, found = min(failed)
    return len(failed), (f"{len(failed)} of {len(trials)} networks give a wrong result. The smallest one of them has {network}.\n"
                         + "\n".join(found)), cycles


def converse(command: list[str], trials: list[Network], right: list[list[int]], budget: float) -> dict:
    """One conversation, which ends at the first right program."""
    nemotron, messages, tries = Nemotron(budget), [{"role": "user", "content": PROMPT}], []
    while len(tries) < TRIES:
        started = time.time()
        reply = nemotron.ask(messages)
        wait, source, failed, cycles = round(time.time() - started, 1), "", None, None
        if not reply.finished:
            complaint = "The answer was cut off, because it was too long."
        else:
            try:
                source = program(reply.text)
                failed, complaint, cycles = trial(command, source, trials, right)
            except Rejected as error:
                complaint = str(error)
        tries.append({"seconds": wait, "failed": failed, "cycles": cycles, "complaint": complaint, "program": source})
        if failed == 0:
            break
        messages += [{"role": "assistant", "content": reply.text or "(no answer)"},
                     {"role": "user", "content": complaint + "\nCorrect the program, and reply with all of it in one ```asm block."}]
    return {"model": MODEL, "right": tries[-1]["failed"] == 0, "cost_usd": round(nemotron.spent, 5), "tries": tries}


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--runs", type=int, default=1)
    parser.add_argument("--budget", type=float, default=0.25, help="US dollars for each conversation")
    args = parser.parse_args()
    trials = networks(TRIAL, TRIAL_SEED)
    right = reference.answers(trials)
    with tempfile.TemporaryDirectory() as scratch:
        command = processor.build(Path(scratch), "verilator")
        with ThreadPoolExecutor(8) as pool:
            runs = list(pool.map(lambda _: converse(command, trials, right, args.budget), range(args.runs)))
    for number, run in enumerate(runs, 1):
        failures = ", ".join("not a program" if one["failed"] is None else f"{one['failed']} wrong" for one in run["tries"])
        print(f"run {number}: {'right' if run['right'] else 'not right'} after {len(run['tries'])} tries ({failures}), "
              f"${run['cost_usd']:.4f}")
    RECORD.write_text(json.dumps(runs, indent=1) + "\n")
    right_ones = [run["tries"][-1] for run in runs if run["right"]]
    if right_ones:
        fastest = min(right_ones, key=lambda one: one["cycles"])
        PROGRAM.write_text(fastest["program"])
        print(f"wrote {PROGRAM.relative_to(processor.ROOT)}, which takes {fastest['cycles']:,} clock cycles for a network on average")
    sys.exit(not right_ones)


if __name__ == "__main__":
    main()
