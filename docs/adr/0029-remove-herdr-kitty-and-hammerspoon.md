---
title: Remove Herdr, kitty and Hammerspoon
status: accepted
date: 2026-12-29
supersedes:
  - 0008-make-herdr-the-owner-of-interactive-worktrees
  - 0025-use-herdr-core-as-the-agent-communication-substrate
  - 0026-retire-the-herdr-tui-server
---

# ADR-0029: Remove Herdr, kitty and Hammerspoon

## Context

Coding agents are now started and supervised in T3 Code, on the laptops and on
the agents VM. The Herdr app, `herdr-core` and the `hc` command no longer run
any agent the owner works with, yet this repository still deployed the app's
configuration and mods, the `hc` child-agent templates and contract, the
`hc-run` and `herdr-run` launchers, a pinned `herdr-core` on the agents VM, and
a Claude Code Stop hook that waited for `hc` children.

kitty was installed only to host the Herdr terminal interface. Hammerspoon
arranged application windows with two hotkeys that are no longer used, and the
repository never installed the application itself.

The terminal's remaining job is a shell on this machine or another one. Ghostty
does it: a shortcut opens a host menu and connects in a new tab.

## Considered options

- Keep the Herdr sources for a possible return. They would keep costing tests,
  lint exceptions and a pinned binary on the agents VM for software nobody runs.
- Move to another agent terminal with remote sessions. It needs a server on
  every machine, and T3 Code already keeps agent sessions alive.
- Remove Herdr, kitty and Hammerspoon, and keep the one Herdr-named part that
  other tools call.

## Decision

Remove from this repository:

- the Herdr app configuration, its mods and the `remote-open` external;
- the `herdr-core` templates, `hc-run`, `herdr-run`, the `hc` symlink and the
  pinned `herdr-core` on the agents VM;
- the `hc` agent contract, its pointer in the global agent instructions and the
  Stop hook that waited for `hc` children;
- the kitty configuration and cask;
- the Hammerspoon configuration;
- the `herdr-mobile` SSH key from both laptops' authorized keys;
- the tests, Makefile targets and lint exceptions that existed for these.

Keep the worktree setup package: the `herdr-worktree-setup` external, its
policy in `~/.config/herdr-worktree-setup/config.toml` and
`herdr-worktree-setup-run`. T3 Code runs it on every new worktree and the
Claude Code `WorktreeCreate` hook calls the same package. It keeps its name
because the package's repository, environment variables and marker file carry
it.

T3 Code and Claude Code own worktree creation, which replaces ADR-0008.
Agent-to-agent delegation uses each client's own subagent tools, which replaces
ADR-0025. Nothing remains of the components ADR-0026 kept.

## Consequences

- Nothing keeps a Mac awake while agents work; the Herdr mod that did so watched
  only Herdr's own agents.
- `morning-cleanup` and the agent removal policy still know `~/.herdr/worktrees`,
  so worktrees left there are still cleaned up and removable. That code can go
  once no machine has the directory.
- The installed software and its state stay on each machine until removed by
  hand; the pull request that made this change lists the commands.
