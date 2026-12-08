# Research: Claude Code under nono on macOS as the default agent sandbox

Date: 2026-12-08. Kind: feasibility. Issue: #758, part of #752. No managed
file changed; the probes ran on the laptop against a throwaway repository.

Versions: `nono` 0.83.0, Claude Code 2.1.332, macOS 27.0.1 (Apple silicon).

Grades: **ran** (a probe was run and its output read), **read** (nono
documentation or CLI help), **inferred**.

## Answer

`nono` can be the default sandbox for agents that Herdr starts in a worktree.
Under the profile below, an interactive `claude` session started, kept its
login, ran tools, committed with git, ran the setup-status hook, started a
sub-agent, and reported its state to Herdr. A write outside the worktree was
refused by the kernel.

Three conditions hold for that answer:

1. The launcher uses `nono run`, not `nono wrap`.
2. The profile is our own. The published `nolabs-ai/claude` pack is not used.
3. The launcher adds two grants for each start: the repository's Git
   administrative directory and the Herdr socket.

Four decisions stay open for #759. They are listed under "Decisions for the
nono ticket".

## How the probes ran

- A new repository with one linked worktree under `~/.herdr/worktrees/`, the
  place where Herdr puts worktrees.
- Shell probes: `nono run ... -- zsh probe.sh`, where each line of the script
  tries one action and prints its exit status. The sandbox policy is the same
  for every descendant process, so a shell shows what an agent's Bash tool
  can do.
- Agent probes: `nono run ... -- claude -p <steps> --permission-mode
  bypassPermissions --model haiku`, and one interactive `claude` in an `hc`
  terminal.
- No probe printed a secret value. Environment probes counted variable names.

## What works (ran)

| Capability | Result |
| --- | --- |
| Login state | Works. See "Login" for which credential is used. |
| `Write` tool in the worktree | Works. |
| `git status`, `git commit`, `git branch` in the linked worktree | Work after the grants below. |
| Write to `$HOME` or to the primary checkout | `Operation not permitted`. |
| Read `~/.zshenv`, `~/.ssh`, `~/.config/secrets`, the primary checkout | `Operation not permitted`. |
| `PreToolUse` hook, setup-status gate | Ran. With a marker `done 1`, `make test` was denied with the gate's message. |
| Sub-agent through the `Agent` tool | Started and returned its output. |
| MCP servers over stdio (`fff`, `memex`) | Connected. |
| MCP servers over HTTPS | Fail under the `developer` network profile; connect when the host is allowed. |
| Toolchain: `mise exec -- node -v`, `bun --version` | Work with the built-in `mise-dev` profile. |
| `gh api` | Works when `~/.config/gh` is readable, or through the credential proxy. |
| `hc ls` from inside | Works when the Herdr socket is granted. |
| Herdr's view of the terminal | `hc` reports the agent as `claude-code`, with `blocked` on the trust prompt and `done` after a turn. |
| Interactive session | The trust prompt, the status line, and one turn with a shell command worked. |

## The profile and the launch command

This profile was the last one probed. It extends the built-in `mise-dev`
profile, which adds the system paths, Homebrew, mise, and the built-in deny
groups for credentials, keychains, browser data, and shell configuration.

```json
{
  "meta": { "name": "herdr-claude" },
  "extends": "mise-dev",
  "groups": { "include": ["git_config"] },
  "workdir": { "access": "readwrite" },
  "filesystem": {
    "allow": ["$HOME/.claude"],
    "allow_file": ["$HOME/.claude.json"],
    "read": [
      "$HOME/.local/bin",
      "$HOME/.local/lib",
      "$HOME/.local/share/herdr-core",
      "$HOME/.agents",
      "$HOME/.config/herdr-worktree-setup",
      "$HOME/Applications/Herdr.app",
      "$HOME/.config/gh"
    ],
    "read_file": ["$HOME/.gitconfig-macos", "$HOME/.gitignore"]
  },
  "environment": {
    "deny_vars": ["*_API_KEY", "*_ACCESS_KEY", "*_ACCESS_KEY_ID", "*_SECRET_ACCESS_KEY", "OSC7577_TOKEN"]
  }
}
```

