#!/usr/bin/env python3
"""Compiles the processor with Quartus and reports how fast its clock can be.

    tools/measure_clock.py --seeds 1 2 3         ask for 200 MHz, to see how far it gets
    tools/measure_clock.py --target 5/2          check that 50 MHz * 5 / 2 works

The numbers come from Quartus's timing analyzer, for the slowest chip of this speed grade at 85 degrees C. Each seed is a
separate compilation in build/quartus, so the project itself doesn't change.
"""
import argparse
import hashlib
import json
import os
import re
import shutil
import subprocess
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
WORK = ROOT / "build" / "quartus"
AT_ONCE = 4  # compilations; each one needs about 1.5 GB of memory
CORES_EACH = max(1, (os.cpu_count() or 1) // AT_ONCE)

REPORT_TCL = r"""
project_open TOP_LEVEL
create_timing_netlist
read_sdc
set out [open result.txt w]
foreach_in_collection corner [get_available_operating_conditions] {
    set_operating_conditions $corner
    update_timing_netlist
    set clock ""
    foreach_in_collection c [all_clocks] {
        if {[string match "*pll*clk*" [get_clock_info -name $c]]} { set clock [get_clock_info -name $c] }
    }
    set corner_name [get_operating_conditions_info $corner -name]
    foreach domain [get_clock_fmax_info] {
        if {[lindex $domain 0] eq $clock} { puts $out "fmax $corner_name [lindex $domain 1] [lindex $domain 2]" }
    }
    foreach kind {setup hold recovery removal} {
        foreach_in_collection path [get_timing_paths -$kind -npaths 1] { puts $out "$kind $corner_name [get_path_info $path -slack]" }
    }
    foreach pulse [get_min_pulse_width -nworst 1] { puts $out "pulse $corner_name [lindex $pulse 0]" }
    if {$corner_name eq "7_slow_1200mv_85c"} {
        puts $out "period $corner_name [get_clock_info -period [get_clocks $clock]] [get_clock_info -waveform [get_clocks $clock]]"
        foreach_in_collection path [get_timing_paths -setup -npaths 2000 -nworst 1 -to_clock $clock] {
            set from [get_node_info [get_path_info $path -from] -name]
            set to [get_node_info [get_path_info $path -to] -name]
            puts $out "path $corner_name [get_path_info $path -slack] [get_path_info $path -num_logic_levels] $from $to"
        }
        report_timing -setup -npaths 3 -detail full_path -to_clock $clock -file worst_paths.txt
    }
}
close $out
delete_timing_netlist
project_close
"""
SLOWEST = "7_slow_1200mv_85c"  # 1.2 V at 85 degrees C, the corner that limits the clock


def quartus_folder():
    """The folder with quartus_map and the others."""
    if "QUARTUS_ROOTDIR" in os.environ:
        return Path(os.environ["QUARTUS_ROOTDIR"]) / "bin"
    found = shutil.which("quartus_map")
    if found:
        return Path(found).parent
    folders = sorted(Path.home().glob("intelFPGA_lite/*/quartus/bin"), reverse=True)
    if not folders:
        raise SystemExit("Quartus was not found. Set QUARTUS_ROOTDIR to its quartus folder.")
    return folders[0]


def simple_name(node):
    """TOP_LEVEL|EX_MEM:EXMEM|ALUOutM[3]~reg0 becomes EXMEM|ALUOutM."""
    parts = [part.split(":")[-1] for part in node.split("|")]
    return re.sub(r"\[\d+\].*|~.*", "", "|".join(parts))


def data_path(folder):
    """The steps of the slowest path, without the clock."""
    text = (folder / "worst_paths.txt").read_text()
    block = text[text.index("; Data Arrival Path"):]
    block = block[:block.index("Data Required Path")]
    rows = [[cell.strip() for cell in line.strip("; \n").split(";")] for line in block.splitlines() if line.startswith(";")]
    start = next(i for i, row in enumerate(rows) if row[-1] == "data path")
    return "\n".join(f"{row[0]:>7} ns  +{row[1]:<6} {row[3]:4} {row[6]}" for row in rows[start + 1:] if len(row) == 7)


def measure(name, root=ROOT, target=(1, 1), seed=1, settings=()):
    """Compiles a copy of the project in root. Returns a dictionary, with "error" if that failed. The same sources give the
    same result every time, so it is kept."""
    sources = sorted(path for part in ("rtl", "programs") for path in (root / part).iterdir()) + [root / "TOP_LEVEL.qsf", root / "TOP_LEVEL.sdc"]
    text = "".join(f"{path.name}\n{path.read_text()}" for path in sources) + repr((REPORT_TCL, target, seed, list(settings)))
    kept = WORK / "kept" / f"{hashlib.sha256(text.encode()).hexdigest()[:24]}.json"
    if kept.exists():
        return json.loads(kept.read_text()) | {"name": name}
    result = compile_and_measure(name, root, target, seed, settings)
    if "error" not in result:
        kept.parent.mkdir(parents=True, exist_ok=True)
        kept.write_text(json.dumps(result))
    return result


def compile_and_measure(name, root, target, seed, settings):
    folder = WORK / name
    shutil.rmtree(folder, ignore_errors=True)
    folder.mkdir(parents=True)
    shutil.copytree(root / "rtl", folder / "rtl")
    shutil.copytree(root / "programs", folder / "programs")
    shutil.copy(root / "TOP_LEVEL.sdc", folder)
    (folder / "TOP_LEVEL.qpf").write_text('PROJECT_REVISION = "TOP_LEVEL"\n')
    project = (root / "TOP_LEVEL.qsf").read_text()
    # the variant decides the clock, the seed and the list of files
    project = re.sub(r"^set_parameter -name PLL_.*\n|^set_global_assignment -name (SEED|SYSTEMVERILOG_FILE) .*\n", "", project, flags=re.M)
    extra = [f"set_global_assignment -name NUM_PARALLEL_PROCESSORS {CORES_EACH}"]
    extra += [f"set_parameter -name PLL_MULTIPLY {target[0]}", f"set_parameter -name PLL_DIVIDE {target[1]}"]
    extra += [f"set_global_assignment -name SEED {seed}"]
    extra += [f"set_global_assignment -name SYSTEMVERILOG_FILE rtl/{file.name}" for file in sorted((root / "rtl").glob("*.sv"))]
    extra += [f"set_global_assignment -name {setting}" for setting in settings]
    (folder / "TOP_LEVEL.qsf").write_text(project + "\n" + "\n".join(extra) + "\n")
    (folder / "report.tcl").write_text(REPORT_TCL)

    programs = quartus_folder()
    for command in (["quartus_map", "TOP_LEVEL"], ["quartus_fit", "TOP_LEVEL"], ["quartus_sta", "-t", "report.tcl"]):
        run = subprocess.run([programs / command[0], *command[1:]], cwd=folder, capture_output=True, text=True)
        (folder / f"{command[0]}.log").write_text(run.stdout + run.stderr)
        if run.returncode:
            errors = [line for line in run.stdout.splitlines() if line.startswith("Error")]
            return {"name": name, "error": "\n".join(errors[:8]) or f"{command[0]} failed"}

    result = {"name": name, "seed": seed, "target_mhz": round(50 * target[0] / target[1], 2), "paths": [], "slack": {}}
    for line in (folder / "result.txt").read_text().splitlines():
        key, corner, *values = line.split()
        if key == "fmax" and corner == SLOWEST:
            result["fmax_mhz"], result["restricted_fmax_mhz"] = float(values[0]), float(values[1])
        elif key == "path":
            result["paths"].append((float(values[0]), int(values[1]), simple_name(values[2]), simple_name(values[3])))
        elif key == "period":
            result["period"], rise, fall = map(float, " ".join(values).replace("{", "").replace("}", "").split())
            asked = 1000 * target[1] / (50 * target[0])
            if abs(result["period"] - asked) > 0.01 or abs(fall - rise - asked / 2) > 0.01:
                return {"name": name, "error": f"the PLL gives {result['period']} ns, high for {fall - rise:.3f} ns, but {asked:.3f} ns was asked for"}
        elif key != "fmax":  # the worst slack of all corners
            result["slack"][key] = min(float(values[0]), result["slack"].get(key, 1e9))
    if "period" not in result:
        return {"name": name, "error": "the processor gets no clock from the PLL"}
    result["slowest_path"] = data_path(folder)
    summary = (folder / "output_files" / "TOP_LEVEL.fit.summary").read_text()
    result["logic_elements"] = int(re.search(r"Total logic elements : ([\d,]+)", summary)[1].replace(",", ""))
    result["registers"] = int(re.search(r"Total registers : ([\d,]+)", summary)[1].replace(",", ""))
    result["memory_bits"] = int(re.search(r"Total memory bits : ([\d,]+)", summary)[1].replace(",", ""))
    return result


def groups(result, count=8):
    """The slowest paths, with the bits of a bus counted as one."""
    seen = {}
    for slack, levels, start, end in result["paths"]:
        seen.setdefault((start, end), (slack, levels))
    period = result["period"]
    return [f"{period - slack:6.2f} ns, {levels:2} levels: {start} -> {end}" for (start, end), (slack, levels) in list(seen.items())[:count]]


def ratio(text):
    multiply, divide = text.split("/")
    return int(multiply), int(divide)


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--target", type=ratio, default=(4, 1), metavar="M/D", help="ask for 50 MHz * M / D (default: 4/1)")
    parser.add_argument("--seeds", type=int, nargs="+", default=[1])
    parser.add_argument("--root", type=Path, default=ROOT, help="measure a changed copy of the project")
    parser.add_argument("--name", default="current")
    parser.add_argument("--setting", action="append", default=[], help='such as \'OPTIMIZATION_MODE "HIGH PERFORMANCE EFFORT"\'')
    parser.add_argument("--json", type=Path)
    args = parser.parse_args()

    with ThreadPoolExecutor(AT_ONCE) as pool:
        results = list(pool.map(lambda seed: measure(f"{args.name}_{seed}", args.root.resolve(), args.target, seed, args.setting), args.seeds))
    for result in results:
        if "error" in result:
            print(f"{result['name']}: {result['error']}")
            continue
        print(f"{result['name']}: {result['fmax_mhz']} MHz (restricted {result['restricted_fmax_mhz']}), "
              f"{result['logic_elements']} logic elements, "
              f"{result['registers']} registers, {result['memory_bits']} memory bits")
        slack = ", ".join(f"{kind} {value}" for kind, value in result["slack"].items())
        print(f"    worst slack in ns at {result['target_mhz']} MHz, over all corners: {slack}")
    good = [result for result in results if "error" not in result]
    if good:
        best = max(good, key=lambda result: result["fmax_mhz"])
        print(f"\nslowest paths of {best['name']}:")
        print("\n".join("  " + line for line in groups(best)))
    if args.json:
        args.json.write_text(json.dumps(results, indent=1))


if __name__ == "__main__":
    main()
