#!/usr/bin/env python3
"""Compiles the processor with Quartus and reports how fast its clock can be.

    tools/measure_clock.py --target 3/1          ask the fitter for 50 MHz * 3
    tools/measure_clock.py --target 3/1 --seeds 1 2 3

The numbers come from Quartus's timing analyzer, for the slowest chip of this speed grade at 85 degrees C. Each seed is a
separate compilation in build/quartus, so the project itself doesn't change.
"""
import argparse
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
create_timing_netlist -model slow
read_sdc
update_timing_netlist
set clock ""
foreach_in_collection c [all_clocks] {
    if {[string match "*pll*clk*" [get_clock_info -name $c]]} { set clock [get_clock_info -name $c] }
}
set out [open result.txt w]
puts $out "period [get_clock_info -period [get_clocks $clock]]"
foreach domain [get_clock_fmax_info] {
    if {[lindex $domain 0] eq $clock} { puts $out "fmax [lindex $domain 1] [lindex $domain 2]" }
}
foreach_in_collection path [get_timing_paths -setup -npaths 1 -to_clock $clock] { puts $out "setup [get_path_info $path -slack]" }
foreach_in_collection path [get_timing_paths -hold -npaths 1 -to_clock $clock] { puts $out "hold [get_path_info $path -slack]" }
foreach_in_collection path [get_timing_paths -setup -npaths 400 -nworst 1 -to_clock $clock] {
    set from [get_node_info [get_path_info $path -from] -name]
    set to [get_node_info [get_path_info $path -to] -name]
    puts $out "path [get_path_info $path -slack] [get_path_info $path -num_logic_levels] $from $to"
}
close $out
report_timing -setup -npaths 3 -detail full_path -to_clock $clock -file worst_paths.txt
delete_timing_netlist
project_close
"""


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


def measure(name, rtl=ROOT / "rtl", target=(1, 1), seed=1, settings=(), work=WORK):
    """Compiles a copy of the project. Returns a dictionary, with "error" if that failed."""
    folder = Path(work) / name
    shutil.rmtree(folder, ignore_errors=True)
    folder.mkdir(parents=True)
    shutil.copytree(rtl, folder / "rtl")
    shutil.copytree(ROOT / "programs", folder / "programs")
    shutil.copy(ROOT / "TOP_LEVEL.sdc", folder)
    (folder / "TOP_LEVEL.qpf").write_text('PROJECT_REVISION = "TOP_LEVEL"\n')
    project = (ROOT / "TOP_LEVEL.qsf").read_text()
    # the variant decides the clock, the seed and the list of files
    project = re.sub(r"^set_parameter -name PLL_.*\n|^set_global_assignment -name (SEED|SYSTEMVERILOG_FILE) .*\n", "", project, flags=re.M)
    extra = [f"set_global_assignment -name NUM_PARALLEL_PROCESSORS {CORES_EACH}"]
    extra += [f"set_parameter -name PLL_MULTIPLY {target[0]}", f"set_parameter -name PLL_DIVIDE {target[1]}"]
    extra += [f"set_global_assignment -name SEED {seed}"]
    extra += [f"set_global_assignment -name SYSTEMVERILOG_FILE rtl/{file.name}" for file in sorted(Path(rtl).glob("*.sv"))]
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

    result = {"name": name, "seed": seed, "target_mhz": round(50 * target[0] / target[1], 2), "paths": []}
    for line in (folder / "result.txt").read_text().splitlines():
        key, *values = line.split()
        if key == "fmax":
            result["fmax_mhz"], result["restricted_fmax_mhz"] = float(values[0]), float(values[1])
        elif key == "path":
            result["paths"].append((float(values[0]), int(values[1]), simple_name(values[2]), simple_name(values[3])))
        else:
            result[key] = float(values[0])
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
    parser.add_argument("--target", type=ratio, default=(1, 1), metavar="M/D", help="the PLL's ratio, for 50 MHz * M / D")
    parser.add_argument("--seeds", type=int, nargs="+", default=[1])
    parser.add_argument("--rtl", type=Path, default=ROOT / "rtl")
    parser.add_argument("--name", default="current")
    parser.add_argument("--setting", action="append", default=[], help='such as \'OPTIMIZATION_MODE "HIGH PERFORMANCE EFFORT"\'')
    parser.add_argument("--json", type=Path)
    args = parser.parse_args()

    with ThreadPoolExecutor(AT_ONCE) as pool:
        results = list(pool.map(lambda seed: measure(f"{args.name}_{seed}", args.rtl, args.target, seed, args.setting), args.seeds))
    for result in results:
        if "error" in result:
            print(f"{result['name']}: {result['error']}")
            continue
        print(f"{result['name']}: {result['fmax_mhz']} MHz (restricted {result['restricted_fmax_mhz']}), setup slack {result['setup']} ns at "
              f"{result['target_mhz']} MHz, hold slack {result['hold']} ns, {result['logic_elements']} logic elements, "
              f"{result['registers']} registers, {result['memory_bits']} memory bits")
    good = [result for result in results if "error" not in result]
    if good:
        best = max(good, key=lambda result: result["fmax_mhz"])
        print(f"\nslowest paths of {best['name']}:")
        print("\n".join("  " + line for line in groups(best)))
    if args.json:
        args.json.write_text(json.dumps(results, indent=1))


if __name__ == "__main__":
    main()
