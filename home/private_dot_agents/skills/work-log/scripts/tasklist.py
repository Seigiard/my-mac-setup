"""Build the folded list of every issue and PR of a period, and assemble the day section."""

import json
import re
import subprocess
import sys
from datetime import datetime, timezone
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import ledger
import paths

DAY_BLOCKS = ("Главное", "Работа без задачи и PR", "Прочее")
# Work a bot opens by itself: closed or cancelled items of this kind fold into one line.
BOT_LABELS = {"error-chain"}
BOT_AUTHOR_PREFIX = "app/"


def my_login():
    done = subprocess.run(["gh", "api", "user", "--jq", ".login"], capture_output=True, text=True, timeout=30, check=False)
    return done.stdout.strip()


bounds = ledger.bounds


def norm(stamp):
    return (stamp[:19] + "Z") if stamp else ""


def day_word(stamp):
    """Local day of month of a UTC stamp, as «15-го»."""
    moment = datetime.strptime(norm(stamp), "%Y-%m-%dT%H:%M:%SZ").replace(tzinfo=timezone.utc).astimezone()
    return f"{moment.day}-го"


def build(facts, me, span=None):
    lo, hi = span or bounds(facts["day"])

    def in_day(stamp):
        return bool(stamp) and lo <= norm(stamp) < hi

    def open_at_day_end(closed_stamp):
        return not closed_stamp or norm(closed_stamp) >= hi

    issues = facts["issues"]
    issue_re = paths.issue_pattern()
    title_prefix = re.compile(rf"^\s*{re.escape(paths.config()['issue_prefix'])}-\d{{3,5}}\s*[:—-]?\s*")
    items = {}
    # A PR whose title names no issue is tied to the issue that carries it as a Linear attachment.
    attached = {}
    for ident, node in issues.items():
        for link in (node.get("attachments") or {}).get("nodes") or []:
            attached.setdefault(link.get("url") or "", ident)

    def item(key):
        return items.setdefault(key, {"issue": None, "prs": [], "done": False, "closed": False, "pending": False})

    for pr in facts["prs"]:
        mine = pr["author"] == me
        merged, closed = pr.get("mergedAt"), pr.get("closedAt")
        created_by_day_end = norm(pr.get("createdAt")) < hi
        if mine and in_day(merged):
            kind = "done"
        elif pr["state"] == "CLOSED" and in_day(closed):
            kind = "closed"
        elif mine and created_by_day_end and open_at_day_end(merged or closed):
            kind = "pending"
        else:
            continue
        named = [ident for ident in issue_re.findall(pr["title"]) if ident in issues]
        if not named and pr["url"] in attached:
            named = [attached[pr["url"]]]
        key = named[0] if named else f"{pr['repo']}#{pr['number']}"
        entry = item(key)
        if named:
            entry["issue"] = issues[named[0]]
        entry["prs"].append((kind, pr))
        entry[kind] = True

    for ident, node in issues.items():
        if not (node.get("assignee") or {}).get("isMe"):
            continue
        if in_day(node.get("completedAt")):
            kind = "done"
        elif in_day(node.get("canceledAt")):
            kind = "closed"
        elif ident in items:
            kind = None
        else:
            continue
        entry = item(ident)
        entry["issue"] = node
        if kind:
            entry[kind] = True
    return items, in_day, title_prefix


def pr_link(pr):
    return f"[{pr['repo'].split('/')[1]}#{pr['number']}]({pr['url']})"


