---
title: Sandbox Herdr agents with nono
status: withdrawn
date: 2026-12-09
supersedes: []
---

# ADR-0028: Sandbox Herdr agents with nono

> **Withdrawn 2026-12-10.** The launcher, the profiles, the sandbox switch in
> the new-agent palette, and the sandbox tag in the sidebar are removed. The
> sandbox could not run the daily development loop of the `platform`
> repository, so it did not give the control it was built for:
>
> - A setuid program does not start in the sandbox on macOS: `ps`, `top`,
>   `sudo` fail with `Operation not permitted`, under every value of nono's
>   `security.process_info_mode`. That repository's type check and its dev
>   server both read the process list with `ps`.
> - A connection to a local service, such as Postgres or Redis on the host,
>   is refused.
> - Docker is unreachable, and granting its socket would let a container
>   mount any host path, the AWS configuration included.
> - A value the AWS CLI signs locally, such as an RDS IAM token or a presigned
>   URL, carries the placeholder keys: nono re-signs only requests that pass
>   through its proxy.
> - A new host needs a profile change and an agent restart. nono's terminal
>   approval prompt overlays the Claude Code screen.
>
> What worked, for a later design: the environment allowlist, the Git common
> directory grant, the Linear credential proxy, and AWS request signing
> outside the sandbox for API calls. nono itself, the `nono-sandbox` skill,
> and the pinned nono of the agents VM (ADR-0027) predate this decision and
> stay.

## Context

Herdr starts agents with the user's host access. Worktree agents need Git,
Claude login, network access, and Herdr communication while limiting mistakes.
The probes in `docs/research/2026-12-08-claude-code-under-nono.md` tested
these requirements with nono 0.83.0 on macOS.

## Considered options

- Grant the Herdr socket or remove agent access to Herdr workflows.
- Grant the macOS keychain or use Claude's file credentials.
- Give GitHub access through its config file or a credential proxy.
- Keep the network filter with explicit MCP hosts or open all network access.
- Deliver secrets through Infisical or defer delivery.

## Decision

The owner chose the following on 2026-12-09:

- Grant the Herdr socket. It also lets a process start an unsandboxed terminal,
  so this protects against mistakes, not a hostile agent.
- Do not grant the macOS keychain. Claude uses `~/.claude/.credentials.json`.
- Grant read access to `~/.config/gh`.
- Keep the network filter and allow configured HTTPS MCP hosts.
- Put no secret into the sandbox. Infisical delivery is deferred.
- One exception since 2026-12-09, by the owner: nono's credential proxy adds
  the Linear API key to requests for `api.linear.app`. The process inside sees
  a placeholder in `LINEAR_API_KEY`, never the key.
- Since 2026-12-09 the profile also lets the agent listen on local port 3118
  and open links to `https://api.membrane.agency`.
- Since 2026-12-09 repository profiles render from the same complete base as
  the default profile. The base grants read access to `~/.bun` and write
  access to `~/.bun/install/cache`.
- Since 2026-12-09 the `platform` profile can read short-lived AWS role keys
  for profiles selected outside the sandbox. The SSO portal token and
  `~/.aws` remain closed: the token can request roles beyond those selected.
- On 2026-12-10 AWS request signing superseded the `herdr-aws-keys` refresher:
  nono signs outside the sandbox with the host credential chain. No refresher
  script, launch job, or real key files are needed inside the sandbox.

The `herdr-claude` profile uses an environment allowlist and extends nono's
`mise-dev` profile. The launcher grants the active Git common directory and
preflights the sandbox before starting Claude.
