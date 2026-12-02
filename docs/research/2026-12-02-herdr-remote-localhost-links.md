# Research: open a remote pane's localhost links through that machine (#727)

Date: 2026-12-02. Task: https://github.com/Seigiard/my-mac-setup/issues/727 (no comments).
Kind: **change**. Run from the agents VM, in a remote Herdr 2 terminal (`HC_TERMINAL_ID=t14`).
Grades: **read** (source opened), **ran** (command executed), **inferred**.

## Correction (same day, after the owner's objection)

Finding 6, the "link-click hook" verdict, option B and the proportion result
below are **wrong**. They rested on an inferred absence and on a mix-up of two
products. Corrected facts:

- C1. The Herdr app (`herdrdev/herdr-app`) lets a mod take over Ctrl/Cmd-clicks
  on terminal links since **0.1.17 (2026-11-22)**. Changelog: "A mod can take
  over clicks on links and file paths in your terminals. Open localhost links
  through your SSH tunnel…" (#228, #1203).
  Source: https://github.com/herdrdev/herdr-app/blob/master/CHANGELOG.md — **read**.
  PR #1203 merged 2026-11-18 — **ran** (`gh pr view 1203 --repo herdrdev/herdr-app`).
- C2. Contract: `mod.json` declares `"link_handlers":[{"kind":"url","pattern":…}]`;
  the layout root lists the mods in `"link_handlers": [...]`; `link.js` exports
  `handleLink({link, source})`. "The source names the clicked terminal and its
  machine, cwd, pane, tab and space." Return `"handled"` or `"pass"`; 30 s
  limit; an error stops the click and shows a toast. `herdr-app check <mod>`
  validates it.
  Source: `defaults/AGENTS.md` of herdr-app, section "Terminal link handlers" — **read**.
- C3. This repository does not use it yet: `layouts/my-main.json` has no
  `link_handlers`, and no mod has a `link.js` — **ran** (grep).
- C4. A handler can run commands: `exec(cmd, args, {cwd, on, timeout})` and
  `machines()` are in the mod API (same file, lines ~1395–1440) — **read**.
  That an `ssh -L` tunnel started from a handler outlives the 30 s handler
  limit — **inferred**, not run.
- C5. A working prototype of exactly this feature exists: `examples/remote-links`
  in the unmerged PR herdrdev/herdr-app#1193 (SSH SOCKS helper + dedicated
  Chrome profile). Its hook API was replaced by #1203; the helper is reusable
  as a reference — **read** (PR body only).
- C6. Findings 1–4 describe **Sheprd** (`sheprd-labs/sheprd`), a different
  client whose shim is installed on this VM. Sheprd's own PR #1190 says
  "herdr-core has no plugin link handlers". This repository configures
  herdr-app, not Sheprd. Which client the owner clicked in — **unanswered**;
  the issue says "Herdr".
- C7. Version of herdr-app on the laptops — **unanswered** from this VM.
  Evidence: `herdr-app status` on a Mac. Needs ≥ 0.1.17.

Corrected options: **E. Link-handler mod in this repository** (what the issue
asks; `my-links` mod + one line in the layout; matches loopback URLs when
`source.machine` is set, opens an SSH tunnel to that machine, opens the
forwarded URL, passes everything else). Leaves: non-SSH machines; tunnel
lifetime policy to choose. Could break: every Ctrl/Cmd-click passes through the
handler, an error in it stops the click. Size: one small mod, one layout line,
a `herdr-app check` run on a Mac. This is the new recommendation; option B
(upstream request) is void.

## Existing mods (second follow-up)

Found with `gh search code handleLink --filename link.js` and a web search — **ran**.
Facts below are from each README and the files named — **read**; none was run.

