---
name: make-pr
description: Ship the current branch as a pull request, from evidence and body to publish and follow-through, or rewrite an existing PR's description. Use when the user asks to make, open, or ship a PR, to write or rewrite a PR description, or asks in Russian ("сделай PR", "открой пулл-реквест", "заливай", "перепиши описание PR").
---

# Make PR

Commit, merge the base, capture evidence, describe, publish, check. The body follows `references/pr-body-template.md`; the rule it must satisfy is `~/.claude/shared/pull-requests.md`.

## Modes

| Invocation | Steps |
|---|---|
| none | Full flow, steps 1 to 10. |
| `describe [PR number or URL]` | Steps 1, 5, 6, then the `gh pr edit` line of step 7, then the step 9 report, which ends the run. The PR is the given one, else the open PR of the current branch; with neither, stop and say so. |
| `--no-evidence` | Step 4 skipped; the Visuals line says why. |

## Workflow

### 1. Resolve the range, the PR state, and the repository's contract

```bash
base=$(git symbolic-ref --short refs/remotes/origin/HEAD 2>/dev/null | sed 's|origin/||'); base=${base:-main}
branch=$(git branch --show-current)
git fetch origin "$base"
git log --oneline "$(git merge-base "origin/$base" HEAD)"..HEAD
gh pr list --state open --head "$branch" --json number,url,title,body,headRepositoryOwner
```

Only an exit-0 `[]` means "no PR yet". A non-zero exit is unknown: stop and show it. With results, take the entry whose head owner and branch match this checkout; an ambiguous match stops here too. On the default branch, stop: a PR needs a branch.

In `describe` mode with a PR number or URL, the given PR replaces the lookup by branch. Run the block's `branch=` line, then:

```bash
gh pr view <number or URL> --json number,state,isCrossRepository,baseRefName,headRefName,url,title,body
```

A non-zero exit stops the run: show it. Steps 5 and 6 read the diff and the evidence from this checkout, so the run continues only for an `OPEN` PR of this repository whose `headRefName` equals `$branch`. For another `state` or a cross-repository PR, stop and say so; for another `headRefName`, stop and name it as the branch to check out. Then `$number` is the PR's `number` and `$base` is its `baseRefName`: run the block's fetch and log lines with that base, and skip its `gh pr list` line.

A repository may carry its own PR contract, and this skill reads it rather than assuming one: `.github/PULL_REQUEST_TEMPLATE.md` first, then a PR-body section in `AGENTS.md` or `CLAUDE.md`. From it take three things: section headings, evidence rules, and the commands it documents for screenshots, image hosting, or demo pages. Also resolve the work item the PR belongs to, taking the first source that has one: references already in the existing PR body, the issues GitHub links to the PR (`gh pr view --json closingIssuesReferences`), a ticket key (`[A-Z]+-\d+`) in the commit subjects or existing title, and last the branch name.

### 2. Commit what is pending

Commit uncommitted changes by `~/.claude/shared/commits.md`. Done when `git status` is clean.

### 3. Merge the fresh base

```bash
git merge --no-edit "origin/$base"   # fetched in step 1
```

Merge rather than rebase: a merge keeps already-pushed history, so publishing stays a plain push. On conflict, invoke the `resolving-merge-conflicts` skill. A hunk that needs a choice between two intents, rather than a combination of both, is the user's call: ask with a decision brief. When the merge resolved conflicts, re-run the repository's checks that cover the conflicted files, and fix a red check here; evidence captured afterwards then proves the merged tree.

Done when `git merge-base --is-ancestor "origin/$base" HEAD` exits 0, `git status` is clean, and every re-run check is green.

### 4. Capture evidence

Read `references/evidence.md` and follow it. Done when every frame has a caption, a URL or a listed local path, and a named hosting route for step 7 to act on, or the change has no visible surface and its behavioural proof is captured as text.

### 5. Write the stakeholder block

Read `~/.agents/skills/explain-for-manager/SKILL.md` as reference and write its block for the resolved range, in English, as the opening paragraph of a new body file. Reading keeps this workflow in charge of the turn; the Skill tool would make the block the reply and end the turn there.

Done when the body file exists and opens with the block. Step 6 completes the file and checks the opening block.

### 6. Compose title and body

