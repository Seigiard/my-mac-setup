// Workspace spaces: repositories, with their checkouts and worktrees,
// grouped by machine when more than one is known. Each expanded space shows its
// Git counts, pull-request state and its most urgent agent state, then
// its agents: name, time in their state and what they are doing. Click to
// switch, right-click for its menu, drag to reorder.

import { View, div, image, svg } from "gpui-kit";
import { v_flex, h_flex, ScrollHandle, HoverCard } from "gpui-base";
import {
  spaces,
  machines,
  panes,
  agents,
  terminals,
  run,
  openOverlay,
  exec,
  hc,
  theme,
  shared,
  setShared,
  watchFolder,
  window,
  setAgentOrder,
  props,
} from "herdr";
import { narrow, place, monoFont, initials, base, agentTask, agentStep, duration, faint } from "./shared.js";
import { SAMPLE, readSample } from "./metrics.js";
import { nextOrigins } from "./origins.js";
import { createAttention } from "./attention.js";
import { buildSidebar, childStatus, needsYou, setupFailed, workingFirst } from "./tree.js";

// The grid: ▾ in the margin, badges and machine icons in column 1, names in column 2.
// EDGE: a row's padding on both sides.
const EDGE = 6;

const BADGE_X = EDGE;

const BADGE_W = 20;

// One gutter everywhere: the edge, the gap after a badge, and the space
// between the last visible mark and the right edge.
const NAME_X = BADGE_X + BADGE_W + EDGE;

// A 22 px icon button holds a 14 px icon; a row ending in one pulls its
// padding in by the difference, so the icon, not the button, sits on EDGE.
const BUTTON = 22;

const BUTTON_PR = EDGE - (BUTTON - 14) / 2;

// Agents and worktrees start under the middle of their space's badge.
const CHILD_X = BADGE_X + 10;

// Their icon, and the gap that puts their text on the name column.
const ICON = 13;

const ICON_GAP = NAME_X - CHILD_X - ICON;

const STEP = 14;

// A machine header's fold arrow and icon, before its name on the name column.
const FOLD_W = 11;

const MACHINE_ICON = 14;

// A row's state glyph sits at the right of a slot this wide, its mark on the edge.
const GLYPH = 14;

// The type scale: every text size and weight the sidebar draws.
const TEXT = { body: 13, meta: 12, small: 11, tiny: 10 };

const WEIGHT = { semibold: 600, bold: 700 };

// The spacing scale: every padding, margin and gap that is not on the grid above.
const SPACE = { hair: 1, xs: 2, sm: 4, md: 6, lg: 8, xl: 12 };

const RADIUS = { sm: 4, md: 6, lg: 8 };

// A machine header's icon, a file in this mod's folder. A name listed here wins;
// other names match the rule my-agents uses: a Mac is a laptop, the rest are servers.
const MACHINE_ICONS = {
  agents: "server",
  mbp2026: "laptop",
};

function machineIcon(machine) {
  if (!machine) return "mods/workspace-chrome/monitor.svg";
  const name = MACHINE_ICONS[machine] ?? (/mbp|mac/i.test(machine) ? "laptop" : "server");

  return `mods/my-spaces/${name}.svg`;
}

// How often a machine's load is sampled.
const METRICS_EVERY = 5000;

const where = (s, ps) => JSON.stringify([s.machine ?? null, place(s, ps)]);

// Changes made outside Herdr (an editor's save, a commit in another app): looked
// for this often, in repos the list shows, while the window is in front.
const FALLBACK = 60000;

const PR_FALLBACK = 120000;

const CHECK_RUN_FAIL = new Set(["FAILURE", "TIMED_OUT", "STARTUP_FAILURE", "ACTION_REQUIRED"]);

const CHECK_RUN_NEUTRAL = new Set(["SKIPPED", "CANCELLED", "NEUTRAL", "STALE"]);

const STATUS_FAIL = new Set(["FAILURE", "ERROR"]);

function normalizeCheck(check) {
  if (check?.__typename === "CheckRun") {
    if (check.status !== "COMPLETED") return "pending";

    if (check.conclusion === "SUCCESS") return "pass";

    if (CHECK_RUN_FAIL.has(check.conclusion)) return "fail";

    if (CHECK_RUN_NEUTRAL.has(check.conclusion)) return "neutral";

    return "neutral";
  }

  if (check?.__typename === "StatusContext") {
    if (check.state === "SUCCESS") return "pass";

    if (STATUS_FAIL.has(check.state)) return "fail";

    return "pending";
  }

  return "neutral";
}

function summarizeChecks(rollup) {
  const counts = { pass: 0, fail: 0, pending: 0, neutral: 0 };

  for (const check of Array.isArray(rollup) ? rollup : []) counts[normalizeCheck(check)] += 1;
  const relevant = counts.pass + counts.fail + counts.pending;
  let state = "none";

  if (counts.fail > 0) state = "fail";
  else if (counts.pending > 0) state = "pending";
  else if (counts.pass > 0) state = "pass";

  return { pass: counts.pass, fail: counts.fail, pending: counts.pending, relevant, state };
}

function prGlyph(state) {
  return { merged: "◆", closed: "⊘", draft: "◌", checks_failed: "⊗", checks_pending: "◐", open: "●" }[state] ?? "●";
}

function prLabel(state) {
  return { merged: "MERGED", closed: "CLOSED", draft: "DRAFT" }[state] ?? null;
}

// A review never shows as a word. A light ✓ means one of two: the pull request
// is approved, or its checks pass; a heavy ✔ means both. Requested changes
// show a red ! instead of either check. Pending or failing checks keep their
// own mark before it ("…✓ 21/25", "✗! 3/25"). With no checks there is nothing
// left to pass, so an approval alone is heavy. A review not given yet is the
// usual state of an open pull request and shows nothing.
const LIGHT_CHECK = "✓";

const HEAVY_CHECK = "✔";

const CHANGES_MARK = "!";

// The checks' parts: their state's mark, the review mark after it ("light",
// "heavy", "changes" or null), and the count. Null when there is nothing to show.
function checksLabel(checks, review) {
  const approved = review === "APPROVED";
  const changes = review === "CHANGES_REQUESTED";

  if (!checks || checks.state === "none" || checks.relevant === 0)
    return changes ? { mark: "", check: "changes", count: "" } : approved ? { mark: "", check: "heavy", count: "" } : null;
  const passed = checks.state === "pass";
  const mark = { fail: "✗", pending: "…" }[checks.state] ?? "";
  const check = changes ? "changes" : passed && approved ? "heavy" : passed || approved ? "light" : null;
  const numerator = checks.state === "fail" ? checks.fail : checks.pass;

  return { mark, check, count: `${numerator}/${checks.relevant}` };
}

// One meta line: the parts that are present, with a dot only between two of them.
function dotted(parts, t) {
  return parts.filter(Boolean).flatMap((part, i) => (i ? [div().flex_none().text_color(t.dim).child("·"), part] : [part]));
}

// "2 sub-agents · 1 command": the kinds that are present.
function childrenTitle(subs) {
  const commands = subs.filter((sub) => sub.status === "command").length;

  return [
    [subs.length - commands, "sub-agent"],
    [commands, "command"],
  ]
    .flatMap(([n, word]) => (n > 0 ? [`${n} ${word}${n === 1 ? "" : "s"}`] : []))
    .join(" · ");
}

// Agent state ages, published by my-agents.
const AGENT_META_KEY = "my-agents.meta";

const ATTENTION_KEY = "my-agents.attention";

const ATTENTION_TOGGLE_KEY = "my-agents.attention.toggle";

