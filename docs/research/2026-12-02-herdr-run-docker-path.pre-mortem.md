# Pre-mortem: herdr-run passes the caller's PATH

Date: 2026-12-02. Design: `docs/research/2026-12-02-herdr-run-docker-path.md`, option 1.
Status: complete. The owner accepted every recommended guard on 2026-12-02 ("да на все четыре вопроса").

## Design restated

- Changes: the launch script that `herdr-run` writes exports the `PATH` of the process that called `herdr-run`, in place of prepending the mise shims to the `PATH` the new terminal inherits.
- For whom: agents and the user who start workloads through `herdr-run` or `make test-ubuntu-herdr` inside Herdr app terminals on the laptops.
- Stays: the holder's `PATH`, every other `hc run` user, the state files and labels, the detached (`nohup`) branch.

The note lists four options and recommends one. The caller handed over option 1 as the design, so it is not treated as an open choice.

## Delivery map

| Line | Claim | Source | Grade |
|---|---|---|---|
| Runs | `~/.local/bin/herdr-run` on each machine, and the checkout copy that `make test-ubuntu-herdr` calls. The deployed copy equals the checkout copy today. | `Makefile:47`; `diff ~/.local/bin/herdr-run home/dot_local/bin/executable_herdr-run` prints no difference | read, ran |
| Consumers | Claude Code sessions: the Bash tool `PATH` comes from a shell snapshot and holds `/usr/local/bin` and `~/.orbstack/bin`. | `echo $PATH` in this session; process chain `zsh -c source ~/.claude/shell-snapshots/…` | ran |
| Consumers | OpenCode started under the holder has the holder `PATH` in its environment (pid 85629, `HC_TERMINAL_ID=t256`). Its zsh shell tool reads `~/.zshenv` only. | `ps eww -p 85629`; `~/.claude/CLAUDE.md` ("The shell tool runs zsh, except Pi's bash tool") | ran, read |
| Consumers | A zsh that reads only `~/.zshenv` finds docker today, because `~/.cache/zsh/mise-activate.zsh` (written Dec 1 17:25, mise 2026.12.0) holds an absolute `export PATH='…'` on line 18. The strip in `home/dot_zshenv.tmpl` removes line 1 only. | `env -i HOME=$HOME PATH=<holder PATH> zsh -c 'command -v docker'` prints `/usr/local/bin/docker`; `grep -n PATH ~/.cache/zsh/mise-activate.zsh` | ran |
| Consumers | Pi children are started with `hc run … -- pi …`. A bash that starts from the holder `PATH` and reads no startup file does not find docker. | `home/private_dot_agents/skills/hc/SKILL.md:43`; `env -i HOME=$HOME PATH=<holder PATH> bash -c 'command -v docker'` prints nothing | read, ran |
| Consumers | That Pi's bash tool passes Pi's own environment to the command unchanged. | follows from the two lines above and the CLAUDE.md sentence; not run, because no Pi child was live and starting one was outside a read-only run | inferred |
| Consumers | Readers of `herdr-run verdict <label>` and of `~/.claude/shared/long-running-work.md:18`, which sends agents to `herdr-run` for evidence runs. | file | read |
| Delivery | Checkout copy: arrives in a checkout or worktree when its branch contains the merge. 1 of 4 worktrees is behind main today. | `Makefile:47`; `git merge-base --is-ancestor` per worktree | read, ran |
| Delivery | Deployed copy: arrives when the user runs `chezmoi apply`; the agents VM gets it by `chezmoi update`. Git tracks the source file. | project `CLAUDE.md` | read |
| Undo | `git revert`, then apply. The launch script is rewritten on every run, so no old script is reused. | `executable_herdr-run:421` | read |
| Signal | The workload log and `.exit` under `~/.cache/herdr-run`. A retry under the same label deletes the earlier log. Nothing shows that the change arrived except the launch script's own text. | `executable_herdr-run:413`; 461 launch scripts in the directory, each with the shims line | read, ran |
| Built | No code for the design exists. The working tree holds only the research note. | `git status --short` | ran |

Two holders run on this machine: pid 2816 (boot, Nov 27) and pid 10643 (Dec 1 17:30, child of `hc --hc-launchd`). Both have the same narrow `PATH` (`ps eww`, ran).

