# Pre-mortem

Reached from `pf-spec` Step 3. A pre-mortem starts from a settled fact: the change shipped a month ago and it failed in production. The work left is to explain why. Causes come easier from a failure that already happened than from a list of risks.

## The failure chain

Every cause is a **failure chain** of three links: the condition, what happens, and who takes which damage.

- Too loose: "performance may be insufficient".
- A chain: "The topic gets more partitions. Producers hold the old metadata. For five minutes every message goes to partition 0, and one user's messages arrive out of order."

A cause that lacks a link is sharpened until it has all three, or it is dropped.

## A round

Start a fresh subagent on the `high` tier of `~/.claude/shared/model-tiers.md`, bounded per pf-cycle → Dispatching subagents with about 30 tool calls. Its input is `git diff origin/main...<epic-branch>`, the purpose of the change in one paragraph, read access to the repository, and the chains of earlier rounds as settled evidence. It gets nothing else from this session: a reader who did not write the spec finds the failures its author cannot.

The brief asks for the failure chains that explain the failure, most damaging first, and for each chain:

1. **Verdict.** HOLDS when the design stops the chain, with the contract line or the test that stops it. BREAKS when it does not, with the `file:line` where the design gives way. UNVERIFIED when the budget ran out.
2. **Blast radius.** Who is hurt, and how many of them or how much data.
3. **Detection.** The signal that shows the failure, and who sees it.
4. **Stop.** The fastest action that ends the damage, and how long it takes.
5. **Guard.** The test or the safeguard that prevents the chain.
6. **Rollout check.** What to look at on staging, and on production right after the deploy.

## Fold the round

Judge each BREAKS chain on its merits, then give it one home:

| The chain needs | Home |
|---|---|
| A different design | A contract delta in the epic PR, or a deferred delta |
| A guard | A benchmark criterion or a Behavior test title in the spec |
| Care at deploy time | A row of the spec narrative's Rollout section |
| Nothing | A rejection with its reason, kept in the Rollout section |

A HOLDS chain whose damage is high gets a Rollout row too: its detection, stop and rollout check are what the deploy needs. Check an UNVERIFIED chain yourself.

Run the next round with a fresh subagent on the changed diff. Stop after the round in which no chain changed the spec, or after three rounds. A BREAKS chain that is still open then goes to the user as an open question in Step 6.