// space -> { repo, main, linked }: its remembered repository role.
const ORIGINS_KEY = "my-spaces.origins";

// The Needs you rows, published by the sidebar's list for its own copy in the
// block below it (layout props { section: "needs-you" }).
const NEEDS_YOU_KEY = "my-spaces.needs-you";

function programIcon(p, size, color) {
  if (!p?.icon) return null;

  return p.tint ? svg(p.icon).size(size).flex_none().text_color(color) : image(p.icon).w(size).h(size).flex_none();
}

export default class Spaces extends View {
  init(_props, cx) {
    // The Needs you block only draws what the list publishes: no Git, no
    // pull requests, no attention state of its own.
    this.section = props()?.section ?? null;

    if (this.section === "needs-you") {
      cx.timer.every(30000, (cx) => cx.notify());

      return;
    }

    const savedAttention = JSON.parse(localStorage.getItem(ATTENTION_KEY) ?? "null");
    this.attention = createAttention(savedAttention);
    this.savedAttention = JSON.stringify(savedAttention);
    this.attentionToggleStartedAt = Date.now();
    this.lastAttentionToggle = null;
    this.git = {}; // where() -> Git metadata, null: not a repo
    this.checked = {}; // where() -> when it was last looked at
    this.unsure = new Set(); // where()s git couldn't answer for (a machine away)
    this.pending = new Set(); // where()s to look at next
    this.pr = {}; // where() -> PR metadata, null: no PR or unavailable
    this.prChecked = {}; // where() -> when the last PR lookup was queued
    this.prPending = new Set(); // where()s to look at next
    this.busy = {}; // pane -> an agent working or a program in front of its shell
    this.ready = {}; // machine -> its layout was readable at the last look
    this.at = {}; // space -> its where() at the last look
    this.watching = new Set(); // local repos' git folders
    // Spaces made while this runs wait (at most a moment) for their git, so a
    // worktree appears under its repo instead of jumping there.
    this.shown = new Set(spaces().map((s) => s.id));
    this.born = {};
    this.pressed = null;
    this.over = null;
    this.machines = [];
    this.reconnecting = JSON.parse(localStorage.getItem("machines.reconnecting") ?? "{}");
    this.scroll = ScrollHandle.new();
    this.origins = shared(ORIGINS_KEY) ?? {};

    for (const state of Object.values(this.reconnecting)) state.busy = false;
    this.folded = new Set(JSON.parse(localStorage.getItem("machines.folded") ?? "[]"));
    this.publishedOrigins = JSON.stringify(shared(ORIGINS_KEY) ?? {});
    this.metrics = new Map(); // machine name (null here) -> { cpu, mem, stat }
    this.sampling = false;
    this.refreshMachines(cx);
    this.sample(cx);
    cx.timer.every(METRICS_EVERY, (cx) => this.sample(cx));
    // Ages are shown in minutes.
    cx.timer.every(30000, (cx) => cx.notify());
    cx.timer.every(15000, (cx) => this.refreshMachines(cx));
    // `git status` walks the whole tree, on another machine a process there:
    // only when its answer could have changed (see `due`).
    cx.timer.every(250, (cx) => this.checkNew(cx));
  }

  checkNew(cx) {
    const now = Date.now();
    const sp = spaces();

    for (const s of sp) if (!this.shown.has(s.id)) this.born[s.id] ??= now;
    const ps = panes();
    const due = this.due(now, sp, ps);

    if (due.size) this.refreshGit(due, cx);
    this.publishOrigins();
    const prDue = this.prDue(now, sp, ps);

    if (prDue.size) this.refreshPR(prDue, cx);

    if (sp.some((s) => !this.shown.has(s.id))) cx.notify();
  }

  refreshOrigins(sp, ps) {
    const live = {};

    for (const s of sp) {
      const g = this.git[where(s, ps)];
      live[s.id] = g ? { repo: g.repo, main: g.main, linked: g.linked } : null;
    }

    const layouts = new Map(machines().map((machine) => [machine.name ?? null, machine.layout]));

    const held = Object.entries(this.origins)
      .filter(([id, origin]) => {
        if (id in live || !origin?.repo) return false;
        const [machine] = JSON.parse(origin.repo);

        return layouts.has(machine) && layouts.get(machine) !== "ready";
      })
      .map(([id]) => id);

    this.origins = nextOrigins(this.origins, live, held);
  }

  // Written only when it changed: every write re-renders every mod.
  publishOrigins() {
    const encoded = JSON.stringify(this.origins);

    if (encoded === this.publishedOrigins) return;
    this.publishedOrigins = encoded;
    setShared(ORIGINS_KEY, this.origins);
  }

  prDue(now, sp, ps) {
    if (!window().active) return new Set();
    const due = new Set();

    for (const s of sp) {
      const key = where(s, ps);
      const g = this.git[key];

      if (!g?.branch || g.detached || this.folded.has(JSON.parse(key)[0])) continue;

      if (now - (this.prChecked[key] ?? 0) > PR_FALLBACK) due.add(key);
    }

    return due;
  }

  // Places whose git could have changed: new ones (a new space, a cd), where a
  // command or an agent's turn just ended (a checkout, a commit, edits), those on
  // a machine that is back, and repos in view whose fallback is due.
  due(now, sp, ps) {
    // Moved there: what it knew of that place may be old.
    const at = {};

    for (const s of sp) at[s.id] = where(s, ps);
    const keys = new Set(Object.values(at).filter((k) => JSON.parse(k)[1]));
    const due = new Set([...keys].filter((k) => !(k in this.git)));

    for (const [id, k] of Object.entries(at)) if (this.at[id] && this.at[id] !== k && keys.has(k)) due.add(k);
    this.at = at;
    const spaceOf = {};

    for (const s of sp) for (const t of s.tabs ?? []) spaceOf[t.id] = s;
    const busy = {};

    for (const p of ps) {
      if (!p.terminal || !spaceOf[p.tab]) continue;
      busy[p.pane] = p.status === "working" || !(p.program?.shell || p.program?.agent);

      if (this.busy[p.pane] && !busy[p.pane]) this.sameRepo(at[spaceOf[p.tab].id], keys).forEach((k) => due.add(k));
    }

    this.busy = busy;

    for (const m of machines()) {
      const ready = m.layout === "ready";

      if (ready && this.ready[m.name] === false) for (const k of keys) if (JSON.parse(k)[0] === m.name) due.add(k);
      this.ready[m.name] = ready;
    }

    if (window().active) {
      for (const k of keys) {
        const asks = this.git[k] || this.unsure.has(k);

        if (asks && !this.folded.has(JSON.parse(k)[0]) && now - (this.checked[k] ?? 0) > FALLBACK) due.add(k);
      }
    }

    return due;
  }

  // `key` and the other places in its repo (a commit there moves their ahead/behind).
  sameRepo(key, keys) {
    const repo = this.git[key]?.repo;

    return [key, ...(repo ? [...keys].filter((k) => this.git[k]?.repo === repo) : [])];
  }

  // CPU and memory of this computer and every connected machine, while the window is in front.
  sample(cx) {
    if (this.sampling || !window()?.active) return;
    this.sampling = true;
    const names = [null, ...this.machines.filter((m) => m.state === "connected").map((m) => m.name)];
    cx.spawn(async (cx) => {
      for (const on of names) {
        try {
          const r = await exec("sh", ["-c", SAMPLE], { on, timeout: 4000 });

          if (r.code !== 0) continue;
          const previous = this.metrics.get(on);
          const reading = readSample(r.stdout, previous);

          if (!reading) continue;
          this.metrics.set(on, { ...reading, cpu: reading.cpu ?? previous?.cpu ?? null });
        } catch {
          /* A machine away: keep its last reading. */
        }
      }

      this.sampling = false;
      cx.notify();
    });
  }

