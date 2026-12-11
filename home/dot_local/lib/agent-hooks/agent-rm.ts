// rm for agents. Their shells call it in place of rm (dot_zshenv.tmpl):
// temporary files are deleted, project and personal files move into
// ~/.scratchpad, and everything else is refused.
//
// That directory is emptied after two days, and a sync client treats a move as
// a deletion right away, so a wrong path here is data loss.

import { spawn, spawnSync } from "node:child_process";
import { existsSync, lstatSync, mkdirSync, readdirSync, realpathSync } from "node:fs";
import { homedir } from "node:os";
import { basename, dirname, join, resolve } from "node:path";

import { REMOVABLE_SUMMARY, removalOf } from "./deletable-paths.ts";

const HOME = realpathSync(homedir());

const TRASH = join(HOME, ".scratchpad");

/** A volume mounted under a temporary directory is not temporary. */
const DELETE = process.platform === "darwin" ? ["-rfx", "--"] : ["-rf", "--one-file-system", "--"];

const LONG_OPTIONS = new Map([
  ["--recursive", "r"],
  ["--force", "f"],
  ["--verbose", "v"],
  ["--dir", "d"],
  ["--one-file-system", "x"],
  ["--preserve-root", ""],
]);

/** Prompts are dropped: no one answers them in an agent's shell. */
const SHORT_OPTIONS = "rRfdvxiIPW";

type Command = { options: Set<string>; targets: string[] };

/** Without a path, the target does not exist. */
type Removal = { target: string; path?: string; permanent: boolean };

function fail(message: string): never {
  console.error(`rm: ${message}`);
  process.exit(1);
}

function refuse(path: string, reason: string): never {
  return fail(
    `refused, nothing was removed: ${path}\nReason: ${reason}.\n` +
      "Do not move or delete it another way. Leave it in place and give the user the exact command to run.",
  );
}

function parse(args: string[]): Command {
  const end = args.indexOf("--");
  const targets = end === -1 ? [] : args.slice(end + 1);
  const options = new Set<string>();

  for (const arg of (end === -1 ? args : args.slice(0, end)).toReversed()) {
    if (!arg.startsWith("-") || arg === "-") {
      targets.unshift(arg);
      continue;
    }

    const letters = arg.startsWith("--") ? LONG_OPTIONS.get(arg) : arg.slice(1);

    if (letters === undefined || [...letters].some((letter) => !SHORT_OPTIONS.includes(letter))) {
      fail(`unsupported option, nothing was removed: ${arg}`);
    }

    for (const letter of letters) options.add(letter.toLowerCase());
  }

  return { options, targets };
}

/** Resolves every parent but not the last component, so a symlink is removed and never its destination. */
function resolveTarget(target: string): string | undefined {
  if (["", ".", ".."].includes(target.replace(/\/+$/, "").split("/").at(-1) ?? "")) {
    refuse(`'${target}'`, "the path is empty, or it names a directory by '.', '..' or '/'");
  }

  const path = resolve(process.env.AGENT_RM_CWD ?? "", target);

  return existsSync(dirname(path)) ? join(realpathSync(dirname(path)), basename(path)) : undefined;
}

function checked(target: string): Removal {
  const path = resolveTarget(target);

  if (path === undefined) return { target, permanent: false };
  const inHome = path === HOME || path.startsWith(`${HOME}/`);
  const removal = removalOf(inHome ? `~${path.slice(HOME.length)}` : path);

  if (removal === "refuse") refuse(path, `it is not ${REMOVABLE_SUMMARY}`);

  if (removal === "keep") {
    // The default macOS filesystem ignores case.
    if (basename(path).toLowerCase() === ".git") refuse(path, "it is the Git data of a whole checkout");

    if (lstatSync(path, { throwIfNoEntry: false })?.isDirectory() && existsSync(join(path, ".git"))) {
      refuse(path, "it is a whole Git checkout; a linked worktree goes with 'git worktree remove'");
    }
  }

  return { target, path, permanent: removal === "delete" };
}

/** On macOS morning-cleanup does this, by the same rule. It does not run on Linux. */
function purgeTrash(): void {
  // A rename resets ctime, so an entry's age counts from its move.
  const expired = ["-mindepth", "1", "-maxdepth", "1", "-ctime", "+2"];

  spawn("find", [TRASH, ...expired, "-exec", "rm", ...DELETE, "{}", "+"], { detached: true, stdio: "ignore" }).unref();
}

const { options, targets } = parse(process.argv.slice(2));

if (targets.length === 0 && !options.has("f")) fail("usage: rm [-rfdv] <path>...");

// Every path is checked before the first one is removed.
const removals = targets.map(checked);

removals.forEach(({ target, path, permanent }, index) => {
  const status = path === undefined ? undefined : lstatSync(path, { throwIfNoEntry: false });

  if (path === undefined || status === undefined) {
    if (options.has("f")) return;
    console.error(`rm: ${target}: No such file or directory`);
    process.exitCode = 1;

    return;
  }

  if (status.isDirectory() && !options.has("r") && !(options.has("d") && readdirSync(path).length === 0)) {
    console.error(`rm: ${target}: is a directory`);
    process.exitCode = 1;

    return;
  }

  mkdirSync(TRASH, { recursive: true });
  const destination = join(TRASH, `${basename(path)}-${Date.now()}-${process.pid}-${index}`);
  const [command, ...args] = permanent ? ["rm", ...DELETE, path] : ["mv", "--", path, destination];

  if (spawnSync(command, args, { stdio: ["ignore", "ignore", "inherit"] }).status !== 0) process.exitCode = 1;
  else if (options.has("v")) console.log(permanent ? target : `${target} -> ${destination}`);
});

if (process.platform !== "darwin" && existsSync(TRASH)) purgeTrash();
