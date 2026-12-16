"""Month level of the work log: the input the writer reads, and the section of the monthly note.

The month runs from its first day to the given last day, which may be before the month ends.
"""

import calendar
import sys
from datetime import datetime
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import ledger
import paths
import tasklist
import week

NAMES = ["январь", "февраль", "март", "апрель", "май", "июнь", "июль", "август", "сентябрь", "октябрь", "ноябрь", "декабрь"]
BLOCKS = week.BLOCKS


def counted(days, me, lead):
    facts, present = week.merge(days)
    lo, hi = ledger.bounds(days[0])[0], ledger.bounds(days[-1])[1]

    def inside(stamp):
        return bool(stamp) and lo <= tasklist.norm(stamp) < hi

    per_repo = {}
    for pr in facts["prs"]:
        if pr["author"] == me and inside(pr.get("mergedAt")):
            name = pr["repo"].split("/")[1]
            per_repo[name] = per_repo.get(name, 0) + 1
    line = (
        f"**{lead}** Слито моих PR: "
        + (", ".join(f"{name} {n}" for name, n in sorted(per_repo.items())) or "0")
        + f". Моих задач Linear закрыто: {len(facts['issues_done_mine'])}, отменено вместе с дубликатами: "
        + f"{len(facts['issues_canceled_mine'])}. Дней с работой: {len(present)}."
    )
    return line, facts["checked_at"]


def frame(last, me):
    end = datetime.strptime(last, "%Y-%m-%d")
    days = [end.replace(day=n).strftime("%Y-%m-%d") for n in range(1, end.day + 1)]
    whole = end.day == calendar.monthrange(end.year, end.month)[1]
    lead = f"Посчитано за {NAMES[end.month - 1]} {end.year}" + ("." if whole else f", с 1 по {end.day} число: месяц не закончен.")
    ready, checked = counted(days, me, lead)
    weeks = {}
    for day in days:
        weeks.setdefault(ledger.monday_of(day), []).append(day)
    return ready + f" Проверено {checked}.", weeks


def prepare(last, me):
    label = ledger.month_label(last)
    ready, weeks = frame(last, me)
    parts = [
        f"# Входные данные месячной сводки {label}",
        "",
        "## ПОСЧИТАНО СКРИПТОМ",
        "",
        ready,
        "",
        "По неделям, только дни этого месяца:",
        "",
    ]
    for monday, part in weeks.items():
        name = ledger.week_label(monday)
        parts.append("- " + counted(part, me, f"Неделя [[{name}]], {week.span_words(part)}.")[0])
    for monday in weeks:
        name = ledger.week_label(monday)
        path = paths.state_dir("week", name) / "main.md"
        if path.exists():
            parts += ["", "", f"# НЕДЕЛЯ {name} — сводка из недельной заметки [[{name}]]", "", path.read_text().strip()]
    text = "\n".join(parts) + "\n"
    (paths.cache_dir("month", label) / "month-input.md").write_text(text)
    paths.state_dir("month", label).mkdir(parents=True, exist_ok=True)
    print(label, "| недель:", len(weeks), "| знаков:", len(text))
    print("  ", ready)


def assemble(last, me):
    label = ledger.month_label(last)
    state = paths.state_dir("month", label)
    ready, weeks = frame(last, me)
    blocks = tasklist.split_blocks((state / "main.md").read_text())
    section = ["## Журнал работы", "", ready]
    for name in BLOCKS:
        if blocks.get(name):
            section += ["", f"### {name}", "", blocks[name]]
    notes = [f"[[{ledger.week_label(m)}]]" for m in weeks if (paths.state_dir("week", ledger.week_label(m)) / "section.md").exists()]
    section += ["", "Списки всех задач и PR — в дневных заметках" + (" и в заметках недель: " + ", ".join(notes) if notes else "") + "."]
    text = "\n".join(section) + "\n"
    (state / "section.md").write_text(text)
    print(label, "| знаков:", len(text), "| лишние блоки:", sorted(set(blocks) - set(BLOCKS)))
    return text