  refreshMachines(cx) {
    cx.spawn(async (cx) => {
      try {
        const r = await hc(["machine", "ls", "--json"]);

        if (r.code === 0) this.machines = (JSON.parse(r.stdout).machines ?? []).filter((m) => !m.temporary);
      } catch {}

      cx.notify();
    });
  }

  rebuilt(machine) {
    return machine?.state === "unreachable" && /^a different core answers there \("[^"]+"\)$/.test(machine.why ?? "");
  }

  reconnect(machine, cx) {
    const name = machine.name;

    if (this.reconnecting[name]?.busy) return;
    const state = (this.reconnecting[name] ??= { machine, removed: false });
    state.busy = true;
    state.error = null;
    localStorage.setItem("machines.reconnecting", JSON.stringify(this.reconnecting));
    cx.notify();
    cx.spawn(async (cx) => {
      try {
        const ask = async (args) => {
          const r = await hc([...args, "--json"]);

          if (r.code !== 0) {
            let error;

            try {
              error = JSON.parse(r.stdout || r.stderr).error?.message;
            } catch {}

            throw new Error(error || r.stderr || r.stdout || "Couldn't connect.");
          }
        };

        if (!state.removed) {
          await ask(["machine", "rm", name]);
          state.removed = true;
          localStorage.setItem("machines.reconnecting", JSON.stringify(this.reconnecting));
        }

        const args = ["machine", "add"];

        if (machine.via) args.push("--via", machine.target);
        else args.push(machine.target);
        args.push("--name", name);

        if (machine.session) args.push("--session", machine.session);

        if (machine.temporary) args.push("--temp");
        await ask(args);
        this.folded.delete(name);
        localStorage.setItem("machines.folded", JSON.stringify([...this.folded]));
        delete this.reconnecting[name];
      } catch (e) {
        state.error = String(e.message ?? e);
        state.busy = false;
      }

      localStorage.setItem("machines.reconnecting", JSON.stringify(this.reconnecting));
      this.refreshMachines(cx);
      cx.notify();
    });
  }

  // One look at a time, each place once however often it was asked for meanwhile.
  refreshGit(keys, cx) {
    for (const k of keys) this.pending.add(k);

    if (this.refreshing) return;
    this.refreshing = true;
    cx.spawn(async (cx) => {
      while (this.pending.size) {
        const keys = [...this.pending];
        this.pending.clear();

        for (const key of keys) await this.check(key, cx);
      }

      const used = new Set(
        Object.values(this.git)
          .filter(Boolean)
          .map((g) => JSON.parse(g.repo))
          .filter(([on]) => !on)
          .map(([, repo]) => repo),
      );

      for (const repo of this.watching) if (!used.has(repo)) this.watching.delete(repo);
      this.refreshing = false;
      cx.notify();
    });
  }

  refreshPR(keys, cx) {
    for (const key of keys) {
      this.prPending.add(key);
      this.prChecked[key] = Date.now();
    }

    if (this.prRefreshing) return;
    this.prRefreshing = true;
    cx.spawn(async (cx) => {
      while (this.prPending.size) {
        const keys = [...this.prPending];
        this.prPending.clear();

        for (const key of keys) await this.checkPR(key);
      }

      this.prRefreshing = false;
      cx.notify();
    });
  }

  // One place's git: branch, counts and its repo.
  async check(key, cx) {
    const [on, cwd] = JSON.parse(key);
    this.checked[key] = Date.now();
    this.unsure.delete(key);

    try {
      // No optional locks: a status that touched the index would wake the watch again.
      // Writes nothing under .git (index lock, fsmonitor cookie): watch() would wake on it.
      const r = await exec(
        "git",
        ["--no-optional-locks", "-c", "core.fsmonitor=false", "status", "--porcelain=v2", "--branch", "--untracked-files=all"],
        { cwd, on },
      );

      if (r.code !== 0) {
        // Only git's own "no" is remembered as no repo; anything else is asked again.
        if (!/not a git repository/i.test(r.stderr)) this.unsure.add(key);
        this.git[key] = null;
        this.pr[key] = null;

        return;
      }

      // The repo's own .git folder names it; a worktree's top differs from it.
      const paths = await exec("git", ["rev-parse", "--show-toplevel", "--path-format=absolute", "--git-common-dir", "--git-dir"], {
        cwd,
        on,
      });

      const [top = "", repo = "", gitDir = ""] = paths.stdout.trim().split("\n");
      const main = repo.endsWith("/.git") ? repo.slice(0, -5) : repo;
      const name = main === repo ? base(repo).replace(/\.git$/, "") : base(main);
      const previous = this.git[key];
      const marker = await exec("cat", [`${gitDir}/herdr-worktree-setup`], { cwd, on });

      const info = {
        name,
        branch: null,
        detached: false,
        oid: null,
        pull: 0,
        push: 0,
        conflicts: 0,
        staged: 0,
        unstaged: 0,
        untracked: 0,
        repo: JSON.stringify([on, repo]),
        main,
        linked: repo !== `${top}/.git`,
        setupFailed: marker.code === 0 && setupFailed(marker.stdout),
      };

      for (const line of r.stdout.split("\n")) {
        if (line.startsWith("# branch.head ")) {
          const branch = line.slice(14);
          info.detached = branch === "(detached)";
          info.branch = info.detached ? "detached" : branch;
        } else if (line.startsWith("# branch.oid ")) {
          const oid = line.slice(13);
          info.oid = oid;
        } else if (line.startsWith("# branch.ab ")) {
          const [a, b] = line.slice(12).split(" ");
          info.push = Math.max(parseInt(a, 10) || 0, 0);
          info.pull = Math.max(-(parseInt(b, 10) || 0), 0);
        } else if (line.startsWith("u ")) {
          info.conflicts += 1;
        } else if (line.startsWith("? ")) {
          info.untracked += 1;
        } else if (line.startsWith("1 ") || line.startsWith("2 ")) {
          const xy = line.split(" ")[1] ?? "..";

          if (xy[0] !== ".") info.staged += 1;

          if (xy[1] !== ".") info.unstaged += 1;
        }
      }

      if (info.detached && /^[0-9a-f]{7,40}$/i.test(info.oid ?? "")) info.branch = info.oid.slice(0, 7);

      this.git[key] = info;

      if (!on) this.watch(repo, cx);

      const changed =
        !previous ||
        ["branch", "oid", "pull", "push", "conflicts", "staged", "unstaged", "untracked"].some((field) => previous[field] !== info[field]);

      if (changed) {
        if (previous?.branch !== info.branch || previous?.detached !== info.detached) {
          this.pr[key] = null;
        }

        if (info.branch && !info.detached) this.refreshPR(new Set([key]), cx);
      }
    } catch {
      // Couldn't ask (the machine is away): keep what it showed, look again later.
      this.git[key] ??= null;
      this.unsure.add(key);
    }
  }