```sh
nono run --profile herdr-claude --allow-cwd \
  --allow "$(git rev-parse --path-format=absolute --git-common-dir)" \
  --allow-unix-socket "$HOME/.local/state/herdr-core/default/default.sock" \
  -- claude
```

Why each grant is there (each was found by a failed probe, then fixed):

- **The worktree, read and write.** Without `--allow-cwd` and
  `workdir.access`, the working directory is read-only.
- **The Git common directory.** A linked worktree keeps its objects, refs,
  and its own administrative directory in the primary checkout's `.git`.
  Without the grant, every git command fails with `gitfile does not point to
  a valid repository`. The path differs for each repository, so the launcher
  computes it. The setup-status marker lives in the same directory, so the
  gate reads it through this grant.
- **`~/.claude` and `~/.claude.json`.** Without them Claude reports
  `Not logged in` and cannot read `settings.json`, so no hook is in effect.
- **`~/.gitconfig-macos` and `~/.gitignore`.** The `git_config` group covers
  the standard paths only. Our `~/.gitconfig` includes `~/.gitconfig-macos`,
  and git stops with `unable to access` when it cannot read an included file.
- **`~/.local/bin`, `~/.local/lib`, `~/.local/share/herdr-core`,
  `~/Applications/Herdr.app`.** `hc`, `herdr-app`, the hook scripts, and
  `fff-mcp` are found through `~/.local/bin`; without the grant they are
  `command not found`.
- **The Herdr socket.** `hc` inside the sandbox needs it. See the first open
  decision: this grant is also a way out of the sandbox.

## Login (ran)

Claude Code has two credentials on this laptop: an entry in the macOS
keychain, and the file `~/.claude/.credentials.json`.

- Without a keychain grant, `claude` under `nono` logs in with the file. Its
  warning named an earlier end date than the same command outside the
  sandbox (`can end at any time from now until 2026-12-10` against `ends
  between 2026-12-12 and 2026-12-15`). The file holds an older sign-in.
- With `--allow ~/Library/Keychains --bypass-protection ~/Library/Keychains`,
  the warning matched the one outside the sandbox: the keychain entry is
  used.

Not probed: what happens when the file's sign-in ends, and whether a
sandboxed session can renew it. `/login` from inside the sandbox was not run.

## Secrets (ran, read)

**What the agent inherits.** By default `nono` passes the whole parent
environment through. The first probe saw 97 variables, 17 of them with `KEY`,
`TOKEN`, `SECRET`, or `PASSWORD` in the name: every API key that
`~/.zshenv` exports. With the `deny_vars` list above, 4 such names remained,
none of them an API key (session and messaging variables). File access does
not help here: `~/.zshenv` is unreadable inside the sandbox, but its values
are already in the environment.

**A deny list is the weaker form.** A new exported secret with another name
suffix passes through. `environment.allow_vars` clears the environment and
passes only the named variables (read). #759 should use an allow list.

**The credential proxy works.** One probe defined a credential captured from
a host command (`credential_capture` with `gh auth token`) and removed read
access to `~/.config/gh`. Inside the sandbox `GH_TOKEN` was a 64-character
placeholder, not the real token, and `curl https://api.github.com/user`
returned 200: the proxy added the real token on the way out. The supervisor
runs the capture command on the host, outside the sandbox.

**Infisical.** `nono` has no Infisical source of its own (read: it lists
1Password, Bitwarden, Apple Passwords, the keyring, files, environment
variables, and a host command). The host-command source fits: a capture
entry whose command is `infisical secrets get <name> --plain`. The Infisical
CLI is logged in on this laptop. No probe fetched a secret from Infisical,
because no project was named for it.

**The proxy fits HTTP APIs only.** It replaces a token in requests to one
upstream. A secret that a tool reads from the environment and uses in any
other way must be injected as a real environment variable
(`env_credentials`), and then the agent can read it.

## What breaks

- **`nono wrap` with a network profile (ran).** `nono wrap does not support
  proxy mode`. With the network filter turned off, `wrap` passed the same
  shell probes as `run`.
