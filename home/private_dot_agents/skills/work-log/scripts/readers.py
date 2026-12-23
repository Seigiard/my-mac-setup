"""Send one work-log draft to its cold readers and save the places they could not follow.

  python3 -I readers.py <draft.md> day|week|month   ->   <draft.md>.readers.txt

One line per place, prefixed by the reader. Exit status 4 means a reader gave no verdict.
"""

import json
import os
import subprocess
import sys
import tempfile
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

PROMPTS = Path(__file__).resolve().parents[1] / "readers"
SOL_MODEL = "openai-codex/gpt-6.2-sol:medium"
HAIKU_MODEL, HAIKU_EFFORT = "haiku", "high"
SECONDS = 400
# A reader started from inside an agent session must not inherit that session.
ENV = {k: v for k, v in os.environ.items() if k not in ("CLAUDECODE", "CLAUDE_CODE_ENTRYPOINT", "CLAUDE_CODE_SESSION_ID")}
LEVELS = {
    "day": ("reader.md", ("Sol",), None),
    "week": ("reader-week.md", ("Sol", "Haiku"), "ten"),
    "month": ("reader-month.md", ("Sol", "Haiku"), "ten"),
}


def run(cmd, prompt):
    try:
        with tempfile.TemporaryDirectory() as cwd:
            return subprocess.run(cmd, cwd=cwd, env=ENV, input=prompt, capture_output=True, text=True, timeout=SECONDS, check=True).stdout
    except (OSError, subprocess.SubprocessError):
        return ""


def sol(prompt):
    return run(["pi-reader", SOL_MODEL], prompt)


def haiku(prompt):
    # A reader only reads: no built-in tool and no MCP server, whatever the user's settings add.
    sealed = ["--tools", "", "--strict-mcp-config", "--mcp-config", '{"mcpServers":{}}']
    cmd = ["claude", "-p", "--model", HAIKU_MODEL, "--effort", HAIKU_EFFORT, *sealed, "--output-format", "json"]
    try:
        return json.loads(run(cmd, prompt)).get("result", "")
    except ValueError:
        return ""


def main():
    os.umask(0o077)
    draft, level = Path(sys.argv[1]), sys.argv[2]
    name, chosen, limit = LEVELS[level]
    prompt = (PROMPTS / name).read_text()
    if limit:
        prompt = prompt.replace("at most fifteen places", f"at most {limit} places")
    prompt += "\n" + draft.read_text()
    ask = {"Sol": sol, "Haiku": haiku}
    with ThreadPoolExecutor(2) as pool:
        answers = list(pool.map(lambda reader: ask[reader](prompt), chosen))
    lines, silent = [], []
    for reader, answer in zip(chosen, answers):
        found = [line for line in answer.splitlines() if line.startswith("ПРОБЕЛ |")]
        if not found and "ПРОБЕЛОВ НЕТ" not in answer:
            silent.append(reader)
        lines += [f"{reader} | {line[len('ПРОБЕЛ | ') :]}" for line in found]
    out = Path(str(draft) + ".readers.txt")
    out.write_text("\n".join(lines) + "\n")
    print(f"{out.name}: {len(lines)} places" + (f"; NO VERDICT from {', '.join(silent)}" if silent else ""))
    if silent:
        sys.exit(4)


if __name__ == "__main__":
    main()
