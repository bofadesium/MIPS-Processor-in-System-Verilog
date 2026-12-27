#!/usr/bin/env python3
"""Tests the testbenches: Nemotron plants bugs in each module, and the module's testbench has to notice them.

    tools/test_testbenches.py                 all modules
    tools/test_testbenches.py ALU CONTROL     only these
    tools/test_testbenches.py --replay        the saved bugs again, without Nemotron

If a testbench misses a bug, Nemotron gets to see it. Then it either adds a check, which only counts if it passes with
the right module and fails with the bug, or it says why the change is harmless. A person has to read those reasons.
Better testbenches are written to tb, and the bugs to tb/bugs.
"""
import argparse
import json
import re
import shutil
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

from nemotron import HOW_TO_EDIT, MODEL, Nemotron, Refused, apply_changes, replace_lines
from run_tests import ROOT, run, testbenches

SAVED = ROOT / "tb" / "bugs"
WORK = ROOT / "build" / "bugs"
AT_ONCE = 6
ATTEMPTS = 2

ASK_FOR_BUGS = """Below is {what} of a 32-bit MIPS processor with five pipeline stages, in SystemVerilog. It is correct.
Plant {count} different bugs in it, one at a time, to find out whether its testbench is any good. Think of the mistakes that
an engineer makes: a wrong condition, a missing case, two signals swapped, one bit too few, the wrong edge or reset, an
operand or a priority the wrong way round. Prefer mistakes that are hard to notice, and spread them over the whole file.

- Each bug has to change what the outputs do for some inputs that can occur in the processor.
- The circuit still has to compile. Don't change the ports, and add no comments.
- Copy the old lines exactly. They have to occur once in the file.

Write each bug like this:
<bug name="what is wrong, in a few words">
<old>
lines of the file now
</old>
<new>
lines that replace them
</new>
</bug>

```systemverilog
{source}
```"""

ASK_ABOUT_MISS = """This is {name}.sv:
```systemverilog
{source}
```
This change was planted in it as a bug, "{bug}":
<old>
{old}
</old>
<new>
{new}
</new>
The testbench doesn't notice it:
```systemverilog
{testbench}
```
tb/check.svh has the macros CHECK(actual, expected, text) and FINISH. The simulator is Icarus Verilog 12, which has no
break, no classes and no concurrent assertions.

Can the change make a difference in the processor? If it can't, answer with one line that starts with HARMLESS: and says
why. If it can, change the testbench so that it passes with the right module and fails with the bug.
{how}
Only tb/{name}_TB.sv can be changed."""


def copy_project(folder):
    shutil.rmtree(folder, ignore_errors=True)
    folder.mkdir(parents=True)
    for part in ("rtl", "tb", "programs"):
        shutil.copytree(ROOT / part, folder / part, ignore=shutil.ignore_patterns("bugs"))
    return folder


def check(name, folder):
    """Runs the testbench of a module. Returns (passed, output)."""
    results = run([name, "PIPELINE"] if name == "TOP_LEVEL" else [name], folder)
    failures = [output for _, passed, output in results if not passed]
    return not failures, "\n".join(failures)