Read `references/pr-body-template.md` and write the body it describes; a slot the template makes conditional appears only when its condition holds. With a repository contract from step 1, keep its headings and place each slot under the section it belongs to; the stakeholder block still comes first. Where the contract states a rule explicitly, that rule beats the slot's own: a mandated format, a forbidden section, a different cap. The Shape section uses the view families in `~/.agents/skills/show-me/SKILL.md` (a manual-only skill: read the file, the Skill tool will not load it).

Done when: the draft passes `~/.claude/shared/pull-requests.md`; its last line is the `Related:` line, or the Evidence section when there is none; every slot cap holds (the word cap counts the slots, not the sections a contract adds); and `git ls-files <path>` returns every repository path the body links, evidence references awaiting `--attach` exempt because `gh` rewrites those to uploaded URLs at publish.

An existing body is rebuilt around three things kept: regions between paired HTML comment markers (`<!-- name --> … <!-- /name -->`, written by CI or a bot) verbatim; existing `Fixes`/`Related` references, folded into the single `Related:` line; and evidence frames or links that are still true.

Title: imperative, under 70 characters, the outcome rather than the mechanism, keeping the ticket key prefix (`ABC-123: …`) when step 1 resolved one.

Write the body into the file step 5 started. Check the opening block against the completed body and its evidence. Correct any mismatch in the file before publishing. Steps 8 and 9 reuse that final block.

`gh` exits 0 with an empty body when the body arrives on stdin, so the file is the only accepted route.

### 7. Publish

```bash
git push -u origin "$branch"
gh pr create --title "$title" --body-file "$body_file"   # no PR yet
gh pr edit "$number" --title "$title" --body-file "$body_file"   # existing PR, after re-checking step 1
```

Re-run the step 1 PR check right before `gh pr create`. Print the PR URL.

The branch ships as one PR that holds every commit of the range. Open a second PR, stacked or separate, only when the user asks for a split. When a split stacks a second PR on another PR's head with `gh pr create --base <parent head branch>`, keep the new PR number as `$stacked_number` and the parent PR number as `$parent` for step 9.

On route 2 of `references/evidence.md`, add one `--attach <path>` per frame to the publishing command.

A failed upload exits non-zero after the PR is already created or edited, so the exit status does not say whether the PR exists: read the URL `gh` prints and check the body before running anything again. Frames that did not upload fall back to route 3.

### 8. Post the summary to the related issue

When the body carries `Fixes #N`, or a `#N` on the Related line before `later:`, and the issue is open, add one comment with the stakeholder block and the PR link:

```bash
gh issue comment "$N" --body-file "$summary_file"
```

The comment begins with the final block from step 6, followed by one line: `Delivered in <PR URL>.` Without a GitHub issue reference, say so in the report and move on.

### 9. Report

Outside `describe` mode, when step 7 kept `$parent` and `$stacked_number`, read the parent's state with `gh pr view "$parent" --json state`. If it is `MERGED`, run `gh pr edit "$stacked_number" --base "$base"` once, then read `baseRefName` with `gh pr view "$stacked_number" --json baseRefName`. Retarget succeeds only when the edit exits 0 and the read succeeds with `baseRefName` equal to `$base`; every other result is a failed retarget. For a failed retarget, the report names the observed base or that it could not be read, merged parent `$parent`, and the `gh` error when a command gives one, otherwise the observed mismatch. Done when this run stacked no PR, the retarget succeeded, the parent is `OPEN`, or the report names a `CLOSED` parent, failed lookup, or failed retarget as it stands.

Report in the chat language, in this order, then continue to step 10; in `describe` mode this report ends the run:

1. **PR status:** PR URL, evidence (frame count and where they are hosted, or why none), issue comment URL or "no related issue", and what the user should do next. In `describe` mode, report the updated PR and omit checks and actions that mode did not run.
2. **For the manager:** reuse the final stakeholder block from step 6. Translate it into the chat language when needed, preserving its meaning and claims.
3. **Optional explanation:** when the PR is large or complex, offer to create an `explain-diff-html` page and briefly name what would benefit from a visual walkthrough (for example, changes across several subsystems, a migration, or a non-obvious control flow). Run that skill only if the user accepts the offer. Omit the offer for a small, straightforward PR.

### 10. Babysit the PR

Invoke the `babysit-pr` skill with the PR number and let it run until it reaches a stop state; its report ends the run. Pass `checkpoint` when the user asked for a single round or said this session must stay free.
