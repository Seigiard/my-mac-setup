import { expect, test } from "bun:test";
import { createAttention } from "../home/private_dot_config/herdr-app/mods/my-spaces/attention.js";

type Status = "blocked" | "done" | "working" | "idle";

const agent = (address: string, status: Status, focused: boolean) => ({ address, status, focused });

test("a focused question stays blocked when the core marks it idle", () => {
  // #given
  const attention = createAttention();
  attention.observe([agent("question", "blocked", true)]);

  // #when
  const viewed = agent("question", "idle", true);
  attention.observe([viewed]);

  // #then
  expect(attention.statusOf(viewed)).toBe("blocked");
});

test("a read finished agent leaves Done when focus moves away", () => {
  // #given
  const attention = createAttention();
  attention.observe([agent("finished", "done", true)]);
  attention.observe([agent("finished", "idle", true)]);

  // #when
  const unfocused = agent("finished", "idle", false);
  attention.observe([unfocused]);

  // #then
  expect(attention.statusOf(unfocused)).toBe("idle");
});

test("a focused finished agent stays in Done after the core marks it idle", () => {
  // #given
  const attention = createAttention();
  attention.observe([agent("finished", "done", true)]);

  // #when
  const viewed = agent("finished", "idle", true);
  attention.observe([viewed]);

  // #then
  expect(attention.statusOf(viewed)).toBe("done");
});

test("a finished agent stays in Done when focus and the core's idle arrive together", () => {
  // #given
  const attention = createAttention();
  attention.observe([agent("finished", "done", false), agent("other", "idle", true)]);

  // #when
  const opened = agent("finished", "idle", true);
  attention.observe([opened, agent("other", "idle", false)]);

  // #then
  expect(attention.statusOf(opened)).toBe("done");
});

test("an idle agent that was never finished stays idle when it is opened", () => {
  // #given
  const attention = createAttention();
  attention.observe([agent("quiet", "idle", false), agent("other", "idle", true)]);

  // #when
  const opened = agent("quiet", "idle", true);
  attention.observe([opened, agent("other", "idle", false)]);

  // #then
  expect(attention.statusOf(opened)).toBe("idle");
});

test("an unanswered question stays blocked when focus moves away", () => {
  // #given
  const attention = createAttention();
  attention.observe([agent("question", "blocked", true)]);
  attention.observe([agent("question", "idle", true)]);

  // #when
  const unfocused = agent("question", "idle", false);
  attention.observe([unfocused]);

  // #then
  expect(attention.statusOf(unfocused)).toBe("blocked");
});

test("a question stops being blocked when its agent starts working", () => {
  // #given
  const attention = createAttention();
  attention.observe([agent("question", "blocked", true)]);
  attention.observe([agent("question", "idle", false)]);

  // #when
  const working = agent("question", "working", false);
  attention.observe([working]);

  // #then
  expect(attention.statusOf(working)).toBe("working");
});

test("a question stays cleared when its working agent becomes idle", () => {
  // #given
  const attention = createAttention();
  attention.observe([agent("question", "blocked", true)]);
  attention.observe([agent("question", "idle", false)]);
  attention.observe([agent("question", "working", false)]);

  // #when
  const idle = agent("question", "idle", false);
  attention.observe([idle]);

  // #then
  expect(attention.statusOf(idle)).toBe("idle");
});

test("marking an open agent unread keeps it blocked after focus leaves", () => {
  // #given
  const attention = createAttention();
  attention.observe([agent("result", "idle", true)]);
  attention.toggleUnread("result");

  // #when
  const unfocused = agent("result", "idle", false);
  attention.observe([unfocused]);

  // #then
  expect([attention.statusOf(unfocused), attention.isUnread("result")]).toEqual(["blocked", true]);
});

test("reopening a marked agent clears its mark and restores its core status after focus leaves", () => {
  // #given
  const attention = createAttention();
  attention.observe([agent("result", "idle", true)]);
  attention.toggleUnread("result");
  attention.observe([agent("result", "idle", false)]);
  const marked = attention.isUnread("result");
  attention.observe([agent("result", "idle", true)]);

  // #when
  const unfocused = agent("result", "idle", false);
  attention.observe([unfocused]);

  // #then
  expect([marked, attention.statusOf(unfocused), attention.isUnread("result")]).toEqual([true, "idle", false]);
});

test("a reopened unread agent stays blocked until focus leaves", () => {
  // #given
  const attention = createAttention();
  attention.observe([agent("result", "idle", true)]);
  attention.toggleUnread("result");
  attention.observe([agent("result", "idle", false)]);

  // #when
  const reopened = agent("result", "idle", true);
  attention.observe([reopened]);
  const whileFocused = [attention.statusOf(reopened), attention.isUnread("result")];
  const unfocused = agent("result", "idle", false);
  attention.observe([unfocused]);

  // #then
  expect([whileFocused, attention.statusOf(unfocused)]).toEqual([["blocked", false], "idle"]);
});

test("marking a remembered question read clears its attention state", () => {
  // #given
  const attention = createAttention();
  attention.observe([agent("question", "blocked", true)]);
  const idle = agent("question", "idle", false);
  attention.observe([idle]);
  const before = [attention.statusOf(idle), attention.isUnread("question")];

  // #when
  attention.toggleUnread("question");

  // #then
  expect([before, attention.statusOf(idle), attention.isUnread("question")]).toEqual([
    ["blocked", true],
    "idle",
    false,
  ]);
});

test("a core-blocked agent without a mark offers Mark unread", () => {
  // #given
  const attention = createAttention();
  const blocked = agent("question", "blocked", false);

  // #when
  attention.observe([blocked]);

  // #then
  expect([attention.statusOf(blocked), attention.isUnread("question")]).toEqual(["blocked", false]);
});

test("marking a focused remembered question read clears its held status immediately", () => {
  // #given
  const attention = createAttention();
  attention.observe([agent("question", "blocked", true)]);
  const idle = agent("question", "idle", true);
  attention.observe([idle]);
  const before = [attention.statusOf(idle), attention.isUnread("question")];

  // #when
  attention.toggleUnread("question");

  // #then
  expect([before, attention.statusOf(idle), attention.isUnread("question")]).toEqual([
    ["blocked", true],
    "idle",
    false,
  ]);
});

test("an empty first render after restart preserves a focused agent's unread mark", () => {
  // #given
  const original = createAttention();
  original.observe([agent("result", "idle", true)]);
  original.toggleUnread("result");
  const attention = createAttention(JSON.parse(JSON.stringify(original.snapshot())));

  // #when
  attention.observe([]);
  attention.observe([agent("result", "idle", true)]);
  const marked = attention.isUnread("result");
  const unfocused = agent("result", "idle", false);
  attention.observe([unfocused]);

  // #then
  expect([marked, attention.statusOf(unfocused), attention.isUnread("result")]).toEqual([true, "blocked", true]);
});
