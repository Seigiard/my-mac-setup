import { expect, test } from "bun:test";
import { join } from "node:path";

const subjectPath =
  process.env.MY_SPACES_ORIGINS_PATH ?? join(import.meta.dir, "../home/private_dot_config/herdr-app/mods/my-spaces/origins.js");

const { nextOrigins } = await import(subjectPath);

const record = (repo: string, main: string, linked: boolean) => ({ repo, main, linked });

test("a main space keeps its role when its live place enters a worktree", () => {
  // #given
  const previous = { space: record("repo-a", "/a", false) };
  const live = { space: record("repo-a", "/a", true) };
  // #when
  const result = nextOrigins(previous, live);
  // #then
  expect(result).toEqual({ space: { repo: "repo-a", main: "/a", linked: false } });
});

test("a linked space keeps its role when its live place enters the main checkout", () => {
  // #given
  const previous = { space: record("repo-a", "/a", true) };
  const live = { space: record("repo-a", "/a", false) };
  // #when
  const result = nextOrigins(previous, live);
  // #then
  expect(result).toEqual({ space: { repo: "repo-a", main: "/a", linked: true } });
});

test("a space keeps its role when its live place has no repository", () => {
  // #given
  const previous = { space: record("repo-a", "/a", true) };
  const live = { space: null };
  // #when
  const result = nextOrigins(previous, live);
  // #then
  expect(result).toEqual({ space: { repo: "repo-a", main: "/a", linked: true } });
});

test("a space adopts the live role when it moves to a different repository", () => {
  // #given
  const previous = { space: record("repo-a", "/a", false) };
  const live = { space: { ...record("repo-b", "/b", true), branch: "feature" } };
  // #when
  const result = nextOrigins(previous, live);
  // #then
  expect(result).toEqual({ space: { repo: "repo-b", main: "/b", linked: true } });
});

test("closed spaces are removed while existing spaces retain their roles", () => {
  // #given
  const previous = { closed: record("repo-a", "/a", true), open: record("repo-a", "/a", false) };
  const live = { open: null };
  // #when
  const result = nextOrigins(previous, live);
  // #then
  expect(result).toEqual({ open: { repo: "repo-a", main: "/a", linked: false } });
});

test("a new space adopts its live repository role", () => {
  // #given
  const previous = {};
  const live = { space: { ...record("repo-a", "/a", true), branch: "feature" } };
  // #when
  const result = nextOrigins(previous, live);
  // #then
  expect(result).toEqual({ space: { repo: "repo-a", main: "/a", linked: true } });
});

test("a new space without a live repository has no origin", () => {
  // #given
  const previous = {};
  const live = { space: null };
  // #when
  const result = nextOrigins(previous, live);
  // #then
  expect(result).toEqual({});
});

test("an older origin without a repository is replaced by the live role", () => {
  // #given
  const previous = { space: { main: "/old", linked: false } };
  const live = { space: record("repo-a", "/a", true) };
  // #when
  const result = nextOrigins(previous, live);
  // #then
  expect(result).toEqual({ space: { repo: "repo-a", main: "/a", linked: true } });
});

test("an older origin without a repository is omitted when the live place has none", () => {
  // #given
  const previous = { space: { main: "/old", linked: false } };
  const live = { space: null };
  // #when
  const result = nextOrigins(previous, live);
  // #then
  expect(result).toEqual({});
});

test("an absent held space keeps its role while an unheld space is removed", () => {
  // #given
  const previous = { held: record("repo-a", "/a", false), closed: record("repo-a", "/a", true) };
  const live = {};
  // #when
  const result = nextOrigins(previous, live, ["held"]);
  // #then
  expect(result).toEqual({ held: { repo: "repo-a", main: "/a", linked: false } });
});

test("a held space present in the live list adopts a different repository", () => {
  // #given
  const previous = { space: record("repo-a", "/a", false) };
  const live = { space: record("repo-b", "/b", true) };
  // #when
  const result = nextOrigins(previous, live, ["space"]);
  // #then
  expect(result).toEqual({ space: { repo: "repo-b", main: "/b", linked: true } });
});

test("an absent held older origin without a repository is omitted", () => {
  // #given
  const previous = { space: { main: "/old", linked: false } };
  const live = {};
  // #when
  const result = nextOrigins(previous, live, ["space"]);
  // #then
  expect(result).toEqual({});
});
