"""Where the work log keeps its files, and the account settings it reads.

The state folder lives inside the Obsidian vault so that it follows the notes to
every machine. The cache holds what any run can build again.
"""

import json
import os
import re
from pathlib import Path

SKILL = Path(__file__).resolve().parents[1]
VAULT = Path(os.environ.get("WORK_LOG_VAULT") or Path.home() / "Documents" / "Knowledge base")
STATE = Path(os.environ.get("WORK_LOG_STATE") or VAULT / ".work-log")
CACHE = Path(os.environ.get("WORK_LOG_CACHE") or Path.home() / ".cache" / "work-log")

TAGS = {"day": "card/log/day", "week": "card/log/week", "month": "card/log/month"}
FOLDERS = {"day": "days", "week": "weeks", "month": "months"}


def config():
    path = STATE / "config.json"
    if not path.exists():
        raise SystemExit(f"{path} is missing: run `worklog.py init <first day>` and fill it in")
    return json.loads(path.read_text())


def issue_pattern():
    return re.compile(rf"\b({re.escape(config()['issue_prefix'])}-\d{{3,5}})\b")


def state_dir(level, key):
    return STATE / FOLDERS[level] / key


def cache_dir(level, key):
    folder = CACHE / FOLDERS[level] / key
    folder.mkdir(parents=True, exist_ok=True)
    return folder


def note(level, key):
    return VAULT / config()["notes"][level] / f"{key}.md"


def bets(month):
    """The snapshot of the bets that were active in a month, as `YYYY-MM`."""
    return STATE / "bets" / f"{month}.md"