  async checkPR(key) {
    const g = this.git[key];

    if (!g?.branch || g.detached) {
      this.pr[key] = null;

      return;
    }

    const [on, cwd] = JSON.parse(key);
    const branch = g.branch;

    try {
      const r = await exec("gh", ["pr", "view", "--json", "number,state,isDraft,reviewDecision,statusCheckRollup"], { cwd, on });

      if (this.git[key]?.branch !== branch) return;

      if (r.code !== 0) {
        if (/no pull requests found/i.test(r.stderr ?? "")) this.pr[key] = null;

        return;
      }

      let raw;

      try {
        raw = JSON.parse(r.stdout);
      } catch {
        return;
      }

      if (!raw || !Number.isInteger(raw.number)) {
        return;
      }

      const checks = summarizeChecks(raw.statusCheckRollup);
      let state = String(raw.state ?? "OPEN").toLowerCase();

      if (state === "open") {
        if (raw.isDraft) state = "draft";
        else if (checks.state === "fail") state = "checks_failed";
        else if (checks.state === "pending") state = "checks_pending";
      }

      this.pr[key] = {
        number: raw.number,
        state,
        review: raw.reviewDecision || null,
        checks,
      };
    } catch {
      /* Keep the previous row and try again on the next sweep. */
    }
  }

  watch(repo, cx) {
    if (this.watching.has(repo)) return;
    this.watching.add(repo);
    cx.spawn(async (cx) => {
      try {
        while (this.watching.has(repo)) {
          await watchFolder(repo);
          const mine = JSON.stringify([null, repo]);

          if (this.watching.has(repo))
            this.refreshGit(
              Object.keys(this.git).filter((k) => this.git[k]?.repo === mine),
              cx,
            );
        }
      } catch {
        this.watching.delete(repo);
      }
    });
  }

  menu(w) {
    // A popup is as tall as its items; height is only the most.
    openOverlay({ mod: "my-menu", kind: "popup", width: 200, height: 260, props: { tab: "space", target: { id: w.id } } });
  }

  // Spaces keep their order; grouped() nests repository checkouts below one header.
  ordered() {
    const sp = spaces(),
      ps = panes();

    this.refreshOrigins(sp, ps);
    const ready = (w) => this.shown.has(w.id) || where(w, ps) in this.git || Date.now() - (this.born[w.id] ??= Date.now()) > 1500;

    for (const w of sp) if (!this.shown.has(w.id) && ready(w)) this.shown.add(w.id);

    const list = sp
      .map((w, i) => {
        const key = where(w, ps);

        return { w, i, key, g: this.git[key] ?? null, origin: this.origins[w.id] ?? null };
      })
      .filter((r) => this.shown.has(r.w.id));

    return list;
  }

