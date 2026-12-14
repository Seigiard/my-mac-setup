import { expect, test } from "bun:test";
import { buildSidebar, childStatus, needsYou, workingFirst } from "../home/private_dot_config/herdr-app/mods/my-spaces/tree.js";
import { setupFailed } from "../home/private_dot_config/herdr-app/mods/my-spaces/tree.js";

const repoSpace = (id: string, linked: boolean, name = id) => ({
  id,
  name,
  machine: "laptop",
  origin: { repo: "laptop:project", main: "/code/project", linked },
});

test("a linked space with one agent joins its primary checkout as one agent row", () => {
  // #given
  const spaces = [repoSpace("main", false, "Project"), repoSpace("branch", true)];

  // #when
  const groups = buildSidebar(spaces, { main: ["main-agent"], branch: ["branch-agent"] });

  // #then
  expect(groups).toEqual([
    {
      kind: "repo",
      repo: "laptop:project",
      machine: "laptop",
      folder: "/code/project",
      name: "Project",
      main: "main",
      mainAgents: ["main-agent"],
      rows: [{ kind: "agent", space: "branch", agent: "branch-agent" }],
    },
  ]);
});

test("a linked space with zero agents keeps a worktree row", () => {
  // #given
  const spaces = [repoSpace("main", false, "Project"), repoSpace("empty", true)];

  // #when
  const groups = buildSidebar(spaces, { empty: [] });

  // #then
  expect(groups).toEqual([
    {
      kind: "repo",
      repo: "laptop:project",
      machine: "laptop",
      folder: "/code/project",
      name: "Project",
      main: "main",
      mainAgents: [],
      rows: [{ kind: "worktree", space: "empty", agents: [] }],
    },
  ]);
});

test("a linked space with multiple agents keeps a worktree row with both agents", () => {
  // #given
  const spaces = [repoSpace("main", false, "Project"), repoSpace("busy", true)];

  // #when
  const groups = buildSidebar(spaces, { busy: ["first", "second"] });

  // #then
  expect(groups).toEqual([
    {
      kind: "repo",
      repo: "laptop:project",
      machine: "laptop",
      folder: "/code/project",
      name: "Project",
      main: "main",
      mainAgents: [],
      rows: [{ kind: "worktree", space: "busy", agents: ["first", "second"] }],
    },
  ]);
});

test("a repository without a primary checkout space uses its folder name and has no main", () => {
  // #given
  const spaces = [repoSpace("branch", true)];

  // #when
  const groups = buildSidebar(spaces, { branch: ["worker"] });

  // #then
  expect(groups).toEqual([
    {
      kind: "repo",
      repo: "laptop:project",
      machine: "laptop",
      folder: "/code/project",
      name: "project",
      main: null,
      mainAgents: [],
      rows: [{ kind: "agent", space: "branch", agent: "worker" }],
    },
  ]);
});

test("groups follow primary checkout order and keep same-named repositories on different machines apart", () => {
  // #given
  const spaces = [
    repoSpace("linked-first", true),
    { id: "standalone", name: "Scratch", machine: null, origin: null },
    { id: "remote", name: "Remote", machine: "server", origin: { repo: "server:project", main: "/srv/project", linked: false } },
    repoSpace("main-later", false, "Local"),
    repoSpace("linked-later", true),
  ];

  // #when
  const groups = buildSidebar(spaces, {
    "linked-first": ["first"],
    standalone: ["scratch-agent"],
    remote: ["remote-agent"],
    "main-later": ["local-agent"],
    "linked-later": ["last"],
  });

  // #then
  expect(groups).toEqual([
    { kind: "space", space: "standalone", agents: ["scratch-agent"] },
    {
      kind: "repo",
      repo: "server:project",
      machine: "server",
      folder: "/srv/project",
      name: "Remote",
      main: "remote",
      mainAgents: ["remote-agent"],
      rows: [],
    },
    {
      kind: "repo",
      repo: "laptop:project",
      machine: "laptop",
      folder: "/code/project",
      name: "Local",
      main: "main-later",
      mainAgents: ["local-agent"],
      rows: [
        { kind: "agent", space: "linked-first", agent: "first" },
        { kind: "agent", space: "linked-later", agent: "last" },
      ],
    },
  ]);
});

