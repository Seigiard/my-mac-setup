import { readFileSync } from "node:fs";

import type { Decision, ToolEventValue } from "./types.ts";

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

// A dynamic import in try/catch rather than a static one: R4 names a failed
// core import as a path that must let the tool call through, and a static
// import failure would put a stack trace on stderr for every matched call.
let dispatchFn: DispatchFn | undefined;

let setupTools: SetupTools | undefined;

try {
  ({ dispatch: dispatchFn } = await import("./index.ts"));
} catch {
  dispatchFn = undefined;
}

try {
  setupTools = await import("./worktree-setup.ts");
} catch {
  setupTools = undefined;
}

function renderDecision(decision: Decision): string | undefined {
  if (decision.verdict === "block") {
    return JSON.stringify(
      {
        hookSpecificOutput: {
          hookEventName: "PreToolUse",
          permissionDecision: "deny",
          permissionDecisionReason: decision.reason,
        },
      },
      null,
      2,
    );
  }

  if (decision.verdict === "context") {
    return JSON.stringify(
      {
        hookSpecificOutput: {
          hookEventName: "PreToolUse",
          additionalContext: decision.text,
        },
      },
      null,
      2,
    );
  }

  return undefined;
}

export function runPreToolUse(client: "claude" | "codex", shell: string | undefined): number {
  if (!dispatchFn) return 0;

  let raw: ToolEventValue;

  try {
    raw = JSON.parse(readFileSync(0, "utf8"));
  } catch {
    return 0;
  }

  let rendered: string | undefined;

  try {
    // SAFETY: The PreToolUse contract supplies cwd as a string in the parsed event.
    const cwd = (raw as { cwd?: string }).cwd;
    const observation = setupTools?.readSetupObservation(cwd) ?? { state: { status: "absent" } };

    const decision = dispatchFn(client, raw, {
      setup: observation.state,
      shell,
      cwd,
    });

    if (setupTools !== undefined && !setupTools.shouldDeliverSetupDecision(observation, decision)) return 0;

    rendered = renderDecision(decision);
  } catch {
    return 0;
  }

  if (rendered !== undefined) process.stdout.write(`${rendered}\n`);

  return 0;
}