  // The rows, under a header per machine once one isn't this computer.
  grouped(t, collapsed) {
    const rows = this.ordered();
    this.spaceScrollIndex = new Map();
    this.spaceScrollCount = 0;
    const raw = agents();
    this.attention.observe(raw);
    const attentionToggle = shared(ATTENTION_TOGGLE_KEY);

    if (attentionToggle?.at > this.attentionToggleStartedAt && JSON.stringify(attentionToggle) !== this.lastAttentionToggle) {
      this.attention.toggleUnread(attentionToggle.address);
      this.lastAttentionToggle = JSON.stringify(attentionToggle);
    }

    const encodedAttention = JSON.stringify(this.attention.snapshot());

    if (encodedAttention !== this.savedAttention) {
      localStorage.setItem(ATTENTION_KEY, encodedAttention);
      this.savedAttention = encodedAttention;
    }

    const crew = {
      list: raw.map((a) => ({ ...a, status: this.attention.statusOf(a) })),
      byAddress: new Map(terminals().map((k) => [k.address, k])),
      meta: shared(AGENT_META_KEY) ?? {},
      now: Date.now(),
    };

    const byId = new Map(rows.map((r) => [r.w.id, r]));
    const byAgent = new Map(crew.list.map((a) => [a.address, a]));
    const agentsBySpace = Object.fromEntries(rows.map((r) => [r.w.id, this.spaceAgents(r.w, crew).map((a) => a.address)]));

    // Working agents come first in their space, so they are not below a long idle list.
    const groups = workingFirst(
      buildSidebar(
        rows.map((r) => ({ id: r.w.id, name: r.w.name, machine: r.w.machine ?? null, origin: r.origin })),
        agentsBySpace,
      ),
      (address) => byAgent.get(address)?.status === "working",
    );

    const remote = [
      ...new Set([...rows.map((r) => r.w.machine).filter(Boolean), ...this.machines.map((m) => m.name), ...Object.keys(this.reconnecting)]),
    ].sort();

    const machineOfGroup = (group) => (group.kind === "space" ? (byId.get(group.space).w.machine ?? null) : group.machine);

    const orderedGroups = remote.length
      ? [null, ...remote].flatMap((machine) => groups.filter((group) => machineOfGroup(group) === machine))
      : groups;

    const order = orderedGroups.flatMap((group) =>
      group.kind === "space"
        ? group.agents
        : [...group.mainAgents, ...group.rows.flatMap((r) => (r.kind === "agent" ? [r.agent] : r.agents))],
    );

    setAgentOrder(order);
    const attention = needsYou(order.map((address) => byAgent.get(address)).filter(Boolean));

    const needsYouRows = attention.map((address) => {
      const a = byAgent.get(address);

      return {
        address,
        status: a.status,
        program: a.program,
        focused: a.focused,
        pane: a.pane,
        name: `${address} · ${byId.get(a.space)?.w.name ?? a.space_name ?? ""}`,
        doing: agentTask({ ...a, ...crew.byAddress.get(address) }) || a.program?.name || address,
        since: crew.meta[address]?.since ?? null,
        unread: this.attention.isUnread(address),
      };
    });

    if (JSON.stringify(needsYouRows) !== JSON.stringify(shared(NEEDS_YOU_KEY) ?? [])) setShared(NEEDS_YOU_KEY, needsYouRows);

    const draw = (r, items) => {
      this.spaceScrollIndex.set(r.w.id, this.spaceScrollCount);
      const content = items ?? (collapsed ? [this.compact(r, t)] : [this.row(r, t), ...this.agentRows(r, t, crew)]);

      const out =
        !collapsed && r.w.active
          ? [v_flex().relative().flex_none().children(content).child(div().absolute().left(0).top(0).bottom(0).w(3).bg(t.dim))]
          : content;

      this.spaceScrollCount += out.length;

      return out;
    };

    const drawGroup = (group) => {
      if (group.kind === "space") return draw(byId.get(group.space));
      const representative = byId.get(group.main ?? group.rows[0].space);
      const badge = { ...representative.w, name: group.name };

      const bar = h_flex()
        .id(`repo-${group.repo}`)
        .h(30)
        .pl(BADGE_X)
        .pr(BUTTON_PR)
        .flex_none()
        .items_center()
        .child(this.badge(badge, t).mr(EDGE))
        .child(div().flex_1().min_w(0).truncate().font_weight(WEIGHT.bold).text_color(t.foreground).child(group.name))
        .on_mouse_down("right", () => {
          if (group.main) this.menu(byId.get(group.main).w);
        })
        .child(
          div()
            .id(`repo-home-${group.repo}`)
            .size(BUTTON)
            .flex_none()
            .flex()
            .items_center()
            .justify_center()
            .rounded(RADIUS.md)
            .text_color(t.dim)
            .hover((el) => el.bg(t.hover).text_color(t.foreground))
            .tooltip("Open primary checkout")
            .on_click(() =>
              group.main
                ? run("space.select", { id: group.main })
                : run("space.new", { folder: group.folder, machine: group.machine ?? "" }),
            )
            .child(svg("mods/workspace-chrome/terminal.svg").size(14)),
        );

      // The group stands where its primary checkout stands: only that space moves
      // it, and a click on the header opens it, as a click on its row does.
      const header = group.main
        ? this.dragSpace(
            bar.cursor_pointer().hover((s) => s.bg(t.chrome)),
            byId.get(group.main),
            true,
          )
        : bar;

      if (group.main) this.spaceScrollIndex.set(group.main, this.spaceScrollCount);
      this.spaceScrollCount += 1;
      const primary = group.main && byId.get(group.main);
      const tabs = new Set(primary?.w.tabs?.map((tab) => tab.id) ?? []);
      const occupied = primary && (group.mainAgents.length || panes().some((pane) => tabs.has(pane.tab) && pane.terminal));

      const mainRows = occupied
        ? draw(primary, [
            this.row({ ...primary, w: { ...primary.w, name: "main" }, tree: "main" }, t),
            ...this.agentRows({ ...primary, tree: "main" }, t, crew),
          ])
        : [];

      const linked = group.rows.flatMap((item) => {
        const r = { ...byId.get(item.space), tree: "linked" };

        if (item.kind === "worktree") return draw(r);
        const agent = byAgent.get(item.agent);

        const items = this.agentRows(r, t, crew, agent.address, true);
        items[0] = this.dragSpace(items[0], r);

        return draw(r, items);
      });

      return [header, ...mainRows, ...linked];
    };

    const drawMine = (mine) =>
      collapsed
        ? groups
            .filter(
              (group) =>
                (group.kind === "space" ? (byId.get(group.space).w.machine ?? null) : group.machine) === (mine[0]?.w.machine ?? null),
            )
            .flatMap((group) =>
              group.kind === "space"
                ? [byId.get(group.space)]
                : [...(group.main ? [byId.get(group.main)] : []), ...group.rows.map((row) => byId.get(row.space))],
            )
            .flatMap((r) => draw(r))
        : groups
            .filter(
              (group) =>
                (group.machine ?? (group.kind === "space" ? byId.get(group.space).w.machine : null) ?? null) ===
                (mine[0]?.w.machine ?? null),
            )
            .flatMap(drawGroup);

    const loading = (m) => {
      const layout = machines().find((k) => k.name === m)?.layout;

      return (
        layout === "loading" ||
        (!layout && this.machines.some((k) => k.name === m && k.state === "connected")) ||
        spaces().some((s) => (s.machine ?? null) === m && !this.shown.has(s.id))
      );
    };

    const loadingRow = (m) =>
      div()
        .id(`machine-loading-${m ?? "local"}`)
        .h(28)
        .flex_none()
        .pl(collapsed ? 0 : NAME_X)
        .when(collapsed, (el) => el.text_center())
        .text_size(TEXT.meta)
        .text_color(t.dim)
        .child(collapsed ? "…" : "Loading…");

    if (!remote.length) return loading(null) && !rows.length ? [loadingRow(null)] : drawMine(rows);
    const machineNames = [null, ...remote];

    return machineNames.flatMap((m) => {
      const mine = rows.filter((r) => (r.w.machine ?? null) === m);
      const repair = this.reconnecting[m];
      const machine = this.machines.find((k) => k.name === m) ?? repair?.machine;
      const connected = !m || machine?.state === "connected";
      const rebuilt = this.rebuilt(machine) || !!repair;
      const folded = this.folded.has(m);
      this.spaceScrollCount += 1;

      const toggle = (_e, cx) => {
        if (folded) this.folded.delete(m);
        else this.folded.add(m);
        localStorage.setItem("machines.folded", JSON.stringify([...this.folded]));
        cx.notify();
      };

      const tag = m ?? "local";
      const newSpace = () => run("space.new", { machine: m ?? "" });
      const icon = svg(machineIcon(m)).size(MACHINE_ICON).flex_none().text_color(t.dim);

      const dot = div()
        .size(8)
        .rounded_full()
        .flex_none()
        .bg(m && connected ? t.ansi2 : t.dim);

      const meters = connected ? this.meters(m, t) : null;

      const bar = h_flex()
        .id(`machine-${tag}`)
        .flex_none()
        .items_center()
        .cursor_pointer()
        .hover((s) => s.bg(t.chrome))
        .on_click(toggle);

      const line = collapsed
        ? bar.h(28).gap(SPACE.sm).justify_center().child(icon).child(dot)
        : bar
            .h(30)
            .pl(SPACE.xs)
            .pr(EDGE)
            .child(
              div()
                .w(FOLD_W)
                .flex_none()
                .text_size(TEXT.tiny)
                .text_center()
                .text_color(t.dim)
                .child(folded ? "▸" : "▾"),
            )
            .child(icon.ml(SPACE.xs).mr(NAME_X - SPACE.xs - FOLD_W - SPACE.xs - MACHINE_ICON))
            .child(
              div()
                .flex_1()
                .min_w(0)
                .truncate()
                .font_weight(WEIGHT.bold)
                .text_color(t.muted ?? t.dim)
                .child(m ?? "This computer"),
            )
            .when(Boolean(meters), (el) => el.child(meters))
            .when(!connected && !rebuilt, (el) =>
              el.child(
                div()
                  .flex_none()
                  .ml(SPACE.lg)
                  .text_size(TEXT.meta)
                  .text_color(t.dim)
                  .child((machine?.state ?? "asleep").replace(/_/g, " ")),
              ),
            )
            .when(rebuilt, (el) =>
              el.child(
                h_flex()
                  .flex_none()
                  .ml(SPACE.lg)
                  .gap(SPACE.sm)
                  .items_center()
                  .text_size(TEXT.meta)
                  .text_color(t.dim)
                  .child(
                    div()
                      .max_w(140)
                      .truncate()
                      .when(Boolean(repair?.error), (d) => d.text_color(t.blocked))
                      .child(repair?.error || "rebuilt ·"),
                  )
                  .child(
                    div()
                      .id(`machine-connect-${m}`)
                      .text_color(repair?.error ? t.blocked : t.accent)
                      .hover((s) => s.text_color(t.foreground))
                      .tooltip(repair?.error || "This machine was rebuilt or replaced. Click to connect to the new one.")
                      .on_click((_e, cx) => {
                        cx.stop_propagation();
                        this.reconnect(machine, cx);
                      })
                      .child(repair?.busy ? "Connecting…" : "Connect"),
                  ),
              ),
            )
            .when(connected, (el) =>
              el.child(
                div()
                  .id(`machine-add-${tag}`)
                  .size(BUTTON)
                  .flex_none()
                  .ml(SPACE.md)
                  .flex()
                  .items_center()
                  .justify_center()
                  .rounded(RADIUS.md)
                  .text_color(t.dim)
                  .hover((s) => s.bg(t.hover).text_color(t.foreground))
                  .tooltip(`New space on ${m ?? "this computer"}`)
                  .on_click((_e, cx) => {
                    cx.stop_propagation();
                    newSpace();
                  })
                  .child(svg("mods/workspace-chrome/plus.svg").size(14)),
              ),
            )
            .child(dot.ml(SPACE.lg));

      // Machines after the first sit under a thin line, with room above it.
      const head = v_flex()
        .flex_none()
        .when(m !== null, (el) => el.mt(SPACE.xl).pt(SPACE.md).border_t(1).border_color(faint(t.border)))
        .child(line);

      const empty = h_flex()
        .id(`machine-new-${tag}`)
        .h(28)
        .flex_none()
        .pl(collapsed ? 0 : NAME_X)
        .when(collapsed, (el) => el.justify_center())
        .gap(SPACE.md)
        .items_center()
        .text_size(TEXT.meta)
        .text_color(t.dim)
        .hover((s) => s.bg(t.hover).text_color(t.foreground))
        .on_click(newSpace)
        .child(svg("mods/workspace-chrome/plus.svg").size(12))
        .when(!collapsed, (el) => el.child("New space there"));

      if (!collapsed && rebuilt) return [head];

      const children = folded ? [] : mine.length ? drawMine(mine) : [loading(m) ? loadingRow(m) : empty];

      if (!mine.length && !folded) this.spaceScrollCount += children.length;

      return [head, ...children];
    });
  }

