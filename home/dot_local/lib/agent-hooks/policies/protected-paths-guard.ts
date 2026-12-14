// Keeps rm and mv inside the places an agent may clean up.
//
// An accident guard over the text of a command, not a sandbox: a path built by
// a substitution, a script, or another program passes. agent-rm checks the
// resolved path, so where the shell runs it in place of rm, this guard also
// refuses the spellings that reach the real one.

import { posix } from "node:path";

import { isMoveOnly, REMOVABLE_SUMMARY, removalOf } from "../deletable-paths.ts";
import { removesPastFunction } from "../raw-removal.ts";
import { parseShellSegments } from "../setup-commands.ts";
import { commandOf, wordsOf, type Variables } from "../shell-words.ts";
import type { Decision, NormalizedEvent, Policy } from "../types.ts";
import { ALLOW, block } from "../types.ts";

const NAME = "protected-paths-guard";

const HOME_DIRECTORY = /^\/(?:Users|home)\/[^/]+(?=\/|$)/;

const ASSIGNMENT = /^(?:export[ \t]+)?([A-Za-z_][A-Za-z0-9_]*)=/;

const LOOP = /^for[ \t]+([A-Za-z_][A-Za-z0-9_]*)/;

const REFUSED_WHOLE = "The whole command was refused, so no part of it ran.";

function protectedReason(path: string): string {
  return (
    `${NAME}: ${path} is protected. The user lets agents delete or move files only ${REMOVABLE_SUMMARY}. ` +
    `${REFUSED_WHOLE} Leave that path in place, run the rest of the command ` +
    "without it, and give the user the exact command to run for it. Do not look for another way to delete or move it."
  );
}

function moveOnlyReason(path: string): string {
  return (
    `${NAME}: the user forbids rm in ~/Documents, which ${path} is in. ${REFUSED_WHOLE} ` +
    "Keep going without asking: move that path with `~/.local/bin/agent-rm <path>...`, then run the rest of the command again."
  );
}

function rawReason(): string {
  return (
    `${NAME}: plain \`rm\` is safe here: it deletes temporary files and moves project files aside. ` +
    `This command deletes past it. ${REFUSED_WHOLE} Keep going without asking: run the command again ` +
    "with plain `rm`, or with `~/.local/bin/agent-rm -rf` behind xargs, find -exec, or in place of find -delete. " +
    "Leave a command that needs sudo to the user."
  );
}

function trashReason(): string {
  return (
    `${NAME}: ~/.scratchpad is emptied for good after two days, so only agent-rm moves files into it, after it checks them. ` +
    `${REFUSED_WHOLE} Keep going without asking: use \`~/.local/bin/agent-rm -rf <path>...\` in place of that move.`
  );
}

/** Undefined when the path is relative to a directory this event does not name. */
function absolute(path: string, directory: string | undefined): string | undefined {
  const anchored = path.startsWith("/") || path === "~" || path.startsWith("~/");

  if (!anchored && (directory === undefined || path.startsWith("~"))) return undefined;
  const full = posix.normalize(anchored ? path : posix.join(directory ?? "", path)).replace(/(?<=.)\/$/, "");

  return full.replace(HOME_DIRECTORY, "~");
}

/** The last word mv names, or the one its -t option names. */
function destinationOf(operands: string[]): string {
  const target = operands.indexOf("-t");

  return (target === -1 ? operands.at(-1) : operands[target + 1]) ?? "";
}

/** The paths that would leave their place: all that rm names, all but the last that mv names. */
function removedPaths(name: string, operands: string[]): string[] {
  const options = operands.indexOf("--");

  const paths =
    options === -1
      ? operands.filter((operand) => !operand.startsWith("-"))
      : [...operands.slice(0, options).filter((operand) => !operand.startsWith("-")), ...operands.slice(options + 1)];

  if (name !== "mv") return paths;

  const target = operands.indexOf("-t");

  if (target !== -1) return paths.filter((path) => path !== operands[target + 1]);

  return operands.some((operand) => operand.startsWith("--target-directory")) ? paths : paths.slice(0, -1);
}

function refusalOf(event: NormalizedEvent): string | undefined {
  const variables: Variables = new Map([["HOME", "~"]]);
  const start = event.cwd?.startsWith("/") ? event.cwd : undefined;
  let directory = start;
  let previous: string | undefined;
  // After a subshell or popd, this reader cannot tell which directory is current.
  let uncertain = false;

  for (const segment of parseShellSegments(event.command) ?? []) {
    const loop = segment.match(LOOP);

    if (loop !== null) variables.delete(loop[1]);
    let rest = segment.replace(/^[ \t]+/, "");

    for (let found = rest.match(ASSIGNMENT); found !== null; found = rest.match(ASSIGNMENT)) {
      const [value] = wordsOf(rest.slice(found[0].length), variables);

      if (value?.known) variables.set(found[1], value.text);
      else variables.delete(found[1]);
      const next = commandOf(rest);

      if (next === rest) break;
      rest = next;
    }

    if (directory !== undefined) variables.set("PWD", directory);
    else variables.delete("PWD");
    const command = commandOf(segment);
    const [first, ...operands] = wordsOf(command, variables);
    const name = first?.text.replace(/^\/(?:usr\/)?bin\//, "") ?? "";

    if (name === "popd" || segment.trimStart().startsWith("(")) uncertain = true;

    if (name === "cd" || name === "pushd" || name === "popd") {
      const target = operands.find((operand) => operand.text !== "--");
      const left = directory;

      if (name === "popd" || target?.text === "-") directory = previous;
      else if (target === undefined) directory = "~";
      else directory = target.known ? absolute(target.text, directory) : undefined;
      previous = left;
    }

    const bases = uncertain ? [directory, start] : [directory];

    const isTemporary = (path: string): boolean => bases.every((base) => removalOf(absolute(path, base) ?? "") === "delete");

    if (event.proxiesRm && removesPastFunction(segment, variables, isTemporary)) return rawReason();

    if (name !== "rm" && name !== "mv") continue;

    if (name === "mv") {
      // The start of a destination is enough, so an unknown tail does not matter.
      const destination = absolute(destinationOf(operands.map((operand) => operand.text)), directory);

      if (/^~\/\.scratchpad(?:\/|$)/.test(destination ?? "")) return trashReason();
    }

    // An unknown word keeps its position, because mv's last word is its destination.
    const unknown = new Set<string>();

    const texts = operands.map((operand, index) => {
      if (operand.known) return operand.text;
      const placeholder = `unknown ${index}`;
      unknown.add(placeholder);

      return placeholder;
    });

    for (const path of removedPaths(name, texts)) {
      if (unknown.has(path) || path === "") continue;

      for (const base of bases) {
        const full = absolute(path, base);

        if (full === undefined) continue;

        if (removalOf(full) === "refuse") return protectedReason(full);

        if (name === "rm" && !event.proxiesRm && isMoveOnly(full)) return moveOnlyReason(full);
      }
    }
  }

  return undefined;
}

function evaluate(event: NormalizedEvent): Decision {
  const refusal = refusalOf(event);

  return refusal === undefined ? ALLOW : block(refusal);
}

export const protectedPathsGuard: Policy = {
  name: NAME,
  tools: ["bash"],
  outcomes: ["block"],
  canary: { tool: "bash", payload: { command: "mv ~/Dropbox /tmp/d" } },
  evaluate,
};
