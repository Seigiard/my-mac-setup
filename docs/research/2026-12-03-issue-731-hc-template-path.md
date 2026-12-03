# Research: issue #731 — hc template children exit 127 on the agents VM

Kind: defect. Question from the user: "why `sh`? Can the VM just use zsh?"

Grades: **read** (source or output read), **ran** (command run in this session), **inferred**.

## Findings

| # | Fact | Source | Grade |
| --- | --- | --- | --- |
| F1 | All six templates put a bare program name in `command:`: five run `opencode --standalone`, `reviewer` runs `claude`. | `home/private_dot_config/herdr-core/templates/*.md` frontmatter | read |
| F2 | `hc` runs the template `command` with `sh -c`; this is fixed in hc, not chosen by the repository. | `home/private_dot_config/herdr-core/README.md` ("Verified `hc` facts") | read |
| F3 | The hc `shell` setting (`config.toml`) overrides the shell "for new terminals and keep recovery" — terminals started with no command. Nothing says it changes how a template `command` runs. | `hc --help` | read; effect on templates **inferred** |
| F4 | The `agent` user's login shell on the VM is already zsh. | `getent passwd agent` → `/usr/bin/zsh` | ran |
| F5 | The core runs as transient user unit `hc-serve-53ef0851`, with an `EnvironmentFile` snapshot of the process that first started it. Snapshot: `SHELL=/bin/bash`, `TERM=unknown`, `_=/home/agent/.local/bin/hc`, PATH without `/home/linuxbrew/.linuxbrew/bin`. | `systemctl --user cat hc-serve-53ef0851.service`; `/run/user/1000/hc-serve-53ef0851/environment`; `/proc/23178/environ` | ran |
| F6 | The core started at 2026-11-30 07:52:44, before the first interactive SSH login (10:09). A non-interactive bash context started it, most likely the homelab bootstrap. | `ps -o lstart= -p 23178`; `last agent`; journal of the unit | ran (start time); bootstrap as starter **inferred** |
| F7 | Programs started by the core see `SHELL=/bin/bash`. | `hc run --rm -- sh -c 'echo SHELL=$SHELL'` | ran |
| F8 | `opencode` lives in `/home/linuxbrew/.linuxbrew/bin`; `claude` in `~/.local/bin` (on the core PATH); `/usr/bin/zsh` is on the core PATH. | `command -v`; `hc run --rm -- sh -c 'command -v zsh'` | ran |
| F9 | `zsh -c` inside a core-started program finds `opencode`: zsh reads `~/.zshenv` in every mode, and `~/.zshenv` adds Homebrew to PATH. | `hc run --rm -- sh -c 'zsh -c "command -v opencode"'` → `/home/linuxbrew/.linuxbrew/bin/opencode`; `home/dot_zshenv.tmpl:7-23` | ran |
| F10 | From a bare env, `zsh -c` also resolves `rg` (Homebrew), `node` (mise) and `mise`. So a wrapped child and the tools it starts get the full managed PATH. | `env -i … sh -c 'zsh -c "command -v rg node mise"'` | ran |
| F11 | `~/.profile` and `~/.bashrc` do not add Homebrew; there is no `~/.bash_profile`. A bash login profile would not fix PATH. | `grep linuxbrew ~/.profile ~/.bashrc` (no match) | ran |
| F12 | The hc binary has a step that collects a login environment (`-l` + `env -0`, "profile did not produce a complete environment", `restart_environment`). When it runs and which shell it picks is not documented. | `strings ~/.local/bin/herdr-core` | read; behaviour **unanswered** |
| F13 | No test covers template commands. `tests/bashunit/hc_run_test.sh` covers the `hc-run` wrapper. | `grep` over `tests/` | ran |

## Verdicts on the issue's claims

| Claim | Verdict |
| --- | --- |
| Child exits 127 because `sh -c` cannot find `opencode`. | Confirmed (F1, F2, F5, F8). |
| The core PATH lacks the Homebrew directory. | Confirmed (F5). |
| The core carries the environment it started with. | Confirmed: unit `EnvironmentFile` snapshot (F5). |
| `sh -c` reads no zsh startup file. | Confirmed (F9 shows the contrast). |
| Not verified: where the core's PATH is set on the VM. | Partly answered: snapshot of the first `hc` caller, a bash context at bootstrap time (F5, F6). The exact caller is inferred. |
| Not verified: laptops. | Still unanswered. On macOS the core likely starts from a Ghostty `zsh -l` session, so PATH would hold Homebrew. Not checked. |

