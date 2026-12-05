// Helpers several Herdr mods use. Herdr rejects an import that resolves outside
// a mod's own folder, so chezmoi writes this file into each mod as `shared.js`
// (see the `shared.js.tmpl` beside each `main.js`). Edit it here, never there.

import { layout, settings, fonts, panes } from "herdr";

// A layout node by id, searched from `node` down.
export function find(node, id) {
  if (node?.id === id) return node;

  for (const child of node?.children ?? []) {
    const found = find(child, id);

    if (found) return found;
  }

  return null;
}

// The sidebar's rail goes by its width, not a flag: dragging its edge narrows it too.
export const narrow = () => (find(layout(), "sidebar")?.size?.px ?? Infinity) < 160;

// Where a space is now: its first terminal's live folder, else where it was made.
// `ps`: panes(), when the caller already read it (each read copies every pane).
export function place(s, ps = panes()) {
  if (!s) return null;
  const tabs = new Set((s.tabs ?? []).map((c) => c.id));

  return ps.find((p) => tabs.has(p.tab) && p.cwd)?.cwd || s.folder || null;
}

export const base = (path) => path?.replace(/[\\/]+$/, "").split(/[\\/]/).pop() ?? "";

export const clean = (s) => (s ?? "").replace(/^[^\p{L}\p{N}]+/u, "").trim();

// The agent's own name for its work: its terminal title, as the tab shows it.
// The report title is not read: Claude Code puts statuses there, such as "1 shell still running".
export function agentTask(terminal) {
  // OpenCode prefixes its terminal title.
  const raw = (terminal?.title ?? "").trim().replace(/^OC \| /, "");

  // A path is a cwd, not a task; test it before clean() strips the leading slash.
  if (/^[~/]|^[A-Za-z]:\\/.test(raw)) return null;

  const task = clean(raw);
  const program = terminal?.program;
  const telling = task && task !== program?.name && task.toLowerCase() !== program?.key && !task.includes("@");

  return telling ? task : null;
}

// What the agent is doing right now. "1 shell still running" is Claude Code waiting
// on background work, not a step, so the row keeps the task name instead.
export function agentStep(terminal) {
  const step = clean(terminal?.report?.msg);

  return /^\d+ \w+ still running$/i.test(step) ? null : step || null;
}

export function duration(ms) {
  const m = Math.floor(ms / 60000);

  if (m < 1) return "<1m";

  if (m < 60) return `${m}m`;
  const h = Math.floor(m / 60);

  return h < 24 ? `${h}h` : `${Math.floor(h / 24)}d`;
}

// The mod's face: the terminals' font when it's Iosevka, else any Iosevka on this machine.
// Looked up once per terminal font: every render asks.
let face = null;

export function monoFont() {
  const terminal = String(settings().font_family ?? "");

  if (face?.terminal !== terminal) {
    const all = /iosevka/i.test(terminal) ? [terminal] : fonts();
    face = { terminal, font: all.find((f) => /^iosevka\s*term/i.test(f)) ?? all.find((f) => /iosevka/i.test(f)) ?? null };
  }

  return face.font;
}

// Two letters for a badge: the first letters of the name's first two words.
export function initials(name) {
  const words = String(name ?? "").split(/[^\p{L}\p{N}]+/u).filter(Boolean);

  if (!words.length) return "·";

  return (words.length > 1 ? words[0][0] + words[1][0] : words[0].slice(0, 2)).toUpperCase();
}

// A divider between groups inside a panel: the theme's border at half strength,
// so it stays quieter than the lines between panels.
export function faint(color) {
  const hex = String(color ?? "");

  if (/^#[0-9a-f]{6}$/i.test(hex)) return hex + "80";

  if (!/^#[0-9a-f]{8}$/i.test(hex)) return color;

  return hex.slice(0, 7) + Math.round(parseInt(hex.slice(7), 16) / 2).toString(16).padStart(2, "0");
}