- **HTTPS MCP servers under the `developer` network profile (ran).** The
  profile allows LLM APIs, package registries, GitHub, and documentation
  sites. Other hosts answer `403` from the proxy, and their MCP servers show
  `ERR_PROXY_TUNNEL`. Each host needs an `allow_domain` entry, or the
  network profile must be cleared.
- **MCP servers that keep a login in the keychain (ran).** One HTTPS server
  showed `Needs authentication` with the network open and no keychain grant.
- **The Playwright MCP server (ran, not diagnosed).** `npx
  @playwright/mcp@latest` closed its connection under both network settings.
- **SSH (ran).** Port 22 is refused under the proxy. With the network open,
  `ssh` reaches GitHub and then fails on `~/.ssh/known_hosts`. Git over SSH
  needs the grants that the nono guide describes for an SSH agent socket.
- **`herdr-app` (ran).** It needs its own socket,
  `~/.config/herdr-app/herdr-app.sock`, which the profile does not grant.
- **`ps` (ran).** `/bin/ps: Operation not permitted`.
- **`docker` (ran).** Not found on `PATH` inside the sandbox; not pursued.
- **The browser (read).** `claude /login` needs
  `--allow-launch-services` on macOS. Not run.

## `nono run` or `nono wrap`

`nono run`. It keeps a supervisor process outside the sandbox, and the
supervisor is what provides the network filter, the credential proxy, and the
audit log. `nono wrap` execs the program with no supervisor, so none of those
exist, and it refuses to start when the profile asks for the proxy.

The cost of `run`: one more process per agent, and a session entry under
`~/.local/state/nono`. Herdr still identified the terminal as `claude-code`.

## Why not the `nolabs-ai/claude` pack (read)

The nono guide starts Claude with `nono run --profile nolabs-ai/claude`. That
pack conflicts with this repository:

- It moves `~/.claude.json` to `~/.claude/.claude.json`, leaves a symlink,
  and sets `CLAUDE_CONFIG_DIR`. chezmoi manages `~/.claude.json` through a
  `modify_` script.
- It installs a Claude Code plugin and writes `enabledPlugins` into
  `~/.claude/settings.json`, which chezmoi also manages.
- It grants read and write access to `~/Library/Keychains`, and an extending
  profile cannot remove a grant.

The pack was not installed. Our own profile ran without it.

## Decisions for the nono ticket

1. **The Herdr socket.** With it, an agent can run `hc run` and start a
   terminal outside the sandbox (inferred from what `hc` does; the probe ran
   `hc ls` only). Without it, the agent cannot use `hc` for children, peers,
   or long runs. Choose: grant it and accept that the sandbox then guards
   against accidents and not against a hostile agent, or withhold it and
   lose `hc` workflows inside sandboxed agents.
2. **The keychain.** Without it the agent uses the older file credential.
   With it the agent can ask the keychain for other entries, subject to the
   prompts macOS applies to each item.
3. **GitHub access.** Read access to `~/.config/gh` gives the agent the
   token file. The credential proxy keeps the token outside, at the cost of
   a capture entry in the profile.
4. **The network.** Keep the `developer` profile and add the MCP hosts, or
   clear the network profile and lose the filter.

## What was not probed

- A long session: sign-in renewal, context compaction, session resume.
- `/login`, opening a browser, and LSP plugins.
- A real `make setup` under the sandbox. `seigi.worktree-setup` starts setup
  from Herdr, outside the agent's sandbox, so setup itself is not confined.
- A remote machine and Linux. Linux cannot subtract a denied path from an
  allowed directory (see `docs/research/2026-09-28-revmux-nono.md`).
- OpenCode and Pi under `nono`.
- Fetching a secret from Infisical through the capture command.

## Left on the laptop by the probes

- `~/.config/nono/` (empty `profiles` and `profile-drafts` directories) and
  `~/.local/state/nono/` (session and audit records). `nono` created both on
  first use.
- `~/.herdr/worktrees/nono-probe/`, the throwaway repository. Remove it with
  `rm -r ~/.herdr/worktrees/nono-probe`.
