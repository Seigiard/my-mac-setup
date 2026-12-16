"""Build the input of one day from memex sessions, GitHub and Linear.

Writes input.md, skipped.md and, for a big day, input.partN.md into the cache, and
facts.json and candidates.json into the state folder of the day.
"""

import json
import re
import subprocess
import sys
from collections import defaultdict
from concurrent.futures import ThreadPoolExecutor
from datetime import datetime, timedelta, timezone
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import ledger
import paths

# A writer reads one input in full; a day above this size is written in parts.
PART_LIMIT = 300_000
TOPIC = "## ТЕМА:"
USER_CAP = 1500
AGENT_CAP = 12000
QUESTION_CAP = 700
BARE_PR_MAX_AGE_DAYS = 90

WORKER_LABEL = re.compile(
    r"^(You are |reply with one word|Review the cumulative|Prepare a revmux|Role: |Read-only research|"
    r"READ-ONLY|Read /private|Read \"/Users|Act as the )",
)
TEMP_CWD = re.compile(r"^(/private/var/folders/|/var/folders/|/tmp/|/private/tmp/)")
CHILD_FIRST = re.compile(r"^\s*\[T3 Code: the agent in T3 thread")
USER_NOISE = re.compile(
    r"^\s*(<hc from=|<task-notification|\[T3 Code:|<system-reminder|Caveat:|<local-command|"
    r"\[Request interrupted|<command-message>|<command-name>|Base directory for this skill|/compact\b|/clear\b|"
    r"/mcp\b|! )",
)
USER_DROP_TURN = re.compile(
    r"^\s*(You are generating a goal-focused Handoff|This session is being continued from a previous)",
)
AGENT_NOISE = re.compile(r"^\s*(No response requested\.?$|compaction:|<analysis>)")
REMINDER = re.compile(r"<system-reminder>.*?</system-reminder>", re.DOTALL)
PR_FIELDS = "number,state,title,mergedAt,closedAt,createdAt,author,additions,deletions,url"
PR_URL = re.compile(r"https://github\.com/([\w.-]+/[\w.-]+)/pull/(\d+)")
PR_NUM = re.compile(r"(?<![\w/&])#(\d{3,5})\b")
PR_WORD_NUM = re.compile(r"(?i)\b(?:drop|pr|пр|merge|мерж\w*|слей|закрой|закрыть)\s+#?(\d{4,5})\b")
DIALOG_PREFIX = "Your questions have been answered:"
DIALOG_PAIR = re.compile(r'"(.*?)"="(.*?)"(?=\s*(?:,\s*"|\.\s*You can now|$))', re.DOTALL)


def run(cmd, stdin=None, timeout=120):
    """The command's output. A failed command ends the run: read as an empty answer, it would write a day without work."""
    done = subprocess.run(cmd, input=stdin, capture_output=True, text=True, timeout=timeout, check=False)
    if done.returncode != 0:
        sys.exit(f"{' '.join(cmd[:3])} failed: {done.stderr.strip()[:300]}")
    return done.stdout


def day_bounds(day):
    start = datetime.strptime(day, "%Y-%m-%d")
    return start.astimezone(), (start + timedelta(days=1)).astimezone()