  // select: a click without a drag opens the space; off where the element opens something of its own.
  dragSpace(element, { w, i }, select = false) {
    return element
      .on_mouse_down("left", () => {
        this.pressed = i;
        this.over = i;
      })
      .on_mouse_move((_e, cx) => {
        const source = spaces()[this.pressed];
        const over = source && (source.machine ?? null) === (w.machine ?? null) ? i : null;

        if (this.pressed !== null && this.over !== over) {
          this.over = over;
          cx.notify();
        }
      })
      .on_mouse_up("left", (_e, cx) => {
        const from = this.pressed;
        const over = this.over;
        this.pressed = null;
        this.over = null;

        if (from !== null && over === i && from !== i) run("space.move", { id: spaces()[from].id, index: i + 1 });
        else if (select && from === i) this.select(w);
        cx.notify();
      });
  }

  gitCounts(g, t) {
    const parts = [
      [g.pull, `⇣${g.pull}`, t.dim],
      [g.push, `⇡${g.push}`, t.dim],
      [g.conflicts, `~${g.conflicts}`, t.blocked],
      [g.staged, `+${g.staged}`, t.dim],
      [g.unstaged, `!${g.unstaged}`, t.dim],
      [g.untracked, `?${g.untracked}`, t.dim],
    ].filter(([count]) => count > 0);

    if (!parts.length) return null;

    return h_flex()
      .flex_none()
      .gap(SPACE.sm)
      .items_center()
      .text_color(t.dim)
      .children(parts.map(([, text, color]) => div().flex_none().text_color(color).child(text)));
  }

  prRow(pr, t) {
    const checks = pr.state === "merged" || pr.state === "closed" ? null : checksLabel(pr.checks, pr.review);

    const color =
      pr.state === "merged"
        ? t.ansi5
        : pr.state === "closed" || pr.state === "draft"
          ? t.dim
          : pr.state === "checks_failed"
            ? t.blocked
            : pr.state === "checks_pending"
              ? t.working
              : t.ansi2;

    // The heavy check is its own element: the sidebar's font draws ✔ barely
    // heavier than ✓, so it takes the bold weight and the foreground colour.
    const checksEl = checks
      ? h_flex()
          .flex_none()
          .items_center()
          .gap(SPACE.sm)
          .child(
            h_flex()
              .flex_none()
              .items_center()
              .when(Boolean(checks.mark), (el) => el.child(checks.mark))
              .when(checks.check === "light", (el) => el.child(LIGHT_CHECK))
              .when(checks.check === "heavy", (el) => el.child(div().font_weight(WEIGHT.bold).text_color(t.foreground).child(HEAVY_CHECK)))
              .when(checks.check === "changes", (el) => el.child(div().font_weight(WEIGHT.bold).text_color(t.blocked).child(CHANGES_MARK))),
          )
          .when(Boolean(checks.count), (el) => el.child(checks.count))
      : null;

    // Last on its line, it gives way first: the number ends in "…" when the line is too narrow.
    return h_flex()
      .h(16)
      .flex_1()
      .min_w(0)
      .items_center()
      .gap(SPACE.sm)
      .text_size(TEXT.meta)
      .text_color(t.dim)
      .child(div().flex_none().text_color(color).child(prGlyph(pr.state)))
      .children(
        dotted(
          [
            div()
              .min_w(0)
              .truncate()
              .child(`#${pr.number}${prLabel(pr.state) ? ` ${prLabel(pr.state)}` : ""}`),
            checksEl,
          ],
          t,
        ),
      );
  }

  // "cpu 12% mem 64%" for one machine (null here), on its header line.
  meters(machine, t) {
    const data = this.metrics.get(machine);

    if (!data || (data.mem === null && data.cpu === null)) return null;

    const pair = (label, v) =>
      h_flex()
        .flex_none()
        .gap(SPACE.sm)
        .child(div().text_color(t.dim).child(label))
        .child(
          div()
            .text_color(v >= 85 ? t.working : (t.muted ?? t.dim))
            .child(v === null ? "—" : `${Math.round(v)}%`),
        );

    return h_flex()
      .flex_none()
      .ml(SPACE.lg)
      .gap(SPACE.lg)
      .items_center()
      .text_size(TEXT.meta)
      .child(pair("cpu", data.cpu))
      .child(pair("mem", data.mem));
  }

  // A space's initials on its colour (space.colors), or the room one takes.
  badge(w, t) {
    const tint = t[(shared("space.colors") ?? {})[w.id]] ?? t.dim;

    return div()
      .w(BADGE_W)
      .h(18)
      .flex_none()
      .rounded(RADIUS.sm)
      .flex()
      .items_center()
      .justify_center()
      .bg(tint + "26")
      .text_color(tint)
      .text_size(TEXT.tiny)
      .font_weight(WEIGHT.semibold)
      .child(initials(w.name));
  }

  // A space: badge and name, then Git counts and its pull request.
  // A worktree (tree) starts under the middle of its space's badge, with a branch icon instead.
  row({ w, i, g, tree, key }, t) {
    const on = w.active;
    const pr = this.pr[key] ?? null;

    const lead = tree
      ? svg("mods/workspace-chrome/git-branch.svg").size(ICON).flex_none().mr(ICON_GAP).text_color(t.dim)
      : g
        ? this.badge(w, t).mr(EDGE)
        : div().w(BADGE_W).flex_none().mr(EDGE);

    const counts = g ? this.gitCounts(g, t) : null;

    return h_flex()
      .relative()
      .id(`space-${w.id}`)
      .pl(tree ? CHILD_X : BADGE_X)
      .pr(EDGE)
      .py(SPACE.sm)
      .flex_none()
      .items_start()
      .when(on, (el) => el.bg(t.hover))
      .when(!on, (el) => el.hover((s) => s.bg(t.chrome)))
      .when(this.pressed === i && this.over !== i, (el) => el.opacity(0.5))
      .when(this.pressed !== null && this.over === i && this.pressed !== i, (el) =>
        el.child(
          div()
            .absolute()
            .left(0)
            .right(0)
            .h(2)
            .bg(t.accent)
            .when(this.pressed < i, (line) => line.bottom(0))
            .when(this.pressed > i, (line) => line.top(0)),
        ),
      )
      .on_mouse_down("left", () => {
        this.pressed = i;
        this.over = i;
      })
      .on_mouse_move((_e, cx) => {
        const source = spaces()[this.pressed];
        const over = source && (source.machine ?? null) === (w.machine ?? null) ? i : null;

        if (this.pressed !== null && this.over !== over) {
          this.over = over;
          cx.notify();
        }
      })
      .on_mouse_up("left", (_e, cx) => {
        const from = this.pressed;
        const over = this.over;
        this.pressed = null;
        this.over = null;

        if (from !== null && over === i && from !== i) run("space.move", { id: spaces()[from].id, index: i + 1 });
        else if (from === i) this.select(w);
        cx.notify();
      })
      .on_mouse_down("right", () => this.menu(w))
      .child(h_flex().h(20).flex_none().items_center().child(lead))
      .child(
        h_flex()
          .flex_1()
          .min_w(0)
          .h(20)
          .items_center()
          .justify_between()
          .gap(SPACE.xl)
          .child(div().min_w(0).truncate().font_weight(WEIGHT.semibold).text_color(t.foreground).child(w.name))
          .child(
            h_flex()
              .min_w(0)
              .items_center()
              .gap(SPACE.md)
              .children(dotted([counts?.text_size(TEXT.meta), pr ? this.prRow(pr, t) : null], t)),
          ),
      );
  }

