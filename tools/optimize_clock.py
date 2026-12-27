#!/usr/bin/env python3
"""Makes the clock faster with Nemotron. It proposes changes, and simulations and Quartus decide which ones stay.

    tools/optimize_clock.py --rounds 6 --budget 1.00

In each round Nemotron gets the slowest paths from Quartus's timing analyzer and the source, and writes several changes. A
change stays only if every testbench passes and, on average over three compilations, the bubble sort takes less time. It
also stays if it takes as long but the other slow paths got shorter, because the next change can build on that. If two
changes of a round are good, they are merged and measured together. The testbenches of the whole processor can't be changed.
The best version ends up in build/optimize/best, and --apply copies it into the project. Every try is written to
results/clock.json.
"""
import argparse
import json
import re
import shutil
import subprocess
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

from measure_clock import groups, measure
from nemotron import HOW_TO_EDIT, MODEL, Nemotron, Refused, apply_changes
from run_tests import ROOT, WHOLE, run, testbenches

WORK = ROOT / "build" / "optimize"
LOG = ROOT / "results" / "clock.json"
TARGET = (4, 1)  # asks Quartus for 200 MHz, more than it can reach, so that it does its best
SEEDS = (1, 2, 3)
AT_ONCE = 4  # compilations
REPAIRS = 3
SAME = 0.01  # differences below 1% can be chance
PROTECTED = {f"tb/{name}_TB.sv" for name in WHOLE} | {"tb/check.svh"}
SETTINGS = {"OPTIMIZATION_MODE", "OPTIMIZATION_TECHNIQUE", "PHYSICAL_SYNTHESIS_COMBO_LOGIC", "PHYSICAL_SYNTHESIS_REGISTER_DUPLICATION",
            "PHYSICAL_SYNTHESIS_REGISTER_RETIMING", "PHYSICAL_SYNTHESIS_EFFORT", "ROUTER_TIMING_OPTIMIZATION_LEVEL",
            "PLACEMENT_EFFORT_MULTIPLIER", "ROUTER_EFFORT_MULTIPLIER", "ALLOW_ANY_RAM_SIZE_FOR_RECOGNITION", "MUX_RESTRUCTURE",
            "AUTO_CARRY_CHAINS", "SYNTH_TIMING_DRIVEN_SYNTHESIS", "FITTER_AGGRESSIVE_ROUTABILITY_OPTIMIZATION"}

PROMPT = """This is a 32-bit MIPS processor with five pipeline stages (IF, ID, EX, MEM, WB) for an Altera Cyclone IV E FPGA,
EP4CE115F29C7. Your job is to raise its maximum clock frequency, Fmax, by changing the SystemVerilog.

{files}

# The chip
- Logic is made of LUTs with 4 inputs. One LUT with the wire to it takes 0.7 to 1.2 ns. An adder uses a carry chain: about 1
  ns to get in, 0.07 ns for each bit, and 0.5 ns to get out.
- Registers give their value 0.2 ns after the clock edge.
- Block RAM (M9K) takes in the address, the data and the write enable at a clock edge, and its output is there about 4 ns
  later. It can't be read without a clock. An array that is read without a clock, as in REGISTERS, becomes 1024 registers with
  wide multiplexers: a multiplexer from 32 to 1 is 5 levels of LUTs.

# Rules
- It stays a processor with the same five stages and the same instructions. You may move work from one stage to another, or
  prepare a value one stage earlier and keep it in a pipeline register, but not add a stage.
- A program has to give the same results. Forwarding, the load-use stall and the flush after a taken branch still have to be
  right, also when they happen together.
- Only TOP_LEVEL instantiates modules. Its ports and parameters stay the same. These names have to stay, because testbenches
  look at them: clock and cpu_reset in TOP_LEVEL, and the arrays INSTMEM.memory and DATAMEM.memory of 256 words of 32 bits.
- If you change the ports of a module, or what it does, change its testbench too, in the same answer. A new module needs a
  testbench, tb/NAME_TB.sv. These can't be changed: {protected}.
- The reset doesn't have to clear the register file or anything else that is written before it is read.
- It has to work in Quartus 22.1 and in Icarus Verilog 12.

# Now
Fmax is {fmax:.1f} MHz, so a clock period of {period:.2f} ns. The slowest paths, by the registers or memories where they start
and end:
{paths}
Fmax only gets better if all of the paths at the top of this list get shorter, so deal with all that are close to the
slowest one. The slowest path in detail:
```
{detail}
```
All registers together miss 200 MHz by {too_slow:.0f} ns. Sorting 16 values takes {cycles} clock cycles. A change is kept if cycles
divided by Fmax gets smaller, or if that stays the same and the sum of the {too_slow:.0f} ns gets clearly smaller.

{history}
# Your answer
{focus}
First explain in a few sentences what you change, which paths get shorter, and why the hazards are still handled. Then write
the changes.
{how}
You can also set options of Quartus, such as <setting>OPTIMIZATION_MODE "AGGRESSIVE PERFORMANCE"</setting>. Allowed are:
{settings}."""

