---
name: pf-issue
description: >-
  Research a `platform` tracker issue against the product contracts and the code, validate the recommended option with a subagent, and hand off to /pf-spec or /pf-build. The `research` skill with three additions for `platform`. Use when the user says "pf-issue <issue>", asks to study an issue relative to code and contracts, or asks in Russian ("изучи <issue> относительно кода и контрактов", "исследуй <issue>, посмотри код и контракты").
argument-hint: "<issue URL or ID> [questions]"
---

# /pf-issue — research a platform issue

A layer over the `research` skill. Read `~/.agents/skills/research/SKILL.md` and run its four steps on the issue. This file adds three things to those steps; where the two differ, this file decides.

The notes file of the run is `~/.claude/artifacts/<ISSUE-ID>/notes.md`. A validator and the next command of the cycle read it, so it is written in English and every fact in it carries its `file:line`.

## Platform — in steps 1 and 3 of research

Authority runs contracts → code → issue. `references/platform.md` caches where the contracts live, the tracker commands, and how to reach primary evidence.

- **Anchor.** `git fetch origin`, then record in the notes the commit you analyse and whether it is behind `origin/main`.
- **Siblings.** Search the tracker for issues that share the screenshot, the surface, or the bet, so the notes say which layer this issue owns. When a sibling has notes in `~/.claude/artifacts/<SIBLING-ID>/`, take its facts for the shared surface and re-check only the files changed since its recorded commit.
- **Contracts, both halves.** For every contract the surface touches, read the prose overview, the built artifact, and the source that feeds the artifact. Quote the governing line and say which half it came from. Read the contract's process rules too ("Making Changes", gates, override policy): a contract can forbid a PR shape, as well as a behaviour.
- **Pins.** Name each test, behaviour entry, or e2e capability that pins the current behaviour.
- **Primary evidence.** When the issue calls a fact "not verified", verify it on the dev stack: rows in the dev database, a live request, the screen viewed as the affected role. Run `~/.claude/shared/pf-cycle.md` → Environment preflight first.

**Scope.** The dig covers the issue's claims and the rule that governs them. A neighbouring finding (another surface, an adjacent defect, a related smell) widens the dig only when it changes the answer: it refutes the answer, it shows the answer leaves the same defect in place under the same rule, or it is a surface the answer itself alters. Say in the notes which finding widened the dig. Every other finding gets one line under `## Nearby` in the notes, and the dig moves on.

Two findings get a sentence of their own in the reply's Problem: the contract intends the behaviour the issue calls a bug, so the fix is a contract change its owner confirms; or the contract prose contradicts the artifact or the code, so the stale prose is in scope.

## Eight lines per option — in step 3 of research

In the notes, each option carries research's four lines and four more. Its first line also names the precedent in the repository it copies, and whether the boundary it moves is enforcement or presentation.

5. Who loses a capability: the actor classes the rule admits and refuses, enumerated.
6. Which pinned test or behaviour entry breaks.
7. Which contract artifacts move, the impact label, and the classifier line that decides it.
8. Which gate blocks the merge, and who can override it.

A number comes from evidence in the repository or is marked unknown. An option the comparison rejects is a finished result: record the line that rules it out.

The reply keeps research's four lines per option. One of lines 5 to 8 enters the reply only where it separates the options.

Done when every option in the notes has its eight lines.

## Validate the recommendation — between steps 3 and 4 of research

One validator checks the recommended option before the reply is written. It works in its own copy of the repository (`isolation: "worktree"`), so research stays read-only for the main tree.

Launch it with the validator prompt in `references/prompts.md`, briefed as `~/.claude/shared/pf-cycle.md` → Dispatching subagents says. The prompt lists the option's load-bearing claims with `file:line` and asks for one verdict: VIABLE, VIABLE WITH CHANGES, or BROKEN. When the change touches gating, add the flow-gap prompt from the same file.

- BROKEN: promote the next option and validate it instead.
- A second validator, for the runner-up, runs only when you cannot choose between the two without its verdict.
- Re-check against source the findings that change a verdict, at the `file:line` the validator cites. Take the rest as reported.
- Each claim the validator did not reach comes back UNVERIFIED: check it yourself, or carry it into the reply's "Not verified".

The reply's Recommendation states the verdict and each change the option needs beyond its description.

Done when the recommended option carries a verdict, every verdict-changing finding is checked at its cited line, and the notes list every required change.

## Hand off — the Next step of research's reply

The notes file ends with a `## Recommendation` section: the chosen option, its eight lines, the validator's verdict, the required changes. The next command reads that section after `/clear`.

- The chosen option changes a contract: `/pf-spec <ISSUE-ID>`. The contract owner's confirmation happens in that step.
- The fix stays inside the contracts: `/pf-build <ISSUE-ID>`; for a small, self-contained fix, ask it for a direct build.
- Follow-ups stay in the notes as ticket-ready text until the user asks to file them.

Put the one decision left to the user through the harness question tool, as a decision brief (`~/.claude/shared/decision-brief.md`).