  select(w) {
    run("space.select", { id: w.id });
  }

  agentState(t, status) {
    if (status === "working")
      return svg("mods/workspace-chrome/spinner.svg")
        .size(12)
        .ml(GLYPH - 12)
        .flex_none()
        .text_color(t.working)
        .spin(900);

    if (status === "blocked")
      return div()
        .flex_none()
        .px(SPACE.md)
        .h(16)
        .rounded(RADIUS.sm)
        .bg(t.blocked + "26")
        .text_size(TEXT.small)
        .font_weight(WEIGHT.semibold)
        .text_color(t.blocked)
        .flex()
        .items_center()
        .child("Needs you");

    if (status === "done")
      return div()
        .w(GLYPH)
        .flex_none()
        .text_size(TEXT.body)
        .font_weight(WEIGHT.semibold)
        .text_color(t.done ?? t.unknown)
        .text_right()
        .child("✓");

    return div()
      .size(7)
      .ml(GLYPH - 7)
      .flex_none()
      .rounded_full()
      .border(1.5)
      .border_color(t.idle ?? t.dim);
  }

  // Live sub-agents and commands of `address`, depth first, each with how deep under it.
  kids(all, address, depth = 1) {
    return all
      .filter((k) => k.parent === address && k.state === "live")
      .flatMap((k) => [{ k, depth }, ...this.kids(all, k.address, depth + 1)]);
  }

  // The space's top-level agents. A sub-agent with a pane of its own is in
  // agents() too; it shows under its parent.
  spaceAgents(w, { list, byAddress }) {
    const listed = new Set(list.map((a) => a.address));

    return list.filter((a) => a.space === w.id && !listed.has(byAddress.get(a.address)?.parent));
  }

  // The live sub-agents and commands of `address`, depth first, with their state and words.
  subAgents(all, listed, meta, address) {
    return this.kids(all, address).map(({ k, depth }) => {
      const status = childStatus(listed.get(k.address) ?? k.status, Boolean(k.template || k.program?.agent));
      const task = [agentTask(k), k.name, k.template, k.program?.name].find(Boolean) ?? "";
      const kind = [k.template, k.program?.name].find(Boolean);

      return {
        address: k.address,
        parent: k.parent,
        depth,
        status,
        since: meta[k.address]?.since,
        task,
        // A command's program is the shell that runs it, which says nothing.
        kind: status !== "command" && kind && kind !== task ? kind : null,
        step: status === "working" ? agentStep(k) : null,
      };
    });
  }

  // A space's agents under the middle of its badge (a worktree's one step further), each with a count of its sub-agents and commands.
  agentRows({ w, tree, key, g }, t, crew, only = null, merged = false) {
    const { list, byAddress, meta, now } = crew;
    const listed = new Map(list.map((a) => [a.address, a.status]));
    const own = this.spaceAgents(w, crew).filter((a) => !only || a.address === only);
    const mine = [...own.filter((a) => a.status === "working"), ...own.filter((a) => a.status !== "working")];
    const all = [...byAddress.values()];
    // A worktree drawn as its one agent stands where the worktree row would.
    const indent = tree && !merged ? CHILD_X + STEP : CHILD_X;

    return mine.map((a) => {
      const terminal = byAddress.get(a.address);

      return this.agentRow(t, {
        address: a.address,
        status: a.status,
        program: a.program,
        focused: a.focused,
        name: a.address,
        doing: agentTask({ ...a, ...terminal }) || a.program?.name || a.address,
        since: meta[a.address]?.since,
        indent,
        now,
        open: () => run("pane.focus", { pane: a.pane }),
        pr: merged ? this.pr[key] : null,
        counts: merged && g ? this.gitCounts(g, t) : null,
        setupFailed: merged && g ? g.setupFailed : false,
        subs: this.subAgents(all, listed, meta, a.address),
      });
    });
  }

  // A sub-agent's state, or a command's terminal, small enough for a pill.
  subGlyph(t, status, size = 9) {
    if (status === "working") return svg("mods/workspace-chrome/spinner.svg").size(size).flex_none().text_color(t.working).spin(900);

    if (status === "blocked") return div().size(6).flex_none().rounded_full().bg(t.blocked);

    if (status === "command") return svg("mods/workspace-chrome/terminal.svg").size(size).flex_none().text_color(t.dim);

    return div()
      .size(6)
      .flex_none()
      .rounded_full()
      .border(1.3)
      .border_color(t.idle ?? t.dim);
  }

  // An agent's sub-agents, counted by state: needs you, working, idle; then its
  // commands. A hover lists every one of them; a click on one in the list peeks
  // at its terminal.
  subTally(t, address, subs, now) {
    const counts = ["blocked", "working", "idle", "command"].flatMap((status) => {
      const n = subs.filter((sub) => sub.status === status).length;

      return n > 0 ? [[status, n]] : [];
    });

    const trigger = h_flex()
      .id(`space-sub-tally-${address}`)
      .h(16)
      .px(SPACE.xs)
      .gap(SPACE.md)
      .flex_none()
      .items_center()
      .rounded(RADIUS.sm)
      .text_size(TEXT.small)
      .text_color(t.dim)
      .hover((s) => s.bg(t.hover).text_color(t.foreground))
      .on_click((_e, cx) => cx.stop_propagation())
      .children(
        counts.map(([status, n]) =>
          h_flex()
            .gap(SPACE.xs)
            .items_center()
            .when(status === "blocked", (el) => el.font_weight(WEIGHT.semibold).text_color(t.blocked))
            .child(this.subGlyph(t, status, status === "command" ? 10 : 9))
            .child(String(n)),
        ),
      );

    return HoverCard.new(`space-sub-list-${address}`)
      .open_delay(250)
      .close_delay(150)
      .trigger(trigger)
      .content(this.subList(t, subs, now));
  }

  // Every sub-agent and command of an agent: address and task, its state, and the
  // step a working one is on. Its own sub-agents are indented under it.
  subList(t, subs, now) {
    const font = monoFont();

    const row = (sub) =>
      v_flex()
        .id(`space-sub-${sub.address}`)
        .py(SPACE.xs)
        .pl(SPACE.xl + STEP * (sub.depth - 1))
        .pr(SPACE.xl)
        .cursor_pointer()
        .hover((s) => s.bg(t.hover))
        .on_click((_e, cx) => {
          cx.stop_propagation();
          run("terminal.peek", { terminal: sub.address });
        })
        .child(
          h_flex()
            .h(18)
            .gap(SPACE.md)
            .items_center()
            .child(div().flex_1().min_w(0).truncate().child([sub.address, sub.task].filter(Boolean).join(" · ")))
            .when(Boolean(sub.since) && sub.status !== "blocked", (el) =>
              el.child(
                div()
                  .flex_none()
                  .text_size(TEXT.small)
                  .text_color(t.dim)
                  .child(duration(now - sub.since)),
              ),
            )
            .child(sub.status === "blocked" ? this.agentState(t, "blocked") : this.subGlyph(t, sub.status, 12)),
        )
        .when(Boolean(sub.kind || sub.step), (el) =>
          el.child(
            h_flex()
              .min_w(0)
              .gap(SPACE.sm)
              .text_size(TEXT.small)
              .text_color(t.dim)
              .children(
                dotted(
                  [sub.kind ? div().flex_none().child(sub.kind) : null, sub.step ? div().min_w(0).truncate().child(sub.step) : null],
                  t,
                ),
              ),
          ),
        );

    return v_flex()
      .w(300)
      .py(SPACE.sm)
      .rounded(RADIUS.lg)
      .border(1)
      .border_color(t.border)
      .bg(t.popover ?? t.background)
      .text_size(TEXT.meta)
      .text_color(t.foreground)
      .when(Boolean(font), (el) => el.font_family(font))
      .child(div().px(SPACE.xl).pb(SPACE.xs).font_weight(WEIGHT.bold).child(childrenTitle(subs)))
      .children(subs.map(row))
      .child(
        div()
          .mt(SPACE.xs)
          .pt(SPACE.sm)
          .px(SPACE.xl)
          .border_t(1)
          .border_color(t.border)
          .text_size(TEXT.small)
          .text_color(t.dim)
          .child("Click a row to open its terminal"),
      );
  }

