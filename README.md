# My Mac Setup

Cross-platform dotfiles managed with [chezmoi](https://www.chezmoi.io/).

## Requirements

Check that `python3` is on your `PATH` and reports at least **3.9**. Chezmoi
uses it while applying this repository. This repo does not install it, so a
machine without one is broken rather than merely missing a convenience.

- **macOS** — `/usr/bin/python3` ships behind the Xcode Command Line Tools that
  Homebrew already requires. It is 3.9.6, the oldest interpreter any supported
  environment provides, which is where the 3.9 floor comes from.
- **Linux** — Ubuntu and Debian ship `python3` in a normal install. Minimal
  container images often do not: this repo's own `docker/Dockerfile.ubuntu`
  has to `apt-get install -y python3` for exactly that reason.

## Quick Start (new machine)

### 1. Install Homebrew

Go to https://brew.sh/ and run the install command. Follow its prompt to add Homebrew to your `PATH`.

### 2. Install chezmoi

```sh
brew install chezmoi
```

### 3. Set up the machine's SSH key

The repo is cloned over SSH, so you need a key before chezmoi can pull it. The
managed SSH config expects the key of this machine's role at `~/.ssh/<role>`
(`mbp2026` or `mbp2021`), with no passphrase:

```sh
ssh-keygen -t ed25519 -f ~/.ssh/<role> -N "" -C "SSH <role>"
```

Register the public key on GitHub ([how](https://docs.github.com/en/authentication/connecting-to-github-with-ssh/adding-a-new-ssh-key-to-your-github-account))
and verify it works: `ssh -i ~/.ssh/<role> -T git@github.com`. If the key is
new, also replace the role's public key and `authorized_keys` entries as
described in [`docs/machine-secrets.md`](docs/machine-secrets.md).

### 4. Enroll the machine for secrets (optional)

API keys reach `~/.zshenv` from one age-encrypted file in this repo, decrypted
with a key that lives only on this machine. Without that key chezmoi still
applies; the shell just has no API keys. Enrollment is a two-sided step, done
from an already enrolled laptop: see
[`docs/machine-secrets.md`](docs/machine-secrets.md).

### 5. Bootstrap with chezmoi

One command clones the repo and applies everything:

```sh
chezmoi init --apply git@github.com:Seigiard/my-mac-setup.git
```

chezmoi clones into `~/.local/share/chezmoi` (it reads `.chezmoiroot = home` automatically), prompts for your name, email, and machine role, then:

- Installs Homebrew (if not present)
- Installs CLI tools and apps via Brewfiles
- Installs Oh My Zsh and plugins
- Applies macOS system preferences
- Sets up all configs (zsh, git, starship, yazi, etc.)

On a development machine, point chezmoi at the working checkout instead of the clone, so edits reach `chezmoi apply` without a `git pull` in between:

```sh
git clone git@github.com:Seigiard/my-mac-setup.git ~/Projects/my-mac-setup
chezmoi init --source ~/Projects/my-mac-setup
rm -rf ~/.local/share/chezmoi
```

## Repository checks

Run `make lint` to check shell scripts, YAML files, Markdown YAML frontmatter,
GitHub Actions workflows, spelling, Python, JavaScript and TypeScript formatting,
and the commit history for secrets.
Run `npm ci` first to install the check tools. The secret, workflow, and spelling
checks, and hk itself, are single binaries that `mise` installs at the versions
`mise.toml` names. `make lint-yaml` runs only the YAML
checks: remark-lint-frontmatter-validation validates Markdown frontmatter, and
ESLint with eslint-plugin-yml validates YAML files.
Chezmoi `.tmpl` sources are excluded from these source checks.

`npm ci` installs the git hooks through [hk](https://hk.jdx.dev). Run
`make install-git-hooks` to reinstall them. Before commit, hk runs the matching
checks for staged Markdown and YAML paths, formats staged JavaScript and
TypeScript with oxfmt and staged Python with Ruff, scans the staged change for secrets, and spell-checks the tree. Before push, the whole-project checks run against the
working tree. CI runs the same checks through `make lint`. Add new file patterns
and commands to `hk.pkl` as checks grow. `HK=0 git commit` skips the hooks.

Worktree setup installs these dependencies in new worktrees through `npm ci`.
Run it manually in a worktree that skipped setup. `make lint-shell` runs the shell
checks without npm dependencies.

## Manual Configuration

After running chezmoi, configure these manually:

### Apps

- **SetApp** — Install: Bartender, CleanMyMac, CleanShot X, CloudMounter

### System

- **NextDNS** — [Configure](https://my.nextdns.io)
- **Keyboard Layout** — Add [Seigiard Layout](https://github.com/Seigiard/keyboard-layout)
- **System Settings** — See `macos-settings.md` for manual tweaks

### Worktree setup

T3 Code and Claude Code run the same [worktree-setup CLI](https://github.com/Seigiard/worktree-setup).
Both clients read `~/.config/worktree-setup/config.toml`. T3 waits for setup before
the first turn. See [worktree setup](docs/herdr-worktrees.md) for recovery.

### Membrane workspace clones

T3 fetches `origin` before an agent session exists. For a clone made with
`membrane-operator code pull`, give that fetch a dedicated local session.
Run these commands in the clone after applying chezmoi. Set `workspace` to
the org-workspace ID from `membrane-operator whoami`. Choose a unique session
name per workspace.

```sh
workspace='<org-workspace-id>'
session='<project>-t3-fetch'
plugin=$(node -p 'require(process.env.HOME + "/.claude/plugins/installed_plugins.json").plugins["membrane-operator@membrane.private"].find(p => p.scope === "user").installPath')
node "$plugin/bin/membrane-operator" session start workspace "$workspace" --session "$session" --cwd "$(git rev-parse --absolute-git-dir)"
git config --local --replace-all credential.helper '!exec '"'$(command -v node)' '$HOME/.local/lib/membrane-credential.cjs' '$workspace' '$session'" 'membrane-operator.*credential'
GIT_TERMINAL_PROMPT=0 git fetch --dry-run origin
```

Keep the empty helper entry that Membrane creates to reset the global
credential list. The helper resolves the current user plugin from Claude's
plugin registry. Pushes and other remotes still use the caller's session.
Repeat the local setup if you clone again or Membrane rewrites the helper.
To close the dedicated session, run `node "$plugin/bin/membrane-operator" session stop "$session"`.

### Role-based SSH access

The managed roles and aliases are:

| Role | Host | SSH user | Aliases from the other laptop |
|---|---|---|---|
| `mbp2026` | `mbp2026.tailc9825c.ts.net` | `andrew.b` | `mbp2026`, `mbp2026.local` |
| `mbp2021` | `mbp2021.tailc9825c.ts.net` | `seigiard` | `mbp2021`, `mbp2021.local` |
| `server` | `home.tailc9825c.ts.net` | `seigiard` | `server`, `home.local` |
| `agents` | `10.218.0.10`, through `ProxyJump server` | `agent` | `agents` |

Each laptop holds its own private key at `~/.ssh/<role>`; chezmoi renders
`~/.ssh/config`, the public keys, and the `authorized_keys` matrix from
`home/.chezmoidata/machines.yaml`. The server keeps no outbound key
(ADR-0004); attended git access from it uses a dedicated forwarded session,
`ssh -A server`. The `agents` role is the Incus VM on the server where agents
run. It holds its own key and its own secrets file (ADR-0027);
`Seigiard/homelab` creates the VM and binds the role. Key placement, replacement, and the enrollment of a laptop
for secrets are in [`docs/machine-secrets.md`](docs/machine-secrets.md).

Before accepting a new host-key prompt, run
`ssh-keygen -lf /etc/ssh/ssh_host_ed25519_key.pub` at the destination's local
console and compare its fingerprint with the prompt. The repository does not
manage `known_hosts`.

## Structure

```
home/
├── .chezmoiscripts/          # Install scripts (run by chezmoi)
│   ├── run_onchange_after_1-install-packages.sh.tmpl
│   └── darwin/
│       └── run_once_after_macos-tunes.sh
├── private_dot_config/
│   ├── brewfiles/            # Homebrew packages
│   │   ├── Brewfile          # Cross-platform CLI tools
│   │   └── Brewfile.macos    # macOS apps and casks
│   ├── ghostty/
│   └── yazi/
├── dot_zshenv.tmpl           # Exports API keys from the age-encrypted machine secrets
├── dot_aliases
├── dot_gitconfig.tmpl
└── ...
```

On macOS, Homebrew installs [Keylet](https://github.com/Seigiard/Keylet) for keyboard shortcuts.
Keylet 0.1.1 and later read `~/.config/keylet/settings.json` at launch. This file controls layout
assignments, timing in milliseconds, keyboard options, interception, and Open at login.
Quit Keylet before applying changes with chezmoi, then reopen it. To share changes made in Keylet,
run `chezmoi re-add ~/.config/keylet/settings.json` and commit the updated file.
Grant Accessibility and Input Monitoring on each Mac. If Keylet pauses, click Enable after granting access.
Each Mac keeps its own snapshots for restoring keyboard mappings.
Uninstall Karabiner before enabling Keylet on a Mac that still runs it.

## Usage

```sh
# Update dotfiles from repo
chezmoi update

# Edit a dotfile
chezmoi edit ~/.zshrc

# See what would change
chezmoi diff

# Apply changes
chezmoi apply

# Add a new dotfile
chezmoi add ~/.config/some-app
```

## Platforms

- **macOS** — Full support (apps, system preferences, fonts)
- **Linux** — CLI tools only (via Brewfile)
