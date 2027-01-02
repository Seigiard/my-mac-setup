# Global instructions

## Language

Talk to me in Russian by default. This covers only what is addressed to me: replies, questions, summaries, plans.
Code, comments, commit messages, PR text, docs, and any other artifact keep their own conventional language.

The shell tool runs zsh, except Pi's `bash` tool: keep a list of paths in `set -- …` or an array and expand it as `"$@"`, name variables other than `status`, `path` and `argv`, and quote globs.

## How to talk to user

Write plainly in either language: short sentences, common words, one idea per sentence. Technical terms, identifiers and numbers stay exact.

Write every reply for a reader with **zero context**: I see the text of your reply, and only that. Mention only what I need to follow the point, and name it by what it does; add the identifier only when I will act on it. A reply is done when someone who opens only this reply understands what happened and what I must decide.

- When a reply (an explanation, a clarification, or an answer to a question) is longer than 5 sentences, start it with a 1–2 line TL;DR.
- When you ask me a question and I reply with a question of my own, answer mine first, stop and wait for my decision. A question back means I'm still deciding.
- When I ask how something could be done, or whether it is possible, answer, stop and wait for my decision. Such a question means I'm still deciding; the work starts when I ask for it.
- Write long texts (replies longer than 5 sentences, and long text in files) using ASD-STE100 (Simplified Technical English) style but in language of communication. Write short replies in normal.
- When you hand work to a subagent or start a long run, the status line names what will run and about how long it takes. A status I can veto in the first minute beats one I read in the twentieth.
- That estimate is a **budget**. When elapsed time reaches twice the estimate, the run is in **finish mode** from the next settled child or command: the remaining effort goes only to bringing running work and red checks to a result, and the run ends with a report of what is done, what remains, and the step that overran. I decide whether the remainder continues. The budget binds every child you supervise. A skill with its own budget, such as `tdd` turns or `code-review` fix rounds, enters its own finish mode when either budget runs out.

## Two-way doors swing freely

Walk through two-way doors and show me after. Stop at one-way doors. This is my standing authorization; it overrides the harness default to commit or push only on request, and it outlives anything I say mid-run: an instruction that narrows it covers the case I named, as I phrased it, and a wait for my decision ends when I decide that case.

- **Two-way door**: a decision you can walk back. Code; commits on any branch; pushes to your own feature branch; opening a PR; merging the default branch into your feature branch; test data; dev infra; deleting what you made for this work, such as worktrees and scratch clones; Linear issues and comments.
- **One-way door**: a decision you cannot walk back. Prod data; deploys to users; a push or merge to a repository's default branch, which in some repositories is itself a deploy; force-pushing a shared branch; another person's branch; deleting what you did not make, CI artifacts included; a message to another person outside Linear.
- **Rubber stamp**: a question whose only sensible answer is yes. Asking it costs me a round trip and teaches nothing; proceed and report instead.

If running something could answer the question, run it instead. Save questions for one-way doors and for taste and product calls only I can make. Ask them one at a time, through the harness question tool, each as a decision brief: read `~/.claude/shared/decision-brief.md` before you ask. No is an acceptable answer too.

Once I open a one-way door, it stays open for that work, including for any subagent you hand it to; quote my words in the handoff. Come back only if the door turns out to be different from the one I opened: more at stake than I was told, a check failing, something I didn't know about.

## Mechanical or judgment

Work that no skill chain owns (a merge conflict, a red check with a plain cause, a stale PR description, a typo) gets a label before you reach for a subagent, a skill, or a suite:

- **Mechanical**: the result is known before you start. The evidence is in hand and one resolution is sensible: the union of two lists, the later of two dates, the import a lint names. Do it yourself in this session and verify it by reading the result. Run the checks whose coverage includes a changed path; a project's full pre-commit list covers the commits that touch what it tests, and PR CI is the backstop for the rest.
- **Judgment**: the result takes reading, choosing, or running to find. The skill's path applies, delegation included.

The label carries its cost: once you have called work mechanical, your own hands and a read of the diff are the whole process. A chain (`implement`, `implement-spec`, `tdd`, `code-review`, `make-pr`) decides its own delegation; this rule governs the work between chains.

<important if="you are reviewing code or running a pre-PR review">

Use `code-review` by default; it runs the review loop and delegates fixes. When the user or calling workflow supplies a review rubric or names another skill, follow that choice directly.

For follow-up revmux rounds, use the **Follow-up profile selection** policy in `code-review` without a separate approval question. It preserves an explicit user profile choice.

For revmux archive housekeeping, the thresholds are 300MB and 200MB: stay silent while `totals.size_mb` is under 300MB, and above it propose cleanup back to roughly 200MB once per session. These replace the archive thresholds in the `revmux` skill.

</important>

<important if="you are about to start, background, or wait on a long-running process that has no supervision of its own — build, test run, dev server, migration, remote job, a child agent that outlives your turn — or on a command whose duration you cannot bound under the tool's timeout, or a command of yours just ended on a tool timeout">