class Module:
    def __init__(self, name):
        self.name = name
        self.source = (ROOT / "rtl" / f"{name}.sv").read_text()
        self.testbench = (ROOT / "tb" / f"{name}_TB.sv").read_text()
        self.bugs = []

    def try_bug(self, bug, testbench=None):
        """Returns "caught", "missed" or "invalid"."""
        folder = copy_project(WORK / f"{self.name}_{bug['number']}")
        try:
            changed = replace_lines(self.source, bug["old"], bug["new"])
        except Refused:
            return "invalid"
        (folder / "rtl" / f"{self.name}.sv").write_text(changed)
        (folder / "tb" / f"{self.name}_TB.sv").write_text(testbench or self.testbench)
        passed, output = check(self.name, folder)
        if "does not compile" in output:
            return "invalid"
        bug["evidence"] = "" if passed else next((line for line in output.splitlines() if "expected" in line or "FAIL" in line or "no result" in line), "")
        return "missed" if passed else "caught"

    def works(self, testbench):
        folder = copy_project(WORK / f"{self.name}_right")
        (folder / "tb" / f"{self.name}_TB.sv").write_text(testbench)
        return check(self.name, folder)

    def find_bugs(self, model, count):
        what = "the top level, which connects all the modules," if self.name == "TOP_LEVEL" else "one module"
        answer = model.ask([{"role": "user", "content": ASK_FOR_BUGS.format(what=what, count=count, source=self.source)}]).text
        found = re.findall(r'<bug name="([^"]*)">\s*<old>\n?(.*?)</old>\s*<new>\n?(.*?)</new>\s*</bug>', answer, re.S)
        seen = set()
        for title, old, new in found:
            if (old, new) not in seen:
                seen.add((old, new))
                self.bugs.append({"number": len(self.bugs) + 1, "name": title, "old": old, "new": new})

    def answer_miss(self, model, bug):
        """Has Nemotron improve the testbench, or explain why the bug is none."""
        question = ASK_ABOUT_MISS.format(name=self.name, source=self.source, bug=bug["name"], old=bug["old"].strip("\n"),
                                         new=bug["new"].strip("\n"), testbench=self.testbench, how=HOW_TO_EDIT)
        messages = [{"role": "user", "content": question}]
        for _ in range(ATTEMPTS):
            answer = model.ask(messages).text
            harmless = re.search(r"HARMLESS:\s*(.+)", answer)
            if harmless:
                bug["harmless"] = harmless[1].strip()
                return
            folder = copy_project(WORK / f"{self.name}_new_testbench")
            (folder / "tb" / f"{self.name}_TB.sv").write_text(self.testbench)
            try:
                apply_changes(answer, folder, lambda file: file == f"tb/{self.name}_TB.sv")
                testbench = (folder / "tb" / f"{self.name}_TB.sv").read_text()
                passed, output = self.works(testbench)
                if not passed:
                    raise Refused(f"With the right module, this testbench fails:\n{output[:1500]}")
                if self.try_bug(bug, testbench) != "caught":
                    raise Refused("This testbench still passes with the bug.")
            except Refused as problem:
                messages += [{"role": "assistant", "content": answer}, {"role": "user", "content": str(problem)}]
                continue
            self.testbench = testbench
            bug["result"] = "caught after a new check"
            return

    def test(self, model, count):
        self.find_bugs(model, count)
        for bug in self.bugs:
            bug["result"] = self.try_bug(bug)
        for bug in self.bugs:
            if bug["result"] == "missed" and self.try_bug(bug) == "missed":  # an earlier new check may catch it now
                self.answer_miss(model, bug)
        return self

    def replay(self):
        path = SAVED / f"{self.name}.json"
        self.bugs = json.loads(path.read_text()) if path.exists() else []
        for bug in self.bugs:
            bug["result"] = self.try_bug(bug)
        return self


def report(modules):
    totals = {}
    for module in modules:
        valid = [bug for bug in module.bugs if bug["result"] != "invalid"]
        caught = [bug for bug in valid if bug["result"].startswith("caught")]
        print(f"{module.name:20} {len(caught)} of {len(valid)} bugs caught")
        for bug in valid:
            totals[bug["result"]] = totals.get(bug["result"], 0) + 1
            if bug["result"] == "caught after a new check":
                print(f"    new check for: {bug['name']}")
            elif bug["result"] == "missed":
                print(f"    missed: {bug['name']}. " + (f"Reviewed: {bug['reviewed']}" if "reviewed" in bug else
                      f"Nemotron says it is harmless: {bug['harmless']}" if "harmless" in bug else "Not explained"))
    print("\n" + ", ".join(f"{count} {result}" for result, count in totals.items()))


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("names", nargs="*", metavar="NAME")
    parser.add_argument("--bugs", type=int, default=8, help="for each module (default: 8)")
    parser.add_argument("--budget", type=float, default=1.0, help="US dollars (default: 1.00)")
    parser.add_argument("--replay", action="store_true")
    args = parser.parse_args()

    names = args.names or [name for name in testbenches() if name != "PIPELINE"]
    modules = [Module(name) for name in names]
    model = None if args.replay else Nemotron(args.budget)
    with ThreadPoolExecutor(AT_ONCE) as pool:
        list(pool.map(lambda module: module.replay() if args.replay else module.test(model, args.bugs), modules))
    report(modules)
    if args.replay:
        return
    SAVED.mkdir(exist_ok=True)
    for module in modules:
        (ROOT / "tb" / f"{module.name}_TB.sv").write_text(module.testbench)
        saved = [{key: value for key, value in bug.items() if key != "evidence"} for bug in module.bugs if bug["result"] != "invalid"]
        (SAVED / f"{module.name}.json").write_text(json.dumps(saved, indent=1) + "\n")
    print(f"{MODEL}: ${model.spent:.3f}")


if __name__ == "__main__":
    main()
