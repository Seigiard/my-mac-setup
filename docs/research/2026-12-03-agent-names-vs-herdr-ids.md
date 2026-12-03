# Research: drop agent names, address agents by Herdr identifiers

Date: 2026-12-03. Kind: change. Read-only research; no code changed.

Task (owner, in prose): "We do not need agent names. We can refer to Herdr
identifiers. This will simplify the code."

Grades: **read** (source read), **ran** (command run), **inferred**.

## How it works today

1. Every hc terminal has an address such as `t14`; `machine/t7` on another
   machine. `$HC_TERMINAL_ID` holds it. — ran: `hc ls --json`; read:
   `home/private_dot_claude/shared/hc-agent-contract.md:7-9`.
2. A terminal may also have a name (`hc run --name`), unique among live
   terminals, 1-32 chars. hc accepts a name wherever it accepts an address. —
   ran: `hc run --help`; `hc --skill` line 12.
3. `hc-run` (the child launcher) gives each child a color-animal name. It
   sources `~/.local/lib/herdr-pane-labels/herdr-aliases.sh` (246 lines, pinned
   external archive), parses live names from `hc ls --json`, walks the candidate
   list, retries on `name_taken`, fails on an exhausted pool, and prints
   `<address> <alias>`. — read: `home/dot_local/bin/executable_hc-run:41-70,
   92-108,258-280,290`; `home/.chezmoiexternal.toml:84-91`.
4. The `my-agents` sidebar mod holds a second copy of the pool in JS (24 colors
   x 101 animals) and gives an alias to every agent row in three passes: the
   terminal name when it is a pool alias; else the alias it remembered; else an
   alias hashed from the address. — read:
   `home/private_dot_config/herdr-app/mods/my-agents/main.js:35-86,381-417`.
5. So a terminal a person opened has no hc name but still shows an alias. —
   ran: `hc ls --all --json` shows `t14` with `name: null` and tab label
   `my-mac-setup / lilac-gar: …`.
6. The mod uses the alias for sidebar rows, for tab names (`alias: task`), and
   to tell its own tab names from a person's (`handName`, `aliasPart`). It
   publishes aliases to `my-spaces`. — read: `my-agents/main.js:117-132,321,
   523-527,631-654,883`; `my-spaces/main.js:1002-1023`.
7. Skills and the contract address children by address only. No skill, template
   or contract text sends to an alias. — read: `skills/hc/SKILL.md`,
   `skills/tdd/dispatch.md:20-22`, `hc-agent-contract.md`; grep for `alias` in
   those trees returned nothing relevant. Grade: read.
8. `herdr-run` passes `--name <label>` for Docker workloads
   (`test-ubuntu-<checkout>`); `verdict <label>` depends on it. This is a
   workload label, not an agent name. — read: `executable_herdr-run:469`.

## History

- 2026-08-23 plan: aliases replaced LLM-made task names; the alias was the
  registered address in the TUI server. — read:
  `docs/plans/2026-08-23-002-refactor-herdr-agent-aliases-plan.md`.
- 2026-11-03 hc migration research recommended: drop aliases as addresses, keep
  them as display names. — read: `docs/research/2026-11-03-hc-migration.md:61`.
- Owner's answer 2 in #596, recorded in ADR-0025: "Use color-animal child names
  from the pane-labels pool so terminal names and the sidebar agree." — read:
  `docs/adr/0025-…md` Constraints.
- #611 built `hc-run` for that. Its problem statement says the sidebar already
  derived an alias from the address before `hc-run` named children. — ran:
  `gh issue view 611`.
- #625 "double sub-agent name": a display bug caused by name plus alias. — ran.

## Verdict on the task's claims

| Claim | Verdict | Grade |
| --- | --- | --- |
| We do not need agent names (as addresses) | True. Nothing addresses by name; every consumer uses `tN`. | read |
| We do not need agent names (as what the person sees) | Not settled by code. The sidebar, tab names and `my-spaces` show aliases. This is a taste call. | read |
| We can refer to Herdr identifiers | True for agents. `herdr-run` workload labels are a separate use and stay. | read |
| It will simplify the code | True, in two unequal parts: launcher side is cheap to remove; display side needs a rework of tab-name ownership. | read + inferred |

## Size of the name code (measured by reading)

- Launcher: about 55 of 290 lines in `hc-run` (library load, live-name parse,
  candidates, `name_taken` retry, pool-exhausted exit, tab name).
- External: one pinned archive entry and the 246-line shell library, used by
  nothing else. — read: `.chezmoiexternal.toml:84`; ADR-0025 Consequences.
- Tests: 3 of 14 `hc_run_test.sh` cases (4701, 4703, 4706), plus
  `tests/helpers/herdr_alias_allocator`, one smoke path line, one
  `scripts_test.sh` external check.
- Mod: about 50 lines of pool, 35 of `assignAliases`, plus the tab-name logic
  that depends on `isPoolAlias`.
- No measured runtime impact. No open issue reports a problem with names.

## Options

### A. Leave it
- Does: nothing.
- Leaves: two copies of the pool (shell and JS), an external archive for one
  function.
- Could break: nothing.
- Size: zero.

### B. Floor: launcher stops naming children
- Does: `hc-run` calls `hc run --bg` without `--name` and prints the address.
  The external library and its tests go. The sidebar derives the alias from the
  address, as it does today for terminals a person opened.
- Leaves: the JS pool and alias display. The agent says `t9`; the sidebar shows
  an alias; nothing links them unless the row also shows the address.
- Could break: ADR-0025's constraint needs an amendment; `<hc from="t9 name">`
  loses the name part; `--tab` must pass another tab name; pass 1 of
  `assignAliases` becomes dead.
- Size: small. One script, three tests, one external entry, ADR note, skill
  wording.

### C. As proposed in full: no aliases anywhere
- Does: B, and the sidebar, tab names and `my-spaces` show the address.
- Leaves: nothing of the alias code.
- Could break: tab-name ownership (`handName` recognises the mod's own names by
  the pool), stored `my-agents.tabNames`, the `my-agents.meta` contract with
  `my-spaces`; rows from two machines both show `t7`; rows are harder to tell
  apart by eye.
- Size: medium. Two mods, a stored-state migration, no test harness for
  `my-agents` rendering.

### D. B plus the address in the sidebar row
- Does: B, and each row shows `alias · t9`.
- Leaves: the JS pool.
- Could break: row width in the narrow sidebar.
- Size: small. B plus a few lines in the mod.

## Proportion (recommended: D, or B)

- Heavy part of the full proposal: the display rework in the mods (tab-name
  ownership, stored state, `my-spaces` contract).
- Cut: keep display aliases, remove launcher naming. It removes the external
  library, the retry loop and the duplicated source of truth, which is most of
  the code that exists only for names. It leaves the JS pool.
- Floor: B.
- Result: out of proportion for C. Question for the owner: is an alias-free
  sidebar worth the mod rework? Pick: no, take the cut.

## Not verified

- Whether an address is ever reused after `hc rm` or a core restart. Observed
  addresses grow (`t14 … t1g`) — inferred not reused. Settle: `hc` docs or a
  run/rm/run probe.
- Whether hash-only aliases stay the same in every Herdr window when two
  addresses collide in the pool. The code resolves collisions by row order —
  inferred order-dependent. Settle: two windows, two colliding addresses.
- Whether the person uses the alias to find a child an agent names by address.
  Only the owner knows.