def render(items, in_day, me, title_prefix, heading="Все задачи дня"):
    groups = {"done": [], "closed": [], "pending": []}
    bot_refs = []
    for key, entry in items.items():
        group = "done" if entry["done"] else "pending" if entry["pending"] else "closed"
        issue = entry["issue"]
        prs = sorted(entry["prs"], key=lambda pair: (pair[0] != "done", pair[1]["number"]))
        parts = []
        if issue:
            parts.append(f"[{issue['identifier']}]({issue['url']})")
        for kind, pr in prs:
            link = pr_link(pr)
            if group != "closed" and kind == "closed":
                link += " (закрыт без слияния)"
            elif group == "done" and kind == "pending":
                link += " (слит " + day_word(pr["mergedAt"]) + ")" if pr.get("mergedAt") else " (открыт)"
            parts.append(link)
        lead = next((pr for kind, pr in prs if kind == "done"), None) or (None if issue else prs[0][1])
        title = title_prefix.sub("", lead["title"]) if lead else issue["title"]
        notes = []
        if group == "done" and issue and not in_day(issue.get("completedAt")):
            state = issue["state"]["name"]
            when = issue.get("completedAt") or issue.get("canceledAt")
            notes.append(f"задача {state}" + (f" {day_word(when)}" if when else ""))
        if group == "done" and not prs:
            notes.append("без моего PR за этот день")
        if group == "closed":
            if issue:
                notes.append(f"задача {issue['state']['name']}")
            others = sorted({pr["author"] for _, pr in prs if pr["author"] != me})
            if others:
                notes.append("автор PR " + ", ".join(others))
        if group == "pending":
            for kind, pr in prs:
                if kind != "pending":
                    continue
                if pr.get("mergedAt"):
                    notes.append(f"PR слит {day_word(pr['mergedAt'])}")
                elif pr["state"] == "CLOSED":
                    notes.append(f"PR закрыт без слияния {day_word(pr['closedAt'])}")
                else:
                    notes.append("PR открыт")
            if issue:
                when = issue.get("completedAt") or issue.get("canceledAt")
                notes.append(f"задача {issue['state']['name']}" + (f" {day_word(when)}" if when else ""))
        repo = prs[0][1]["repo"].split("/")[1] if prs else "я"
        number = prs[0][1]["number"] if prs else int(key.split("-")[1])
        line = "- " + " · ".join(parts) + " — " + title.strip() + (" · " + ", ".join(notes) if notes else "")
        labels = {label["name"] for label in ((issue or {}).get("labels") or {}).get("nodes") or []}
        by_bot = bool(labels & BOT_LABELS) or (not issue and all(pr["author"].startswith(BOT_AUTHOR_PREFIX) for _, pr in prs))
        if group == "closed" and by_bot:
            bot_refs.append(((repo, number), ", ".join(parts)))
            continue
        groups[group].append(((not prs, repo, number), line))

    heads = {"done": "Сделано", "closed": "Закрыто без слияния или отменено", "pending": "Начато, итог позже"}
    if bot_refs:
        refs = "; ".join(text for _, text in sorted(bot_refs))
        groups["closed"].append(((True, "~", 0), f"- Задачи и PR, которые завёл бот по ошибкам продакшена, — {len(bot_refs)}: {refs}"))
    counts = {group: len(lines) + (len(bot_refs) - 1 if group == "closed" and bot_refs else 0) for group, lines in groups.items()}
    short = {"done": "сделано", "closed": "закрыто или отменено", "pending": "начато"}
    summary = ", ".join(f"{short[group]} {counts[group]}" for group in ("done", "closed", "pending") if counts[group])
    out = ["Список построен скриптом по GitHub и Linear. Названия взяты оттуда как есть."]
    for group in ("done", "closed", "pending"):
        if groups[group]:
            out += ["", f"**{heads[group]} — {counts[group]}**", ""]
            out += [line for _, line in sorted(groups[group])]
    # A foldable Obsidian callout, collapsed by default: the "-" after the type.
    folded = [f"> [!note]- {heading}: {summary}"] + [(">" + (" " + line if line else "")) for line in out]
    return "\n".join(folded), counts, "\n".join(out)


def split_blocks(text):
    """Model output -> {heading: body} for level-3 headings."""
    blocks, name = {}, None
    for line in text.splitlines():
        if line.startswith("### "):
            name = line[4:].strip()
            blocks[name] = []
        elif name:
            blocks[name].append(line)
    return {name: "\n".join(body).strip() for name, body in blocks.items()}


def assemble_day(day, me):
    """Join the model's blocks with the script's list into the section of the daily note."""
    state = paths.state_dir("day", day)
    facts = json.loads((state / "facts.json").read_text())
    items, in_day, title_prefix = build(facts, me)
    task_block, counts, _ = render(items, in_day, me, title_prefix)
    main_path = state / "main.md"
    blocks = split_blocks(main_path.read_text()) if main_path.exists() else {}
    section = ["## Работа", "", facts["ready_line"]]
    if blocks.get("Главное"):
        section += ["", "### Главное", "", blocks["Главное"]]
    section += ["", task_block]
    for name in DAY_BLOCKS[1:]:
        if blocks.get(name):
            section += ["", f"### {name}", "", blocks[name]]
    text = "\n".join(section) + "\n"
    (state / "section.md").write_text(text)
    print(day, "| знаков:", len(text), "| список:", counts, "| лишние блоки:", sorted(set(blocks) - set(DAY_BLOCKS)))
    return text


def day_list(day, me):
    """The plain list of the day, which the writer reads beside the input."""
    facts = json.loads((paths.state_dir("day", day) / "facts.json").read_text())
    items, in_day, title_prefix = build(facts, me)
    plain = render(items, in_day, me, title_prefix)[2]
    (paths.cache_dir("day", day) / "tasklist.md").write_text("# Список задач дня, который строит скрипт\n\n" + plain + "\n")
