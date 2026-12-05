# /build in `platform` — step 1 through the `tdd` chain

Part of the personal layer over the `platform` repository, reached from the pointer in that repository's `CLAUDE.local.md`. The shared command (`.claude/skills/build/SKILL.md` in that repository) runs as written. This file adds one step to it; on that step, this file decides. `/ship-this` does all of /build, so this step binds it too.

Do /build's step "1. Implement" through the chain: children write every test body and every line of code, and this session orchestrates. The steps before it ("The goal", "The branch", and the Behavior test titles when building from the shape) and the steps after it (2 to 7) stay as /build writes them.

When the argument names the spec folder of another session, read its `handback.md` before "The goal": its open questions, their working picks and the review verdicts are part of the brief. A spec folder from before this file has none; build from the spec page alone.

On the build branch, call the Skill tool with `implement`. The ticket holds:

- the Why and the What of the spec, or of the shape when there is no spec;
- the path of the spec page and the draft commit, with the spec's Contracts Diff as the target;
- every Behavior test title, as the tests the chain writes and locks;
- /build's rule for the draft: keep every declaration as it is, replace each stubbed handler by the real code, and report a declaration that building shows wrong as a difference from the spec.

When the spec splits into tickets that can be built apart, and one chain cannot hold it, call `implement-spec` with the build branch as its integration branch. It opens no pull request: /build's step 4 opens the one PR.

`implement` and `implement-spec` close with `code-review`. Its outcome goes into the build artifact's Sources and the PR body.

A chain that stops on a block or a decision is a blocker of /build: report it as /build's rules for a blocker say. A fix in /build's step 6 (a failed check, a review comment) follows the Mechanical-or-judgment rule of `~/.claude/CLAUDE.md`.

Done when the chain and its review report success and the worktree is clean; then go on at /build's step 2.
