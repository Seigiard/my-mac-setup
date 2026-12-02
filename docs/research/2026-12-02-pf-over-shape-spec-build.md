# Research: replace the pf- skills with a layer over platform's shape/spec/build

Date: 2026-12-02. Kind: change. Read-only run; nothing but this file was written.

Task (user's words, translated): platform now has shape/spec/build, a development of the skills the pf- skills
were written on. Maybe replace pf- with a wrapper over shape/spec/build plus a few personal improvements.

Grades: **read** (opened the file), **ran** (command output), **inferred**.

## Verdicts on the task's claims

| Claim | Verdict | Evidence |
|---|---|---|
| platform has shape/spec/build | confirmed (read) | `~/Projects/platform/.claude/skills/{shape,spec,build}/SKILL.md` at `65b075e3eb` (main, 2026-12-02); also `ship-this` |
| they are a development of the skills pf- was written on | plausible, not proven (inferred) | Same stages, same terms (contracts diff, missing priors, demo, hand-back). pf- dates from 2026-08-07 (`edd91c20`, divine/inscribe); platform's shared skills from 2026-11-19 (`75634bafea`), /shape from 2026-11-22 (`2c485b562d`). No file names the common ancestor. |
| pf- can become a wrapper over them | confirmed, with limits (read) | Each platform skill declares seams for "a person's own layer": `<!-- step:id -->` blocks and `<!-- var:name -->` spans. See below. |

## How it works today

### pf cycle (this repo)

- Skills: `home/private_dot_agents/skills/pf-{research,spec,build,issue}/` (48 / 93 / 149 / 79 lines) plus
  references (158 lines), `home/private_dot_claude/shared/pf-cycle.md` (89), `pf-cycle-narratives.md` (39),
  `pf-cycle-pages/*.html` (4 templates). (ran: `wc -l`)
- State lives in `~/.claude/artifacts/<topic or issue id>/`; steps hand off through `/clear`. (read: pf-cycle.md:38-44)
- pf-research: frame, parallel gather lanes, "before" screenshots, a published HTML narrative in the user's language. (read)
- pf-spec: real contract deltas in an open, green epic PR; spec narrative; opencode `high+` review; iterate. (read)
- pf-build: orchestrator; slices sub-tasks, runs each through the `tdd` chain with children, child PRs into the epic
  branch, watcher + 30-minute heartbeat, `code-review` on the epic branch, demo; never merges. (read)
- pf-issue: audit of a tracker issue; hands off to /pf-spec or /pf-build. No platform analogue. (read)

### platform cycle

- `/shape` (78 lines): chat only; `S/shape.md` (Why ≤5 lines, What ≤10), `S/decisions.md`; research in background agents. (read)
- `/spec` (85 + `writer.md` 111 + `template/`): a background spec writer keeps `S/index.html`; draft code on
  `spec-draft/<session id>`; generated contracts diff; story and kit mockups; no PR at this stage. (read)
- `/build` (155): one session implements, merges `origin/main`, generates the contracts diff against the spec,
  opens the PR, publishes the build artifact (`bun run demo:publish`), clears CI and reviews, records timings. Never merges. (read)
- `/ship-this`: all of /build, then merge and watch production. (read)
- `S` is `.scratch/<CLAUDE_CODE_SESSION_ID>/spec/` in the repo; another session names the folder in its argument. (read: shape/SKILL.md:26, spec/SKILL.md:28)
- All four carry `disable-model-invocation: true`: only the person can start them; an agent cannot call them through the Skill tool. (read: front matter)

### The layer seams (read: `scripts/agent-skills.test.ts:11-17`, the skills)

| File | Replaceable steps | Vars |
|---|---|---|
| shape | `publish`, `render` | `person`, `advisortell` |
| spec | `publish`, `ask`, `hand-back` | `person`, `template`, `writerfile`, `handback`, `synccheck`, `advisor*` |
| spec/writer.md | `priors` | `person`, `template`, `handback`, `synccheck`, `advisor`, `chrome` |
| build | `mode`, `publish`, `hand-back` | `person`, `specfolder`, `shapefile`, `resultfolder`, `template`, `writerfile` |
| ship-this | `mode`, `client-write`, `hand-back` | `buildfile` |

- The marker grammar is a tested contract: `scripts/agent-skills.test.ts` (527 lines) fails when a marker is unknown or unclosed. (read)
- The composer that applies a personal layer is not in the platform repo. PR #7826 says "A personal layer composed
  over these texts builds all four commands", so one exists on its author's machine. (ran: `rg` for the markers
  outside the four skills finds no composer; read: PR body)
- "1. Implement" and "6. Clear the checks" in /build are not step blocks. A layer cannot replace them by the declared grammar. (read: build/SKILL.md:54, 114)

## Measurements (ran, 2026-12-02)

- Churn: 12 commits touched shape/spec/build between 2026-11-19 and 2026-11-30. `git log -- .claude/skills/{shape,spec,build}`
- pf use since 2026-10-01, by artifact files in `~/.claude/artifacts/*/`: `issue.html` 11, `demo.html` 7,
  `research.html` 2, `spec.html` 1, `tasks/` 1. `find ... -newermt 2026-10-01`
