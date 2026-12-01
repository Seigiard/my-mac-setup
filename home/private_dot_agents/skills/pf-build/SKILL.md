---
name: pf-build
description: Implement an approved contract spec in real code by running each sub-task through the tdd chain, then prove it live with a demo. Third step of the /pf-research → /pf-spec → /pf-build cycle. Use when the user says "pf-build <epic-or-topic>" or wants an approved contract spec implemented.
argument-hint: "<epic-or-topic>"
---

# /pf-build — implement the contract spec and prove it live

Implement the open **epic PR**'s contract deltas in real code — slice the work into local sub-task files, run each sub-task through the `tdd` chain, then validate each sub-task through `tdd` step 5 and the contract-delta check, then push, open, triage, and merge its PR **into the epic branch** (never to main). `code-review` runs once, on the epic branch. The orchestrator pushes and opens each sub-task PR after chain validation. The build ends with a **demo**: a walkthrough of the new functionality in the real product, validated live, with a discrepancy report against the contract spec — and one big PR the user reviews and merges as the cycle's single merge to main. Third step of the `/pf-research` → `/pf-spec` → `/pf-build` cycle (shared mechanics: read `~/.claude/shared/pf-cycle.md` first; for screenshots and narrative pages also `~/.claude/shared/pf-cycle-narratives.md`). You are the orchestrator and the only human-facing party; task management stays in the artifact directory's `tasks/` files (pf-cycle → Linear is opt-in — mirror to Linear sub-issues only when the user explicitly asks).

