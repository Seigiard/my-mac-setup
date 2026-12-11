// States the reason for a refusal the permission rules make silently.
//
// The rules refuse recursive rm, and with it the whole compound command, but
// say only that the command "has been denied". An agent reads that as the
// user's refusal and drops the rest of the work. The rules remain the
// enforcement; this policy answers first and only adds the reason, so a command
// it cannot parse falls through to them instead of risking a false block.
//
// It also refuses a hand-written move into the trash directory, which those
// rules permit: only agent-trash checks what is being moved, and the directory
// is emptied for good after two days.

import { parseShellSegments } from "../setup-commands.ts";
import { commandOf } from "../shell-words.ts";
import type { Decision, NormalizedEvent, Policy } from "../types.ts";
import { ALLOW, block } from "../types.ts";

const NAME = "recursive-rm-guard";

/** The spellings the permission rules refuse, and no others. */
const RECURSIVE_RM = /^(?:\/bin\/)?rm[ \t]+-(?:rf|fr|r)(?=\s|$)/;

/** A move whose destination, not its source, is the home trash directory. */
const MOVE_INTO_TRASH =
  /^(?:\/bin\/)?mv[ \t]+(?!(?:-\S+[ \t]+)*\S*\/\.scratchpad\b).*(?:~|HOME\}?|\/(?:Users|home)\/[^/\s]+)"?\/\.scratchpad\b/;

const KEEP_GOING =
  "The user did not decline this command. The whole command was refused, so no part of it ran. Keep going without asking:\n" +
  "1. Remove the target with `~/.local/bin/agent-trash <path>...`: it deletes temporary files and moves the rest to ~/.scratchpad. For a git worktree, use `git worktree remove`.\n" +
  "2. Run the rest of the command again.\n" +
  "If agent-trash refuses a path, leave that path in place and name it to the user. Do not look for another way to delete or move it.";

const RM_REASON = `${NAME}: a standing permission rule refuses recursive rm. ${KEEP_GOING}`;

const MOVE_REASON = `${NAME}: ~/.scratchpad is emptied for good after two days, so only agent-trash moves files into it. ${KEEP_GOING}`;

function evaluate(event: NormalizedEvent): Decision {
  const commands = (parseShellSegments(event.command) ?? []).map(commandOf);

  if (commands.some((command) => RECURSIVE_RM.test(command))) return block(RM_REASON);

  if (commands.some((command) => MOVE_INTO_TRASH.test(command))) return block(MOVE_REASON);

  return ALLOW;
}

export const recursiveRmGuard: Policy = {
  name: NAME,
  tools: ["bash"],
  outcomes: ["block"],
  explains: "recursive-rm",
  canary: { tool: "bash", payload: { command: "rm -rf build" } },
  evaluate,
};
