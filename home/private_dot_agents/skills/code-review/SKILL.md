---
name: code-review
description: Default code review and pre-PR review. Choose the review route, fix confirmed findings through fresh tdd chain children or a direct commit, and repeat after fixes. Use when asked to review code, a diff, a branch, or a PR.
argument-hint: "[scope | PR URL/number | base:<ref>] [plan:<path>] [--profile <name>] [mode:agent]"
---

# Code review loop

Settle the routes in step 1 before loading the `revmux` skill; a pull request is fetched there
first, from that skill's `references/pr.md` alone, and step 1 resolves its scope. On the revmux
route, use the `revmux` skill for scope resolution of any other subject and for the first round;
use the preparation and collection procedure in step 2 for follow-up rounds and report summaries.
This skill owns the apply and repeat policy below; it replaces revmux's interactive fix choice
and its stock `references/loop.md` policy. It also owns the lifetime of a fetched PR's worktree
(step 1).

When already acting as a reviewer inside revmux or another report-only review job, follow
that job's supplied rubric and return findings directly.

## 1. Establish the review scope

For a pull request, fetch it first: run steps 1-2 of revmux's `references/pr.md`, reading that
file alone. Done when the worktree or scratch clone exists and `merge_base` and `head_sha` are
recorded. That worktree is the checkout this step records and every route reads; `merge_base` is
the fixed base of every round.

Resolve the user's scope through the applicable review route. Record the checkout, fixed base
commit, paths, explicit exclusions, and initial working-tree state. Include the in-scope committed,
staged, unstaged, and untracked work. List untracked files for reviewers to read because
git diff omits them. Every later round covers this same cumulative scope plus its fixes,
against the same base; the base is not reset to the commit at which the loop started.

Reuse the caller's run directory when one is supplied. Otherwise create
`~/.claude/artifacts/review-<task-id>/` in the first round. Create the directory only.
Use this directory for every round's report and verdict files, and for the tdd chain when
delegation starts.

Resolve an explicit `base:<ref>` to a full commit SHA once and use it for every round.
Treat `plan:<path>` as goal context, not a path filter on the reviewed changes.

Preserve existing user edits. Apply only to the local checkout being reviewed. A fetched
PR in a temporary worktree is report-only unless the user explicitly authorizes editing
that branch. `mode:agent` also requests one report-only round, with no apply loop.

The caller owns the lifetime of the worktree and temp branch, or scratch clone, fetched by
following `references/pr.md` in step 1. Keep them until the loop ends: every route the last round
launched has a terminal result, and each report a route wrote is read. Then remove them with the
commands of revmux's `references/pr.md` step 5, on every exit path: finish, blocked, a failed
route, report-only, and `mode:agent`. This replaces that step's timing, which removes the
worktree as soon as revmux returns.

Name the project's gates: lint, types, tests, and CI jobs. Ask what part of the diff no gate
verifies. When nothing is left, take the no-review route.

Decide the review routes once per round from `git diff --name-status -M100% -C100% <base>` plus
untracked files; for a fetched PR, run it in the PR's worktree with `merge_base` as `<base>`:

- If every entry is `R100` or `C100` and each path keeps its meaning to the tools that read it
  (including chezmoi prefixes, suffixes, significant parent directories, and skill names), skip
  review. The final report, and the PR when there is one, state why. A rename that changes such
  meaning takes the revmux route. Both ends of that rename are code paths, whatever they hold.
- The **prose paths** are changed paths that hold agent-facing text: skills and their reference
  files, `AGENTS.md`, `CLAUDE.md`, agent rules and shared instruction docs. Every other changed
  path is a **code path**, including scripts, templates, configs and tests. A `.tmpl` file counts
  as a template.