FOCUS = ("Make the change that you expect to help most.",
         "Move work between the stages, or prepare values one stage earlier, so that no stage has much more to do than the others.",
         "Look at how block RAM is used: which clock edge takes in the address, and how much logic is behind the output.")


def copy_project(source, folder):
    shutil.rmtree(folder, ignore_errors=True)
    folder.mkdir(parents=True)
    for part in ("rtl", "tb", "programs"):
        shutil.copytree(source / part, folder / part, ignore=shutil.ignore_patterns("bugs"))
    for part in ("TOP_LEVEL.qsf", "TOP_LEVEL.sdc"):
        shutil.copy(source / part, folder)
    return folder


def header(path):
    return re.search(r"\bmodule\b.*?\)\s*;", path.read_text(), re.S)[0]


def check_rules(root, start):
    """The rules that can be checked by reading."""
    modules = {path.stem for path in (root / "rtl").glob("*.sv")}
    if header(root / "rtl/TOP_LEVEL.sv") != header(start / "rtl/TOP_LEVEL.sv"):
        raise Refused("The ports and parameters of TOP_LEVEL have to stay the same.")
    for path in (root / "rtl").glob("*.sv"):
        code = re.sub(r"//.*|/\*.*?\*/", "", path.read_text())
        inside = [name for name in modules - {path.stem} if path.stem != "TOP_LEVEL" and re.search(rf"\b{name}\s*(#\s*\(|\w+\s*\()", code)]
        if inside:
            raise Refused(f"{path.stem} instantiates {inside[0]}, but only TOP_LEVEL may do that.")
        if not re.search(rf"\bmodule\s+{path.stem}\b", code):
            raise Refused(f"rtl/{path.name} has to have the module {path.stem}.")
    missing = modules - set(testbenches(root))
    if missing:
        raise Refused(f"There is no testbench for {', '.join(sorted(missing))}.")


def simulate(root):
    """Runs all testbenches. Returns the clock cycles for the bubble sort."""
    results = run(testbenches(root), root)
    failures = [f"{name}_TB:\n{output[:900]}" for name, passed, output in results if not passed]
    if failures:
        raise Refused(f"{len(failures)} testbenches fail.\n" + "\n\n".join(failures[:3]))
    return next(int(re.search(r"CYCLES: (\d+)", output)[1]) for name, _, output in results if name == "TOP_LEVEL")


class Version:
    """A copy of the project, with what Quartus and the simulator say about it."""

    def __init__(self, name, root, settings=()):
        self.name, self.root, self.settings = name, root, list(settings)
        self.cycles = None
        self.results = {}

    def measure(self, seed):
        self.results[seed] = measure(f"{self.name}_{seed}", self.root, TARGET, seed, self.settings)
        return self.results[seed]

    @property
    def error(self):
        return next((result["error"] for result in self.results.values() if "error" in result), None)

    @property
    def fmax(self):
        return sum(result["restricted_fmax_mhz"] for result in self.results.values()) / len(self.results)

    @property
    def too_slow(self):
        """How much all registers together miss 200 MHz, in ns."""
        return -sum(min(0, path[0]) for result in self.results.values() for path in result["paths"]) / len(self.results)

    @property
    def microseconds(self):
        return self.cycles / self.fmax

    def beats(self, other):
        """Better on the seeds that both have been compiled with."""
        if self.microseconds < other.microseconds * (1 - SAME):
            return True
        return self.microseconds < other.microseconds * (1 + SAME) and self.too_slow < other.too_slow * 0.9

    def with_seeds(self, seeds):
        part = Version(self.name, self.root, self.settings)
        part.cycles, part.results = self.cycles, {seed: self.results[seed] for seed in seeds}
        return part

    def __str__(self):
        return f"{self.fmax:.1f} MHz and {self.cycles} cycles, {self.microseconds:.2f} us for the sort, all paths together {self.too_slow:.0f} ns too slow"

    def numbers(self):
        return {"fmax_mhz": round(self.fmax, 2), "by_seed": {seed: result["restricted_fmax_mhz"] for seed, result in self.results.items()},
                "cycles": self.cycles, "sort_us": round(self.microseconds, 2), "too_slow_ns": round(self.too_slow), "settings": self.settings,
                "logic_elements": self.results[SEEDS[0]]["logic_elements"], "registers": self.results[SEEDS[0]]["registers"],
                "slowest": groups(self.results[SEEDS[0]])}


