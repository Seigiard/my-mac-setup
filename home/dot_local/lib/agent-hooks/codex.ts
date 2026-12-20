// Codex PreToolUse transport for the shared dispatch core.

import { readFileSync } from "node:fs";

import type { Decision, ToolEventValue } from "./types.ts";

const CLIENT = "codex";

type SetupTools = typeof import("./worktree-setup.ts");

type DispatchFn = (
  client: string,
  rawEvent: ToolEventValue,
  options?: {
    setup?: ReturnType<SetupTools["readSetupObservation"]>["state"];
    shell?: string;
    cwd?: string;
  },
) => Decision;

let dispatchFn: DispatchFn | undefined;

let setupTools: SetupTools | undefined;

try {
  ({ dispatch: dispatchFn } = await import("./index.ts"));
  setupTools = await import("./worktree-setup.ts");
} catch {
  dispatchFn = undefined;
  setupTools = undefined;
}

export function main(): number {
  if (!dispatchFn) return 0;
  let raw: ToolEventValue;

  try {
    raw = JSON.parse(readFileSync(0, "utf8"));
  } catch {
    return 0;
  }

  try {
    // SAFETY: Codex PreToolUse events carry cwd as a string when provided.
    const cwd = (raw as { cwd?: string }).cwd;
    const observation = setupTools?.readSetupObservation(cwd) ?? { state: { status: "absent" } };
    const decision = dispatchFn(CLIENT, raw, { setup: observation.state, shell: process.env.SHELL, cwd });

    if (setupTools && !setupTools.shouldDeliverSetupDecision(observation, decision)) return 0;

    if (decision.verdict === "block") {
      process.stdout.write(
        `${JSON.stringify({ hookSpecificOutput: { hookEventName: "PreToolUse", permissionDecision: "deny", permissionDecisionReason: decision.reason } }, null, 2)}\n`,
      );
    } else if (decision.verdict === "context") {
      process.stdout.write(
        `${JSON.stringify({ hookSpecificOutput: { hookEventName: "PreToolUse", additionalContext: decision.text } }, null, 2)}\n`,
      );
    }
  } catch {
    return 0;
  }

  return 0;
}

if (import.meta.main) process.exit(main());
