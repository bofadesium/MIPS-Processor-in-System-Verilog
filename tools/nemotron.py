"""Calls NVIDIA Nemotron 3.5 Super VL on Nebius Token Factory, and applies the changes that it writes."""
import json
import os
import re
import time
import urllib.error
import urllib.request
from dataclasses import dataclass
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
MODEL = os.environ.get("NEBIUS_MODEL", "nvidia/Nemotron-3.5-Super-VL")
BASE_URL = os.environ.get("NEBIUS_BASE_URL", "https://api.tokenfactory.nebius.com/v1/")
PRICE_INPUT, PRICE_CACHED, PRICE_OUTPUT = 0.30, 0.06, 0.90  # US dollars per million tokens, on 2026-12-26
MAX_OUTPUT_TOKENS = 32768  # the model's reasoning and its answer share this
TRIES = 5

HOW_TO_EDIT = """Write each change like this. The old lines have to be copied exactly, and occur once in the file:
<edit file="rtl/NAME.sv">
<old>
lines of the file now
</old>
<new>
lines that replace them
</new>
</edit>
To write a whole file, new or not:
<file name="rtl/NAME.sv">
all of its text
</file>"""


class Refused(Exception):
    """An answer that can't be used. The message can go back to the model."""


def api_key():
    if os.environ.get("NEBIUS_API_KEY"):
        return os.environ["NEBIUS_API_KEY"]
    env = ROOT / ".env"
    for line in env.read_text().splitlines() if env.exists() else []:
        name, _, value = line.partition("=")
        if name.strip() == "NEBIUS_API_KEY" and value.strip():
            return value.strip().strip("\"'")
    raise SystemExit("Put NEBIUS_API_KEY=... in the file .env. Get a key at https://tokenfactory.nebius.com")


@dataclass
class Reply:
    text: str
    finished: bool  # False if the reply was cut off


class Nemotron:
    def __init__(self, budget):
        self.key = api_key()
        self.budget = budget  # US dollars
        self.spent = 0.0

    def ask(self, messages):
        if self.spent >= self.budget:
            raise SystemExit(f"stopped: ${self.spent:.2f} spent of the ${self.budget:.2f} allowed")
        body = {"model": MODEL, "messages": messages, "max_tokens": MAX_OUTPUT_TOKENS, "temperature": 1.0, "top_p": 0.95,
                # with full effort the model often thinks until it has no room left for an answer
                "chat_template_kwargs": {"enable_thinking": True, "medium_effort": True}}
        request = urllib.request.Request(BASE_URL + "chat/completions", json.dumps(body).encode(),
                                         {"Authorization": f"Bearer {self.key}", "Content-Type": "application/json"})
        for attempt in range(TRIES):
            try:
                with urllib.request.urlopen(request, timeout=900) as response:
                    answer = json.load(response)
                break
            except urllib.error.HTTPError as error:
                if error.code not in (408, 429, 500, 502, 503, 504) or attempt == TRIES - 1:
                    raise SystemExit(f"Token Factory: {error.code} {error.read()[:500].decode(errors='replace')}") from None
            except (urllib.error.URLError, TimeoutError) as error:
                if attempt == TRIES - 1:
                    raise SystemExit(f"Token Factory: {error}") from None
            time.sleep(5 * 2 ** attempt)
        usage = answer["usage"]
        cached = (usage.get("prompt_tokens_details") or {}).get("cached_tokens") or 0
        self.spent += ((usage["prompt_tokens"] - cached) * PRICE_INPUT + cached * PRICE_CACHED
                       + usage["completion_tokens"] * PRICE_OUTPUT) / 1e6
        choice = answer["choices"][0]
        return Reply(choice["message"].get("content") or "", choice["finish_reason"] == "stop")


def replace_lines(text, old, new):
    """Replaces the one place where these lines are. Spaces and tabs don't have to match."""
    if text.count(old) == 1:
        return text.replace(old, new)
    lines = text.splitlines(keepends=True)
    wanted = [" ".join(line.split()) for line in old.strip().splitlines()]
    have = [" ".join(line.split()) for line in lines]
    places = [i for i in range(len(have) - len(wanted) + 1) if have[i:i + len(wanted)] == wanted]
    if len(places) != 1 or not wanted:
        raise Refused(f"These old lines occur {len(places)} times in the file, not once:\n{old.strip()[:600]}")
    end = places[0] + len(wanted)
    return "".join(lines[:places[0]]) + new.strip("\n") + "\n" + "".join(lines[end:])


def apply_changes(answer, root, allowed):
    """Applies the <edit> and <file> blocks of an answer to a copy of the project. Returns the names of the files."""
    # Nemotron often ends <old> or <new> with the wrong tag, and it is still clear what it means
    pattern = r'<edit file="([^"]+)">\s*<old>\n?(.*?)(?:</(?:old|new|edit)>)?\s*<new>\n?(.*?)</(?:new|edit)>|<file name="([^"]+)">\n?(.*?)</file>'
    changed = []
    for edited, old, new, written, text in re.findall(pattern, answer, re.S):
        name = edited or written
        if not allowed(name):
            raise Refused(f"{name} can't be changed.")
        path = root / name
        if written:
            text = re.sub(r"^```\w*\n|\n?```\s*$", "", text.strip("\n")) + "\n"
        elif not path.exists():
            raise Refused(f"There is no file {name}. Modules are in rtl/, and testbenches in tb/.")
        else:
            text = replace_lines(path.read_text(), old, new)
        path.write_text(text)
        changed.append(name)
    if not changed:
        raise Refused("There is no <edit> or <file> block in the answer.")
    return sorted(set(changed))
