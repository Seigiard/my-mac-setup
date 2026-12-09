import { expect, test } from "bun:test";
import { nextSandbox, paletteRows, sandboxFor, startPlan } from "../home/private_dot_config/herdr-app/mods/my-new-agent/palette.js";

const spaces = [
  { id: "zeta", name: "Remote Z", machine: "zeta", folder: "/z/scratch" },
  { id: "linked", name: "Feature", machine: null, folder: "/trees/feature" },
  { id: "alpha", name: "Remote A", machine: "alpha", folder: "/a/scratch" },
  { id: "scratch", name: "Notes", machine: null, folder: "/home/notes" },
  { id: "main", name: "Project", machine: null, folder: "/code/project" },
  { id: "orphan", name: "Branch", machine: null, folder: "/trees/orphan" },
  { id: "other-main", name: "Other", machine: null, folder: "/code/project" },
  { id: "alpha-second", name: "Second", machine: "alpha", folder: "/a/second" },
];

const origins = {
  linked: { repo: "local:project", main: "/code/project", linked: true },
  main: { repo: "local:project", main: "/code/project", linked: false },
  "other-main": { repo: "local:project", main: "/code/project", linked: false },
  orphan: { repo: "local:orphan", main: "/code/orphan-repo", linked: true },
  scratch: null,
};

test("repositories collapse their spaces and standalone spaces retain their fields", () => {
  // #given
  const input = spaces.filter((space) => space.machine === null);

  // #when
  const result = paletteRows(input, origins, "", null);

  // #then
  expect(result.rows).toEqual([
    { kind: "repo", key: "local:project", name: "Project", machine: null, folder: "/code/project", main: "main" },
    { kind: "space", key: "scratch", name: "Notes", machine: null, folder: "/home/notes", space: "scratch" },
    { kind: "repo", key: "local:orphan", name: "orphan-repo", machine: null, folder: "/code/orphan-repo", main: null },
  ]);
});

test("machine groups sort local first and keep first appearance order within each machine", () => {
  // #given
  const input = spaces;

  // #when
  const result = paletteRows(input, origins, "", null);

  // #then
  expect(result.rows.map((row: { key: string }) => row.key)).toEqual([
    "local:project", "scratch", "local:orphan", "alpha", "alpha-second", "zeta",
  ]);
});

test("search matches names and folders without case and a blank search keeps all rows", () => {
  // #given
  const input = spaces.filter((space) => space.machine === null || space.id === "alpha");

  // #when
  const results = ["REMOTE a", "/HOME", "", "missing"].map(
    (query) => paletteRows(input, origins, query, null).rows.map((row: { key: string }) => row.key),
  );

  // #then
  expect(results).toEqual([
    ["alpha"],
    ["scratch"],
    ["local:project", "scratch", "local:orphan", "alpha"],
    [],
  ]);
});

test("selection follows a linked or standalone current space and falls back when hidden or empty", () => {
  // #given
  const input = spaces.filter((space) => space.machine === null);

  // #when
  const selections = [
    paletteRows(input, origins, "", "orphan").selected,
    paletteRows(input, origins, "", "scratch").selected,
    paletteRows(input, origins, "notes", "orphan").selected,
    paletteRows(input, origins, "missing", "orphan").selected,
    paletteRows(input, origins, "", null).selected,
  ];

  // #then
  expect(selections).toEqual([2, 1, 0, -1, 0]);
});