Invoked as `/pf-build <epic-or-topic>` (the artifact directory's id: a topic slug, or a Linear identifier like PRD-1234 when an epic exists). If none is given, use the one from the current conversation. When `/pf-issue` handed off here, the audit's `issue.html` (`#recommendation`) in that directory is the input.

**Fresh context.** When this conversation already ran `/pf-research` or `/pf-spec`, say in one line that the artifact directory and the epic PR carry everything and `/clear` then `/pf-build <id>` runs leaner; then continue unless the user clears. This step spends the most tokens of the cycle, so it gains most from a clean start.

## Two ways to build

**Epic-PR-based (the default, everything below).** The full cycle: an open epic PR is the target, children merge into its branch, local task files track the sub-tasks, and the child-CI caveat, watcher, and heartbeat all apply. Every section after this one assumes this mode.

**Direct build (no epic PR)** — when the user asks to skip the spec step, or the change is small and self-contained enough that the ceremony is pure overhead. Follow `references/direct-build.md` instead of the sections below.

**No epic PR yet, epic-PR-based mode? Spec first, in this same run.** `/pf-build` can be invoked directly on an approved research narrative, or on a change the user simply described. Begin by doing `/pf-spec`'s job (read `~/.claude/skills/pf-spec/SKILL.md` and follow it): author the contract deltas, open the epic PR with base `main`, and keep it open — no Linear epic unless the user explicitly asked for one. Then continue with Step 0 below. Two adjustments when spec'ing inside a build run:

- **The user is away, so the spec's iterate-until-confirmed loop does not apply.** Author it, verify the gates are green, and record every judgement call you made in your status report as an assumption the user should check at final review — instead of blocking on their confirmation.
- **Scale the spec to the change.** A change with genuine contract surface (new entities, commands, pages, agent tools) gets the full treatment. A change with almost none — dev tooling, scripts, docs, a single behavior tweak — gets a correspondingly small spec; if it turns out there is *no* contract delta at all, say so plainly in the report and carry on with a plain feature branch as the base the children merge into. Everything downstream (children merge into that branch, one final user merge to main) is unchanged either way. Never invent contract surface to satisfy the ceremony.

**Prerequisite — epic PR open.** Once the spec exists (from `/pf-spec` earlier or from you just now), the epic PR must exist and be open with base `main`. Ideally its CI is green; if it's red, **fix it in parallel — a red epic PR does not block the build.** Slicing and dispatching sub-tasks proceed concurrently with the fix: a red epic PR is almost always an isolated gate miss (a stale allowlist, an unbuilt artifact) that children don't inherit into their implementation, and serializing the whole build behind it idles the first wave for nothing. Run the fix as its own ticket through the `tdd` chain in the epic branch's worktree, with run directory `~/.claude/artifacts/<id>/runs/epic-fix-<n>/`, and let its CI run alongside the first wave. The one thing a red big PR genuinely gates is **merging children** (step 5) — don't compound a red base — but even that is "fix immediately, in parallel," never "halt dispatch and review." If it's `DIRTY` against main, update the branch (merge `origin/main` into it, rebuild committed contract artifacts — never trust a text-merged generated JSON) before slicing. Its branch is `<epic-branch>` everywhere below. **Never merge the epic PR itself** — that final merge to main is the user's, after the demo.

**Prerequisite — opencode ready.** `opencode --version` runs and `opencode models` lists the `openai/` provider (auth check: `opencode auth list`). When no chain child can start (see `tdd` → Dispatch), stop and report; never write the work yourself.

## Autonomy

Run the whole loop autonomously — the user is away and will not answer mid-run. Never ask, never pause, never wait for input. Slicing, dispatching, validating, routing fixes to chain children, merging into the epic branch, and closing tasks are all yours. When something would normally prompt a question, make the most reasonable call and record the assumption in your status report. Genuinely-user decisions (scope changes, contract-spec changes, an approach contradicting the epic's goal, human-only override labels, the final merge to main) get **flagged and routed around** while independent work can advance; when none can, the blocked phase in Each pass takes over. The global time budget ends a pass, not the build: a pass that overruns finishes narrow, and the next heartbeat resumes.

## Step 0 — Slice the work into sub-tasks

Derive the implementation work from the contract spec: the epic PR's diff plus the spec narrative's **deferred deltas** section (`~/.claude/artifacts/<id>/spec.html`, or the older cycle's file pf-cycle → Artifact storage names). **Author each sub-task as a local markdown file in `~/.claude/artifacts/<id>/tasks/<TASK-ID>.md`** — the files are the tracker, canonical for both content and status. Task ids are `<id>-1`, `<id>-2`, … (when a Linear epic exists and the user asked for Linear tracking, use the real PRD ids instead). Each file's first line is `Status: Ready | In progress | In review | Blocked | Done`, updated as the build proceeds. Task bodies are copied verbatim into each chain's `ticket.md` and quoted in PRs — write them for a zero-context reader and follow pf-cycle → Naming on public surfaces.

**No Linear issues.** Only when the user explicitly asks for Linear tracking, mirror the task files as sub-issues under the epic via GraphQL (`linear issue create/update --assignee` silently no-ops — set `assigneeId`/`parentId` via `issueCreate`/`issueUpdate`, raw `linear auth token` in the `Authorization` header, no `Bearer`; re-fetch to verify; renderer caveat in pf-cycle → Linear is opt-in) — the local files stay canonical either way.

Each sub-task carries:

- **Goal** — one sentence: what becomes true.
- **Contract deltas** — which pieces of the contract spec this issue fulfills (link the stories/declarations), plus any deferred deltas it must itself produce: the artifact file and the precise entries/fields/values expected in its diff.
- **Validation criteria** — numbered; each pairs an outcome that is plainly true or false with the named, committed, re-runnable check that decides it (test file, benchmark assertion, gate expectation, artifact diff). No vibes — a reader runs the checks and says "achieved" or "not yet". Each criterion names its source: the contract delta it fulfills, or an occurrence the research narrative records (`tdd` → Before the chain). A criterion whose only source is a brief written during the build is a construction and stays out of the task.
- **Deploy note** — required when the issue carries a migration or a flag: the big PR's merge is deploying, so state the rollout shape (expand-contract vs accepted transient errors, flag default). Also required when the spec narrative's Rollout section has a row this sub-task owns: copy the row's detection, stop, and after-deploy check.
- **Out of scope** — one line.
- **Dependencies** — which sibling(s) it builds on, if any.
- **Overlaps** — which siblings touch the same files or shared surfaces (whole-repo generated artifacts, `all-commands`, the same service) even with no logical dependency — unmarked overlap is how sibling PRs grind each other down in rebase conflicts.

Slicing rules:

- **The contract spec decides outcomes; sub-tasks leave only implementation judgement.** Every decision about what the product becomes lives in the spec or the task text, never in the implementer's discretion. Audit each sub-task: "where could the implementer choose between two different observable outcomes?" — decide it there. A decision that genuinely can't be made yet is a flag for the user, not a buried ambiguity.
- **Every sub-task must be independently implementable by a cold chain child.** Full context in the file — file paths, commands, API surfaces, known gotchas, links to the epic PR and relevant stories. Chain children cannot see this conversation and cannot ask questions. Don't restate what repo `CLAUDE.md`/`AGENTS.md` already documents.
- **Slice vertical.** Each sub-task delivers a user-visible increment end-to-end (data + API + UI for a subset of functionality), never backend-now-UI-later. Standalone non-vertical tasks only for: deliberate no-UI contract/SDK work, cleanup/migration/tooling, or a genuinely shared foundation — and prefer folding a foundation into the first slice that uses it. A UI-visible sub-task's validation includes a user-facing check (play-function/VRT assertion or screenshot), not just backend tests.
- **Fewest reviewable PRs.** Plan the minimum PR count where each stays one coherent concern.

## Role boundaries

- **Every public surface you write — PR titles and bodies, GitHub review comments, commit messages, Linear text — follows pf-cycle → Naming on public surfaces**: name the product change, don't narrate the cycle. All of it is English (pf-cycle → Language).
- **Children write every test and every line of code, except a `direct` fix under `code-review` step 4.** The orchestrator slices, decides, validates, rebases, pushes, opens PRs, triages, and merges into the epic branch. Findings follow Findings routing.
- **The contract spec is binding.** Implementation PRs must conform to it. A sub-task that carries deferred deltas must produce exactly those artifact diffs — verify against the task file. An *unexpected* contract delta (an unplanned Breaking/Notable label, an artifact change no task called for) is a finding: either the PR is wrong (fix it) or the spec missed something (flag for the user). Breaking overrides are human-only — flag, continue with everything else.
- Don't invent scope: only this run's sub-tasks, nothing else, however green it looks.

## CI reality of building into a branch

`pr.yml` fires only on PRs whose base is `main`. Consequences you build the whole loop around:

- **Child PRs (base = `<epic-branch>`) get ZERO CI.** Their `CLEAN` status is *unverified*, not green. The merge gate for every child is `tdd` step 5, the contract-delta check, and Greptile triage: package typechecks, the tests its validation criteria name, and contract artifact diffs matching the issue.
- **The big PR is the real gate — for merges, not for dispatch.** Every merge into the epic branch re-triggers the epic PR's own CI. After **every** child merge, watch that run to a terminal state; a red big PR blocks further *merges* (don't stack merges on a red base) — diagnose and fix it as its own ticket through the `tdd` chain in the epic branch's worktree, in parallel with continued dispatch and review of other children. A red big PR never halts slicing, dispatching, or reviewing. Impact labels recompute there too — check them against the contract spec's expectations.
- A red **non-required** workflow on the big PR (e.g. VRT "Capture stories") never blocks — note it and move on; "runner lost communication" or a run with no failed step is an infra flake → `gh run rerun --failed`.

## Running a sub-task through the chain

1. Create the worktree and branch — the base is **always** the epic branch (or `oc/<DEP-ID>` to stack on an unmerged dependency — rare; prefer waiting for the merge and dispatching off the fresh tip):
   ```bash
   git -C <main-checkout> worktree add .claude/worktrees/oc-<TASK-ID> -b oc/<TASK-ID> origin/<epic-branch>
   ```
   `git worktree add` runs no setup hook, so prepare the checkout with `~/.local/bin/herdr-worktree-setup-run <worktree-path>` and wait for exit 0 before dispatching. When it logs `no configuration`, seed what the repo's `AGENTS.md` asks for instead. On a non-zero exit the sub-task is blocked before dispatch: handle it as a stopped chain under step 4, with the runner's error as the blocker.
2. Call the Skill tool with `tdd` in that worktree, as the sub-task's orchestrator, with caller run directory `~/.claude/artifacts/<id>/runs/<TASK-ID>/` and the ticket built per `references/chain-ticket.md`.
3. Children commit only on `oc/<TASK-ID>` inside that worktree and never push. Models and tiers come from `tdd`'s Dispatch and starting tiers.
4. When the chain stops, set the task file's Status to `Blocked`; its dependents wait; independent tasks continue; report the blocker in the next status report at once, without pausing the loop.

### Push and PR after validation

Only after `tdd` step 5 passes for the sub-task and the contract-delta check below, the orchestrator pushes `oc/<TASK-ID>` and runs `gh pr create --base <epic-branch> --head oc/<TASK-ID>`, following `references/chain-ticket.md` → PR. A PR is never opened earlier, so no PR carries a lock commit without its code.

## Scheduling: waves onto a moving tip

Children merge into the epic branch as they're accepted, so the branch tip advances throughout the build:

- **Dispatch in small waves off the current tip.** A child dispatched before its overlap-partner merged will need a rebase onto the new tip — sub-tasks the plan marks as overlapping (same files, same service, shared generated artifacts) go in one wave-slot serially, never racing. **Artifact-touching sub-tasks land serially, one per quiet window.**
- **A dependent sub-task waits for its dependency to merge** into the epic branch, then dispatches off the tip — stacking on `oc/<DEP-ID>` is the fallback when waiting would idle the whole build, and its base must be a PR you've already reviewed.
- **Rebasing children onto the advanced tip is yours** — `git rebase --onto origin/<epic-branch> <old-base-tip> oc/<TASK-ID>`, `git push --force-with-lease`, rebuild any committed contract artifacts. When a rebase becomes archaeology (conflicts piling), don't grind: **re-run the sub-task's chain fresh against the current tip, with every review decision written into its task file** — routinely cheaper than surgical rebasing.
- **Keep the epic branch current with main between waves.** Being behind main is mergeable (only real conflicts, `DIRTY`, block), but don't let drift compound: when main moves significantly or the big PR goes `DIRTY`, merge `origin/main` into the epic branch between waves (no open children mid-flight), rebuild artifacts, wait for the big PR's CI.

## Dispatch throttle

There is no local usage meter for opencode. Throttle by policy instead:

- **Cap at most 2 chain children running at once across all sub-tasks**; the cap counts running children, not sub-tasks or chains. A chain between phases, or in validation, holds no slot. Small steady waves beat a fan-out.
- If a child log shows provider throttling (HTTP 429, quota or rate-limit errors), hold new dispatches, report it as a blocker, and resume only after a one-child probe succeeds.
- Each `step_finish` JSONL event carries a `tokens` object — sum them from the children's JSONL logs in their run directories when the user asks what a build run consumed.

## Findings routing

Every finding on a sub-task — the orchestrator's own contract-delta check or a Greptile P1/P2 on a child PR — gets a verdict as in `code-review` step 4 (`test`, `code`, `direct`, `decision`, `defer`, `reject`). A `direct` fix is the orchestrator's own commit, verified as `code-review` step 4 says; a `defer` goes into the PR body's "Watch out for" section. Only `test` and `code` verdicts enter `tdd` → Entering mid-chain in that sub-task's run directory. A behavior gap goes to a fresh test writer, then re-lock, then a fresh implementer; a code-only finding goes to a fresh implementer; use one child per role per round. A `decision` is flagged for the user under Autonomy while independent work continues. A `reject` is answered (for Greptile: body block + inline comment with the reason) without a code change. The orchestrator writes no fix except a `direct` one, and resumes a child only for a handoff gap, as `tdd` → Dispatch describes. After the fix passes `tdd` step 5 again, the orchestrator pushes and answers Greptile (body block + inline comments per repo `CLAUDE.md` → AI PR Review). Greptile P1/P2 on the big PR route the same way, as a ticket on the epic branch.

**All rebases are yours.** The orchestrator runs clean rebases itself and then confirms each locked path still matches its `lock_sha` content and the test command is green. On a conflict, `git rebase --abort` and start a fresh medium-tier child to redo the rebase and resolve, then the same lock and green checks (as `implement-spec` steps 7–8 does for merges); or re-run the sub-task's chain fresh against the current tip.

## Watch + heartbeat

Wake and stuck checks follow the launch mode `tdd` → Dispatch chose. In headless mode, the background process exit wakes you, and a JSONL log under the run directory unchanged for ≥ 20 min while the process lives marks a stuck child. In headless mode, a child confirmed stuck is stopped and counted as a failed attempt in that chain (`tdd` → Responding to a failure). A bash watcher on PR-state changes also wakes you. A 30-minute loop catches what both miss.
In hc mode, the core's `<hc>` note and the child's `hc send` wake you. Progress is `hc get <address>` status: `working` is live, `idle` or `done` is settled, and `blocked` needs the parent. A child with status `working` and an unchanged `hc read` screen for ≥ 20 min is stuck; run `hc read <address>`, send a nudge with `hc send <address> '<nudge>'`, then report it to the person. Never kill a working child; run `hc kill <address>` only for `idle`, `exited`, or `done`, then run `hc rm <address>`.

1. **First pass:** run one full pass (below) immediately.
2. **Arm the watcher** over the full child-id set from Sync — every not-yet-Done child, never a subset. No helper script exists — run an inline poller as a background Bash task: every ~60s snapshot each child PR and the big PR (`gh pr view <N> --json state,commits,statusCheckRollup,reviews,body`), hash the combined output, and exit when the hash changes (new/closed PRs, commits, checks, reviews, PR-body edits — how Greptile reports). Bound it: exit after 6h of quiet; on repeated `gh` API failures, check `gh auth status` before re-arming.
3. **On wake:** run a pass, then re-derive the child list from the `tasks/` directory and re-arm the watcher from that fresh set — after the pass, never from memory.
4. **Heartbeat — mandatory:** arm `/loop 30m /pf-build <epic-or-topic>` in the first pass; verify it exists on every pass and re-arm if missing; never cancel it while the build is open. On a loop-invoked pass, run the stuck-detection checklist instead of full work: watcher alive? in headless mode, child JSONL logs under `~/.claude/artifacts/<id>/runs/` progressing? every believed-in-flight sub-task has a live chain child or a recorded run directory? armed id set matches a fresh `tasks/` read? throttling errors in child logs? big PR CI green? Then one light pass. Healthy and quiet → stay silent, keep the loop.
   In hc mode, `hc ls` shows each believed-in-flight child live.

## Each pass

1. **Sync.** Re-read the **complete** child list from `~/.claude/artifacts/<id>/tasks/` — the single source of truth, never a remembered list. Enumerate every task file in every status and account for the total count. Non-active children (a task file marked Canceled/Duplicate in its Status line) count as resolved, explicitly. For each active child, find its PR: `gh pr list --search "<TASK-ID>"` (branches are `oc/<TASK-ID>`). A task marked `In progress` whose chain has finished and passed step 5 is ready for Step 3, not a second chain. (When mirroring to Linear on explicit request, also reconcile issue states there — `linear issue view <ID> --json`, read `state.name`, never `grep -i state`; the local files remain canonical.)

2. **Dispatch.** Apply the throttle policy (Dispatch throttle) → this pass's concurrency cap. Then for each `Ready` child with no PR and no running chain, apply the wave rules (Scheduling): non-overlapping ready issues dispatch off the current epic-branch tip; a child whose dependency or overlap-partner hasn't merged yet is blocked — report it as blocked-on-`<DEP-ID>`. Set its task file's Status to `In progress` when its chain starts. A task marked `In progress` whose chain has finished and passed step 5 goes to Step 3, never to a second chain. Start chains under the cap.

3. **Validate and open the PR.** Per sub-task, run only `tdd` step 5 (no per-sub-task review), plus the contract-delta check: artifact diffs match the task file and no unplanned contract change exists. An unplanned change is a finding through Findings routing or a flag for the user under the contract-spec-is-binding rule. Then push and open the PR as described in Push and PR after validation, and set the task file's Status to `In review`.

4. **Triage findings.** Re-check open threads against new commits — confirm fixes in the diff, never from a reply. If Greptile reviewed the child PR, triage every P1/P2 through Findings routing: fix or answer after the fix passes `tdd` step 5 again (body block + inline comments per repo `CLAUDE.md` → AI PR Review). The big PR gets fresh Greptile passes as merges land — triage there continuously too.

5. **Merge into the epic branch.** When a child PR passes its merge gate (`tdd` step 5 passed, contract deltas verified, Greptile P1/P2 triaged): `gh pr merge <N> --squash` (its base is the epic branch, so this never touches main). Then **watch the big PR's CI run to a terminal state** — that run is the real gate; red blocks further merges until fixed. Never `--delete-branch` while any sibling still stacks on the branch; never enable GitHub auto-merge; **never merge the epic PR**.

6. **Close out.** Right after each child merge: flip the task file's Status to Done (as you go, never batched; mirror to Linear only when tracking there on explicit request), remove its worktree (`git -C <main-checkout> worktree remove .claude/worktrees/oc-<TASK-ID>`, `--force` if needed), and rebase any in-flight children onto the new tip (Scheduling) so they stay current.

7. **Report.** Post a short status only when something changed — dispatch, new PR, review, fix, merge, or a new blocker/assumption/throttle event. A no-change pass stays silent.

When at least one task is `Blocked` and no active task can advance — every task is Done, Canceled, Duplicate, `Blocked` (chain stopped, or a flagged decision holds its merge), or waiting directly or transitively on a `Blocked` task — and no chain child is running, stop the loop's autonomous work and report what has merged. Each task blocked on a **Decision** goes to the user one per turn as a decision brief; read `~/.claude/shared/decision-brief.md` before drafting it. A task whose chain ended blocked at its budget is listed as remaining work. Resume the passes after the user decides. Set a task to `Blocked` when a `decision` finding holds its merge. The epic-branch review and the demo wait until no task is `Blocked`.

## Epic-branch review

When every child is merged and the big PR is green, call the Skill tool with `code-review` once on the epic branch. Its step 1 picks the review route; defer route selection to it. Its fixes follow its step 4, chain children or a `direct` commit for a mechanical minor, and commit on the epic branch. A review that finishes blocked puts its remaining critical or major among the final report's flagged items. Wait for the big PR's CI to go green again; then run the demo.

## The demo — proof it works live

When every child is merged, the big PR is green, and epic-branch review finished, prove the change in the real product, publish the demo, and refresh the big PR: `references/demo.md`. Every PR whose base is `main` gets one, no exceptions and no waiting to be asked.

## End condition

Against a **fresh** read of the `tasks/` directory, never a remembered list: every child terminal (Done, or Canceled/Duplicate), no open child PR, no chain child running, big PR green, epic-branch review finished, demo published, big PR title and body refreshed to describe the full shipped change (see "The demo"). Then: remove leftover `oc/*` worktrees, kill the watcher, cancel the loop, and present the final report to the user — the big PR link, the demo link, the discrepancy summary. The final report carries shipped facts only; items flagged for the user's judgement follow it, one per turn, each as a decision brief; read `~/.claude/shared/decision-brief.md` before drafting them. **The user reviews and performs the final merge to main** (or explicitly asks you to after their review). When a Linear epic exists, it goes Done when the big PR merges — not before.
