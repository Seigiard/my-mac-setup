# /spec in `platform` — a proportion check and a second-model review before each hand-back

Part of the personal layer over the `platform` repository, reached from the pointer in that repository's `CLAUDE.local.md`. The shared command (`.claude/skills/spec/SKILL.md` in that repository) runs as written. This file adds two steps to it, in this order; on those steps, this file decides.

## The proportion check

When the spec writer reports that the spec has caught up with the chat, run the check of `~/.claude/shared/proportion.md` before the review below. The solution is the Contracts Diff: the contracts it touches, the Migration rows, and the open questions of the spec writer's reply. The problem is the Why of `S/shape.md`.

The hand-back summary opens with a part "Proportion": the one line, or the one question. A cluster in the spec writer's open questions goes there as that one question, and the questions of the cluster follow it as its detail. The cut changes who gets what, so its answer belongs to /shape: when the person takes the cut, go back as "An idea change" says.

Done when the hand-back summary opens with the "Proportion" part.

## The second-model review

When the spec writer reports that the spec has caught up with the chat, review the spec with a second model before "Handing back". Run opencode on the `high+` tier of `~/.claude/shared/model-tiers.md`, from the spec's draft worktree:

```bash
(
  cd <root of the checkout>/.scratch/<session id>/draft || exit
  exec opencode run \
    -m <the `high+` OpenCode model and variant from model-tiers.md, as model#variant> \
    --standalone \
    -f <S/mock-a.png> -f <S/mock-b.png> ... \
    "<review prompt>"
) < /dev/null
```

The stdin redirect keeps `opencode run` from waiting for EOF, and `--standalone` gives the run a private server with this shell's environment. Pass every mockup as a real PNG through repeated `-f` flags. Run without `--auto`; the prompt is the mutation boundary. Start it as a background task and reply in chat meanwhile, as SPEC mode requires.

The review prompt, filled in:

```
Review only. Do not edit, write, create, or delete anything — report findings as text.

You are reviewing a product spec for the Membrane `platform` monorepo. Its draft code is this
checkout, on branch spec-draft/<session id>. Read the actual diff: `git diff origin/main...HEAD`.
Read the shape at <S>/shape.md, the decisions at <S>/decisions.md, and the spec page at
<S>/index.html (markdown inside an HTML shell). Attached: every mockup as a PNG.

Judge this as a CONTRACT review, not a prose edit. Challenge decisions; do not restyle
wording. Report numbered findings, each with a severity, covering:
1. Contract changes that are wrong, missing, or inconsistent with the shape and its decisions.
2. Decisions left to the implementer that the spec should have made.
3. Incoherence between the spec page and the diff.
4. Deploy and migration risks the spec does not carry.
```

Give each finding a verdict on its merits:

- **Accepted, on the contracts** (a name, a field, a screen detail, a Behavior test title): append it to `S/decisions.md` as the session's own decision. The spec writer takes it in; hand back once it reports caught up again.
- **Accepted, but it changes the idea** (the Why, or who gets what): it goes on the hand-back summary as an open question. The person decides whether to return to /shape.
- **Rejected**: it goes on the hand-back summary with the reason.

The hand-back summary gains a part "Second-model review": each finding, its verdict, and the decision line or the reason.

One review per hand-back. The decisions a review produced do not call for another review; a later hand-back is reviewed again only when a decision since the last review changed a contract.

Done when every finding carries a verdict and the hand-back summary lists them.

## The hand-back file

A build in a new session starts with a small context, and the hand-back summary is the one part of the spec that lives only in chat. After each hand-back, write the summary to `S/handback.md`, replacing the earlier one. End the chat reply with the line `/build <path of S>`, which the person runs in a new session of the same worktree.

Done when `S/handback.md` holds the summary the chat shows, and the reply ends with the `/build` line.
