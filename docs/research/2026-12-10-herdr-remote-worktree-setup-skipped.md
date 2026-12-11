# Herdr toast "Worktree setup skipped" on a remote machine

Task: two toasts at 21:34 on 2026-12-10, "Worktree setup skipped: Created <path>, but Herdr could not place its setup tab on mbp2026". Kind: defect. The user confirmed that they create worktrees on mbp2026 from the app on mbp2021.

Grades: **read** (source or docs), **ran** (command output), **inferred**.

## Where and why

- The toast is ours: `home/private_dot_config/herdr-app/mods/my-worktree/main.js:250-255`. (read)
- `create()` calls `run("space.new", …)` at line 245 and reads `spaces()` at line 248 with no wait. (read)
- `~/.config/herdr-app/herdr.d.ts`, doc of `run`: "Most commands apply right after the call returns"; `run` returns null, so no id comes back. (read)
- The match condition itself is right. `herdr-app ls` on mbp2021 lists every affected space with `machine: mbp2026` and `folder` equal to the worktree path. Only the moment of the read is wrong. (ran)
- The same early read also misses locally, where the `else` branch passes `space: undefined` and `tab.new` lands in the space just shown. (inferred: the local path works and cannot distinguish the two)
- Deployed mods are the same on both machines: equal md5 of `my-worktree/main.js` and `my-new-agent/palette.js`; Herdr 0.1.21 on both. (ran)

## Since when

- The guard is from 8f0b14f6 (2026-11-04). It is reached only when `argv` is passed. (read)
- f5651319 (2026-11-14) made the no-`argv` path run setup in the first tab. (read)
- 270df37e / PR #762 (2026-12-08) bound Cmd+Shift+N to the palette, which always passes `argv`. From then on the palette reaches the guard for remote machines. (read)
- `New worktree…` in `my-new-menu` and `my-menu` passes no `argv`, so it does not reach the guard. (read; not run remotely)

## Scale

`~/.local/state/herdr-core/default/terminals.json` on mbp2026, terminals since #762 (ran). Remote-started terminals carry a `sh -c 'shell=${SHELL…}'` wrapper.

- Remote, new worktree with claude: 5 of 5 without a setup terminal and without the setup marker: my-mac-setup/crisp-meadow-7126, platform/rapid-stone-8355, platform/lucky-field-f019, my-mac-setup/golden-mesa-461d, platform/warm-stone-cec2.
- Local, new worktree with claude: 14 of 14 have a setup terminal.

Consequences:

- platform: its own `.githooks/post-checkout` copies `.env` files and runs `bun install`. Missing: build (`engine/api/dist`), `CLAUDE.local.md`, `.revmux/profile.md`, `e2e-tests/.env`. (ran, checked on lucky-field and rapid-stone; warm-stone not checked)
- my-mac-setup: no `node_modules`, so repository checks and git hooks lack their tools. (ran for absence; hook failure inferred)
- fresh-base skipped: the three platform worktrees began on the primary checkout's bc83b62873; reflog shows a later fast-forward to origin/main at 3349c135e0. (ran)
- The agent is not warned: no marker means ALLOW in `worktree-setup-guard.ts`. (read)

## Claim verdicts

- "Created <path>": true. (ran)
- "Herdr could not place its setup tab on mbp2026": misleading. The mod never tried; it looked for the space too early. (read + ran)
- "setup skipped": true. (ran)

## Options

1. **Wait for the space (floor).** Poll `spaces()` with `cx.sleep` up to about 10 s, then `tab.new` with the found id; keep the toast for a real timeout. Leaves: agent starts beside setup, as it does locally. Could break: Escape during the wait may end the task and skip setup silently. Size: about 10 lines, one file.
2. **Run setup through `exec` on the remote**, as `git worktree add` already runs. Leaves: no visible log tab. Could break: PATH on the remote, the 10 min cap, lifetime tied to the dialog. Size: medium.
3. **Leave it**, run `herdr-worktree-setup-run <path>` by hand. Leaves everything. Size: none.

Proportion: in proportion. Option 1 is the floor; its heavy part is the wait, and the wait is the fix.

## Not settled

- How long the remote space takes to appear. Settled by one remote run of the fixed mod.
- Whether closing the dialog cancels the task. Same run, pressing Escape.

## Side finding

`my-worktree` passes `machine: this.on` where the stock `worktree` mod passes `this.on ?? ""`. Herdr's notes mention a fixed bug for a local worktree created while a remote terminal is focused; ours may still have it. Not reproduced.