Unknown: what starts a holder and with which environment (the note's "Not verified"). It keeps the after-delivery check from relying on "docker is found": a holder that restarts with a full `PATH` gives the same reading with and without the change.

## Causes and verdicts, round one

1. **Narrow caller.** Condition: a Pi child started by `hc run -- pi` has the holder `PATH`, and its bash reads no startup file (read, ran, one link inferred). Event: `herdr-run` copies that `PATH` into the launch script. Damage: Pi children still get `docker: No such file or directory` on every Docker workload, after the defect was reported as fixed. **Breaks** at the event: nothing widens a narrow caller `PATH`.
2. **Narrow caller, delayed.** Condition: OpenCode under the holder finds docker only through the frozen `export PATH` in the mise cache; the cache regenerates when the mise binary is newer than it, from whichever zsh starts first (`home/dot_zshenv.tmpl`, ran). Event: after a regeneration from a narrow shell, or after the strip is repaired, OpenCode passes a `PATH` without docker. Damage: as cause 1, for OpenCode children, starting on a day nobody links to this change. **Breaks**, same link as cause 1.
3. **Shims lose first place.** Condition: the caller `PATH` holds `~/.local/share/mise/installs/node/lts/bin` ahead of the shims (ran, this session); `~/Projects/platform` and three sibling checkouts pin Node through `mise.toml` and `.nvmrc` (ran); a Claude Code snapshot `PATH` dates from session start (inferred from the snapshot file name in the process chain). Event: the design writes the caller `PATH` "in place of the mise-only prepend", so the baked install directory wins over the per-directory shim. Damage: a workload whose `--cwd` pins another Node version, or whose pin changed after the session started, runs on the wrong Node, and its verdict is stored as evidence. **Breaks** at the event.
4. **Test passes without the change.** Condition: the detached branch inherits the caller's environment, and the `hc` stub runs the script with its own inherited environment (`tests/bashunit/herdr_run_test.sh`, stub `run` case; read). Event: "one test" that starts `herdr-run` with a `PATH` and reads the workload's `PATH` is green before and after the change. Damage: a later edit that drops the export goes unnoticed, and the defect returns for every agent. **Breaks**: no link stops it.
5. **Old copies stay.** Condition: worktrees whose branch lacks the merge, and the deployed copy before the user's apply (read, ran). Event: those copies still write the old script. Damage: one failed launch per session, then the known `env PATH=…` bypass. **Breaks, minor**: the agent that notices undoes it alone in one action.

Holds:

- Undo leaves nothing behind: the launch script is rewritten on every run (`executable_herdr-run:421`, read).
- Linux, Docker and CI: the detached branch already inherits the caller `PATH`, so exporting it changes nothing there (`executable_herdr-run:453`, read; that docker sits on the default `PATH` on the agents VM is inferred).
- Repeated and nested runs do not grow the `PATH`: the export is absolute (design text, read).
- A `PATH` entry with a space or a quote: every other value in the script is written with `printf %q` (`executable_herdr-run:82-97`, read); holds when the new line uses the same form (inferred, no code yet).

Prior (happen the same way without the change):

- Other `hc run` users (dev stacks, agent children) keep the holder `PATH`; the design names this.
- A failed attempt leaves no record after a retry under the same label (`executable_herdr-run:413`).
- The mise cache freezes a `PATH` into every zsh again: mise 2026.12.0 emits the absolute `export PATH` on line 18, and the strip from #31 removes line 1 only. This also contradicts facts 6 and 7 of the research note as they read today.

## Round two: design plus the round-one guards

Guards applied on paper: shims stay first; a narrow caller still finds docker through "the entries a login zsh has"; the test runs the script under a `PATH` other than the caller's. A fresh child attacked that design. Conditions re-checked here.

6. **A login-zsh probe imports the frozen cache.** Condition: `env -i HOME=$HOME PATH=/usr/bin:/bin zsh -lc 'print $PATH'` returns mise install directories and a version-pinned Claude plugin directory, 3 such entries (ran). Event: the launch script appends another session's entries as "login entries". Damage: for a narrow caller two runs of one label on one commit resolve tools differently, and `.meta` does not record the `PATH`. **Breaks.**
7. **The probe regenerates the mise cache from a narrow shell.** Condition: the cache regenerates in `.zshenv`, before `path_helper`, when the mise binary is newer (`home/dot_zshenv.tmpl`, read); a Pi caller starts no zsh today (inferred). Event: the first `herdr-run` from Pi after a mise upgrade freezes the holder `PATH` into the cache. Damage: every `.zshenv`-only zsh on the machine loses docker until the next mise upgrade. **Breaks** (inferred, not reproduced).
8. **No test oracle for the probe.** Condition: the suite runs every case with `HOME` set to an empty temp directory (`tests/bashunit/herdr_run_test.sh:15-22`, read). Event: a probe test stubs zsh or asserts host files. Damage: the only protection for narrow callers ships untested. **Breaks.**

Result: the login-zsh mechanism is dropped. The narrow-caller guard is restated on the system path list (`/usr/libexec/path_helper`, which reads `/etc/paths` and `/etc/paths.d/*`; `env -i PATH=/usr/bin:/bin /usr/libexec/path_helper -s` prints `/usr/local/bin` first, ran). No shell starts and no user startup file is read.

Also from this round, prior: both holders carry `SSH_CLIENT` and `SSH_CONNECTION` and have no `LANG` and no `TERM` (`ps eww -p 2816`, `-p 10643`, ran). The holders were started from an SSH session. This answers the note's first "Not verified" item in part, and it means `PATH` is not the only gap in an `hc run` terminal.

## Round three: design plus the restated guard

9. **The helper branch runs only where the tests do not look.** Condition: `herdr-run` runs under `/bin/bash` 3.2 on the laptops; `path_helper` is absent on Linux, so the Ubuntu image and the Ubuntu CI job never enter the branch (ran by the child; whether the macOS CI job runs `herdr_run_test.sh` is not verified). Event: bash 4 constructs in the split and de-duplication code fail on the laptop only, and `herdr-run` has no `set -e` (`executable_herdr-run:3`, read). Damage: a narrow caller on a laptop still misses docker while CI is green. **Breaks.**
10. **The test cannot state what the helper must add.** Condition: the helper's output differs per host (ran by the child on two laptops). Event: the test asserts only "caller entries, shims first", which holds when the helper adds nothing. Damage: a broken helper branch passes everywhere. **Breaks.**
11. **How the helper output is consumed is not stated.** Condition: the output is shell code (`PATH="…"; export PATH;`), plus a `MANPATH` line when the caller has one (ran). Event: `eval` inside `herdr-run` replaces its own `PATH` with system directories, and `hc` in `~/.local/bin` is no longer found at line 427. Damage: every launch on macOS fails with "failed to create workload terminal", wide callers included. **Breaks.**
12. **Relative or empty caller entries.** Condition: a caller `PATH` with `.`, `node_modules/.bin`, or an empty entry (inferred; none in this session's `PATH`). Event: the frozen entry resolves in `--cwd`, not in the caller's directory. **Breaks, minor.**

Ruled out: the Docker credential helper under the SSH-started holder. The three bypass runs used `hc run` terminals and ended with exit 0 (`~/.cache/herdr-run/test-ubuntu-*.exit`, ran).

Three rounds have run. The breaks of rounds two and three all sit inside the narrow-caller guard, so they are folded into its wording and its tests in question 1.

## Decisions

The owner answered yes to all four questions. Each guard sentence below is a requirement of the design.

### Guards accepted

1. `herdr-run`, called from a process whose `PATH` lacks `/usr/local/bin`, starts a workload in which `command -v docker` prints `/usr/local/bin/docker` on mbp2026. The entries of the system path list (`/usr/libexec/path_helper`) stand after the caller's entries, each one once. No shell is started. The `PATH` of `herdr-run` itself does not change. When the helper is absent or fails, the script gets the shims and the caller's `PATH`, and the launch continues.
   Answers causes 1, 2, 6, 7, 11: a narrow caller (Pi under `hc run`, OpenCode after the mise cache changes) passes a `PATH` without docker; a login-zsh probe or an `eval` of the helper output would do new damage.
2. A test replaces the helper with a stub that prints one fixed line, and the workload's `PATH` ends with that entry exactly once. With the helper absent or failing, the workload's `PATH` is the shims plus the caller's `PATH` and the launch exits 0. This test passes on macOS under `/bin/bash` 3.2.
   Answers causes 8, 9, 10: the helper branch runs only on macOS, and no host-independent assertion can see it without a stub.
3. In the launch script `~/.local/share/mise/shims` is the first `PATH` entry, ahead of the caller's entries; test 4604 passes unchanged.
   Answers cause 3: a mise install directory in the caller's `PATH` wins over the per-directory shim, and the workload runs on the wrong Node.
4. A test writes the launch script from a process with `PATH` A, executes that script under a different `PATH` B, and the workload prints A's entries.
   Answers cause 4: a test through the detached branch or the `hc` stub is green with and without the change.
5. The PR body says that a worktree gets the change when it merges main, and that `~/.local/bin/herdr-run` gets it at the user's `chezmoi apply`.
   Answers cause 5 (minor): old copies keep the old script for a while.
6. Relative and empty entries of the caller's `PATH` are not written to the launch script.
   Answers cause 12 (minor): such an entry resolves in `--cwd`, not in the caller's directory.

### After delivery

"docker is found" is not a check: a holder that the local Herdr app starts first has the full `PATH`, so it reads the same without the change.

- Checkout route (`make test-ubuntu-herdr` in a checkout or worktree whose branch contains the merge): read `~/.cache/herdr-run/test-ubuntu-<directory>.sh`. With the change, its `export PATH=` line starts with the shims and holds the caller's entries as literal text. Without it, the line ends with `:$PATH`.
- Deployed route (`herdr-run <label> …` after the user's apply): the same reading of `~/.cache/herdr-run/<label>.sh`. `diff ~/.local/bin/herdr-run home/dot_local/bin/executable_herdr-run` printing nothing shows that the apply happened.
- Narrow caller, on a laptop: `env PATH=/usr/bin:/bin:$HOME/.local/bin herdr-run pathprobe --wait -- sh -c 'command -v docker'`, then read `~/.cache/herdr-run/pathprobe.log`. It prints `/usr/local/bin/docker` when guard 1 arrived, and nothing (exit 1) when only the caller's `PATH` is passed or the change is absent. Run it while the holder's `PATH` is narrow (`hc run --rm -- bash -c 'command -v docker'` prints nothing); otherwise use the script reading above.
- Shims: in the same script, the first entry of the `export PATH=` line is `~/.local/share/mise/shims`.

### Risks accepted

None. The owner accepted a guard for every break.

### Implementation

None. No code for the design existed during this run.

### Holds

- Undo leaves nothing behind: the launch script is rewritten on every run (`executable_herdr-run:421`, read).
- Linux, Docker and CI: the detached branch already inherits the caller's `PATH` (`executable_herdr-run:453`, read); that docker is on the default `PATH` where it is used there is inferred.
- Repeated and nested runs do not grow the `PATH`: the export is absolute (design text, read).
- A `PATH` entry with a space or a quote: the script's other values use `printf %q` (`executable_herdr-run:82-97`, read); holds when the new line uses the same form (inferred).
- Docker credential helper in an `hc run` terminal: the three bypass runs ended with exit 0 (ran).

### Minor and prior

- Minor: old copies in worktrees and before apply (guard 5). Minor: relative and empty `PATH` entries (guard 6).
- Prior: other `hc run` users (dev stacks, agent children) keep the holder's `PATH`.
- Prior: a retry under the same label deletes the failed attempt's log (`executable_herdr-run:413`).
- Prior: the mise cache freezes a `PATH` into every zsh again; mise 2026.12.0 emits `export PATH` on line 18 and the strip from #31 removes line 1 only. Facts 6 and 7 of the research note do not hold as written while this lasts.
- Prior: the holder keeps the environment of the first `herdr-core connect` after a boot. After the Nov 27 boot that was an SSH connection from mbp2021 (research note, Addendum, facts 14-19; fact 19 inferred). The holder therefore also lacks `LANG` and `TERM` and carries `SSH_CONNECTION`; this design repairs `PATH` only.
- Prior: on the agents VM the holder's `PATH` lacks linuxbrew and the mise shims, and guard 1 adds nothing on Linux (ran by the round-three child over ssh).

### Unknown

- Whether Pi's bash tool passes Pi's environment to the command unchanged (inferred, not run). If it widens the `PATH` itself, cause 1 does not fire for Pi, and guard 1 protects only OpenCode and other narrow callers.
- Whether the macOS CI job runs `tests/bashunit/herdr_run_test.sh`. If it does not, guard 2's bash 3.2 requirement has only local evidence.
- Whether the holder should get a full environment at its start (option 3 of the note). The owner has not decided; it would remove the cause for every `hc run` terminal.

### Cost

Three rounds, two child agents (about 2 minutes each), about 25 minutes of work in all, not counting the wait for the owner's answers.