| Mod | What it does | Gaps against #727 | Cost |
| --- | --- | --- | --- |
| `ovestokke/herdr-app-ssh-links` (v0.1.0, 2026-11-27, MIT, 0 stars) | Click on a loopback URL in a remote terminal → SSH tunnel → local browser. Passes local terminals and other links. Target from `hc machine ls`, existing ssh config. Error → `notify`, browser stays closed. | Pattern in `mod.json`/`link.js` has no `0.0.0.0`. Machines with `via` or `temporary` are passed. | Prebuilt Go helper from a release (`SHA256SUMS`). Needs herdr-app ≥ 0.1.18. `link.js` is 20 lines. Go source not read. |
| `jeffarese/herdr-remote-open` (2026-11-24, MIT, 1 star) | Clicks plus programs' own opens (`BROWSER`), sign-in callbacks, images, PDFs. | README "Limits": no `0.0.0.0`, no ports < 1024, macOS only. | ~100 KB JS, `python3`; installer edits layouts, `terminal_menu`, and shell startup files on remote machines — conflicts with chezmoi-managed files. |
| `ohblue/herdr-port-forwarder` (2026-11-19, MIT, 0 stars) | Reads remote terminal output, opens `ssh -L` per printed URL, lists tunnels in a panel. | No click handling; local port may differ from the printed one. | Panel block in the layout; reads last 40 lines of remote terminals. |

Recommendation now: adopt `ovestokke/herdr-app-ssh-links`, pinned (ADR-0009),
enabled through `link_handlers` in `layouts/my-main.json`; add `0.0.0.0` by a
pattern change (own copy or upstream request). Unverified: helper source,
ProxyJump path to the agents VM, herdr-app version on the laptops.

## Findings (first pass; see the correction above)

### How it works today

1. The Herdr app (Sheprd) already forwards a remote host's loopback port to the
   user's machine, but only when the agent asks for the page through the app's
   CLI. Shim help: "An address on this host's localhost is forwarded to the
   user's machine first."
   Source: `~/.local/state/herdr/gpui/bin/herdr-gpui --help` — **ran**.
2. The same is stated in the app's skill: "`localhost:PORT` on that host is
   forwarded to the user's machine for you", and `ports open 3000` = "Open a dev
   server in a tab, forwarded when you run on an SSH host".
   Source: `~/.claude/skills/herdr-gpui-browser/SKILL.md:300,501` — **read**.
3. Automatic forwarding needs an SSH endpoint: "automatic localhost forwarding
   currently requires an SSH endpoint (WSL uses its host's localhost
   integration)". Cloud callers get no forwarding.
   Source: same skill, lines 321–323 — **read**.
4. The skill tells the agent to print the URL when the command fails (exit
   1/3/5/8) or is missing. Source: same skill, lines 273–294 — **read**.
5. The app connects to other machines with the system `ssh` (`hc machine add`).
   Source: memex record `rid1_a255f41c…` (session 417fe023, 2026-12-01) — **read**,
   an assistant statement, not re-verified. `machines.yaml` shows both laptops
   hold each other's SSH keys (`home/.chezmoidata/machines.yaml`) — **read**.
   That the Mac-to-Mac link of the occurrence was an SSH endpoint — **inferred**.

### What is missing

6. Nothing in this repository handles a click on a link in a pane. No mod under
   `home/private_dot_config/herdr-app/mods/` subscribes to a link or URL event;
   their imports from `herdr` are `spaces, machines, panes, agents, focused,
   terminals, run, openOverlay, exec, hc, …`.
   Source: `grep -i 'url|link' mods/*/main.js` — **ran**; absence of a hook in
   the mod API itself — **inferred** (the API reference is not on this VM).
7. No instruction owned by this repository tells an agent to open a local page
   through the app instead of printing its URL. The only text is the app-shipped
   skill (finding 2), which loads on its own trigger.
   Source: `grep -i 'herdr-gpui|sheprd|browser open|preview' ~/.claude/CLAUDE.md ~/.claude/shared/*.md` → no match — **ran**.
