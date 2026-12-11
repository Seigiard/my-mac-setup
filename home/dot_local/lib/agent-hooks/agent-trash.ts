// Removes what an agent made, in place of recursive rm: temporary files are
// deleted, everything else moves into ~/.scratchpad.
//
// morning-cleanup empties that directory after two days, and a sync client
// treats a move as a deletion right away, so a wrong path here is data loss.

import { spawnSync } from "node:child_process";
import { existsSync, lstatSync, mkdirSync, realpathSync } from "node:fs";
import { homedir } from "node:os";
import { basename, dirname, join, resolve } from "node:path";

import { REMOVABLE_SUMMARY, removalOf } from "./deletable-paths.ts";

const HOME = realpathSync(homedir());

const TRASH = join(HOME, ".scratchpad");

/** A volume mounted under a temporary directory is not temporary. */
const DELETE = process.platform === "darwin" ? ["-rfx", "--"] : ["-rf", "--one-file-system", "--"];

type Removal = { path: string; permanent: boolean };

function refuse(path: string, reason: string): never {
  console.error(
    `agent-trash: refused, nothing was removed: ${path}\nReason: ${reason}.\n` +
      "Do not move or delete it another way. Leave it in place and name it to the user.",
  );
  process.exit(1);
}

function isPresent(path: string): boolean {
  return lstatSync(path, { throwIfNoEntry: false }) !== undefined;
}

/** Resolves every parent but not the last component, so a symlink is moved and never its destination. */
function resolveTarget(target: string): string | undefined {
  if (["", ".", ".."].includes(target.replace(/\/+$/, "").split("/").at(-1) ?? "")) {
    refuse(`'${target}'`, "the path is empty, or it names a directory by '.', '..' or '/'");
  }

  const path = resolve(process.env.AGENT_TRASH_CWD ?? "", target);

  return existsSync(dirname(path)) ? join(realpathSync(dirname(path)), basename(path)) : undefined;
}

function checked(target: string): Removal | undefined {
  const path = resolveTarget(target);

  if (path === undefined) return undefined;
  const inHome = path === HOME || path.startsWith(`${HOME}/`);

  const removal = removalOf(inHome ? `~${path.slice(HOME.length)}` : path);

  if (removal === "refuse") refuse(path, `it is not ${REMOVABLE_SUMMARY}`);

  // The default macOS filesystem ignores case.
  if (path.toLowerCase().split("/").includes(".git")) refuse(path, "it is Git's own data");

  if (inHome && lstatSync(path, { throwIfNoEntry: false })?.isDirectory() && existsSync(join(path, ".git"))) {
    refuse(path, "it is a whole Git checkout; a linked worktree goes with 'git worktree remove'");
  }

  return { path, permanent: removal === "delete" };
}

function run(command: string, args: string[]): void {
  if (spawnSync(command, args, { stdio: ["ignore", "ignore", "inherit"] }).status !== 0) process.exit(1);
}

const targets = process.argv.slice(2);

if (targets.length === 0) {
  console.error("usage: agent-trash <path>...");
  process.exit(2);
}

// Every path is checked before the first one is removed.
const removals = targets.map(checked);

mkdirSync(TRASH, { recursive: true });

removals.forEach((removal, index) => {
  if (removal === undefined || !isPresent(removal.path)) {
    console.log(`absent: ${targets[index]}`);

    return;
  }

  const { path, permanent } = removal;

  if (permanent) {
    run("rm", [...DELETE, path]);
    console.log(`deleted: ${path}`);

    return;
  }

  const destination = join(TRASH, `${basename(path)}-${Date.now()}-${process.pid}-${index}`);

  run("mv", ["--", path, destination]);
  console.log(`moved: ${path} -> ${destination}`);
});
