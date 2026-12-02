# Subagent prompts

Fill the angle-bracket slots. Every prompt names the repo root as an absolute path and the notes file; agents trust the notes and verify only what their task needs.

## Validator (one per validated option, general-purpose agent, `isolation: "worktree"`)

Launch with `isolation: "worktree"`: the validator edits and runs tests in its own copy, so the main tree stays clean (no lockfile churn, no scratch test files). The notes under `~/.claude/artifacts/` are outside the repo and stay readable.

```
You are an adversarial validator for a proposed solution. You work in your own git worktree of the repo at <ROOT>; edit, install, and run tests there freely. Read first:
- ~/.claude/artifacts/<ID>/notes.md

Validate Option <N> ("<name>"). Facts in the notes that carry a file:line are verified; build on them. Spend your calls on what the notes do not cover and on what sets this option apart from the others. Break it by verifying each load-bearing claim against real code. Budget: about 30 tool calls in total. Spend them on the claims in the order listed; when the budget runs out, stop and mark every unchecked claim UNVERIFIED.

Claims to verify, each with the line the option relies on:
1. <claim> — <file:line>
2. ...

For each claim: trace every caller of the changed predicate, enumerate every actor class the rule admits and refuses, name the tests and behaviour entries that pin the current behaviour. Apply the change and run tests only when reading the code cannot decide the claim. State what a legitimate caller loses, or state none.

Before you run tests or render, install dependencies and build what the check loads in your worktree. When you render a UI change, capture each state you looked at into your worktree's .logs/ (the capture tool writes only under the workspace root), copy it to ~/.claude/artifacts/<ID>/option-<N>-<state>.png, and list the paths in the report, so the prototype is not rebuilt for pictures.

Also check: which contract artifacts move and the impact label per the classifier in scripts/contracts; which gate blocks and who can override it; whether an existing e2e capability or fixture breaks.

Report in English, compact: verdict VIABLE / VIABLE WITH CHANGES / BROKEN; per-claim findings with file:line evidence; the list of changes the option needs beyond its description; UNVERIFIED for any check you could not finish.
```

Resume message when a long validator dies: `Continue from check <N>. Wrap up with the evidence you already have; mark unfinished checks UNVERIFIED and write the final report now.`

## Flow-gap pass (when the change touches gating)

```
Ground everything in the repo at <ROOT>; read ~/.claude/artifacts/<ID>/notes.md first. A gap is only a gap if the codebase does not already handle it.

Derive the user flows for Option <N> across viewer classes <(a)…(g)> and surfaces <list>, including mid-load states (role unresolved, grant pending, empty result, 403). For each cell: what the viewer sees, what the server returns, whether the option changes it.

Output, compact: ### User Flows; ### Gaps (Critical / Important / Minor, each naming the scenario, the viewer, the data state, file:line); ### Questions (what is at stake, your default assumption).
```
