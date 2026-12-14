import { expect, test } from "bun:test";
import { removalLine, removalPlan } from "../home/private_dot_config/herdr-app/mods/my-agent-remove/removal.js";

const facts = {
  title: "Fix login",
  pane: "pane-1",
  space: "space-1",
  linked: true,
  top: "/trees/fix-login",
  main: "/code/project",
  branch: "fix-login",
  commits: 0,
  files: 0,
  others: 0,
};

test.each([
  {
    name: "linked checkout with a branch",
    input: facts,
    expected: {
      kind: "worktree",
      steps: [
        { run: "space.close", args: { id: "space-1", confirmed: true } },
        { git: ["worktree", "remove", "--force", "/trees/fix-login"], cwd: "/code/project" },
        { git: ["branch", "-D", "fix-login"], cwd: "/code/project" },
      ],
    },
  },
  {
    name: "linked checkout with detached HEAD",
    input: { ...facts, branch: null },
    expected: {
      kind: "worktree",
      steps: [
        { run: "space.close", args: { id: "space-1", confirmed: true } },
        { git: ["worktree", "remove", "--force", "/trees/fix-login"], cwd: "/code/project" },
      ],
    },
  },
])("removal plan closes the space before deleting a $name", ({ input, expected }) => {
  // #given
  const agent = input;

  // #when
  const plan = removalPlan(agent);

  // #then
  expect(plan).toEqual(expected);
});

test.each([
  { name: "primary checkout", input: { ...facts, linked: false, top: "/code/project" } },
  { name: "space outside a repository", input: { ...facts, linked: false, top: null, main: null, branch: null } },
  { name: "worktree with another agent", input: { ...facts, others: 1 } },
])("removal plan only closes the pane in a $name", ({ input }) => {
  // #given
  const agent = input;

  // #when
  const plan = removalPlan(agent);

  // #then
  expect(plan).toEqual({ kind: "agent", steps: [{ run: "pane.close", args: { pane: "pane-1" } }] });
});

test.each([
  {
    name: "no unpushed work",
    input: facts,
    expected: 'Stops "Fix login" and deletes the worktree /trees/fix-login and the branch fix-login.',
  },
  {
    name: "multiple commits and files",
    input: { ...facts, commits: 3, files: 2 },
    expected:
      'Stops "Fix login" and deletes the worktree /trees/fix-login and the branch fix-login. 3 commits and 2 files not on origin will be lost.',
  },
  {
    name: "one commit",
    input: { ...facts, commits: 1 },
    expected: 'Stops "Fix login" and deletes the worktree /trees/fix-login and the branch fix-login. 1 commit not on origin will be lost.',
  },
  {
    name: "one changed file",
    input: { ...facts, files: 1 },
    expected: 'Stops "Fix login" and deletes the worktree /trees/fix-login and the branch fix-login. 1 file not on origin will be lost.',
  },
  {
    name: "multiple commits and one changed file",
    input: { ...facts, commits: 2, files: 1 },
    expected:
      'Stops "Fix login" and deletes the worktree /trees/fix-login and the branch fix-login. 2 commits and 1 file not on origin will be lost.',
  },
  {
    name: "detached HEAD",
    input: { ...facts, branch: null },
    expected: 'Stops "Fix login" and deletes the worktree /trees/fix-login.',
  },
])("confirmation describes a worktree with $name", ({ input, expected }) => {
  // #given
  const agent = input;

  // #when
  const line = removalLine(agent);

  // #then
  expect(line).toBe(expected);
});

test.each([
  {
    name: "primary checkout",
    input: { ...facts, linked: false, top: "/code/project" },
    expected: 'Stops "Fix login". No worktree or branch is removed.',
  },
  {
    name: "space outside a repository",
    input: { ...facts, linked: false, top: null, main: null, branch: null },
    expected: 'Stops "Fix login". No worktree or branch is removed.',
  },
  {
    name: "one other agent",
    input: { ...facts, others: 1 },
    expected: 'Stops "Fix login". 1 other agent runs in this worktree, so the worktree and its branch stay.',
  },
  {
    name: "two other agents",
    input: { ...facts, others: 2 },
    expected: 'Stops "Fix login". 2 other agents run in this worktree, so the worktree and its branch stay.',
  },
])("confirmation says nothing is removed for a $name", ({ input, expected }) => {
  // #given
  const agent = input;

  // #when
  const line = removalLine(agent);

  // #then
  expect(line).toBe(expected);
});