- Prose paths go to the prose route; code paths go to the revmux route. A route runs only when it
  has paths. See [Mixed rounds](#mixed-rounds) when both routes have paths.

When code paths exist, read `revmux config` and record the resolved default profile. Judge the
starting profile against the code paths alone. Use that default, with `--profile` omitted, unless
the user names another or the gap is small and nameable. For a small gap, take the narrowest
profile whose `description`
covers it; the length of its `roster` is its cost. When the gap is broad or unclear, keep the
default. Go wider than the default only when the user names the profile. State the profile and
the reason before launch. A user-selected profile stays in effect across rounds unless the user
authorizes a change.

## 2. Run one review round

On every return to this step, first decide the routes again from the current diff, by the rule in
step 1. A fix can add a path of the other kind, and that path needs its route.

Choose the profile before preparing each revmux round. Use the selection from step 1 for the
first round; apply the confirming-round rule below on every return to this step.

### Confirming rounds

A confirming revmux round runs on `final` unless the user pinned a profile. This replaces
revmux's Step 7 profile-selection question. A prose route repeats the prose review. See
[Mixed rounds](#mixed-rounds) when both routes have paths.
A partial or failed review is re-run with its missing coverage first. Announce the selected
profile when revmux runs, then launch. Carry unresolved findings and decisions forward: a finding
the `final` roster did not look for is still open, and the report states what the round covered.

### Prepare and collect the round

Prepare each route that has paths:

- On the no-review route, end the loop and state the reason: the gates that cover the diff,
  or that the changes are verbatim moves, copies, or pure renames.
- On the prose route, dispatch one fresh prose child as described below.
- On the revmux route, prepare round 1 with the `revmux` skill. For a fetched PR, that skill
  enters `references/pr.md` with steps 1-2 done and reuses the worktree, `merge_base`, and
  `head_sha` from step 1. Prepare every later round yourself by running

  ```
  <this skill's directory>/scripts/revmux-round.sh next --task <id> --base <fixed base sha> \
    --profile <selected profile> --out-dir <run-dir> --exclude "<exclusion>" \
    --context-file <evidence file> --note "<what changed since the previous round>" --wait
  ```

  Add `--workdir <worktree>` for a fetched PR. When the follow-up targets only part of the cumulative
  change, add one repeatable `--only <pathspec>` per part to review. Collect the round's report,
  progress log, and terminal status from `<run-dir>/<run>.json`, `.log`, and `.exit`.

  Values that do not live in Git, such as checksums or version strings, go in a `--candidate` file:
  format and limits in [`revmux-round.md`](revmux-round.md).

Reuse the task ID and create a new round each time. Carry the original goal and every exclusion
recorded so far forward; on the revmux route that is one `--exclude` per exclusion. Let revmux
inject prior findings and describe the current scope rather than copying old reports into it.
Later rounds reuse the same run directory and its lock and Verdicts.
Reviewers are report-only: they inspect the checkout without editing it or running tests;
step 4 routes the fixes and verification stays with the caller.

Include available verification results in the round context, naming their commands and the
state they cover; on the revmux route, write them to the `--context-file` under the same file
name in every round, so it replaces the carried copy. Mark checks without current evidence as
unknown. When the scope came through the `tdd` chain, include its report's **Risks** section as
the reviewers' reproduction list: on the revmux route in the `--context-file`, on the prose route
in the child's prompt. Each line names a doubt the chain could not settle, with the command that
reproduces it.

On the revmux route, wait for a terminal result under the host's long-running-work rules and
read the `.exit` code and the coverage fields by [`revmux-round.md`](revmux-round.md): a tool
failure or incomplete coverage is reported as such, never as convergence.

On the prose route, the fresh child must produce a parseable report with the required keys;
an absent or malformed report is incomplete coverage, so report the failure and stop.

Run `<this skill's directory>/scripts/revmux-round.sh summary <report.json>` and read its output
instead of the full report. Its last line is the severity count. The projection includes source
coverage, findings, open questions, and the
`pre_existing`/`immaterial` counts. Open one finding's full entry, for example
`jq '.findings[] | select(.id == "<id>")' <report.json>`, only when the projection cannot settle
that finding's verdict. In report-only mode, return here. For `mode:agent`, return the report
JSON without wrapping it in a CE report or adding prose. When both routes ran, return the revmux
report JSON with the prose report's `findings`, `open_questions`, `pre_existing` and `immaterial`
entries appended to the revmux arrays of the same names; leave every other revmux key unchanged.

For a prose route, dispatch one fresh child per round using only the tier and launch mode from
the `tdd` skill's Dispatch section, on tier high. Give it its own prompt: pointers to
`prose-review.md`, the checkout, base SHA, changed paths, the source decisions named by the
caller, the original goal, explicit exclusions, paths of earlier prose-review reports, and
`<run-dir>/prose-review-<round>.json`; give it no `Role` or commit instruction.
Use the narrowest posture that can still write the report outside the checkout. Its report uses
the same keys, so the same projection applies. The follow-up profile policy does not apply to
prose rounds; the repeat and stop rules do.

### Mixed rounds

When both routes have paths, run them in the same round, including the first; their report-only
reviewers may run at the same time. The revmux route reviews code paths, and the prose child
reviews prose paths. Each reads the other route's paths as context and reports a defect there
only when it breaks its own paths. For example, revmux may report a manifest entry that names a
skill the prose does not define. In round 1, keep the resolved base and range in the revmux
handoff and append `-- <code paths>` to its diff and shortstat commands. On a fetched PR, the
round-1 scale is `git diff --shortstat <merge_base>...<head_sha> -- <code paths>`, run in the
worktree; it replaces the PR's GitHub totals, which count prose paths. Pass prose paths as
revmux context, identifying them as the files the prose route reviews. Prose paths are not user
exclusions. In the prose prompt, list only prose paths as changed paths and name code paths as
context. On a fetched PR, both routes read the same worktree; a revmux return leaves it in place
while the prose child runs (step 1).

In later rounds, `revmux-round.sh` reads only the committed range, so pass one `--only <pathspec>`
per code path that `git diff --name-only <base>..HEAD` lists. Name every other code path in
`--note` with the command that shows its change: `git diff <base> -- <path>`, or the file itself
when it is untracked. When that range lists no code path, pass no `--only` and say in `--note`
that the committed range holds only prose paths, which are context.

The round's findings are the union of both reports. Summarize each report with the same
projection, and put every verdict in one `review-<round>.md`. The round's `test` and `code`
findings from both routes form one `tdd` batch. The round is complete only when both routes
return complete reports; failure of either route means incomplete coverage. Collect the terminal
result of every launched route before stopping on it. Share the existing
two-fix-round budget across both routes: a round is a fix round when findings from either route
produce fix commits. The confirming round runs every route that has paths after the re-split
in step 2, under Confirming rounds. Judge closeout on the union of the confirming round's
findings. The final report names the coverage of each route that ran.

## 3. Check browser behavior and styles

For changes to markup, styles, or browser logic, use `modern-web-guidance` to check the
affected feature against the project's browser targets. Report a missing fallback
with the affected browser and the behavior that breaks. A newer API alone is
no reason to request a rewrite. If guidance is unavailable, state the gap and continue.

### Styles

Skip this subsection when the scope adds or changes no styling. Styling means CSS, Tailwind
classes, StyleX, CSS-in-JS, and inline styles, in any file type. Revmux reviewers do not
carry the `good-css` rules, so the parent checks the changed styling itself.

Load the `good-css` skill and read the reference files it names for the declarations in
the diff. Judge every added or changed styling line against the matching entry and the
conditions in its rules. Tag the results `good-css` and treat them like revmux findings
in step 4: a clear, local replacement is a fix; a taste call, or a technique the project's
browsers lack per the entry's `Support:` line, is a decision to report.

When `good-css` is not installed, report that in the final report and continue; the
styling then counts as unchecked.

## 4. Fix and verify

### Recheck prior rejections

After reviewers finish independently, compare each finding with earlier `reject` verdicts
in this loop's review files. Match the trigger, failure mechanism and consequence across
wording and line changes. Reuse a rejection only if its evidence still holds on the current
checkout and no new evidence challenges it. Cite the round and reason, then skip the fix.
If the relevant code, assumptions or evidence changed, or the reason is missing, verify
the finding afresh. A deferred defect remains open.

### Grade

Grade each remaining finding before writing its verdict. The reviewer's severity is a proposal; the
grade is the caller's. A finding is **reachable** when it names a path the ticket owns, the
ticket being the issue or request the caller named, `plan:<path>` included: an acceptance
criterion, a flow the ticket's description names, an input an occurrence shows this project's users produce, or,
for agent-facing text, a run an agent following the text takes. A criterion establishes
reachability through the occurrence `ticket.md` records as its evidence (`tdd`, Before the
chain); a scenario, limit, or guard that no occurrence names is polish, however plausible it
reads. A finding whose input the reviewer built is a **construction**: polish, unless the
ticket or the review context names an occurrence of that input, or an incident in which its class
failed. A **Risks** line from the `tdd` chain is a doubt to reproduce, not an occurrence. When the ticket
relaxes a guard, filter, or validator, an input the base blocked and the head allows is the
ticket's intended direction, and a defect only through an occurrence. A
reachable finding is graded by the risk below. Every other finding is **polish** and is
graded `minor`. A **behavior gap** on a reachable path keeps that path's grade; a finding
that asks only for a test, with the code correct, is `minor` and is deferred: a test enters the
chain through a criterion with an occurrence.

For each reachable defect, record who is affected, what they lose and how they recover.
Estimate exposure from observed inputs, incident counts or how often the affected flow runs.
Mark frequency unknown when evidence is missing. Grade the impact in light of that exposure
and explain any change to the proposed severity. Rare or unknown frequency alone never
justifies lowering a security or data-loss finding.

A **fix round** is a round whose verdicts produced fix commits, `direct` included; the budget is two per
review loop. Each fix round is followed by one confirming round (step 2). The loop is in
**closeout** once a confirming round graded nothing above `minor`, or once the second fix round
has been confirmed. In closeout, apply no fix, `direct` included: defer every remaining `minor`, and report a
reachable critical or major as remaining work; the loop then finishes blocked (step 5).

### Simplify before a second fix

On a confirming round, compare verified reachable defects with earlier fixes in this loop.
Trigger when the same defect returns or a mechanism changed by a fix causes another
defect. Losing a request first on reopen and then on retry counts. Sharing a file
alone does not. Skip polish, test-only requests and deferred minors in closeout.

Before routing fixes or asking for a decision, start one fresh read-only simplifier for
all such mechanisms that have not yet had one in this loop. Give it only the original
user goal and constraints, the concrete failures before and after each fix, and the
current cumulative diff for the affected paths. Start without conversation history.
Use this brief even when revmux already ran its `simplify` lens:

> Group failures by the mechanism that causes them. Can we remove the mechanism or relax
> the requirement that creates it? Name the behavior and users each option would lose.
> Give the simplest design that still meets the original goal. Flag any constraint it
> would change. If no simpler alternative works, explain why. Return at most ten lines
> per group. Write no code and make no edits.

Wait for the child to finish before routing. For each mechanism, record its advice or
the reason it is missing, your recommendation and why in the round’s review file.
Reuse the analysis on later rounds. For a returning defect,
diagnose the failed remedy before retrying within the rules below. Repeated attempts
without progress stay blocked for a decision. For a new defect from the same mechanism,
route no fix. Assess narrowing the ticket and redesigning the mechanism against the goal.
Give the user a decision brief (`~/.claude/shared/decision-brief.md`). Compare each viable
remedy with leaving the defect open, even when only one remedy works. Name the occurrences
each choice preserves or loses and explain why any discarded remedy fails the goal.
Advice never changes the agreed scope or extends the fix budget.

### Check the cost of the fix

Before routing an eligible fix that adds state, an abstraction, a recovery path or changes
several interacting components, apply `~/.claude/shared/proportion.md` to the impact above.
Reuse any simplifier analysis. Record the smallest remedy and what it leaves exposed.
Choose it when it meets the agreed criteria and covers the verified failures. If cutting
complexity would sacrifice required behavior, explain what the extra complexity protects.
Route a trade-off that needs the user's choice as `decision` before implementation.

### Verdicts

Write one verdict per finding and open question in `<run-dir>/review-<round>.md`:
`test`, `code`, `direct`, `decision`, `defer` or `reject`. Include the reason and, for each
graded finding, its grade and reachability evidence. A fix round appends its diff size
and trims (last paragraph of this step).

Confirm the in-scope tree still matches what was reviewed. If it changed during the
round, review the new state before routing stale findings. Report the round's findings
and the browser and style checks briefly, then act without another approval prompt:

- Keep `decision` and `reject` verdicts out of the fix batch.
- Fix a reachable `critical` or `major` in the agreed scope through fresh `tdd` chain children.
- Fix a reachable `minor` yourself, verdict `direct`, when its remedy is **mechanical** (global
  `CLAUDE.md`, Mechanical or judgment) and local, touches no locked path, and adds no behavior a
  test would have to cover.
- Fix any other reachable `minor` through a fresh child when its defect and remedy are clear,
  the edit is one local, reversible change, and it needs no product decision, design choice, or
  taste judgment.
- Defer every other `minor`, polish and test-only findings included: one line each in the review file, with the
  reviewer's title and the reason. Deferred findings go into the final report under step 5;
  the PR body's "Watch out for" section lists them as deliberate omissions, and the ticket's
  closing comment names them, from there.
- Use `confirmed` and `refined` findings as candidates, checking each against the current
  source. Establish an `unverified` finding yourself before acting on it.
- Keep false positives, disputed fixes, and decisions out of the apply batch and explain
  why. Keep `pre_existing` and `immaterial` separate.

Before the first fix delegation, run `tdd`'s "Before the chain" in the run directory when it has no
`ticket.md`; this performs the clean-tree check and defines the review scope and goal.

Fix the mechanism, including matching in-scope occurrences, rather than only the quoted
example. Each round's `test` and `code` findings form one `tdd` batch; `direct` fixes stay outside it. Run `tdd` steps 1-2 for them in the
existing run directory, reusing the fields an earlier batch recorded when they are unchanged,
then enter through `tdd`'s "Entering mid-chain" section. Copy every literal in a routed
criterion, such as an expected string, escape, or number, from the finding's body or from a
tool's output. When a later round shows a routed criterion wrong, correct it in `ticket.md`
and note the correction in that round's review file; a second correction of the same
criterion is a decision. "Entering mid-chain" routes a **behavior gap**, a **code-only** finding,
and a **suspect test**; `tdd` owns the batch's path, the child modes, tiers, calibration, and the
response to a failure.

Apply `direct` fixes once the round's `tdd` batch has settled, passed or blocked, or at once
when the round has no `test` or `code` finding: one commit per finding, touching only its paths.
Verify them as the mechanical rule says, then confirm the lock diff still exits 0 when a lock
exists and the worktree is clean. A `direct` fix that fails a check is reverted; the finding
carries to the next round with verdict `code`, or is deferred in closeout.

Children, and the caller for `direct` fixes, commit on the reviewed branch. Pushes and PR
creation follow the two-way-door rule in the global `CLAUDE.md`. Editing a fetched PR or running under `mode:agent`
follows the report-only rules in step 1.

When no child can start, apply the `direct` fixes, report the reason, and stop. Every fix
other than a `direct` one comes from a child.

The caller verifies child fixes through the complete `tdd` step 5, including any planned test
calibration, on `tdd`'s evidence rules: a child's verdict is not evidence, its logs are. The
caller still checks browser behavior and styles in code-review's own step 3.

When the round produced fix commits, size it, because the confirming round reviews everything
the fixes added. `tdd` step 5 Scope has already tied each child hunk to a criterion; check here
that each routed criterion covers only its finding's mechanism, and that each `direct` commit
holds only its finding's remedy. Remove a `direct` hunk beyond its remedy yourself in one commit
and re-verify it as the mechanical rule says. For a child hunk beyond its finding, narrow the
criterion in `ticket.md` and take `tdd`'s "When a child fails" with the hunk as the diagnosis.
Then append to `review-<round>.md` the size before,
`git diff --shortstat <base> <parent of the round's first fix commit>`, the size after,
`git diff --shortstat <base> HEAD`, and one line per trim: the hunk, its commit, and the finding
it exceeded.

## 5. Repeat or finish

For a returning defect, apply the diagnosis rule in step 4 before retrying.

Apply these rules in order:

1. If checks fail, coverage is incomplete, or the round's `tdd` batch ended blocked, stop as
   blocked and report the batch's remaining work.
2. If this round produced fix commits and caller verification passed, return to step 2 for its
   confirming round. This includes minor-only fixes and edits to docs, prompts, or
   skills, even when another finding still needs a decision.
3. Otherwise finish: this complete round routed no fix, or the loop is in closeout. An unresolved reachable critical or
   major, one left at closeout included, leaves the review blocked; skipping it does not make
   the review clean. Report deferred findings and open decisions as remaining work, not as an
   empty findings list.

Report first why the loop stopped and the findings and decisions that remain. Then the task and
rounds, the actual revmux profile and coverage of each route that ran, applied fixes, each fix
round's diff size before and after with its trims, check results, deferred findings, and commit
status. When simplification was triggered, summarize the alternative, its cost and the decision
or the analysis gap.
Use revmux's finding tags and report format, with a decision question only when one remains.
