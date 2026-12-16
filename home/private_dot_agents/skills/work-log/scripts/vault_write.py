"""Put an assembled section into a vault note, between the work-log markers.

The note is created from a frame when it does not exist. Text outside the markers
is never changed, and a published note is never touched.
"""

import re

START = "<!-- work-log:start -->"
END = "<!-- work-log:end -->"
FOOTER = "--------\n> [[Daily Notes]]\n"
BODY = {
    "card/log/day": (
        "## План\n<!-- start-day: настроение, фокус дня -->\n\n## Дневник\n<!-- checkpoint: нарратив дня -->\n\n"
        "## Handoff\n<!-- end-day: открытые треды, контекст для завтра -->\n\n"
    ),
    "card/log/week": "date period\n\n- Работа\n- Финансы\n- Здоровье\n- Отношения\n- Счастье\n\n",
    "card/log/month": (
        "## Ревью\n### Счастье\n### Отношения\n### Здоровье\n### Финансы\n### Работа\n"
        "## Цели\n### Счастье\n### Отношения\n### Здоровье\n### Финансы\n### Работа\n\n"
    ),
}
BLOCK = re.compile(r"<!-- work-log:start[^\n]*?-->.*?<!-- work-log:end -->", re.DOTALL)


class Refused(Exception):
    """The note is one the work log must not change."""


def refusal(note):
    """Why the note must not be written, in Russian, or None when it may be."""
    if not note.exists():
        return None
    old = note.read_text()
    # The log's own text may name the property; only the user's part of the note decides.
    if "dg-publish" in BLOCK.sub("", old):
        return f"{note.name}: заметка опубликована (dg-publish), не трогаю"
    blocks = len(BLOCK.findall(old))
    if blocks > 1:
        return f"{note.name}: несколько разделов журнала, не трогаю"
    # A marker without its pair would make the next replace run from it across the user's text.
    if old.count("<!-- work-log:start") != blocks or old.count(END) != blocks:
        return f"{note.name}: маркер журнала без пары, не трогаю"
    return None


def write(section, note, title, tag):
    """Write `section` into `note` and return what was done, in Russian."""
    if "<!-- work-log:" in section:
        raise Refused(f"{note.name}: в тексте раздела есть маркер журнала, не пишу")
    why = refusal(note)
    if why:
        raise Refused(why)
    block = f"{START}\n{section.strip()}\n{END}"
    if not note.exists():
        lead = "\n" if tag.endswith("day") else ""
        note.parent.mkdir(parents=True, exist_ok=True)
        note.write_text(f"Up: [[Log MOC]]\ntags: #{tag}\n# {title}\n{lead}{BODY[tag]}{block}\n\n{FOOTER}")
        return "создана"
    old = note.read_text()
    if BLOCK.search(old):
        text, how = BLOCK.sub(lambda _: block, old), "раздел заменён"
    elif "\n--------\n" in old:
        head, tail = old.rsplit("\n--------\n", 1)
        text, how = head.rstrip("\n") + "\n\n" + block + "\n\n--------\n" + tail, "раздел добавлен перед подвалом"
    else:
        text, how = old.rstrip("\n") + "\n\n" + block + "\n", "раздел добавлен в конец"
    note.write_text(text)
    return how