def files_of(root):
    paths = sorted((root / "rtl").glob("*.sv")) + sorted((root / "tb").glob("*_TB.sv"))
    return "\n".join(f'<file name="{path.relative_to(root)}">\n{path.read_text()}</file>' for path in paths)


class Optimizer:
    def __init__(self, model, hints):
        self.model, self.hints = model, hints
        self.log = []
        self.best = None

    def history(self):
        if not self.log:
            return ""
        lines = [f"- {entry['summary'][:500]} Result: {entry['outcome']}" for entry in self.log[-12:]]
        return "# Tried before, newest last\n" + "\n".join(lines) + "\n"

    def prompt(self, focus, hint):
        version = self.best
        result = version.results[SEEDS[0]]
        text = PROMPT.format(files=files_of(version.root), protected=", ".join(sorted(PROTECTED)), fmax=version.fmax, period=1000 / version.fmax,
                             paths="\n".join("- " + line for line in groups(result, 14)), detail=result["slowest_path"], cycles=version.cycles, too_slow=version.too_slow,
                             history=self.history(), focus=focus, how=HOW_TO_EDIT, settings=", ".join(sorted(SETTINGS)))
        return text + (f"\n\n# Advice from the engineer\n{hint}" if hint else "")

    def advice(self, number):
        """What to look at. With hints, each change of a round gets the next one."""
        if self.hints:
            return "Do what the engineer advises at the end.", self.hints[number % len(self.hints)]
        return FOCUS[number % len(FOCUS)], ""

    def candidate(self, name, focus, hint):
        """One change by Nemotron, with a few chances to repair it. Returns (version or None, log entry)."""
        messages = [{"role": "user", "content": self.prompt(focus, hint)}]
        entry = {"name": name, "summary": "", "tries": 0, "outcome": ""}
        problem = ""
        root = copy_project(self.best.root, WORK / name)
        for attempt in range(1 + REPAIRS):
            reply = self.model.ask(messages)
            if len(messages) > 1 and reply.text.strip() == messages[-2]["content"].strip():
                break  # the same answer again: more tries don't help
            (WORK / f"{name}_answer_{attempt + 1}.txt").write_text(reply.text)
            entry["tries"] = attempt + 1
            if not entry["summary"]:
                entry["summary"] = " ".join(re.split(r"<edit |<file |<setting>|```", reply.text)[0].split())
            # an option that isn't allowed is left out, because the change to the circuit can still be good
            settings = [setting.strip() for setting in re.findall(r"<setting>(.*?)</setting>", reply.text, re.S)]
            settings = [setting for setting in settings if setting and setting.split()[0] in SETTINGS and "\n" not in setting]
            applied = False
            try:
                if not reply.finished:
                    raise Refused("Your answer was cut off, so nothing was changed. Write a smaller change.")
                if attempt == 0 and settings and "<edit " not in reply.text and "<file " not in reply.text:
                    applied = True
                else:
                    # an answer that repairs an earlier one builds on it, and a refused edit changes nothing
                    draft = copy_project(root, WORK / f"{name}_draft")
                    entry["files"] = sorted(set(entry.get("files", [])) | set(apply_changes(
                        reply.text, draft, lambda file: re.fullmatch(r"rtl/\w+\.sv|tb/\w+_TB\.sv", file) and file not in PROTECTED)))
                    root = copy_project(draft, WORK / name)
                    applied = True
                check_rules(root, self.best.root)
                version = Version(name, root, self.best.settings + settings)
                version.cycles = simulate(root)
                return version, entry
            except Refused as refusal:
                problem = str(refusal)
                entry.setdefault("problems", []).append(problem[:600])
                if applied:
                    now = "".join(f'<file name="{file}">\n{(root / file).read_text()}</file>\n' for file in entry.get("files", []))
                    advice = f"Your changes are in the files, which are now:\n{now}\nRepair them. Write only what has to be different now."
                else:
                    advice = "Nothing of this answer was applied, so the files are as they were before it. Write all of its changes again, corrected. Don't leave out the change to the circuit."
                messages += [{"role": "assistant", "content": reply.text}, {"role": "user", "content": f"{problem}\n\n{advice}"}]
        entry["outcome"] = "refused: " + problem.splitlines()[0]
        return None, entry

    def measure(self, versions):
        """Compiles with the first seed, and only what looks good with the others too. Returns what is better than the best."""
        with ThreadPoolExecutor(AT_ONCE) as pool:
            list(pool.map(lambda version: version.measure(SEEDS[0]), versions))
            versions = [version for version in versions if not version.error]
            promising = [version for version in versions if version.beats(self.best.with_seeds(SEEDS[:1]))]
            list(pool.map(lambda job: job[0].measure(job[1]), [(version, seed) for version in promising for seed in SEEDS[1:]]))
        return sorted((version for version in promising if version.beats(self.best)), key=lambda version: version.microseconds)

    def merge(self, base, first, second, name):
        """A version with both changes, or None if they touch the same lines or don't work together."""
        root = copy_project(first.root, WORK / name)
        for path in [*(second.root / "rtl").glob("*.sv"), *(second.root / "tb").glob("*.sv")]:
            part = path.relative_to(second.root)
            if not (root / part).exists():
                shutil.copy(path, root / part)
            elif (base / part).exists():
                if subprocess.run(["git", "merge-file", "-q", root / part, base / part, path]).returncode:
                    return None
        version = Version(name, root, list(dict.fromkeys(first.settings + second.settings)))
        try:
            check_rules(root, base)
            version.cycles = simulate(root)
        except Refused:
            return None
        return version

    def round(self, number, count):
        names = [f"r{number}{letter}" for letter in "abcdef"[:count]]
        with ThreadPoolExecutor(count) as pool:
            candidates = list(pool.map(lambda pair: self.candidate(pair[1], *self.advice(pair[0])), enumerate(names)))
        entries = {entry["name"]: entry for _, entry in candidates}
        alive = [version for version, _ in candidates if version]
        better = self.measure(alive)
        for version in alive:
            entry = entries[version.name]
            if version.error:
                entry["outcome"] = "refused: Quartus can't compile it: " + version.error[:300]
                continue
            entry.update(version.numbers())
            entry["outcome"] = f"{'better' if version in better else 'not kept'}: {version}. Now the slowest path is {entry['slowest'][0]}"
        self.log += entries.values()
        if better:
            base = copy_project(self.best.root, WORK / "base")
            self.best = better[0]
            merged = [self.best.name]
            for version in better[1:]:
                both = self.merge(base, self.best, version, f"r{number}{''.join(sorted(name[-1] for name in [*merged, version.name]))}")
                if both and self.measure([both]):
                    self.best = both
                    merged.append(version.name)
                else:
                    entries[version.name]["outcome"] += ". It isn't in the source above, because it doesn't go together with another change that was better"
            for name in merged:
                entries[name]["outcome"] = "kept, " + entries[name]["outcome"]
            self.best.root = copy_project(self.best.root, WORK / "best")
        for entry in entries.values():
            print(f"  {entry['name']}: {entry['summary'][:300]}\n      {entry['outcome']}", flush=True)
        print(f"  best: {self.best.name}, {self.best}", flush=True)


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--rounds", type=int, default=6)
    parser.add_argument("--candidates", type=int, default=3, help="changes for each round (default: 3)")
    parser.add_argument("--budget", type=float, default=1.0, help="US dollars (default: 1.00)")
    parser.add_argument("--hint", action="append", default=[], help="advice for Nemotron, which is written to the log. "
                        "With several, each change of a round gets the next one. @FILE reads it from a file")
    parser.add_argument("--apply", action="store_true", help="copy the best version into the project")
    args = parser.parse_args()

    hints = [Path(hint[1:]).read_text().strip() if hint.startswith("@") else hint for hint in args.hint]
    model = Nemotron(args.budget)
    optimizer = Optimizer(model, hints)
    log = json.loads(LOG.read_text()) if LOG.exists() else []
    start = Version("start", copy_project(ROOT, WORK / "start"))
    start.cycles = simulate(start.root)
    with ThreadPoolExecutor(AT_ONCE) as pool:
        list(pool.map(start.measure, SEEDS))
    if start.error:
        raise SystemExit(start.error)
    optimizer.best = start
    print(f"start: {start}", flush=True)
    this_run = {"model": MODEL, "hints": hints, "start": start.numbers(), "rounds": [], "tries": optimizer.log}
    log.append(this_run)
    try:
        for number in range(1, args.rounds + 1):
            print(f"round {number}, ${model.spent:.2f} so far", flush=True)
            optimizer.round(number, args.candidates)
            this_run["rounds"].append({"round": number, "best": optimizer.best.name, **optimizer.best.numbers()})
            this_run["cost_usd"] = round(model.spent, 4)
            LOG.parent.mkdir(exist_ok=True)
            LOG.write_text(json.dumps(log, indent=1) + "\n")
    finally:
        best = optimizer.best
        print(f"best: {best.name}, {best}. ${model.spent:.2f} spent")
    if args.apply and best is not start:
        for part in ("rtl", "tb"):
            for path in (best.root / part).glob("*.sv"):
                shutil.copy(path, ROOT / part)
        print("copied into the project" + (f", without these settings for TOP_LEVEL.qsf: {best.settings}" if best.settings else ""))


if __name__ == "__main__":
    main()