8. Whether a click on a loopback link in a remote pane is forwarded by the
   current app version: **unanswered**. Checked: the skill and the shim; both
   describe only the agent-initiated path. Evidence that settles it: one click
   on such a link on a Mac, or the app's source/changelog.

### What exists to reuse

9. The app's forwarding (findings 1–3). It works for loopback-only servers,
   because the tunnel ends on the remote host itself.
10. `tailscale serve` pattern, used once for the Paseo daemon: a fixed port
    forwarded from the tailnet to `127.0.0.1`.
    Source: `home/.chezmoiscripts/darwin/run_after_paseo-tailscale-serve.sh` — **read**.
    It is per-port and static; it opens the port to every tailnet peer.
11. Finicky (`home/dot_finicky.js`) rewrites URLs on the clicking Mac. It gets
    the URL only; it does not know which pane or machine the click came from —
    **read** (config), **inferred** (no origin data in the handler signature used here).

### Scale

12. One occurrence, reported in the issue (2026-12-02). No count available:
    the session archive on this VM does not hold the laptops' sessions, and a
    lexical search for `http://127.0.0.1` returned only noise — **ran**
    (`memex search`, since 2026-11-01).

## Verdict on the task's claims

| Claim | Verdict |
| --- | --- |
| A loopback link clicked on another computer opens that computer's loopback | Holds by definition of loopback; the occurrence itself not reproduced. |
| "The only way to see the page was to ask the agent to publish it" | **Wrong.** The agent could run `herdr-gpui browser open localhost:<port>`; the app forwards the port (findings 1–2), given an SSH endpoint. |
| Way 1: Herdr forwards the port through its existing connection | Exists already for agent-initiated opens. Missing only for clicks. |
| Way 2: rewrite host to the tailnet name | Fails for loopback-only servers; needs a per-port `tailscale serve` (finding 10). |
| Way 3: built-in browser proxied through the remote machine | In effect what `browser open` does today (tab + forward). |
| Open question: which way works with loopback-only servers | Ways 1 and 3. |
| Open question: forwarded port lifetime | Unanswered; an app internal. |
| Open question: link-click hook for a plugin in this repository | None found (finding 6, inferred). Click handling is an upstream feature. |

## Options

**A. Instruction (floor).** A rule for agents in the global instructions: show a
local page with `herdr-gpui browser open localhost:<port>`; print the URL only
when the command fails.
- Leaves: links that tools print by themselves (a dev server's own log line);
  hosts connected without SSH.
- Could break: nothing in code; one more always-loaded rule.
- Size: a few lines in one managed doc, plus `chezmoi apply`.

**B. Upstream request.** Ask the Sheprd authors: a click on a loopback link in a
remote pane uses the same forwarding.
- Leaves: everything, until it ships.
- Could break: nothing here.
- Size: one issue in another project; delivery time unknown.

**C. Tailnet rewrite here.** Finicky or a mod rewrites the host to the machine's
tailnet name; `tailscale serve` exposes ports.
- Leaves: loopback-only servers on ports not served; which machine a link
  belongs to is unknown to Finicky.
- Could break: loopback links of the local machine; opens ports to all tailnet peers.
- Size: medium, several files, security review.

**D. Leave it.** Ask the agent to open or publish the page each time.

## Proportion (recommended: A + B)

- Heavy part of the task as written: click interception inside the app. All
  three open questions of the issue concern it (cluster signal). This
  repository cannot build it.
- Cut: option A. It removes the reported occurrence (an agent hands over a
  preview). It leaves out links printed by tools on their own.
- Floor: option A.
- Result: out of proportion for this repository. Question to the owner: is
  click handling worth an upstream request? Pick: A now; B costs one issue.

## Check not run

From this terminal: start a throwaway `python3 -m http.server` and run
`herdr-gpui browser open localhost:<port>`. It settles whether forwarding works
on the user's current connection. Not run: it opens a tab in the user's app.