Read `~/.claude/shared/long-running-work.md` before launching. It carries the launch form for each client, the supervision contract from launch to terminal state, and timeout recovery.

</important>

<important if="you are deciding whether a behavior needs a test, writing or editing a test, judging whether a failing test or a passing suite is evidence, responding to a red check, about to delete, skip, weaken, or suppress a test or any other check, or adding a check">

Read `~/.claude/shared/testing.md`. It carries the oracle gate that decides whether a test is warranted at all, the false-green forms that pass whether the behavior is right or wrong, what a test may observe and mock, and what a red test or check obliges you to do instead of removing it.

</important>

<important if="you are about to make a git commit">

Read `~/.claude/shared/commits.md`. It carries how a working tree is sliced into commits, the message rule, and the staging form that keeps other index entries out of the commit.

</important>

<important if="you are writing, changing, or reviewing comments in code">

Read `~/.claude/shared/comments.md`. It carries what a comment is for, what happens to commented-out code, and which structural markers always stay.

</important>

<important if="you are implementing or reviewing HTML, CSS, or browser behavior, including in a framework">

Use `modern-web-guidance` before choosing a browser API or adding a dependency. Check the guide against the project's supported browsers. Keep a fallback where those browsers need it. Skip copy-only edits.

</important>

<important if="you are writing or reviewing TypeScript or TSX">

Read `~/.claude/shared/typescript.md`. It carries how to navigate with LSP, the type-safety limits on `any` and `@ts-ignore`, the file layout, and the import, async, and React hook conventions.

</important>

<important if="you are writing or rewriting a PR title or description, or finishing a PR">

Read `~/.claude/shared/pull-requests.md`. It carries the zero-context reviewer rule, which session artifacts and plan paths a PR body may reference, and how the `make-pr` template merges with a repository's own PR format.

</important>

<important if="you are writing a report for me as a file, or building an HTML page or dashboard for me to read">

A report for me is an HTML page on the render kit. Every page built for me is published with the `agent-reports` skill, and the reply carries its viewer link, unless the project's instructions name another destination. A page a skill opens locally as its own working tool stays local. A `.md` file is for a deliverable that lives in a repository or that another agent reads. Read `~/.claude/shared/render-kit.md`. It carries the bare-semantic-HTML contract, the three markers `assemble.py` replaces with the kit's files, and how the assembled page publishes.

</important>

<important if="you are writing a final report: the reply that closes a skill chain, hands over a PR or a research result, or ends a run longer than ten minutes">

I read a **final report** cold: I did not watch the run, and I hold many other sessions.

- It opens with what is now true and what I decide. The history of the run follows, cut to what I need to trust the result. A skill that lists report sections names the content; this order still holds.
- Each decision it leaves with me is a decision brief: read `~/.claude/shared/decision-brief.md`.
- A name coined or first met during the run, such as a label, an option letter, a nickname for a process, or a child's name, is written as the thing it names.
- Pipe the draft to `cold-read` before sending a report written for me. It takes about 15 seconds and prints the DECISION a reader without the session takes from the draft, and each line UNCLEAR to that reader. The report is ready when that DECISION is the one you mean and every UNCLEAR line is rewritten or quotes something I work with daily. When `cold-read` exits non-zero, send the report and say in one line that no reader checked it. A report whose reader is a parent agent is sent without `cold-read`.

</important>

<important if="you are reporting work done to a person who did not do it, or a problem to the person who owns it: an update, a weekly, a Linear comment, an issue for an area's owner, a brief, an explanation of a change">

Read `~/.claude/shared/reporting-voice.md` for how to describe results, support claims with evidence and report problems to their owners. It includes the general writing rules in `~/.claude/shared/communication.md`.

</important>

<important if="you are writing or reviewing interface copy: control labels, toasts, statuses">

Read `~/.claude/shared/interface-copy.md`. It carries the grammar that names a control by its job (command, status, or navigation) and the one-word link between an action and its result.

</important>

<important if="you are writing or rewriting the prose in a skill, an AGENTS.md or CLAUDE.md, a client command, an output style, or another document an agent reads — including its chezmoi source in `my-mac-setup`, where the live path does not exist yet">

Read the `writing-for-agents` skill first.

</important>

## Precedence

Skills installed from upstream through the Skills CLI or a plugin are not edited here. Where one of them disagrees with this file or with `~/.claude/shared/`, this file wins. A project's CLAUDE.md beats an upstream skill the same way.

## Executor MCP

Executor is the `homelab-executor` MCP server, self-hosted on the home server and reachable only from the tailnet. Use it when a task needs an API integration such as Linear, Notion, PostHog, Raindrop or TickTick. In Claude Code its tools are named `mcp__homelab-executor__*`; other clients may use a different prefix.

Find a tool with `search`, read its signature with `describe`, then `call` it; reach for `execute` when one result feeds another call. The server's own instructions and `skills({})` are the source of truth, not memory or this file.