  // An agent: its icon, what it is doing, how long, and its state; under
  // that, from the icon's edge, its name and its sub-agents' count.
  agentRow(
    t,
    {
      address,
      status,
      program,
      focused,
      name,
      doing,
      since,
      indent,
      now,
      open,
      pr = null,
      counts = null,
      setupFailed = false,
      subs = [],
      attention = false,
      unread = null,
    },
  ) {
    const row = v_flex()
      .id(`${attention ? "attention-agent" : "space-agent"}-${address}`)
      .py(SPACE.sm)
      .flex_none()
      .pl(indent)
      .pr(EDGE)
      .cursor_pointer()
      .when(focused, (el) => el.bg(t.hover))
      .when(!focused, (el) => el.hover((s) => s.bg(t.chrome)))
      .on_click(open)
      .on_mouse_down("right", () =>
        openOverlay({
          mod: "my-menu",
          kind: "popup",
          width: 200,
          height: 120,
          props: { tab: "agent", target: { address, unread: unread ?? this.attention.isUnread(address) } },
        }),
      );

    return (
      row
        .child(
          h_flex()
            .h(20)
            .items_center()
            .child(
              h_flex()
                .flex_none()
                .items_center()
                .mr(ICON_GAP)
                .child(programIcon(program, ICON, t.foreground) ?? div().w(ICON)),
            )
            .child(
              h_flex()
                .flex_1()
                .min_w(0)
                .gap(SPACE.md)
                .items_center()
                .child(
                  div()
                    .id(`${attention ? "attention-doing" : "space-agent-doing"}-${address}`)
                    .flex_1()
                    .min_w(0)
                    .truncate()
                    .text_size(TEXT.body)
                    .text_color(t.foreground)
                    .tooltip(doing)
                    .child(doing),
                )
                .when(Boolean(since), (el) =>
                  el.child(
                    div()
                      .flex_none()
                      .text_size(TEXT.meta)
                      .text_color(t.dim)
                      .child(duration(now - since)),
                  ),
                )
                .child(this.agentState(t, status)),
            ),
        )
        // The agent and its sub-agents on the left, its branch's Git and pull request on the right.
        .child(
          h_flex()
            .h(16)
            .min_w(0)
            .overflow_hidden()
            .items_center()
            .justify_between()
            .gap(SPACE.xl)
            .text_size(TEXT.meta)
            .text_color(t.dim)
            .child(
              h_flex()
                .flex_none()
                .items_center()
                .gap(SPACE.sm)
                .children(
                  dotted(
                    [
                      name ? div().flex_none().text_size(TEXT.small).child(name) : null,
                      setupFailed ? div().flex_none().text_color(t.blocked).child("setup failed") : null,
                      subs.length ? this.subTally(t, address, subs, now) : null,
                    ],
                    t,
                  ),
                ),
            )
            .when(Boolean(counts || pr), (el) =>
              el.child(
                h_flex()
                  .min_w(0)
                  .items_center()
                  .gap(SPACE.sm)
                  .children(dotted([counts, pr ? this.prRow(pr, t) : null], t)),
              ),
            ),
        )
    );
  }

  compact({ w, i, g }, t) {
    return h_flex()
      .id(`space-${w.id}`)
      .h(28)
      .flex_none()
      .justify_center()
      .items_center()
      .when(w.active, (el) => el.bg(t.hover))
      .hover((s) => s.bg(t.chrome))
      .on_click(() => this.select(w))
      .child(
        g
          ? this.badge(w, t)
          : div()
              .text_color(w.active ? t.foreground : t.muted)
              .child(String(i + 1)),
      );
  }

  // The block below the list: its own height, set by dragging the boundary,
  // so nothing moves when an agent starts or stops needing you.
  needsYou() {
    const t = theme();
    const font = monoFont();
    const rows = shared(NEEDS_YOU_KEY) ?? [];
    const now = Date.now();

    return v_flex()
      .size_full()
      .min_h(0)
      .bg(t.background)
      .text_size(TEXT.body)
      .when(Boolean(font), (el) => el.font_family(font))
      .when(!narrow(), (el) =>
        el
          .child(
            h_flex()
              .h(28)
              .flex_none()
              .pl(NAME_X)
              .items_center()
              .font_weight(WEIGHT.bold)
              .text_color(rows.length ? t.blocked : t.dim)
              .child("Needs you"),
          )
          // The list's own scroll bar, so its rows end where the list's rows do.
          .child(
            v_flex()
              .id("needs-you")
              .flex_1()
              .min_h(0)
              .pb(SPACE.lg)
              .overflow_y_scrollbar()
              .mode("always")
              .when(rows.length === 0, (el) =>
                el.child(div().pl(NAME_X).text_size(TEXT.meta).text_color(t.dim).child("No agent is waiting for you")),
              )
              .children(
                rows.map((r) =>
                  this.agentRow(t, { ...r, indent: CHILD_X, now, attention: true, open: () => run("pane.focus", { pane: r.pane }) }),
                ),
              ),
          ),
      );
  }

  render() {
    if (this.section === "needs-you") return this.needsYou();

    const t = theme();
    const collapsed = narrow();
    const palette = ["ansi6", "ansi3", "ansi4", "ansi5", "ansi2", "ansi1"];
    const sp = spaces();
    const ids = new Set(sp.map((p) => p.id));
    const kept = Object.fromEntries(Object.entries(shared("space.colors") ?? {}).filter(([id]) => ids.has(id)));
    let changed = Object.keys(kept).length !== Object.keys(shared("space.colors") ?? {}).length;

    for (const p of sp) {
      if (kept[p.id] || p.name === "~") continue;
      const uses = (c) => Object.values(kept).filter((v) => v === c).length;
      kept[p.id] = palette.reduce((best, c) => (uses(c) < uses(best) ? c : best));
      changed = true;
    }

    if (changed) setShared("space.colors", kept);

    const children = this.grouped(t, collapsed);

    const font = monoFont();

    return v_flex()
      .size_full()
      .min_h(0)
      .bg(t.background)
      .text_size(TEXT.body)
      .when(Boolean(font), (el) => el.font_family(font))
      .when(collapsed, (el) =>
        el.child(
          h_flex()
            .h(31)
            .items_center()
            .justify_center()
            .text_color(t.dim)
            .child(
              div()
                .id("space-new")
                .size(26)
                .flex_none()
                .flex()
                .items_center()
                .justify_center()
                .rounded(RADIUS.md)
                .hover((s) => s.bg(t.hover).text_color(t.foreground))
                .on_click(() => run("space.new"))
                .child(svg("mods/workspace-chrome/plus.svg").size(14)),
            ),
        ),
      )
      .child(
        v_flex()
          .flex_1()
          .min_h(0)
          .pb(SPACE.xl)
          .overflow_y_scrollbar()
          .mode("always")
          .track_scroll(this.scroll)
          .on_mouse_up("left", (_e, cx) => {
            this.pressed = null;
            cx.notify();
          })
          .children(children),
      );
  }
}