def iso_utc(moment):
    return moment.astimezone(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")


def export(row):
    raw = paths.CACHE / "raw"
    raw.mkdir(parents=True, exist_ok=True)
    path = raw / f"{row['session_id']}.jsonl"
    stamp = raw / f"{row['session_id']}.last_at"
    if path.exists() and stamp.exists() and stamp.read_text() == row["last_at"]:
        return path
    out = run(
        [
            "memex",
            "session",
            row["session_id"],
            "--machine",
            row.get("machine") or "local",
            "--source-path",
            row["source_path"],
            "--full",
            "--non-interactive",
            "--no-update-check",
            "--format",
            "jsonl",
        ],
        timeout=300,
    )
    if not out.strip():
        sys.exit(f"memex returned nothing for session {row['session_id']}")
    path.write_text(out)
    stamp.write_text(row["last_at"])
    return path


def load_records(path):
    records = []
    for line in path.read_text().splitlines():
        if not line.strip():
            continue
        rec = json.loads(line).get("record") or {}
        role = rec.get("role")
        text = rec.get("text") or ""
        if role in ("user", "assistant") and text:
            text = REMINDER.sub("", text).strip()
            if text:
                records.append({"role": role, "ts": rec["ts"], "text": text})
        elif role == "tool_result" and rec.get("tool_name") == "AskUserQuestion" and DIALOG_PREFIX in text:
            pairs = DIALOG_PAIR.findall(text.split(DIALOG_PREFIX, 1)[1])
            if pairs:
                records.append({"role": "dialog", "ts": rec["ts"], "text": text, "pairs": pairs})
    return records


def build_turns(records):
    """A turn: one real user message, the user's dialog answers, the last agent answer before the next message."""
    turns = []
    current = None
    dropping = False
    for rec in records:
        if rec["role"] == "user":
            if USER_DROP_TURN.match(rec["text"]):
                dropping = True
                continue
            if USER_NOISE.match(rec["text"]):
                continue
            dropping = False
            current = {"user": rec, "answer": None, "dialogs": [], "ts": rec["ts"]}
            turns.append(current)
            continue
        if rec["role"] == "assistant" and (dropping or AGENT_NOISE.match(rec["text"])):
            continue
        if current is None:
            current = {"user": None, "answer": None, "dialogs": [], "ts": rec["ts"]}
            turns.append(current)
        if rec["role"] == "dialog":
            current["dialogs"].append(rec)
        else:
            current["answer"] = rec
    return [t for t in turns if t["user"] or t["answer"] or t["dialogs"]]


class Groups:
    def __init__(self):
        self.parent = {}

    def find(self, item):
        self.parent.setdefault(item, item)
        while self.parent[item] != item:
            self.parent[item] = self.parent[self.parent[item]]
            item = self.parent[item]
        return item

    def union(self, left, right):
        self.parent[self.find(left)] = self.find(right)


def cap(text, limit):
    text = text.strip()
    return text if len(text) <= limit else text[:limit] + f" …[обрезано, всего {len(text)} знаков]"


def clock(ts):
    return datetime.fromtimestamp(ts / 1000).strftime("%H:%M")


def local_day(ts):
    return datetime.fromtimestamp(ts / 1000).strftime("%Y-%m-%d")


def turn_text(turn):
    parts = [turn["user"]["text"] if turn["user"] else "", turn["answer"]["text"] if turn["answer"] else ""]
    parts += [d["text"] for d in turn["dialogs"]]
    return "\n".join(parts)


def turn_end(turn):
    stamps = [rec["ts"] for rec in (turn["user"], turn["answer"]) if rec] + [d["ts"] for d in turn["dialogs"]]
    return max(stamps)


def pr_fact(ref):
    """The pull request's state, or None when the number names none: a number met in session text may be anything."""
    repo, number = ref
    cmd = ["gh", "pr", "view", number, "--repo", repo, "--json", PR_FIELDS]
    done = subprocess.run(cmd, capture_output=True, text=True, timeout=60, check=False)
    if done.returncode != 0:
        if "Could not resolve" in done.stderr or "no pull requests found" in done.stderr:
            return None
        sys.exit(f"gh pr view {repo}#{number} failed: {done.stderr.strip()[:300]}")
    data = json.loads(done.stdout)
    data["repo"] = repo
    data["author"] = (data.get("author") or {}).get("login")
    return data


LINEAR_FIELDS = (
    "identifier title url state { name type } completedAt canceledAt createdAt "
    "project { name } labels { nodes { name } } assignee { isMe name } attachments { nodes { url } }"
)
ISSUES_QUERY = "query($filter: IssueFilter!) { issues(filter: $filter, first: 250) { nodes { " + LINEAR_FIELDS + " } } }"


def linear(query, variables):
    out = run(["linear", "api", "--variables-json", json.dumps(variables)], stdin=query, timeout=90)
    found = re.search(r'\{"data".*', out, re.DOTALL)
    if not found:
        sys.exit(f"linear api gave no data: {out.strip()[:300]}")
    return json.loads(found.group(0)).get("data") or {}


def issue_facts(identifiers, team):
    numbers = sorted({int(ident.split("-")[1]) for ident in identifiers})
    if not numbers:
        return {}
    data = linear(
        ISSUES_QUERY,
        {"filter": {"number": {"in": numbers}, "team": {"key": {"eq": team}}}},
    )
    nodes = (data.get("issues") or {}).get("nodes") or []
    return {node["identifier"]: node for node in nodes}


def my_issues(field, start, end):
    data = linear(
        ISSUES_QUERY,
        {"filter": {"assignee": {"isMe": {"eq": True}}, field: {"gte": iso_utc(start), "lt": iso_utc(end)}}},
    )
    return (data.get("issues") or {}).get("nodes") or []


def my_merged_prs(start, end):
    span = f"{iso_utc(start)}..{iso_utc(end - timedelta(seconds=1))}"
    out = run(
        ["gh", "search", "prs", "--author", "@me", "--merged-at", span, "--limit", "100", "--json", "number,title,repository,url,closedAt"],
        timeout=90,
    )
    return json.loads(out)


def service_session(row):
    """Why a session is not the user's own work, in Russian, or None when it is."""
    if row.get("conversation_kind") != "main":
        return "субагент"
    if row.get("message_count", 0) <= 2:
        return "не больше двух записей"
    if WORKER_LABEL.match((row.get("label") or "").strip()):
        return "служебная сессия по названию"
    if TEMP_CWD.match(row.get("cwd") or ""):
        return "временная папка"
    return None


def brings_text(row, day, known):
    """Whether the session has a message inside the day that is later than the activity the written day holds."""
    after = datetime.strptime(known, "%Y-%m-%dT%H:%M:%SZ").replace(tzinfo=timezone.utc).timestamp() * 1000 if known else 0
    if service_session(row):
        return False
    records = load_records(export(row))
    if CHILD_FIRST.match(next((record["text"] for record in records if record["role"] == "user"), "")):
        return False
    return any(local_day(record["ts"]) == day and record["ts"] >= after + 1000 for record in records)


def split(folder, text):
    """Cut a big input into parts of whole topics; each part keeps the header and both tables."""
    for old in folder.glob("input.part*.md"):
        old.unlink()
    if len(text) <= PART_LIMIT:
        return 1
    lines = text.splitlines(keepends=True)
    first = next(n for n, line in enumerate(lines) if line.startswith(TOPIC))
    head, topics = "".join(lines[:first]), []
    for line in lines[first:]:
        if line.startswith(TOPIC):
            topics.append("")
        topics[-1] += line
    count = -(-len(text) // PART_LIMIT)
    target = sum(map(len, topics)) / count
    parts, size = [[]], 0
    for topic in topics:
        if parts[-1] and size + len(topic) / 2 > target and len(parts) < count:
            parts.append([])
            size = 0
        parts[-1].append(topic)
        size += len(topic)
    for n, part in enumerate(parts, 1):
        note = f"Это часть {n} из {len(parts)}: ниже только часть тем дня. Таблицы выше — за весь день.\n\n"
        (folder / f"input.part{n}.md").write_text(head + note + "".join(part))
    return len(parts)


def prepare(day, rows):
    """Returns (parts, empty): how many inputs the day has, and whether it holds no work at all."""
    cfg = paths.config()
    repos, issue_re = cfg["repos"], paths.issue_pattern()
    start, end = day_bounds(day)
    lo, hi = iso_utc(start), iso_utc(end)
    out_dir = paths.cache_dir("day", day)
    state = paths.state_dir("day", day)
    state.mkdir(parents=True, exist_ok=True)
    skipped = []
    kept = []
    for row in rows:
        if not (row["started_at"] < hi and row["last_at"] >= lo):
            continue
        reason = service_session(row)
        if reason:
            skipped.append((reason, row))
        else:
            kept.append(row)

    with ThreadPoolExecutor(max_workers=6) as pool:
        exported = list(pool.map(export, kept))

    sessions = []
    for row, path in zip(kept, exported):
        records = load_records(path)
        first_user = next((r["text"] for r in records if r["role"] == "user"), "")
        if CHILD_FIRST.match(first_user):
            skipped.append(("запущена другим агентом", row))
            continue
        all_turns = build_turns(records)
        turns = [t for t in all_turns if local_day(t["ts"]) == day]
        if not turns:
            skipped.append(("нет сообщений за день", row))
            continue
        sessions.append(
            {
                "row": row,
                "turns": turns,
                "first_user": first_user,
                "only_user": not any(r["role"] == "assistant" for r in records),
                "started_before": local_day(all_turns[0]["ts"]) < day,
            }
        )

    groups = Groups()
    by_text = {}
    by_issue = {}
    for index, sess in enumerate(sessions):
        groups.find(index)
        lead = issue_re.search(sess["first_user"][:400]) or issue_re.search(sess["row"].get("label") or "")
        if lead:
            groups.union(index, by_issue.setdefault(lead.group(1), index))
        for turn in sess["turns"]:
            for rec in (turn["user"], turn["answer"]):
                if rec and len(rec["text"]) > 200:
                    groups.union(index, by_text.setdefault((rec["role"], rec["text"]), index))
    grouped = defaultdict(list)
    for index, sess in enumerate(sessions):
        grouped[groups.find(index)].append(sess)

    topics = []
    url_refs = set()
    bare_refs = set()
    issue_ids = set()
    for members in sorted(grouped.values(), key=lambda m: min(t["ts"] for s in m for t in s["turns"])):
        seen = set()
        turns = []
        for sess in members:
            for turn in sess["turns"]:
                key = (
                    turn["user"]["text"] if turn["user"] else "",
                    turn["answer"]["text"] if turn["answer"] else "",
                    tuple(d["text"] for d in turn["dialogs"]),
                )
                if key not in seen:
                    seen.add(key)
                    turns.append(turn)
        turns.sort(key=lambda t: t["ts"])
        repo_name = members[0]["row"].get("repo_project") or members[0]["row"].get("project") or "-"
        repo = repos.get(repo_name)
        text_all = "\n".join(turn_text(t) for t in turns)
        user_text = "\n".join(t["user"]["text"] for t in turns if t["user"])
        t_url = {(m.group(1), m.group(2)) for m in PR_URL.finditer(text_all)}
        t_bare = set()
        if repo:
            numbers = set(PR_NUM.findall(text_all)) | set(PR_WORD_NUM.findall(user_text))
            with_url = {number for _, number in t_url}
            t_bare = {(repo, number) for number in numbers if number not in with_url}
        t_issues = set(issue_re.findall(text_all))
        url_refs |= t_url
        bare_refs |= t_bare
        issue_ids |= t_issues
        topics.append({"members": members, "turns": turns, "repo_name": repo_name, "url": t_url, "bare": t_bare, "issues": t_issues})

    merged = my_merged_prs(start, end)
    for item in merged:
        found = PR_URL.search(item["url"])
        if found:
            url_refs.add((found.group(1), found.group(2)))
    done = my_issues("completedAt", start, end)
    canceled = my_issues("canceledAt", start, end)
    issue_ids |= {node["identifier"] for node in done + canceled}

    refs = sorted(url_refs | bare_refs)
    with ThreadPoolExecutor(max_workers=8) as pool:
        fetched = dict(zip(refs, pool.map(pr_fact, refs)))
    oldest = iso_utc(start - timedelta(days=BARE_PR_MAX_AGE_DAYS))
    prs = {}
    for ref, fact in fetched.items():
        if not fact:
            continue
        if ref in bare_refs and ref not in url_refs and (fact.get("createdAt") or "") < oldest:
            continue
        prs[ref] = fact
    for fact in prs.values():
        issue_ids |= set(issue_re.findall(fact["title"]))
    issues = issue_facts(issue_ids, cfg["linear_team"])

    def in_day(stamp):
        return bool(stamp) and lo <= stamp[:19] + "Z" < hi

    merged_urls = {item["url"] for item in merged}
    merged_today = [p for p in prs.values() if in_day(p.get("mergedAt")) and p["url"] in merged_urls]
    closed_today = [p for p in prs.values() if p["state"] == "CLOSED" and in_day(p.get("closedAt"))]
    per_repo = defaultdict(int)
    for p in merged_today:
        per_repo[p["repo"].split("/")[1]] += 1
    checked_at = datetime.now().strftime("%Y-%m-%d %H:%M")
    ready = (
        "**Посчитано.** Слито моих PR: "
        + (", ".join(f"{name} {n}" for name, n in sorted(per_repo.items())) or "0")
        + f". Моих задач Linear закрыто: {len(done)}, отменено вместе с дубликатами: {len(canceled)}."
        + (f" Закрыто без слияния PR, о которых шла речь в сессиях: {len(closed_today)}." if closed_today else "")
        + f" Сессий: {len(sessions)}. Проверено {checked_at}."
    )
    facts = {
        "day": day,
        "checked_at": checked_at,
        "ready_line": ready,
        "prs": list(prs.values()),
        "issues": issues,
        "issues_done_mine": [n["identifier"] for n in done],
        "issues_canceled_mine": [n["identifier"] for n in canceled],
        "sessions": len(sessions),
        "topics": len(topics),
    }
    (state / "facts.json").write_text(json.dumps(facts, ensure_ascii=False, indent=1))
    (state / "candidates.json").write_text(json.dumps(ledger.candidates(rows, day), indent=1))

    def stamp(value):
        return (value or "")[:16].replace("T", " ") or "-"

    lines = [
        f"# Входные данные журнала за {day}",
        f"Проверено в GitHub и Linear: {checked_at}. Время в таблицах — UTC.",
        "",
        "## ПОСЧИТАНО СКРИПТОМ",
        "СТРОКА ДЛЯ ВСТАВКИ ДОСЛОВНО:",
        ready,
        "",
        f"- мои задачи, закрытые за день: {', '.join(facts['issues_done_mine']) or 'нет'}",
        f"- мои задачи, отменённые за день (вместе с дубликатами): {', '.join(facts['issues_canceled_mine']) or 'нет'}",
        f"- мои PR, слитые за день: {', '.join(sorted(p['repo'].split('/')[1] + '#' + str(p['number']) for p in merged_today)) or 'нет'}",
        "",
        "## СОСТОЯНИЕ PR (GitHub)",
        "| PR | состояние | автор | создан | слит | закрыт | +/− строк | название |",
        "|---|---|---|---|---|---|---|---|",
    ]
    for p in sorted(prs.values(), key=lambda p: (p["repo"], p["number"])):
        closed = stamp(p.get("closedAt")) if p["state"] == "CLOSED" else "-"
        lines.append(
            f"| {p['repo']}#{p['number']} {p['url']} | {p['state']} | {p['author']} | {stamp(p.get('createdAt'))[:10]} | "
            f"{stamp(p.get('mergedAt'))} | {closed} | +{p['additions']}/−{p['deletions']} | {p['title']} |"
        )
    lines += [
        "",
        "## СОСТОЯНИЕ ЗАДАЧ (Linear)",
        "| задача | состояние | создана | закрыта или отменена | проект | метки | исполнитель я | название |",
        "|---|---|---|---|---|---|---|---|",
    ]
    for ident in sorted(issues):
        node = issues[ident]
        labels = ", ".join(label["name"] for label in (node.get("labels") or {}).get("nodes") or [])
        lines.append(
            f"| {ident} {node['url']} | {node['state']['name']} | {stamp(node.get('createdAt'))[:10]} | "
            f"{stamp(node.get('completedAt') or node.get('canceledAt'))} | {(node.get('project') or {}).get('name') or '-'} | "
            f"{labels or '-'} | {'да' if (node.get('assignee') or {}).get('isMe') else 'нет'} | {node['title']} |"
        )
    lines += [
        "",
        "# ТЕМЫ ДНЯ",
        "В каждой теме: сообщения пользователя, его ответы в диалогах с вариантами, и последний ответ агента на каждое сообщение.",
    ]

    blocks = []
    for topic in topics:
        members, turns = topic["members"], topic["turns"]
        shown = sorted(f"{r}#{n}" for r, n in (topic["url"] | topic["bare"]) if (r, n) in prs)
        label = members[0]["row"].get("label") or ""
        title = label.strip().splitlines()[0][:90] if label.strip() else "без названия"
        head = [
            f"\n\n## ТЕМА: {title}",
            (
                f"- проект: {topic['repo_name']}; машины: {sorted({s['row'].get('machine') for s in members})}; "
                f"клиент: {sorted({s['row'].get('source') for s in members})}"
            ),
            f"- время: {clock(turns[0]['ts'])}–{clock(max(turn_end(t) for t in turns))}; сессий: {len(members)}",
            f"- задачи в тексте: {', '.join(sorted(topic['issues'])) or 'нет'}",
            f"- PR в тексте (есть в таблице): {', '.join(shown) or 'нет'}",
        ]
        if any(s["started_before"] for s in members):
            head.append("- тема начата в предыдущие дни; ниже только сообщения этого дня")
        if all(s["only_user"] for s in members):
            head.append("- ВНИМАНИЕ: в memex нет ответов агента для этой сессии, есть только сообщения пользователя")
        body = []
        for turn in turns:
            if turn["user"]:
                body.append(f"\n[ПОЛЬЗОВАТЕЛЬ {clock(turn['user']['ts'])}] {cap(turn['user']['text'], USER_CAP)}")
            for dialog in turn["dialogs"]:
                for question, answer in dialog["pairs"]:
                    body.append(
                        f"[ОТВЕТ ПОЛЬЗОВАТЕЛЯ В ДИАЛОГЕ {clock(dialog['ts'])}] вопрос агента: «{cap(question, QUESTION_CAP)}» "
                        f"→ пользователь выбрал: «{answer.strip()}»"
                    )
            if turn["answer"]:
                body.append(f"[АГЕНТ {clock(turn['answer']['ts'])}] {cap(turn['answer']['text'], AGENT_CAP)}")
        blocks.append("\n".join(head) + "\n" + "\n".join(body))

    text = "\n".join(lines) + "".join(blocks) + "\n"
    (out_dir / "input.md").write_text(text)
    (out_dir / "skipped.md").write_text(
        "\n".join(f"{reason}\t{row.get('source')}\t{row.get('message_count')}\t{(row.get('label') or '')[:80]}" for reason, row in skipped)
        + "\n"
    )
    parts = split(out_dir, text)
    empty = not sessions and not merged and not done and not canceled
    print(day, "| темы:", len(topics), "| сессий:", len(sessions), "| знаков:", len(text), "| PR:", len(prs), "| задач:", len(issues))
    print("  ", ready)
    return parts, empty
