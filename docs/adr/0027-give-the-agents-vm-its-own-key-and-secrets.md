---
title: Give the agents VM its own key and secrets
status: accepted
date: 2026-11-30
supersedes: []
---

# ADR-0027: Give the agents VM its own key and secrets

## Context

Coding agents and herdr-core move off the laptops into an Incus VM named
`agents` on the homelab server (#250). The VM is a clean Ubuntu machine that
cannot reach the server host, the LAN, or the tailnet; it has only the
internet. `Seigiard/homelab` creates it and runs `chezmoi init --apply` in it
with `MMS_MACHINE_ROLE=agents`. This repository owns its whole home directory.

ADR-0004 keeps the server free of a persistent outbound key and gives it
client identity through agent forwarding in an attended session. ADR-0023
keeps the server free of secrets. Agents in the VM work unattended: no
session forwards an agent to them, and they need API keys and Git access to
do anything.

## Considered options

- **Forward the laptop's agent, as the server does.** Works only while a
  laptop session is attached, and hands the VM every key the laptop holds.
- **Enroll the VM as a reader of the laptop secrets.** One file and no new
  mechanism, but a compromised VM then reads every laptop key, and git
  history keeps them readable to it.
- **Give the VM its own SSH key and its own secrets file.** A second file
  and a second edit path, in exchange for a VM that holds only what the
  owner chose to place there.

## Decision

The owner chose "Свои ключи VM" on 2026-11-30: the `agents` role is an
exception to the keyless, secret-less rule that ADR-0004 and ADR-0023 set for
the server. The server role itself is unchanged.

- The VM holds a persistent outbound SSH key at `~/.ssh/agents`. Only the
  public half is committed and it is not registered on the owner's GitHub
  account. GitHub access uses a fine-grained token in the agents secrets,
  limited to selected repositories, and GitHub SSH remotes are rewritten to
  HTTPS. The key is unused until the owner grants it somewhere.
- The VM holds its own Machine identity and reads its own secrets file,
  `agents-api-keys.yaml`. A role's `secrets_scope` in `machines.yaml` selects
  the file. The laptop file is never encrypted for the VM identity; the
  agents file is encrypted for every enrolled role, so a laptop can edit it.
- The laptops reach the VM over SSH with `ProxyJump` through the server to
  the VM's bridge address. The VM is not a tailnet node and lists only the
  laptop keys in `authorized_keys`.
- Inside the VM, agent confinement is nono. herdr-core and nono are pinned
  externals for this role (ADR-0009).

## Consequences

- A compromised VM exposes the agents' keys and whatever its SSH key was
  granted, and nothing of the laptops. Scoping those two sets is the owner's
  recurring duty, not a property of the mechanism.
- Two secrets files have two edit paths: `make edit-secrets` and
  `make edit-agent-secrets`. The second calls age directly, because a
  laptop's chezmoi recipient list leaves the VM out by design.
- The VM identity and SSH key live only on the VM disk. Restoring a snapshot
  taken before they were generated is a reinstall: generate both again,
  commit the public halves, and re-encrypt the agents file.
- Adding a role still means updating validation, topology data, fixtures and
  rollout checks together (ADR-0004).
