# Issue 842: a note in a table cell becomes a pill, and nothing makes the agent look at the page

Research of 2026-12-23 for <https://github.com/Seigiard/my-mac-setup/issues/842>. Read-only: no code, commit, or tracker change. Paths are relative to the repository root; `K` is `home/private_dot_claude/shared`.

Kind: mixed. Defect: the pill rule styles `<small>` in a table cell. Change: documentation rules, a gallery example, a look-before-publish step.

Grades: **read** (seen in a file), **ran** (a command and its output), **inferred**.

## Findings

| # | Fact | Source | Grade |
|---|---|---|---|
| F1 | One rule turns `ins`, `del`, `mark`, `small` inside `article > header` or `td` into a pill: `display: inline-block`, border, `text-transform: uppercase`, `white-space: nowrap`. | `K/render-kit/head.html:84` | read |
| F2 | Outside those contexts `small` is muted text only. | `K/render-kit/head.html:75,79` | read |
| F3 | The rule entered with the Pico removal. | `git log -S'td) :is(ins, del, mark, small)'` → `01228c53`, 2026-10-09, #421 | ran |
| F4 | The vocabulary row for labels gives one-word examples and no length limit, and no plain-text verdict form. | `K/render-kit.md:49` | read |
| F5 | The `table` row says only "a wide table scrolls inside itself". Cells keep whole words (`overflow-wrap: normal`) and the table is `display: block; overflow-x: auto`. | `K/render-kit.md:50`, `K/render-kit/head.html:108-110` | read |
| F6 | `render-kit.md` "Publishing" is two sentences and names no check. The `agent-reports` publish steps are: write folder, run `publish-report`, hand over the link. Neither names a render, a snapshot, or a look. | `K/render-kit.md:21-23`, `home/private_dot_agents/skills/agent-reports/SKILL.md:18-24` | read |
| F7 | The gallery has no label inside a `td`. Its three tables hold plain text; its labels sit in `article > header` and in headings. | `grep '<table\|<td\|<small\|<ins' K/render-kit/gallery.html` | ran |
| F8 | No other shipped page or template puts a label in a `td`. | `grep -rnE '<td…<(small\|ins\|del\|mark)' home` → no match | ran |
| F9 | `tests/test_render_kit.py` covers `assemble.py` (images, shipped pages assemble, build id, repeated headings). It has no CSS or layout assertion. | `grep '^class' tests/test_render_kit.py` | read |
| F10 | `assemble.py` already prints a warning for a draft defect (a repeated heading without `id`). | `K/render-kit.md:17` | read |
| F11 | The published occurrence, opened at a 1440 px viewport: the summary table has 41 rows (40 + head), 6 columns, `clientWidth` 833, `scrollWidth` 1900. It holds 68 labels in cells; 35 are `small`. Every label has more than two words; the longest has 22. The widest `small` pill is 1185 px, the widest verdict pill 575 px. | `get-r2-report r2://agent-reports/reports/prd-4397-mcp-migration/20261223T165805Z-93f28fc2/`, then `playwright-cli eval` | ran |
| F12 | The same page has another 6-column table with 8 labels of at most two words. It fits: `scrollWidth` 833 = `clientWidth` 833. | same run | ran |
| F13 | Tables of 9 and 11 columns on that page overflow (1013, 1142, 1154 against 833) with no labels in them. | same run | ran |
| F14 | Style overrides injected into the occurrence, summary table `scrollWidth` against 833: no change 1900; `small` in a cell as plain wrapping small print 1290; that plus `white-space: normal` on verdict pills 875; that plus verdicts as plain coloured text 846. | `playwright-cli eval` with injected `<style>` | ran |
| F15 | `playwright-cli` is on `PATH` on this laptop. It refuses `file:` URLs; the page was served from `127.0.0.1`. | `command -v playwright-cli`; error text "Access to \"file:\" protocol is blocked" | ran |
| F16 | Whether the agents VM and other clients have a browser tool is not known. | not checked | — |
| F17 | How many published reports carry a label in a table cell is not known. The bucket was not listed; the issue reports one occurrence. | not checked | — |

