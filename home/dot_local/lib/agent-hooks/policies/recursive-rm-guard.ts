// States the reason for a refusal the permission rules make silently.
//
// The rules refuse recursive rm, and with it the whole compound command, but
// say only that the command "has been denied". An agent reads that as the
// user's refusal and drops the rest of the work. The rules remain the
// enforcement; this policy answers first and only adds the reason, so a command
// it cannot parse falls through to them instead of risking a false block.

import { parseShellSegments } from "../setup-commands.ts";
import type { Decision, NormalizedEvent, Policy } from "../types.ts";
import { ALLOW, block } from "../types.ts";

const NAME = "recursive-rm-guard";

/** The spellings the permission rules refuse, and no others. */
const RECURSIVE_RM = /^(?:\/bin\/)?rm[ \t]+-(?:rf|fr|r)(?=\s|$)/;

/** What may stand before the command word and still leave it refused. */
const COMMAND_PREFIXES = [
  /^\\\n\s*/,
  /^#[^\n]*(?:\n\s*|$)/,
  /^[({!]\s*/,
  /^(?:if|then|elif|else|while|until|do)\s+/,
  /^[A-Za-z_][A-Za-z0-9_]*=(?:"[^"]*"|'[^']*'|[^\s"';&|]*)\s+/,
  /^xargs(?:\s+-(?:[0rt]|[nPI]\s*\S+))*\s+/,
  /^timeout\s+\d\S*\s+/,
  /^(?:nohup|time)\s+/,
];

const REASON =
  `${NAME}: a standing permission rule refuses recursive rm. The user did not decline this command. ` +
  "The rule refused the whole command, so no part of it ran. Keep going without asking:\n" +
  "1. Move the target instead: `mkdir -p ~/.scratchpad && mv <target> ~/.scratchpad/<name>-$(date +%s)`. " +
  "For a git worktree, use `git worktree remove`.\n" +
  "2. Run the rest of the command again.\n" +
  "Do not look for another spelling of recursive delete.";

function commandOf(segment: string): string {
  let rest = segment.trim();

  while (true) {
    const prefix = COMMAND_PREFIXES.find((candidate) => candidate.test(rest));

    if (prefix === undefined) return rest;

    rest = rest.replace(prefix, "");
  }
}

function evaluate(event: NormalizedEvent): Decision {
  const segments = parseShellSegments(event.command) ?? [];

  return segments.some((segment) => RECURSIVE_RM.test(commandOf(segment))) ? block(REASON) : ALLOW;
}

export const recursiveRmGuard: Policy = {
  name: NAME,
  tools: ["bash"],
  outcomes: ["block"],
  explains: "recursive-rm",
  canary: { tool: "bash", payload: { command: "rm -rf build" } },
  evaluate,
};
