import { runPreToolUse } from "./pre-tool-use.ts";

if (import.meta.main) process.exit(runPreToolUse("claude", process.env.CLAUDE_CODE_SHELL ?? process.env.SHELL));