- Timing records: of the user's 58 platform PRs created since 2026-11-01, 17 carry an `agent-timings` record, 41 do not.
  Of the last 300 merged PRs since 2026-11-20, 75 carry one: 61 by the skills' author, 14 by the user. `gh pr list ... | jq`
  (300 is the query limit, so the team total is a lower bound.)
- So the user already runs the platform commands on about a third of their PRs.

## What a wrapper named pf-* would lose (timings)

- `scripts/agent-timings.ts:74-81,178,193`: a command's line is a typed `/shape|/spec|/build|/ship|/ship-this`, or the agent's
  call of a skill with one of those names. (read)
- A session started with `/pf-build` has no such line. Its turns belong to no command. (inferred from the regexp; not run)
- The CI/CD dashboard reads these records. (read: build/SKILL.md:133)

## What pf- has that the platform cycle lacks

| pf feature | Fits a declared seam? |
|---|---|
| Pages and chat in the user's language | chat: yes (global CLAUDE.md already covers it). Spec page: no seam for its language. |
| Publish through `agent-reports` instead of a local server | yes: `step:publish` of shape/spec |
| One question per turn as a decision brief | yes: `step:ask` |
| Hand-back for a zero-context reader | yes: `step:hand-back` |
| Missing-prior analysis | already upstream: `writer.md` `step:priors` |
| Implementation by `tdd` chain children, locked tests | no: "1. Implement" is not a step |
| `code-review` (revmux) before the PR is handed back | no seam; an added step after step 2 |
| opencode `high+` review of the spec | no seam; an added step before hand-back |
| Frame, budgeted subagent briefs, environment preflight | no seam; shared text a layer can point to |
| Topic-named state that survives `/clear` | partly: vars `specfolder`, `shapefile`; the session-id path is also in fixed text |
| Issue audit (`pf-issue`) | no analogue; stays a skill of its own |
| Heartbeat and finish-mode budget | no seam; the global CLAUDE.md budget rule already binds |

## What removing pf-research / pf-spec / pf-build touches (ran: `rg 'pf-'`)

- Skills and symlink adapters: `home/private_dot_agents/skills/pf-*`, `home/private_dot_claude/skills/symlink_pf-*.tmpl`
- `home/private_dot_config/agent-skills/repository-owned:18-21`
- `home/private_dot_claude/CLAUDE.md:41` (list of chains), `shared/decision-brief.md:3`, `shared/README.md:12-13`, `shared/render-kit.md:3`
- `tests/test_render_kit.py:114` (lists the four page templates)
- `docs/herdr-worktrees.md:207`
- `pf-issue` reads `pf-cycle.md`, `pf-cycle-narratives.md`, `pf-cycle-pages/issue.html` and hands off to `/pf-spec`, `/pf-build`: these parts stay or are retargeted.
- Deployed files stay on disk after apply; the PR body names the `rm` commands (repo rule).
- Cycles in flight in `~/.claude/artifacts/` cannot resume with the old commands.

## Options

### 1. Leave it
- Does: pf-* stays; platform commands are typed by hand where wanted.
- Leaves unsolved: two cycles for one repo; pf-* drifts from a base that changed 12 times in 12 days.
- Could break: nothing.
- Size: zero.

### 2. Wrapper skills pf-shape / pf-spec / pf-build (the task's proposal)
- Does: each wrapper reads the platform skill at run time and applies personal replacements at the seams.
- Leaves unsolved: the timing record does not count a `/pf-*` session (inferred); features without a seam need added text.
- Could break: the dashboard loses those PRs; a wrapper breaks when a step id changes upstream.
- Size: 3 short skills + 3 adapters, minus about 500 lines; about 12 files; one PR.

### 3. A layer document, no wrapper commands
- Does: the user types `/shape`, `/spec`, `/build`, `/ship-this`. A conditional pointer in the global CLAUDE.md
  loads `~/.claude/shared/<layer>.md`, which names each seam and its replacement, and the added steps. pf-research,
  pf-spec, pf-build are deleted; pf-issue stays and hands off to `/spec` or `/build`.
- Leaves unsolved: a seam replacement is prose the agent must follow; nothing composes or tests it.
- Could break: the same step-id drift as option 2; the old artifact directories.
- Size: one layer file (about 40 lines) + the same deletions; one PR.

### 4. A composer that generates same-name personal skills
- Does: a script merges layer and upstream text into personal `shape`/`spec`/`build`; this is the mechanism PR #7826 describes.
- Leaves unsolved: precedence of a personal skill over a project skill of the same name (inferred: personal wins; not run).
  Personal skills named `build`/`spec` then appear in every repository.
- Could break: stale generated text after each upstream change; a "last good copy" fallback is needed.
- Size: a script, tests, a refresh step; the largest.

## Not answered

- Which improvements the user means by "a few for me". Source checked: the task text; it does not name them.
  The table above lists the candidates.
- Whether a `/pf-*` session really yields no timing record: read from the regexp, not run. Settled by
  `bun scripts/agent-timings.ts` on a PR built by such a session (dry, if the script has a print mode).
- Personal-over-project skill precedence in Claude Code: settled by placing a same-name skill and listing skills.
- Whether the skills' author would add step markers around "1. Implement" for the `tdd` chain: a question to a person.
