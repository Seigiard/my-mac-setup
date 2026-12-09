---
title: Extract Herdr worktree setup
status: accepted
date: 2026-09-18
supersedes: []
---

# ADR-0018: Extract Herdr Worktree Setup

> 2026-12-09: The worktree-identity component was removed at the owner's request.

## Context

The worktree setup event handler, manifest, behavior tests, and lifecycle
documentation lived in this dotfiles repository even though Herdr loads the
handler as a reusable plugin. Keeping that implementation here coupled plugin
installation to a temporary chezmoi checkout and mixed reusable behavior with
repository-specific preparation policy.

The generated-worktree marker is a cross-package contract: worktree setup
writes it and the worktree-identity component reads it as the provenance record
before renaming a generated branch. Worktree creation itself remains native
Herdr behavior and is not assumed to pass through the provenance PATH wrapper.

## Considered options

- Keep the implementation and local link script in dotfiles.
- Create a shared runtime framework for Herdr plugins.
- Extract Worktree Setup into its own package and leave policy/configuration in
  dotfiles.

## Decision

Own the reusable implementation, manifest, behavioral tests, documentation, CI,
and releases in
[`Seigiard/herdr-worktree-setup`](https://github.com/Seigiard/herdr-worktree-setup).
The package is installed and enabled from its default branch without a pin;
`herdr-auto-update` trusts the `Seigiard` owner and fast-forwards it on Herdr
start.

Keep the repository-keyed `copy`, `steps`, and `fresh-base` policy in
`config.toml` managed by this repository. A one-time chezmoi migration replaces
the old local plugin with the package and retains the old files when
installation or enablement fails. `herdr-auto-update` owns later updates; uninstalling the package does not remove the policy file.

## Status

The Herdr app's `my-worktree` mod runs the setup package by fixed path after
`git worktree add`. The package is pinned as a chezmoi external, no longer
installed as a TUI plugin, and no longer updated by `herdr-auto-update`; the
policy file stays managed here, and the package still writes the marker.

The package writes `herdr-generated-worktree` atomically in the Git per-worktree
administrative directory, with the generated branch on line one. It observes
`worktree.created` and does not create resources or maintain a provenance
registry. Unsupported creation paths remain unknown-provenance paths.
