"""Week level of the work log: the input the writer reads, and the section of the weekly note."""

import json
import sys
from datetime import datetime, timedelta
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import ledger
import paths
import tasklist

MONTHS = ["января", "февраля", "марта", "апреля", "мая", "июня", "июля", "августа", "сентября", "октября", "ноября", "декабря"]
BLOCKS = ("Главное", "Улучшения", "Кроме того", "Свои инструменты и личные проекты")


def week_days(monday):
    start = datetime.strptime(monday, "%Y-%m-%d")
    return [(start + timedelta(days=n)).strftime("%Y-%m-%d") for n in range(7)]


def span_words(days):
    first, last = (datetime.strptime(d, "%Y-%m-%d") for d in (days[0], days[-1]))
    if first.month == last.month:
        return f"{first.day}–{last.day} {MONTHS[last.month - 1]}"
    return f"{first.day} {MONTHS[first.month - 1]} – {last.day} {MONTHS[last.month - 1]}"


def merge(days):
    """The facts of several days as one: each PR and issue once, in its last state."""
    prs, issues, done, canceled, present = {}, {}, set(), set(), []
    checked = ""
    for day in days:
        path = paths.state_dir("day", day) / "facts.json"
        # A day prepared and found without work has facts too; it is not a day with work.
        if not path.exists() or (path.parent / "empty").exists():
            continue
        facts = json.loads(path.read_text())
        present.append(day)
        for pr in facts["prs"]:
            prs[pr["url"]] = pr
        issues.update(facts["issues"])
        done |= set(facts["issues_done_mine"])
        canceled |= set(facts["issues_canceled_mine"])
        checked = max(checked, facts["checked_at"])
    merged = {
        "day": days[0],
        "prs": list(prs.values()),
        "issues": issues,
        "issues_done_mine": sorted(done),
        "issues_canceled_mine": sorted(canceled),
        "checked_at": checked,
    }
    return merged, present


def week_facts(monday, me):
    days = week_days(monday)
    facts, present = merge(days)
    span = (ledger.bounds(days[0])[0], ledger.bounds(days[-1])[1])
    items, in_week, title_prefix = tasklist.build(facts, me, span)
    block, counts, plain = tasklist.render(items, in_week, me, title_prefix, heading="Все задачи недели")
    per_repo = {}
    for pr in facts["prs"]:
        if pr["author"] == me and in_week(pr.get("mergedAt")):
            name = pr["repo"].split("/")[1]
            per_repo[name] = per_repo.get(name, 0) + 1
    ready = (
        f"**Посчитано за неделю {span_words(present or days)}.** Слито моих PR: "
        + (", ".join(f"{name} {n}" for name, n in sorted(per_repo.items())) or "0")
        + f". Моих задач Linear закрыто: {len(facts['issues_done_mine'])}, отменено вместе с дубликатами: "
        + f"{len(facts['issues_canceled_mine'])}. Дней с работой: {len(present)}. Проверено {facts['checked_at']}."
    )
    return days, present, ready, block, plain, counts


def bets_months(monday):
    """The months whose bets were active in the week, as `YYYY-MM`."""
    return sorted({day[:7] for day in week_days(monday)})


def prepare(monday, me):
    """Returns how many days of the week hold work."""
    label = ledger.week_label(monday)
    days, present, ready, _, plain, counts = week_facts(monday, me)
    parts = [
        f"# Входные данные недельной сводки {label} ({span_words(days)})",
        "",
        "## ПОСЧИТАНО СКРИПТОМ",
        ready,
        "",
        "## СПИСОК ЗАДАЧ НЕДЕЛИ (строит скрипт, состояние последнее)",
        "",
        plain,
    ]
    for day in present:
        section = paths.state_dir("day", day) / "section.md"
        if section.exists():
            parts += ["", "", f"# ДЕНЬ {day} — раздел дневной заметки [[{day}]]", "", section.read_text().strip()]
    text = "\n".join(parts) + "\n"
    (paths.cache_dir("week", label) / "week-input.md").write_text(text)
    paths.state_dir("week", label).mkdir(parents=True, exist_ok=True)
    print(label, "| дней:", present, "| знаков:", len(text), "| список:", counts)
    print("  ", ready)
    return len(present)


def assemble(monday, me):
    label = ledger.week_label(monday)
    state = paths.state_dir("week", label)
    _, _, ready, block, _, _ = week_facts(monday, me)
    blocks = tasklist.split_blocks((state / "main.md").read_text())
    section = ["## Работа", "", ready]
    for name in BLOCKS:
        if blocks.get(name):
            section += ["", f"### {name}", "", blocks[name]]
    section += ["", block]
    text = "\n".join(section) + "\n"
    (state / "section.md").write_text(text)
    print(label, "| знаков:", len(text), "| лишние блоки:", sorted(set(blocks) - set(BLOCKS)))
    return text
