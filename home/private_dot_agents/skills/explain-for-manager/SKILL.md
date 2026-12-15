---
name: explain-for-manager
description: Explain a code change or tech-debt item to a product owner or manager, so they know why it mattered rather than what was done. Use when the user asks to explain something for non-engineers or stakeholders, asks in Russian ("объясни для менеджера", "как это продать продакту", "что это даёт бизнесу"). make-pr and explain-diff-html read this file as reference for the stakeholder block.
---

# Explain for a manager

Translate one technical change into language a product owner reads at sprint planning. The reader must come away knowing **why** it was worth doing, not what was done to the code.

## Arguments

| Argument | Meaning |
|---|---|
| none | The current branch against the default branch. |
| `<PR number or URL>`, `<sha>`, `<sha>..<sha>`, `uncommitted` | That change, resolved the same way explain-diff-html does. |
| a sentence | A problem or tech-debt item to pitch instead of a diff. |
| `--lang <code>` | Output language. Default is English: a manager's summary is English unless the user or the calling skill says otherwise; explain-diff-html writes in its page language, make-pr in English for the PR body. |

## Workflow

1. **Know the change.** For a diff: the commit messages, the diff, and enough surrounding code to say what a user or teammate could not do before. For a pitched problem: the code that hurts and who feels it. Done when you can name the person who notices the difference.
2. **Fill the four slots**, in this order. Each slot reads in one breath: one sentence where one carries it, a second when a number or a consequence needs its own. The reader test in step 3 is the only gate:
   - **Problem**: what was wrong or missing, seen from the person who felt it.
   - **Impact**: what it cost, in time, errors, blocked work, or numbers. This slot carries the "why"; when it is weak, the whole block fails. Numbers come from the PR discussion, the author's production queries, or the tests; when none exist, say who is affected and how often, in words.
   - **What was done**: the change as a capability. A refactor with no visible effect says so plainly: "nothing changes in daily use; this makes X possible next".
   - **What you will notice**: the visible result, or the honest "nothing yet, this is groundwork for X". State what is still not done when a reader could assume otherwise.
3. **Run the reader test**, twice. First as the product owner: if they could not answer "why do this" from the Impact slot alone, rewrite that slot before anything else. Then as an editor: read `~/.claude/shared/reporting-voice.md` and apply its rules, with the product's own vocabulary supplying the domain terms: `GLOSSARY.md`, or in a multi-context repo the `GLOSSARY.md` of the changed context as `GLOSSARY-MAP.md` lists it, when present.

## Output

The block, in this exact shape: a bold label line, then four bullets with bold slot names.

```markdown
**For non-engineers.**
- **Problem:** …
- **Impact:** …
- **What was done:** …
- **What you will notice:** …
```

In another language the label and the four slot names are translated once and kept identical across blocks; in Russian: **Для нетехнических читателей.** with Проблема, Влияние, Что сделано, Что вы заметите.

When a step of another skill reached this file (make-pr, explain-diff-html), the block is an intermediate product: write it straight into the file that skill is building, then take that skill's next step in the same turn. A block printed as the reply ends the turn and strands the caller. Only when the user invoked this skill directly is the block the whole reply.

Example of the register; your own change supplies the facts and the length:

> **For non-engineers.**
> - **Problem:** A client saw every connection in their workspace, including the operator's own tools, and the operator's "No access" choice changed nothing.
> - **Impact:** 117 of 178 live connections were set up by operators, so every client could read which tools their operator runs and no operator could keep one private.
> - **What was done:** Visibility is now a per-connection choice: shared by default, withheld with "Only you", or private from the start.
> - **What you will notice:** Withheld connections leave the client's list; existing ones stay visible until withheld.