Column arithmetic (inferred from F1, `head.html:42`): the text column is at most 66rem − 14.5rem − 3.25rem − 2rem ≈ 46 rem; F11 measures 833 px at 1440 px.

## Verdict on each claim of the issue

| Claim | Verdict | Basis |
|---|---|---|
| The pill rule turns every `<small>` in a table cell into an uppercase, non-wrapping pill. | True | F1 |
| `render-kit.md` states no label length limit and no plain-text verdict form. | True | F4 |
| The `table` row permits any width. | True | F5 |
| No look-before-publish step exists in `render-kit.md` or `agent-reports`. | True | F6 |
| The summary table had 40 rows and 6 columns; both `ins` and `small` rendered as uppercase non-wrapping pills. | True | F11 |
| "Four columns of prose fit, six do not." | Not supported as a column limit | F12: six columns with short labels fit. F11, F14: the overflow comes from the non-wrapping pills. F13: plain tables start to overflow somewhere between 6 and 9 columns, by content. |
| Done-when 1: with `small` out of the pill rule, the occurrence markup renders the sentence as wrapping small print. | True, but it does not make the table readable | F14: the table still scrolls to 1290 px, because the five-word verdict pills keep `nowrap`. |

## Options

**A. Floor: two style changes.** Drop `small` from the `td` half of the pill rule, and let a label in a `td` wrap.
- Does: the occurrence table goes from 1900 px to 875 px in an 833 px column (F14).
- Leaves: a 42 px scroll; long uppercase multi-line pills; no rule that stops the next author; no look step.
- Could break: a page that relies on `<small>` in a cell as a neutral pill. None found in the repository (F8); published reports not checked (F17).
- Size: one line of CSS, in `head.html`.

**B. The issue as written.** A, without the wrap, plus the documentation rules (label length, column limit), the gallery example, and the look-before-publish step.
- Does: closes all three done-when lines.
- Leaves: verdict pills still `nowrap`, so a long verdict still overflows (1290 px, F14) when the author ignores the length rule. The column limit of four is not what the measurement shows (F12).
- Could break: same as A; a column limit of four forbids tables that fit.
- Size: `head.html`, `render-kit.md`, `gallery.html`, and `render-kit.md` or `agent-reports/SKILL.md`. About four files, prose mostly.

**C. A, plus rules, plus a mechanical warning.** A; the label length rule; a width rule stated by result ("a table that scrolls at desktop width is a finding: split it or shorten cells") in place of a column count; the gallery example; a look step as prose in `render-kit.md` "Publishing"; and `assemble.py` warns on a label in a cell longer than two or three words.
- Does: all of B's intent. The warning catches the occurrence without a browser: 68 of 68 labels (F11). It works on every machine (F16 does not matter for it).
- Leaves: layout failures the warning cannot see (a wide plain table, F13) depend on the prose look step, which nothing enforces.
- Could break: the warning fires on a deliberate long label; it is a warning, not a stop.
- Size: B plus about ten lines in `assemble.py` and one test in `tests/test_render_kit.py`.

**D. Leave it.**
- Does: nothing.
- Leaves: the next report with notes in a verdict column repeats the occurrence.
- Could break: nothing.
- Size: zero.

## Revision after the user's review: option C is withdrawn, option E replaces it

The user rejected every numeric limit (words, characters, columns) and the `assemble.py` warning. The reason: a limit treats the symptom. The cause is that the kit gives one markup two jobs. `ins`, `del`, `mark` are the only way to colour text, and in a cell the same tags are a label. An agent that wants to colour a sentence gets a label that holds a sentence. Additional fact: label text in the working table is 10 to 13 characters, in the broken table 20 to 126 (ran, regex count over the fetched page); it is recorded as evidence, not as a threshold.

