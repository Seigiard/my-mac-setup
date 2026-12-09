# Alternatives to nono for confining Herdr agents

Date: 2026-12-10. Kind: comparison with probes. Follows the withdrawal of
ADR-0028. No managed file changed; the probes ran on the laptop against
throwaway copies and worktrees of the `platform` repository, and their
containers, images, and worktrees were removed.

Grades: **ran** (run on the owner's laptop, macOS 27, Apple silicon),
**read** (read in the named source), **inferred**.

## Answer

A Linux container per agent on a closed Docker network, with a filtering
proxy container as the only way out, ran the whole daily loop of `platform`
and gave file isolation, a site allowlist that changes without a restart, a
log of refused sites, and key substitution. nono is not part of it: on macOS
it cannot start setuid programs, and on Linux it refuses netlink sockets,
which stops a Vite dev server that lists network interfaces. Neither has a
setting. Open after the probes: AWS credentials, a confirmation dialog for a
new site, the user's Claude configuration inside the image, and memory, since
the dev stack itself takes about 6 GiB.

## The five failures to avoid (ADR-0028)

1. setuid programs (`ps`, `top`, `sudo`) do not start.
2. Connections to local services on the host are refused.
3. Docker is unreachable; its socket would void the sandbox.
4. Locally signed AWS values (RDS IAM token, presigned URL) are invalid.
5. A new host needs a profile edit and a restart; the terminal prompt
   overlays the Claude Code screen.

## Findings

### macOS Seatbelt itself

- **ran** `sandbox-exec -p '(version 1)(allow default)' /bin/ps` fails with
  `Operation not permitted`: the setuid ban holds under an allow-all profile.
- **ran** Adding `(allow process-exec (literal "/bin/ps") (with no-sandbox))`
  lets `ps` run (1120 rows). The named binary then runs outside the sandbox.
- **ran** Under the allow-all profile a connection to host Postgres on 5432
  succeeds and `docker ps` lists containers. Failures 2 and 3 were nono
  policy, not a Seatbelt limit.
- **read** The profile language is undocumented for third parties
  (developer.apple.com/forums/thread/707513). Codex closed a PR that added
  the `ps` carve-out without merging it (openai/codex #26671); its issue
  #23505 says `ps`/`pgrep` also need `mach-lookup` to `com.apple.sysmond`.
- **inferred** Seatbelt cannot filter by domain name; every tool adds a proxy.

### Claude Code's built-in sandbox (docs: code.claude.com/docs/en/sandboxing)

- **read** Confines Bash, PowerShell, Monitor and their children only. Read,
  Edit, WebFetch, hooks, local MCP servers, LSP and `!` commands run outside.
- **read** Writes: working directory and temp. Reads: almost the whole
  machine, `~/.aws/credentials` included, by default.
- **read** A new domain is asked for inside the Claude Code UI, no restart,
  and "don't ask again" saves the rule. In auto and dontAsk modes it is a
  refusal; in bypassPermissions there is no question.
- **read** `network.allowLocalBinding: true` allows any localhost port.
- **read** Programs that ignore proxy variables ("most database drivers",
  `ssh`) cannot reach even allowed remote hosts.
- **read** Docker is named incompatible; the advice is
  `excludedCommands: ["docker compose *"]`, which runs with full access.
  `excludedCommands` matches command text. `dangerouslyDisableSandbox` retries
  outside the sandbox with a prompt; `allowUnsandboxedCommands: false`
  removes it.
- **read** A project's `.claude/settings.json` can carry the policy.
- **read + inferred** The `sandbox-runtime` macOS profile has
  `(allow process-exec)` with no `no-sandbox` rule, so `ps` fails inside. Not
  run under the real Claude Code sandbox.
- **inferred** `ps` in `platform` is called by a child of `bun run typecheck`
  and `bun run dev`. An exclusion by command text would have to exclude those
  whole commands, which then run with full access.

### Containers and VMs

- **ran** Only OrbStack 2.2.5 is installed (Docker 29.8.2). No lima, tart,
  apple `container`, `sbx`, devcontainer CLI.
- **ran** A worktree's `.git` is a file with an absolute `gitdir:` path into
  the primary checkout; the common directory must be mounted at the same path.
- **read** Docker Sandboxes (`sbx`): one microVM per agent with its own Docker
  daemon; workspace over virtiofs at the same path; deny-by-default network
  through a host proxy, `sbx policy allow network <host>`; secrets stay in the
  host keychain and a proxy injects headers; ports published on a running
  sandbox. Git does not work inside when one linked worktree is mounted;
  `--clone` from a linked worktree is refused. Host `127.0.0.1` is
  unreachable. AWS is not a built-in service. Whether a network rule applies
  to a running sandbox is not documented. (docs.docker.com/ai/sandboxes)
- **read** Anthropic's devcontainer: iptables allowlist resolved once at
  start; a new host is a script edit and a restart. Anthropic states it does
  not stop exfiltration of what is inside. Compose needs privileged
  docker-in-docker or the host socket.
- **read** OrbStack isolated machine: `orb create --isolated --mount`, shared
  kernel, no host allowlist. Bind mount about 77% of native for
  `yarn install` (vendor figure).
- **read** Lima: own VM, mount-only or sync mode; no allowlist built in.
- **read** apple/container 1.0: one VM per container; no egress filter in its
  reference.
- **read** darwin binaries in a shared `node_modules` break in Linux and the
  reverse; separate installs are needed.
- **read** Claude login on Linux is `~/.claude/.credentials.json`;
  `claude setup-token` gives a year-long `CLAUDE_CODE_OAUTH_TOKEN` that does
  not work with Remote Control or claude.ai connectors.

### AWS credentials for a confined process

- **read** `credential_process`: with `Expiration` in the output the SDK
  reruns the command before expiry; the SDK keeps no disk cache. AWS CLI v2
  and the JS SDK v3 support it. Not checked under bun.
- **read** `aws configure export-credentials --profile X --format process`
  prints that JSON from the normal CLI chain. That it returns fresh keys
  after a host `aws sso login` is **inferred**.
- **read** Container endpoint (`AWS_CONTAINER_CREDENTIALS_FULL_URI`): any
  host over HTTPS; over HTTP only loopback and the fixed link-local
  addresses. `host.docker.internal` over HTTP is refused (**inferred**).
- **read** `aws-sso-cli` `ecs` server serves only roles loaded by hand, with
  slots and a bearer token: the nearest ready-made allowlist. aws-vault's
  99designs repository is abandoned; the ByteNess fork ships releases; its
  ECS server also serves `/role-arn/<ARN>`, so it is not limited to one role.
- **read** An RDS IAM token lives 15 minutes; a presigned URL expires with
  the role keys. Both are valid when made from role keys.
- **read** `op run` puts secrets in the child's environment; the agent reads
  them. Only a header-injecting proxy keeps a bearer key out of the agent's
  environment, and that does not work for SigV4 (**inferred**, matches the
  nono result).
- Left open in every design: the agent can read the short-lived role keys.

### Dev container probe on `platform` (all **ran**, OrbStack 2.2.5)

Setup: a shallow copy of the repository bind-mounted at its own path into a
`node:26-bookworm` container with bun 1.4.4, `procps`, `lsof`; Postgres,
Redis and MinIO as sibling containers sharing one network namespace, so the
launcher finds them on `localhost` and needs no Docker.

- `ps` and `lsof` run; ports 5432, 6379, 9010 are open on `localhost`; git
  works in the mounted copy.
- `bun install`: 2380 packages in 28 s. `bun run build:all`: 16 of 16 tasks
  in 23 s. The `agent` type check passes (the step that failed under nono).
- `bun run dev` first stops with `Cannot find dev executable: infisical`: the
  launcher's `DEV_PREFIX_*` entries wrap services in `infisical run`.
- With `DEV_PREFIX_MODE=manual` and the 59 dev secrets passed in the
  environment, the stack starts: migrations run, API on 9000 answers 200,
  console on 4000 answers 302, sandbox on 2000 answers 200.
- Not working in the probe: the agent service on 3838 does not listen; the
  demo fixture fails with "No worker claimed this check within 5 minutes";
  OpenRouter embedding calls return 401. None was compared with a host run.
- Memory: the dev container used 5.7 GiB with the stack running; the three
  services together about 140 MiB.
- Not probed: Claude Code inside the container, a real linked worktree, host
  browser access to the ports, file watching, an egress filter, AWS.

### Second dev container probe: a linked worktree, Claude Code inside (all **ran**)

Setup differences: a real linked worktree mounted at its own path, with the
primary checkout's `.git` mounted at its own path; the unprivileged `node`
user; Claude Code 2.1.337 installed in the image, signed in through the
host's `~/.claude/.credentials.json` mounted read-only into
`CLAUDE_CONFIG_DIR`; the 59 dev secrets and `DEV_PREFIX_MODE=manual` set in
the container's environment at start; ports published on `127.0.0.1`.

- Files are owned by `node` and writable. `git status`, `git log`, and
  `git switch -c` work. `git commit` stops on a missing author identity.
- `bun install` 15 s; `bun run build:all` 16 of 16 in 21 s.
- `claude -p` with the Bash tool ran `ps` and the `agent` type check, both
  exit 0, in 7 s. It warns that the workspace is not trusted, so the
  project's `permissions.allow` entries are ignored.
- `bun run dev --port=9100 --detach` holds 9100, 4100, 2100, and 3938 (the
  agent service listens this time). From the Mac: engine 200, `/app` 200
  after redirects, code sandbox 200.
- `bun run dev:wait` fails: readiness `account=ready fixture=failed`, the
  fixture push returns 400 with a data error. The host stack of the
  same repository reports `fixture=ready`; the two were started at different
  times and the cause was not traced.
- Memory with the stack up: 6.0 GiB in the dev container.
- Not probed: an interactive Claude Code session, the user's Claude
  configuration (CLAUDE.md, skills, hooks, MCP servers), `gh`, AWS, an egress
  filter, file watching from host edits, a token refresh.

### Third probe: nono for Linux inside the container (all **ran**)

nono 0.83.0 `aarch64-unknown-linux-gnu` in the same image; OrbStack kernel
7.2.12; `nono setup --check-only` reports Landlock V10, enforcing V6 rights,
TCP network filtering available. Profile: `extends: node-dev`, the work
directory read-write, `open_port` for the sibling services, an
`allow_domain` list, one `custom_credentials` entry with `env://`.

Stage A, a bare container beside Postgres and Redis:

- `ps` runs. A file in the home directory outside the grants is closed;
  the work directory is writable; the home directory is not.
- Ports in `open_port` (5432, 6379) connect; another local port is refused.
  A listed listen port binds; an unlisted one fails.
- An allowed site answers 200; unlisted sites and a direct connection past
  the proxy fail. `github.com` answers 200: the `node-dev` base allows it.
- Credential proxy with a fake key: the sandbox sees a 64-character
  placeholder; the upstream receives the real value.

Stage B, the `platform` worktree:

- Under nono: `git status` works; Claude Code runs `ps` (exit 0) and is
  refused an unlisted site; the `agent` type check passes once `~/.cache`
  is granted (the memory gate writes there).
- A profile that allows all of `~/.config` is rejected on Linux: Landlock
  has no deny inside an allow, and nono's deny list names paths there.
- `bun run dev --detach` under nono: the stack starts, then the dev-user
  seed fails with `ENOSYS: function not implemented, write` on the `pg`
  socket. An isolated bun script under the same profile queries Postgres
  and Redis without error.
- `bun run dev` without `--detach` under nono: `account=ready`; the engine
  on 9100 and the code sandbox on 2100 listen; the console and the agent
  service do not; the log has `EACCES` on `mkdir` of one more folder in the
  home directory.
  From the Mac: engine 500, `/app` 503, code sandbox 200. Stopped here: the
  missing grants were not chased further.
- Not probed: AWS signing inside the container (it needs the host
  credential chain inside the container, behind nono only), approvals.

Completion pass (all **ran**):

- With `~/.cache`, `~/.npm`, and that folder granted, `bun run dev` under
  nono builds and starts, then the console dev server (Vite) crashes:
  `uv_interface_addresses returned Unknown system error 1`.
- Cause: nono on Linux refuses `socket(AF_NETLINK)`. Under nono
  `os.networkInterfaces()` throws in node and a netlink socket in python
  fails with `EPERM`; without nono both work. It holds with no network
  filter in the profile at all. The nono binary's own text says "UDP, raw
  sockets, and netlink stay denied"; the profile guide names no setting.
- The console's `vite.config.ts` sets `server.host: true`, and Vite then
  lists the network interfaces at start. So this dev server cannot start
  under nono on Linux without a change in that repository.
- `linux.isolate` with `network` and `loopback` is not available in an
  OrbStack container ("namespace isolation ... is not available on this
  host"), and it would make the sibling services unreachable anyway.
- The `ENOSYS ... write` failure of the detached form was not traced.

### Fourth probe: a container on a closed network with a filtering proxy (all **ran**)

Setup: no nono. The agent container and its Postgres, Redis and MinIO share
one network namespace on a Docker network with `internal: true`. A
`mitmproxy` container sits on that network and on a normal one, and is the
only way out; the agent container has `HTTPS_PROXY` set to it. A 40-line
addon reads an allowlist file on every request, refuses other hosts with
403, appends each refused host to a log, passes allowed hosts through
without TLS interception, and intercepts only the hosts that get a header
injected.

- An allowed site answers 200; an unlisted site is refused. A direct
  connection past the proxy fails by name and by address, and outside names
  do not resolve in the agent container.
- A line added to the allowlist file takes effect on the next request with
  nothing restarted.
- Injection with a fake key: the agent sends a placeholder, the upstream
  receives the real value. The agent trusts the proxy CA for that host only.
- `os.networkInterfaces()` and `ps` work.
- `platform`: `bun install` first fails on one package served from a host
  off the list; the refusal log names it; with the host added, install,
  `build:all` (16 of 16) and the `agent` type check pass.
- Claude Code works through the proxy and is refused an unlisted site.
- `bun run dev --detach`: all four services listen; inside the container the
  engine, `/app`, the console, and the code sandbox answer 200. Readiness is
  `account=ready fixture=failed` with the same data error as in the second
  probe, which had an open network.
- From the Mac the dev server answers 200 at the container's address and at
  its `orb.local` name, though the network is internal and no port is
  published. This relies on OrbStack routing.
- Hosts refused during the cycle: `telemetry.vercel.com`, `github.com`,
  `mcp-proxy.anthropic.com`, a Datadog intake host.
- Not probed: AWS, `gh` and git over HTTPS through the proxy, WebSocket and
  non-HTTP protocols, a restart of the proxy under a running agent, real
  Linear.

## Comparison

What was read before the probes:

| Option | setuid `ps` | local services | Docker | AWS local signing | new site |
| --- | --- | --- | --- | --- | --- |
| Host, no confinement | works | works | works | works | n/a |
| Claude Code sandbox | fails; unsandboxed retry | works | excluded, unsandboxed | works, keys readable | works, in the UI |
| Own Seatbelt profile | works with a carve-out | works | works, voids the sandbox | needs the helper | none: build a proxy |
| `sbx` microVM | works (inferred) | host unreachable | own daemon | needs the helper | rule by command; restart unknown |

What the probes ran:

| Requirement | nono on the macOS host | Container + nono inside | Container + filtering proxy |
| --- | --- | --- | --- |
| Agent cannot read outside its grants | yes | yes | yes |
| `ps`, type check | no | yes | yes |
| Postgres and Redis on `localhost` | no, as configured | yes | yes |
| Dev server starts | no | no: netlink refused | yes |
| Dev server reachable from the Mac | not reached | not reached | yes, through OrbStack routing |
| Environment and dev secrets passed in | yes | yes | yes |
| Site allowlist | yes | yes | yes, for every process |
| New site without an agent restart | no | not probed | yes, a line in a file |
| Refused sites are logged | not probed | not probed | yes |
| Key substitution | yes | yes | yes |
| AWS API calls | yes, signing proxy | not probed | not probed |
| AWS locally signed values | no | not probed | not probed |
| Confirmation dialog for a new site | no | no | no |

## Not checked

- `ps`, `bun run dev`, type check under the real Claude Code sandbox, and
  whether it can deny reads of `~/.aws` to sandboxed Bash.
- The AWS helper: `credential_process` against a host-side helper that
  serves an allowlist of profiles. Every fact about it above is **read**.
- An interactive Claude Code session in the container; the user's Claude
  configuration there; `claude setup-token`; a token refresh.
- `gh` and git over HTTPS through the proxy; WebSocket and non-HTTP traffic.
- Tart; granted, aws-sso-util, Leapp, Doppler; Infisical machine identities.
- Memory and start time per `sbx` sandbox; file watching over virtiofs.
- A Docker engine other than OrbStack.
