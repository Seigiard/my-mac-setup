import { isAbsolute } from "node:path";

try {
  const { cwd } = await Bun.stdin.json();

  if (isAbsolute(cwd)) {
    const { buildLocalInstructions } = await import("./agent-hooks/local-instructions.ts");
    const { block, warnings } = await buildLocalInstructions(cwd);

    if (block || warnings.length) {
      console.log(
        JSON.stringify({
          hookSpecificOutput: block ? { hookEventName: "SessionStart", additionalContext: block } : undefined,
          systemMessage: warnings.length ? warnings.join("\n") : undefined,
        }),
      );
    }
  }
} catch {
  // A missing library or malformed input must leave the session usable.
}