test("start plans choose worktree, primary checkout, or standalone tab for each mode", () => {
  // #given
  const repo = { kind: "repo", key: "server:project", name: "Project", machine: "server", folder: "/srv/project", main: "primary" };
  const withoutMain = { ...repo, main: null };
  const localWithoutMain = { ...withoutMain, machine: null };
  const standalone = { kind: "space", key: "scratch", name: "Scratch", machine: null, folder: "/home/scratch", space: "scratch" };
  const withoutFolder = { ...standalone, folder: null };
  const claude = ["claude", "--continue"];

  // #when
  const plans = [
    startPlan(repo, "worktree", claude),
    startPlan(repo, "main", claude),
    startPlan(withoutMain, "main", claude),
    startPlan(localWithoutMain, "main", claude),
    startPlan(standalone, "worktree", claude),
    startPlan(standalone, "main", claude),
    startPlan(withoutFolder, "main", claude),
  ];

  // #then
  expect(plans).toEqual([
    { kind: "worktree", props: { folder: "/srv/project", machine: "server", argv: ["claude", "--continue"] } },
    { kind: "run", command: "tab.new", args: { space: "primary", folder: "/srv/project", argv: ["claude", "--continue"] } },
    { kind: "run", command: "space.new", args: { folder: "/srv/project", machine: "server", argv: ["claude", "--continue"] } },
    { kind: "run", command: "space.new", args: { folder: "/srv/project", machine: "", argv: ["claude", "--continue"] } },
    { kind: "worktree", props: { space: "scratch", argv: ["claude", "--continue"] } },
    { kind: "run", command: "tab.new", args: { space: "scratch", folder: "/home/scratch", argv: ["claude", "--continue"] } },
    { kind: "run", command: "tab.new", args: { space: "scratch", argv: ["claude", "--continue"] } },
  ]);
});

test("sandbox choices cycle in Tab order", () => {
  // #given
  const choices = ["auto", "nono", "host"];

  // #when
  const result = choices.map(nextSandbox);

  // #then
  expect(result).toEqual(["nono", "host", "auto"]);
});

test("sandbox selection respects mode, explicit choices, and remote machines", () => {
  // #given
  const local = { kind: "repo", machine: null };
  const remote = { ...local, machine: "server" };

  // #when
  const result = [local, remote].map((row) =>
    ["worktree", "main"].map((mode) =>
      ["auto", "nono", "host"].map((choice) => sandboxFor(row, mode, choice))),
  );

  // #then
  expect(result).toEqual([
    [["nono", "nono", "host"], ["host", "nono", "host"]],
    [["host", "host", "host"], ["host", "host", "host"]],
  ]);
});

test("sandboxed start plans preserve the full agent argv in every plan kind", () => {
  // #given
  const repo = { kind: "repo", machine: null, folder: "/code/project", main: "primary" };
  const standalone = { kind: "space", machine: null, folder: "/notes", space: "scratch" };
  const claude = ["claude", "--continue"];
  const launcher = "/home/user/.local/bin/herdr-nono-run";

  // #when
  const plans = [
    startPlan(repo, "worktree", claude, "nono", launcher),
    startPlan(repo, "main", claude, "nono", launcher),
    startPlan({ ...repo, main: null }, "main", claude, "nono", launcher),
    startPlan(standalone, "worktree", claude, "nono", launcher),
    startPlan(standalone, "main", claude, "nono", launcher),
  ];

  // #then
  expect(plans).toEqual([
    { kind: "worktree", props: { folder: "/code/project", machine: null, argv: [launcher, "claude", "--continue"] } },
    { kind: "run", command: "tab.new", args: { space: "primary", folder: "/code/project", argv: [launcher, "claude", "--continue"] } },
    { kind: "run", command: "space.new", args: { folder: "/code/project", machine: "", argv: [launcher, "claude", "--continue"] } },
    { kind: "worktree", props: { space: "scratch", argv: [launcher, "claude", "--continue"] } },
    { kind: "run", command: "tab.new", args: { space: "scratch", folder: "/notes", argv: [launcher, "claude", "--continue"] } },
  ]);
});

test("explicit host start plans retain the original argv for every plan kind", () => {
  // #given
  const repo = { kind: "repo", machine: null, folder: "/code/project", main: "primary" };
  const claude = ["claude", "--continue"];
  const launcher = "/home/user/.local/bin/herdr-nono-run";

  // #when
  const plans = [
    startPlan(repo, "worktree", claude, "host", launcher),
    startPlan(repo, "main", claude, "host", launcher),
    startPlan({ ...repo, main: null }, "main", claude, "host", launcher),
  ];

  // #then
  expect(plans).toEqual([
    { kind: "worktree", props: { folder: "/code/project", machine: null, argv: ["claude", "--continue"] } },
    { kind: "run", command: "tab.new", args: { space: "primary", folder: "/code/project", argv: ["claude", "--continue"] } },
    { kind: "run", command: "space.new", args: { folder: "/code/project", machine: "", argv: ["claude", "--continue"] } },
  ]);
});
