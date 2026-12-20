---
name: consilium-writing-for-agents
description: Review agent documents with two independent writing-for-agents reviewers, Claude Fable and OpenAI Astra, then reconcile their reports and apply what holds. Use when the user asks for a consilium, or for Fable and Astra together, on a skill, CLAUDE.md, AGENTS.md, or shared doc.
---

# Consilium: writing-for-agents

Two reviewers read the same documents against `writing-for-agents`, independently and read-only. You reconcile their reports and own every edit.

## Arguments

| Argument | Meaning |
|---|---|
| none | Agent documents changed in the working tree and on the branch against the default branch: `SKILL.md` files, `CLAUDE.md`, `AGENTS.md`, shared docs under `~/.claude/shared` or their chezmoi sources, and the files they point to. |
| paths | Exactly these files. |

## Reviewers

Give both reviewers the same read-only prompt and the current checkout, including uncommitted changes. Launch both before waiting for either. Use Claude Fable and OpenAI Astra at medium effort. Record a missing reviewer if the requested model or effort is unavailable. Reconcile only the reports received.

In T3 Code, follow **Child agents** in `~/.claude/shared/long-running-work.md`. Start a fresh review task for each reviewer and each re-check with shared isolation and the prompt below. Collect each final report through its task handle.

### Outside T3 Code

In an hc terminal, use **Writing reviewers** in `~/.claude/shared/hc-agent-contract.md`. Otherwise use the client's agent tool for each supported reviewer. If the client cannot launch Astra directly, use `env -u CLAUDECODE -u CLAUDE_CODE_ENTRYPOINT -u CLAUDE_CODE_SESSION_ID opencode run --model openai/gpt-6.3-astra#medium "<prompt>"` when OpenCode is available.

Collect the final answer from each successful run. Report a failed or incomplete run as an absent reviewer.

## Prompt

```text
Read only. Leave the checkout unchanged and send questions to the caller in your report.
Review these files as a reviewer of documents written for agents: <paths>, in <cwd>.
First read ~/.agents/skills/writing-for-agents/SKILL.md and SKILL-MECHANICS.md in the same folder, and judge strictly by those rules.
Report only actionable findings. For each: file and line, the rule it breaks (pointer wording, information hierarchy, co-location, completion criterion clarity or demand, negation, duplication, cache, leading word, sprawl), why it matters here, and the concrete rewrite.
Say "no findings" for a file that is clean. Return the report only; the caller owns every edit.
```

Add context a reader of only the files would miss: what the change is for, and which other documents it must agree with.

## Reconcile

1. **Merge** the reports into one table keyed by file and line, with a column for which reviewer raised each finding. Done when every finding from either report has a row; findings on one file and line share a row.
2. **Judge** each row against the rule text and the file. Accept it when the rule text supports it, whoever raised it; otherwise reject it with the reason in one sentence. Done when every row is marked accepted or rejected.
3. **Edit** the files for every accepted row. Mark a row applied once the resulting text carries its rewrite. Done when every row is applied or rejected.
4. **Report** to the user: the table with its verdicts, the absent reviewer if any, and the files you changed.
