# herdr-run terminals do not find docker

Date: 2026-12-02. Kind: defect. Machine: mbp2026.

## Task

`make test-ubuntu-herdr` failed before any test ran: `make: docker: No such file or directory`.
The user reports it is the second time. Question: what is it.

## Findings

| # | Fact | Source | Grade |
|---|---|---|---|
| 1 | With `HC_TERMINAL_ID` set, `herdr-run` starts the workload with `hc run --bg … -- bash <script>`. | `home/dot_local/bin/executable_herdr-run:427-431` | read |
| 2 | The generated script only prepends the mise shims to the `PATH` it inherits. | `home/dot_local/bin/executable_herdr-run:93` | read |
| 3 | A terminal started by `hc run -- bash -c …` has `PATH` = mise, cargo, `~/.local/bin`, `/opt/homebrew/{bin,sbin}`, `/usr/bin:/bin:/usr/sbin:/sbin`. `command -v docker` finds nothing. | `hc run --rm --name pathprobe-research -- bash -c 'printf … "$PATH"; command -v docker'` | ran |
| 4 | That `PATH` is byte-identical to the `PATH` of the holder process `herdr-core hold` (pid 2816, parent 1, started Fri Nov 27 11:57:21, the boot time: uptime 5 days). | `ps eww -p 2816`, `uptime` | ran |
| 5 | `docker` exists only at `/usr/local/bin/docker` (symlink into OrbStack.app) and `~/.orbstack/bin/docker`. There is no `/opt/homebrew/bin/docker`. | `ls -la`, `command -v` | ran |
| 6 | `/usr/local/bin` reaches a shell through `/etc/paths` (`path_helper`, login shells). `~/.orbstack/bin` reaches it through `~/.zprofile` and `~/.zshrc`. `~/.zshenv` adds neither. | `/etc/paths`, `home/dot_zprofile:5`, `home/dot_zshrc.tmpl:126`, `home/dot_zshenv.tmpl:18,28` | read |
| 7 | The holder's `PATH` equals the launchd base `PATH` plus exactly what `~/.zshenv` adds, so it was started from a context that ran `.zshenv` only. | comparison of 4 and 6 | inferred |
| 8 | Other Herdr processes have the full `PATH`: `herdr server` (launchd, `zsh -lc`) and `herdr-core connect` (child of Herdr.app, started Dec 1). | `ps eww -p 885`, `-p 2227` | ran |
| 9 | An interactive pane (this session's shell) has the full `PATH`, because its zsh runs the login and interactive startup files. | `echo $PATH` in the agent shell | ran |
| 10 | Three other sessions hit the same wall since the boot and used the same bypass: their launch scripts read `env PATH=… make test-ubuntu`. Labels: `test-ubuntu-my-mac-setup-pre-mortem` (12-01 18:16), `test-ubuntu-own-research-skill` (12-01 21:54), `test-ubuntu-tailscale-cli-717` (12-02 11:56). This session is the fourth. | `~/.cache/herdr-run/<label>.sh` | read |
| 11 | Runs before the boot (10-16, 10-30, 11-09, 11-10) reached docker with a plain `make test-ubuntu`. | `~/.cache/herdr-run/*.log`, `.sh` | read |
| 12 | The failed attempts leave no record: a retry under the same label overwrites the log. | `executable_herdr-run:413` (`rm -f "$log_file" …`) | read |
| 13 | No issue and no `docs/solutions` entry covers this. | `gh issue list --search`, `grep` | ran |

## Verdict on the task's claims

- "In the Herdr pane `PATH` had no docker": true (3).
- "It happens the second time": understated. Four sessions in two days (10).

## Cause

A program started with `hc run -- <program>` inherits the environment of the holder process. The holder
that started at boot on Nov 27 has a `PATH` without `/usr/local/bin` and `~/.orbstack/bin`. `herdr-run`
trusts that `PATH`. Every `herdr-run` workload that needs docker fails until the holder restarts with a
fuller environment. What started the holder at boot, and why with that environment, is not established.

## Options

1. `herdr-run` passes the caller's `PATH` into the launch script.
   - Does: writes `export PATH=<caller PATH>` in place of the mise-only prepend. The caller is the agent shell, which finds docker.
   - Leaves: other `hc run` users (agent children, templates) keep the holder's `PATH`.
   - Could break: a caller with a narrow `PATH` (a launchd job) passes that narrow `PATH`. Today such a caller takes the nohup branch, which already inherits it.
   - Size: one line in `herdr-run`, one test in `tests/bashunit` that owns `herdr-run`.
2. Put docker on the `PATH` every zsh gets: add `~/.orbstack/bin` (or `/usr/local/bin`) in `dot_zshenv.tmpl`.
   - Does: fixes the holder's `PATH` at its next start, and every non-login zsh.
   - Leaves: takes effect only after the holder restarts; rests on inferred fact 7.
   - Could break: `PATH` order for every shell; `.zshenv` is deployment-sensitive.
   - Size: a few template lines, `make test-ubuntu`.
3. Fix how the holder starts, so it gets a login environment.
   - Does: fixes every `hc run` terminal.
   - Leaves: nothing, if the start path is ours.
   - Could break: unknown; the start path is not established and may belong to Herdr upstream.
   - Size: unknown; needs a dig into herdr-core first.
4. Leave it.
   - Does: nothing.
   - Leaves: each agent session loses one failed launch and rediscovers the bypass.
   - Could break: nothing.
   - Size: zero.

## Not verified

- What starts the holder at boot and with which environment (7).
- Whether restarting the Herdr app or the holder changes its `PATH`.
- Whether mbp2021 shows the same.

## Addendum: who starts the holder (checked 2026-12-02)

| # | Fact | Source | Grade |
|---|---|---|---|
| 14 | The holder's environment carries `SSH_CLIENT=100.64.2.45` and `SSH_CONNECTION`, `SHLVL=0`, `HC_RUNTIME=1`, no `LANG`, no `TERM`. | `ps eww -p 2816` | ran |
| 15 | `100.64.2.45` is mbp2021. | `tailscale status` | ran |
| 16 | The machine booted Nov 27 11:55; the holder started 11:57:21. | `who -b`, `ps -o lstart` | ran |
| 17 | A Herdr app reaches another machine with `ssh <host> sh -c '… exec herdr-core connect'`. This machine runs the same command toward mbp2021 and agents. | `pgrep -fl herdr` (pids 81554, 81755) | ran |
| 18 | The local `herdr-core connect` (child of Herdr.app, started Dec 1) has the full `PATH`. | `ps eww -p 2227` | ran |
| 19 | `connect` starts the holder when none runs, and the holder keeps the environment of that first `connect`. | 14, 16, 17 together | inferred |

Cause, completed: the first `herdr-core connect` after a boot creates the holder. After the Nov 27 boot
the first one came from mbp2021 over SSH. sshd ran it through a non-login, non-interactive zsh, which
reads `.zshenv` only. The holder kept that environment. When the local Herdr app connects first, the
holder gets the app's full `PATH`, which matches the runs before the boot (11) that needed no bypass.