## Hidden extra impact (inferred)

Even when the program is found, a child inherits the core PATH and `SHELL=/bin/bash` (F7). Its own shell tool then misses Homebrew and mise tools (`rg`, `node`). This also hits the `reviewer` template, whose `claude` starts fine today. Not observed in a run.

## Options

A. **Wrap every template command in zsh** — `… exec zsh -c 'exec opencode --standalone'` (env prefix stays before `zsh`).
- Does: zsh reads `~/.zshenv`, child gets the full managed PATH on VM and laptops.
- Leaves: the core itself and `hc run <program>` without a template still use the bare PATH.
- Breaks: needs `zsh` on PATH of every machine (true on macOS and VM); `.zshenv` cost per start (~tens of ms). Quoting inside the `command` line.
- Size: 6 one-line edits + README fact update.

B. **Floor: same wrap, only the 5 `opencode` templates.**
- Does: removes the measured 127.
- Leaves: `reviewer` child without Homebrew/mise tools (inferred).
- Breaks: same as A.
- Size: 5 one-line edits.

C. **Fix the core's environment** — start the core from a zsh login env (`zsh -lc 'hc server start'` in bootstrap, or restart it once from a zsh session).
- Does: every program the core starts gets the full PATH, templates or not.
- Leaves: depends on who starts the core first after each reboot; the bootstrap lives outside this repo; F12 behaviour unknown.
- Breaks: a core restart; regresses silently if anything else starts `hc` first.
- Size: small edit outside repo + manual restart; no in-repo guard.

D. **`shell = ["zsh"]` in herdr-core `config.toml`.**
- Does: zsh for terminals started without a command.
- Leaves: template commands still go through `sh -c` (F2, F3 inferred) — likely does not fix the issue.
- Breaks: nothing known.
- Size: one new managed file.

## Proportion (option A)

Heavy part: none — one line per template. The extra file over the floor (reviewer) serves an inferred, unobserved case but costs one line. In proportion.

## Recommendation

A. Optionally C later as defence in depth for non-template `hc run`.

## Follow-up: laptop measurement and VM probes

A laptop note (user-supplied) reported: the macOS core runs under launchd with a bare PATH and `SHELL=/bin/zsh`, yet its children see the full Homebrew/mise PATH. It concluded that hc builds the child environment through a login shell from the core's `$SHELL`, and that option C reduces to "start the core with `SHELL=/usr/bin/zsh`". The Ghostty guess above (laptops verdict) is wrong per that note.

VM probes, each on a separate scratch hc session (`HC_SESSION=probe731*`), started from `env -i` with PATH `~/.local/bin:/usr/local/bin:/usr/bin:/bin`; the default core was not touched (uptime kept growing):

| Probe | Starter | Child PATH | `opencode` | Grade |
| --- | --- | --- | --- | --- |
| P1 | `sh`, `SHELL=/usr/bin/zsh` | starter PATH, verbatim | not found | ran |
| P2 (control) | `sh`, `SHELL=/bin/bash` | starter PATH, verbatim | not found | ran |
| P3 | P1 + `hc server restart` before the run | starter PATH, verbatim | not found | ran |
| P4 | `/usr/bin/zsh -c` (reads `~/.zshenv`), `SHELL=/bin/bash` | (not printed) | `/home/linuxbrew/.linuxbrew/bin/opencode` | ran |

Conclusions:

- On Linux, `SHELL` of the core does not change the child PATH, at start or after restart (P1–P3). The "login shell from `$SHELL`" hypothesis does not hold here. It may hold only for a launchd-started core on macOS (binary strings: `LoginSession`, "Unknown provenance never triggers automatic replacement") — **inferred**.
- On Linux the child PATH is the PATH of whoever ran `hc server start` first (P4 vs P2, F5).
- Option C on the VM therefore means: the starter must have the full PATH (start via `zsh -c`/`zsh -lc`), not just `SHELL=zsh`. Its risk is unchanged: any bare-PATH caller that starts the core first breaks it again silently.
- Option A is unaffected and stays the recommendation.

Scratch state left behind: `~/.local/state/herdr-core/probe731{b,r,s,z}` (removal was denied in-session).
