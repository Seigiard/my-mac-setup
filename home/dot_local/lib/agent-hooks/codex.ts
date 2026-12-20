import { runPreToolUse } from "./pre-tool-use.ts";

if (import.meta.main) process.exit(runPreToolUse("codex", process.env.SHELL));
