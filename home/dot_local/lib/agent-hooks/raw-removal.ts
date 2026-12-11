// Recognizes a command that deletes past the shell function named rm.

import { posix } from "node:path";

import { parseShellSegments } from "./setup-commands.ts";
import { commandOf, typedCommandOf, wordsOf, type Variables } from "./shell-words.ts";

const REMOVERS = new Set(["rm", "grm", "srm", "unlink", "gunlink", "shred", "gshred"]);

/** zsh is absent: it reads the same startup file, so it runs the function too. */
const SHELLS = new Set(["bash", "sh", "dash", "ksh"]);

const FINDERS = new Set(["find", "gfind", "fd"]);

const FINDER_EXEC = new Set(["-exec", "-execdir", "-ok", "-okdir", "-x", "-X", "--exec", "--exec-batch"]);

/** Whether a program started with these words deletes files, with no shell function in its way. */
function removes(words: string[]): boolean {
  const name = posix.basename(words[0] ?? "");

  if (REMOVERS.has(name)) return true;

  if (!SHELLS.has(name)) return false;
  const flag = words.findIndex((word) => /^-[a-z]*c$/.test(word));
  const script = flag === -1 ? "" : (words[flag + 1] ?? "");

  return (parseShellSegments(script) ?? []).some((segment) => {
    const inner = wordsOf(commandOf(segment), new Map()).map((word) => word.text);

    return removes(inner);
  });
}

function finderRemoves(words: string[], isTemporary: (path: string) => boolean): boolean {
  if (words.some((word, index) => FINDER_EXEC.has(word) && removes(words.slice(index + 1)))) return true;

  if (!words.includes("-delete")) return false;
  const options = words.findIndex((word, index) => index > 0 && /^[-(!]/.test(word));
  const roots = words.slice(1, options);

  return !(roots.length === 0 ? ["."] : roots).every(isTemporary);
}

export function removesPastFunction(
  segment: string,
  variables: Variables,
  isTemporary: (path: string) => boolean,
): boolean {
  const command = commandOf(segment);
  const words = wordsOf(command, variables).map((word) => word.text);

  if (FINDERS.has(posix.basename(words[0] ?? ""))) return finderRemoves(words, isTemporary);

  // A launched rm is a program; a typed one is the function.
  if (words[0] === "rm" && typedCommandOf(segment) === command) return false;

  return removes(words);
}
