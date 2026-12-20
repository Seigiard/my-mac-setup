# Agent Setup Inventory

The repository reproduces the selected Claude Code, OpenCode, and Pi setup.
Codex, Gemini CLI, and GitHub Copilot are intentionally out of scope.

## Shared MCP servers in T3 Code

Chezmoi enables the MCP gateway and installs the [server list](../home/dot_t3/agent-mcp.json)
at `~/.t3/agent-mcp.json`. T3 does not import this file automatically.
Standalone clients do not inherit the gateway.

On a new machine or after changing the list, open a default or full-access T3 thread
and ask the agent to sync shared MCP servers from `~/.t3/agent-mcp.json`.

1. Read the environment with `t3_mcp_servers_read` without a project ID.
2. For each missing or changed entry, call `t3_mcp_server_update` with the key as
   `name` and the value as `server`. Leave other servers and project overrides alone.
3. Read the environment again and verify every listed entry matches.

## Skill Ownership

[The upstream skills manifest](../home/private_dot_config/agent-skills/manifest)
is the source of truth for selected upstream skills. `~/.local/bin/skills`
installs them globally under `~/.agents/skills`; its global lock owns those
upstream children at `${XDG_STATE_HOME:-$HOME/.local/state}/skills/.skill-lock.json`.

[The repository-owned skills manifest](../home/private_dot_config/agent-skills/repository-owned)
reserves names managed from `home/private_dot_agents/skills/`. Claude Code
receives symlink adapters under `~/.claude/skills`; OpenCode and Pi discover
`~/.agents/skills` natively. No effective skill name may have both owners.

`code-review` is the default code-review skill for all three clients. This
repository-owned workflow picks a review route, delegates accepted fixes to
fresh `tdd` chain children, and keeps verification with the caller.
The upstream `mattpocock/skills` skill with the same name is excluded from wildcard
installation.

After fixes, `code-review` selects `final` for contained changes and the starting
profile for new review surface. It announces the choice without asking again and
preserves an explicit user-selected profile. A final pass does not claim minor coverage.

`wait-what` is a local, manual rewrite of [Matt Pocock's skill](https://github.com/mattpocock/skills/tree/main/skills/productivity/wait-what).
It restates the last reply briefly and uses the user's wording when the project
has no relevant glossary entry. The manifest excludes the upstream copy.

`better` is explicit-only: Claude Code and Pi receive a manual skill adapter,
while OpenCode receives a command adapter only. It rewrites a prompt with the
"Depth" prompt from Felix Rieseberg's
[How to be more ambitious](https://felixrieseberg.com/how-to-be-more-ambitious-a-tutorial-for-humans-with-models/#depth),
in the form [pi-better](https://github.com/nicobailon/pi-better) gives it.

`handoff` is absent and is not managed. `linear-cli`, not `linear`, is the
selected upstream skill name.

## Skills CLI

Use `skills add <source> [skill...]`, `skills remove <source> [skill...]`,
`skills update [skill...]`, or `skills sync`. `sync` installs every manifest
entry and reports unmanaged or obsolete lock entries with explicit commands to
remove them or preserve them through `skills add`. Before a managed `add` or
`remove`, the wrapper requires a clean chezmoi source branch, pulls it with
`--ff-only`, and refreshes the live manifest. After the local operation, it
captures the manifest with `chezmoi add`, commits only that file, and pushes the
commit. A wildcard may be followed by path exclusions, for example
`skills add mattpocock/skills '*' '!*/in-progress/*'`. After the wildcard
installation, each `!<glob>` removes skills whose upstream `skillPath` matches;
named skills still cannot be mixed with `*`. To drop a whole source, run
`skills remove <source>` with no skill names, or, for a wildcard source, name
every skill the lock records for it; both remove those skills, delete the
manifest line, and delete their dangling Pi links. Removing only some skills
of a wildcard source stays rejected because it cannot produce a durable path
exclusion. `sync` applies declared exclusions but never removes other drift
automatically. Restart Claude Code, OpenCode, and Pi after installation or
discovery configuration changes.
Successful upstream CLI output is hidden by default; use `skills --verbose
<command>` to restore it. Failed commands always replay the captured diagnostics.

## Plugin-Owned Functionality

Portable bare `ce-*` skills replace the former client-specific Compound
Engineering providers.

Browser automation uses the Microsoft `playwright-cli` skill from the shared
manifest and the `playwright-cli` Homebrew formula. The CLI needs a browser on the machine.
The Claude Playwright plugin stays disabled on machines where it is installed.

Claude retains `plugin-dev`, `security-guidance`, and
`typescript-lsp` for non-skill functionality. Its Compound Engineering,
`frontend-design`, and `claude-md-management` plugins are retired
(`claude-md-improver` overlaps with the manifest-installed `improve-claude-md`
skill, which all three agents see; the `/revise-claude-md` command goes with
it). OpenCode does
not install the Compound Engineering plugin or its generated convenience
commands. Pi does not install the Compound Engineering package; its managed
extension list remains the source of truth for non-skill packages.

`open-source-librarian` is the repository-managed Claude agent.
