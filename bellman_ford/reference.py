"""The right answers, worked out by AnTT, the proof checker of Anthropic's Rattle language, from the model that it has proven."""
import os
import re
import shutil
import subprocess
import tempfile
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

from networks import FAR, MAX_COST, MAX_ROUTERS, Network

PROOF = Path(__file__).resolve().parent / "proof"
BATCH = 250  # networks for each run of AnTT


def antt_home() -> Path:
    home = Path(os.environ.get("ANTT_HOME", "")).expanduser().resolve()
    if not os.environ.get("ANTT_HOME") or not (home / "antt").is_file():
        raise SystemExit("Set ANTT_HOME to the folder that has antt and lib. The README says how to get them.")
    return home


def project(folder: Path) -> None:
    """A copy of the proof next to AnTT's library."""
    shutil.copytree(PROOF, folder, ignore=shutil.ignore_patterns("lib"), dirs_exist_ok=True)
    (folder / "lib").symlink_to(antt_home() / "lib")


def antt(folder: Path, *arguments: str) -> subprocess.CompletedProcess:
    done = subprocess.run([antt_home() / "antt", *arguments], cwd=folder, capture_output=True, text=True,
                          env={**os.environ, "ANTT_CACHE_DIR": str(folder / "cache")})
    if done.returncode:
        raise SystemExit(f"antt {' '.join(arguments)} refused:\n{(done.stdout + done.stderr)[-4000:]}")
    return done


def questions(networks: list[Network]) -> str:
    """A module that applies the proven model to these networks. Routers count from 0 there."""
    tables = []
    for network in networks:
        links = "".join(f"link {a - 1} {b - 1} {cost} ∷ " for a, b, cost in network.links)
        tables.append(f"bellman_ford {network.routers} {FAR} ({links}[]) 0")
    named = "\n".join(f"q{number} : List ℕ\nq{number} = {table}" for number, table in enumerate(tables))
    return f"""from routing.Contract use Link
from routing.Model use bellman_ford
from Prim.Native.Nat use ℕ
from std.List use List, [], ◌∷◌

abbrev link : ℕ → ℕ → ℕ → Link
link a b c = record {{ source = a; target = b; cost = c }}

{named}

answers : List (List ℕ)
answers = {''.join(f'q{number} ∷ ' for number in range(len(tables)))}[]
"""


def check_proof() -> str:
    """Has AnTT check the whole proof from its source. It accepts no gap, and no axiom, because the project lists none."""
    with tempfile.TemporaryDirectory() as scratch:
        folder = Path(scratch) / "proof"
        project(folder)
        done = antt(folder, "check", "--no-cache", "src")
    admitted = re.search(r"(\d+) declaration\(s\) admitted, 0 not", done.stdout + done.stderr)
    if not admitted:
        raise SystemExit(f"AnTT's verdict can't be read:\n{done.stderr[-2000:]}")
    return f"AnTT accepts all {admitted[1]} definitions and proofs"


def answers(networks: list[Network]) -> list[list[int]]:
    with tempfile.TemporaryDirectory() as scratch:
        folder = Path(scratch) / "proof"
        project(folder)
        antt(folder, "check", "src")
        root = folder / "src" / "Lib.antt"
        batches = [networks[i:i + BATCH] for i in range(0, len(networks), BATCH)]
        root.write_text(root.read_text() + "".join(f"mod Ask{number}\n" for number in range(len(batches))))
        for number, batch in enumerate(batches):
            (folder / "src" / f"Ask{number}.antt").write_text(questions(batch))

        def ask(number: int) -> list[list[int]]:
            text = antt(folder, "nf", "--whole", f"src/Ask{number}.antt", "answers").stdout
            return tables(text, batches[number])

        with ThreadPoolExecutor(os.cpu_count()) as pool:
            return [table for found in pool.map(ask, range(len(batches))) for table in found]


def tables(text: str, batch: list[Network]) -> list[list[int]]:
    numbers = [int(number) for number in re.findall(r"\d+", text)]
    if len(numbers) != sum(network.routers for network in batch):
        raise SystemExit(f"AnTT's answer can't be read: {text[:500]}")
    found = iter(numbers)
    return [[next(found) for _ in range(network.routers)] for network in batch]


assert (MAX_ROUTERS - 1) * MAX_COST < FAR  # what the proof asks of FAR
