"""The ledger of what the work log has already written, and what is due.

A day is rebuilt while its week is not written yet: a session can reach memex late,
from another machine. Once the week is written its days are closed, and a session
that arrives after that is recorded as late instead of changing text the user read.
"""

import calendar
import json
from datetime import date, datetime, timedelta, timezone

FRESH = {"start": None, "days": {}, "weeks": {}, "months": {}, "late": []}


def load(path):
    return json.loads(path.read_text()) if path.exists() else json.loads(json.dumps(FRESH))


def save(path, ledger):
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(json.dumps(ledger, ensure_ascii=False, indent=1, sort_keys=True) + "\n")


def bounds(day):
    """The local day as a pair of UTC stamps, the form memex and GitHub use."""

    def midnight(moment):
        return moment.astimezone().astimezone(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")

    start = datetime.strptime(day, "%Y-%m-%d")
    # The next local midnight, not 24 hours later: a day is 23 or 25 hours long when the clocks change.
    return midnight(start), midnight(start + timedelta(days=1))


def candidates(rows, day):
    """Sessions of the user's own that were active in the day: {session id: last activity}."""
    lo, hi = bounds(day)
    return {
        row["session_id"]: row["last_at"]
        for row in rows
        if row.get("conversation_kind") == "main" and row["started_at"] < hi and row["last_at"] >= lo
    }


def unseen(entry, found, day):
    """Sessions the written day does not hold: new ones, and ones that grew inside the day."""
    known, day_end = entry.get("sessions", {}), bounds(day)[1]
    return sorted(sid for sid, last in found.items() if sid not in known or (known[sid] < day_end and last != known[sid]))


def monday_of(day):
    moment = datetime.strptime(day, "%Y-%m-%d")
    return (moment - timedelta(days=moment.weekday())).strftime("%Y-%m-%d")


def week_label(monday):
    year, week, _ = datetime.strptime(monday, "%Y-%m-%d").isocalendar()
    return f"{year}--W{week:02d}"


def month_label(day):
    return f"{day[:4]}---M{day[5:7]}"


def span(first, last):
    lo, hi = date.fromisoformat(first), date.fromisoformat(last)
    return [(lo + timedelta(days=n)).isoformat() for n in range((hi - lo).days + 1)]


def plan(ledger, rows, today, level, brings_text=lambda day, sid, known: True):
    """What to write now, in order, as (kind, key) pairs. Records late sessions in the ledger.

    `level` "day" plans days only. "week" also plans each week that has ended and each
    month whose last week is written or planned here.

    A session row says when a session started and last moved, not on which days it has
    text. `brings_text(day, session id, last activity the written day holds or None)` answers
    that. A session that brings the day nothing is recorded as seen, so it is asked about once.
    """
    start = ledger["start"]
    yesterday = (date.fromisoformat(today) - timedelta(days=1)).isoformat()
    due = []
    if not start or start > yesterday:
        return due
    seen_late = {(item["day"], item["session"]) for item in ledger["late"]}
    for day in span(start, yesterday):
        entry = ledger["days"].get(day)
        if entry is None:
            due.append(("day", day))
            continue
        found = candidates(rows, day)
        missing = []
        for sid in unseen(entry, found, day):
            if brings_text(day, sid, entry.get("sessions", {}).get(sid)):
                missing.append(sid)
            else:
                entry.setdefault("sessions", {})[sid] = found[sid]
        if not missing:
            continue
        if entry.get("closed"):
            for sid in missing:
                if (day, sid) not in seen_late:
                    ledger["late"].append({"day": day, "session": sid, "seen": today})
        else:
            due.append(("day", day))
    if level != "week":
        return due
    planned = set()
    monday = monday_of(start)
    while (date.fromisoformat(monday) + timedelta(days=6)).isoformat() <= yesterday:
        label = week_label(monday)
        if label not in ledger["weeks"]:
            due.append(("week", monday))
            planned.add(label)
        monday = (date.fromisoformat(monday) + timedelta(days=7)).isoformat()
    year, month = int(start[:4]), int(start[5:7])
    while True:
        last = date(year, month, calendar.monthrange(year, month)[1]).isoformat()
        if last > yesterday:
            break
        closing = week_label(monday_of(last))
        whole = f"{year}-{month:02d}-01" >= start
        if whole and month_label(last) not in ledger["months"] and (closing in ledger["weeks"] or closing in planned):
            due.append(("month", last))
        year, month = (year + 1, 1) if month == 12 else (year, month + 1)
    return due


def mark_day(ledger, day, sessions, stamp, empty=False):
    ledger["days"][day] = {"sessions": sessions, "written": stamp, "closed": False, "empty": empty}


def mark_week(ledger, monday, stamp):
    """Record the week and close its days: from here on they are not rebuilt."""
    ledger["weeks"][week_label(monday)] = {"written": stamp}
    for day in span(monday, (date.fromisoformat(monday) + timedelta(days=6)).isoformat()):
        if day in ledger["days"]:
            ledger["days"][day]["closed"] = True


def mark_month(ledger, last_day, stamp):
    ledger["months"][month_label(last_day)] = {"written": stamp}
