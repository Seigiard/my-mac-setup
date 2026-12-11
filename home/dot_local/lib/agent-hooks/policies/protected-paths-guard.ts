// Keeps rm and mv inside the places an agent may clean up.
//
// An accident guard over the text of a command, not a sandbox: a path built by
// a substitution, a script, or another program passes. agent-trash checks the
// resolved path, and is where recursive deletion is sent.

import { posix } from "node:path";

import { REMOVABLE_SUMMARY, removalOf } from "../deletable-paths.ts";
import { parseShellSegments } from "../setup-commands.ts";
import { commandOf, wordsOf, type Variables } from "../shell-words.ts";
import type { Decision, NormalizedEvent, Policy } from "../types.ts";
import { ALLOW, block } from "../types.ts";

const NAME = "protected-paths-guard";

const HOME_DIRECTORY = /^\/(?:Users|home)\/[^/]+(?=\/|$)/;

const ASSIGNMENT = /^(?:export[ \t]+)?([A-Za-z_][A-Za-z0-9_]*)=/;

const LOOP = /^for[ \t]+([A-Za-z_][A-Za-z0-9_]*)/;

/** Undefined when the path is relative to a directory this event does not name. */
function absolute(path: string, directory: string | undefined): string | undefined {
  const anchored = path.startsWith("/") || path === "~" || path.startsWith("~/");

  if (!anchored && (directory === undefined || path.startsWith("~"))) return undefined;
  const full = posix.normalize(anchored ? path : posix.join(directory ?? "", path)).replace(/(?<=.)\/$/, "");

  return full.replace(HOME_DIRECTORY, "~");
}

/** The paths that would leave their place: all that rm names, all but the last that mv names. */
function removedPaths(name: string, operands: string[]): string[] {
  const options = operands.indexOf("--");

  const paths = options === -1
    ? operands.filter((operand) => !operand.startsWith("-"))
    : [...operands.slice(0, options).filter((operand) => !operand.startsWith("-")), ...operands.slice(options + 1)];

  return name === "mv" ? paths.slice(0, -1) : paths;
}

function protectedPath(event: NormalizedEvent): string | undefined {
  const variables: Variables = new Map([["HOME", "~"]]);
  let directory = event.cwd?.startsWith("/") ? event.cwd : undefined;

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
    const [first, ...operands] = wordsOf(commandOf(segment), variables);
    const name = first?.text.replace(/^\/(?:usr\/)?bin\//, "") ?? "";

    if (name === "cd") {
      const target = operands.find((operand) => operand.text !== "--");
      directory = target === undefined ? "~" : target.known ? absolute(target.text, directory) : undefined;
    }

    if (name !== "rm" && name !== "mv") continue;

    // An unknown word keeps its position, because mv's last word is its destination.
    const unknown = new Set<string>();

    const texts = operands.map((operand, index) => {
      if (operand.known) return operand.text;
      const placeholder = `unknown ${index}`;
      unknown.add(placeholder);

      return placeholder;
    });

    for (const path of removedPaths(name, texts)) {
      const full = unknown.has(path) || path === "" ? undefined : absolute(path, directory);

      if (full !== undefined && removalOf(full) === "refuse") return full;
    }
  }

  return undefined;
}

function evaluate(event: NormalizedEvent): Decision {
  const path = protectedPath(event);

  if (path === undefined) return ALLOW;

  return block(
    `${NAME}: ${path} is protected. The user lets agents delete or move files only ${REMOVABLE_SUMMARY}. ` +
      "The whole command was refused, so no part of it ran. Leave that path in place, run the rest of the command " +
      "without it, and give the user the exact command to run for it. Do not look for another way to delete or move it.",
  );
}

export const protectedPathsGuard: Policy = {
  name: NAME,
  tools: ["bash"],
  outcomes: ["block"],
  canary: { tool: "bash", payload: { command: "mv ~/Dropbox /tmp/d" } },
  evaluate,
};