**E. Separate colour from label, and describe good and bad to the author.**
- Does: in a `td`, `ins`, `del`, `mark`, `small` are coloured text that wraps, with no pill; the pill stays in the `article` header, where a label is the only content beside the title. This is the form F14 measured at 846 px against 833. `render-kit.md` says what a label is (the name of a state, the word a status column would hold), that an explanation is uncoloured text beside it, and that colour marks only what differs from the norm. `gallery.html` shows a verdict column with a note under the verdict, and one bad example beside the good one. The look step is prose in "Publishing".
- Leaves: a 13 px scroll on the occurrence as written; an author who still colours whole sentences gets coloured wrapping text, which is ugly but readable. Nothing enforces the prose.
- Could break: a page that wants a pill in a cell loses it. None in the repository (F8); published reports not checked (F17).
- Size: `head.html` (one rule split), `render-kit.md` (two vocabulary rows and the publishing paragraph), `gallery.html`. No code in `assemble.py`, no test.

Proportion for E: in proportion. The heavy part is the prose that defines a label, and the problem is that definition's absence.

## Decision of the user: option E is withdrawn too, option F is chosen

The user rejected E: it turns the label into free colour, which the kit never offered. Further facts found on the way to the decision:

| # | Fact | Source | Grade |
|---|---|---|---|
| F18 | Before `01228c53` (#421) the verdict label was its own element, `<span class="chip good\|bad\|new">`, bare `chip` neutral, and a step's status was `<small class="new">` in `h2`–`h4`. `ins`, `del`, `mark` kept their HTML meaning, styled by Pico. | `git show 01228c53 -- K/render-kit.md`; `git grep chip 01228c53~1 -- K/render-kit` | ran |
| F19 | #421 removed Pico and every class but `language-x` and `mermaid`. It gave the chip's job and its pill styling to `ins`, `del`, `mark`, `small`. Its check was the gallery in Chromium; the gallery has no label in a cell (F7). | commit message and PR body of #421 | read |
| F20 | The same tags now carry three meanings: HTML (inserted, deleted, highlighted), the kit's stylesheet comment (good, bad, new, neutral), the gallery example (corroborates, contradicts, new capability). | `K/render-kit/head.html:78`, `K/render-kit.md:49`, HTML | read |
| F21 | In the occurrence the `ins` and `mark` cells hold category names that repeat ("перенесено в MCP, без ухудшения" in 14 cells); the sentences sit in `small`. | regex count over the fetched page | ran |

**F. The chip is its own element again; the four tags return to their HTML meaning; no Pico.** The user's words: «верни чипу отдельный элемент, а тегам родное значение, но без Pico».
- Does: an author gets a pill only where the markup asks for one. `small` in a cell is small print, which closes done-when 1. `ins`, `del`, `mark` wrap as text of any length.
- Leaves: a chip that holds a long category name still does not wrap; the documentation describes what a chip is, and no check enforces it. The look step stays prose.
- Could break: a draft or a published page that uses the four tags as labels loses the pill on its next assembly. Shipped templates are converted with the change; published pages carry their kit inside and stay as they are.
- Size: `head.html`, `render-kit.md`, `gallery.html`, the `explain-diff-html` skill and template.

Rejected by the user and not part of F: a word, character, or column limit, and a warning in `assemble.py`.

## Proportion (option C, withdrawn)

- Heavy part: the look-before-publish step. It is the only element that needs a browser on every machine and that no check can enforce.
- Cut: the look step as one prose sentence, plus the static warning in `assemble.py`. The cut removes the reported failure completely (F11, F14) and leaves out wide plain tables (F13).
- Floor: option A.
- Result: in proportion. As prose plus a warning, the heavy part costs a paragraph and ten lines, and the problem statement names it.

## Unanswered

- F16: is a browser tool present on the agents VM? Settled by `command -v playwright-cli` there. It decides whether the look step can say "take a snapshot" or must say "when a browser tool is present".
- F17: how many published reports use a label in a cell? Settled by a listing of the report bucket and a grep of each `index.html`. It decides how much the `small` change can alter existing pages; reports expire after 28 days.