test("a second primary checkout space keeps its agent as a row under the first", () => {
  // #given
  const spaces = [repoSpace("main", false, "Project"), repoSpace("other", false, "Other")];

  // #when
  const groups = buildSidebar(spaces, { main: ["main-agent"], other: ["other-agent"] });

  // #then
  expect(groups).toEqual([
    {
      kind: "repo",
      repo: "laptop:project",
      machine: "laptop",
      folder: "/code/project",
      name: "Project",
      main: "main",
      mainAgents: ["main-agent"],
      rows: [{ kind: "agent", space: "other", agent: "other-agent" }],
    },
  ]);
});

test("Needs you lists blocked before done in their original order and excludes other statuses", () => {
  // #given
  const agents = [
    { address: "done-first", status: "done" },
    { address: "working", status: "working" },
    { address: "blocked-first", status: "blocked" },
    { address: "idle", status: "idle" },
    { address: "done-second", status: "done" },
    { address: "blocked-second", status: "blocked" },
  ];

  // #when
  const addresses = needsYou(agents);

  // #then
  expect(addresses).toEqual(["blocked-first", "blocked-second", "done-first", "done-second"]);
});

test("working agents and the rows that hold them move to the top and keep their order otherwise", () => {
  // #given
  const working = new Set(["busy-main", "busy-row", "busy-in-tree", "busy-loose"]);

  const groups = [
    { kind: "space", space: "scratch", agents: ["quiet-loose", "busy-loose"] },
    {
      kind: "repo",
      repo: "laptop:project",
      machine: "laptop",
      folder: "/code/project",
      name: "Project",
      main: "main",
      mainAgents: ["quiet-main", "busy-main"],
      rows: [
        { kind: "agent", space: "a", agent: "quiet-row" },
        { kind: "worktree", space: "b", agents: [] },
        { kind: "agent", space: "c", agent: "busy-row" },
        { kind: "worktree", space: "d", agents: ["quiet-in-tree", "busy-in-tree"] },
      ],
    },
  ];

  // #when
  const sorted = workingFirst(groups, (address: string) => working.has(address));

  // #then
  expect(sorted).toEqual([
    { kind: "space", space: "scratch", agents: ["busy-loose", "quiet-loose"] },
    {
      kind: "repo",
      repo: "laptop:project",
      machine: "laptop",
      folder: "/code/project",
      name: "Project",
      main: "main",
      mainAgents: ["busy-main", "quiet-main"],
      rows: [
        { kind: "agent", space: "c", agent: "busy-row" },
        { kind: "worktree", space: "d", agents: ["busy-in-tree", "quiet-in-tree"] },
        { kind: "agent", space: "a", agent: "quiet-row" },
        { kind: "worktree", space: "b", agents: [] },
      ],
    },
  ]);
});

test.each([
  ["exit code 1", "done 1 1733700000000"],
  ["exit code 127", "done 127 1733700000000"],
  ["exit code 1 with a trailing newline", "done 1 1733700000000\n"],
  ["exit code 127 with a trailing newline", "done 127 1733700000000\n"],
])("a completed setup with %s is a failure", (_scenario, marker) => {
  // #given
  const text = marker;

  // #when
  const failed = setupFailed(text);

  // #then
  expect(failed).toBe(true);
});

test("a completed setup with exit code 0 is not a failure", () => {
  // #given
  const marker = "done 0 1733700000000";

  // #when
  const failed = setupFailed(marker);

  // #then
  expect(failed).toBe(false);
});

test.each([
  ["a running marker", "running 4242 1733700000000"],
  ["an empty marker", ""],
  ["a missing marker", null],
  ["a done marker without a code", "done"],
  ["a done marker with a non-integer code", "done abc 1"],
  ["an unknown status", "finished 1 2"],
])("%s is not a setup failure", (_scenario, marker) => {
  // #given
  const text = marker;

  // #when
  const failed = setupFailed(text);

  // #then
  expect(failed).toBe(false);
});

test("a child terminal that is not an agent and reports no status is a command", () => {
  // #given
  const status = null;

  // #when
  const shown = childStatus(status, false);

  // #then
  expect(shown).toBe("command");
});

test("a sub-agent that has not reported a status yet is idle, not a command", () => {
  // #given
  const status = null;

  // #when
  const shown = childStatus(status, true);

  // #then
  expect(shown).toBe("idle");
});
