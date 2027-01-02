# External coding-agent CLI flags (headless invocation)

For working subagents, follow **Child agents** in `~/.claude/shared/long-running-work.md`. Check the permissions of each external CLI before use.

**Provenance.** The `claude` row is **verified live** here (Claude Code 2.1.181:
`claude -p` returns clean output, generates its own child session, does not
contaminate the parent transcript). The Codex row uses the installed CLI. The remaining rows are transcribed from
**oh-my-claude source** and are **not independently verified** in this repo —
treat them as a starting point, re-check each CLI's `--help` before wiring it in.

Source files (oh-my-claude-sisyphus npm package):
`scripts/run-provider-advisor.js` and `dist/team/model-contract.js`.

## Flags

| Provider | Binary | Headless invocation | Output |
|---|---|---|---|
| claude | `claude` | `claude -p <prompt>` (or `claude -p` reading the prompt from stdin) | plain text |
| codex | `codex` | `codex exec --no-subagents --json -` with stdin | JSONL events |
| gemini | `gemini` | `gemini -p <prompt> --yolo` (a.k.a. `--approval-mode yolo`) | plain text |
| grok | `grok` | `grok -p <prompt> --always-approve` | plain text |
| cursor | `cursor-agent` | `cursor-agent --print --force --trust --sandbox disabled <prompt>` | plain text |
| antigravity | `agy` | `agy --dangerously-skip-permissions -p <prompt>` | plain text |

## Per-provider gotchas

- **Prompt via stdin vs argv (the #3221 trap).** The claude CLI parses a prompt
  whose first token starts with `-` (a leading dash or YAML frontmatter `---`) as
  an **option** and drops the prompt; long / multiline argv is fragile too. Route
  those over stdin (`claude -p` with no prompt arg reads stdin). A future headless
  implementation must pipe when the prompt is leading-dash, multiline, or longer
  than 500 characters; otherwise it can keep `-p <prompt>` in argv.
  - oh-my-claude pipes **codex** and **gemini** via stdin on the same condition
    (multiline / > 500 chars / Windows).
  - **grok** never pipes the prompt — its stdin is reserved for ACP JSON-RPC.
  - **cursor** never pipes — keep stdin closed so prompt bytes aren't read as
    interactive input.
  - **antigravity (`agy`)** never pipes — `-p` takes the prompt as its **value**
    (next token); `agy -p` with no value errors "flag needs an argument".

- With `codex exec --json`, the child's answer is the last `agent_message` with phase `final_answer` before `turn.completed`. A question in that message or in an earlier `final_answer` message marks a child that stopped: before you accept the answer, follow **Child agents** in `~/.claude/shared/long-running-work.md`, which says how to recognise the question and what to do. Check for `turn.completed` and a successful exit. Add `--sandbox read-only` to restrict filesystem writes.

- **antigravity (`agy`) is fragile headless.** Known upstream non-TTY bug
  (`google-antigravity/antigravity-cli#76`): it can exit 0 with **no output**, or
  **hang indefinitely**, and its own `--print-timeout` is non-functional. Bound the
  subprocess yourself and kill with **SIGKILL** (a catchable SIGTERM can be trapped
  and hang past the timeout). Treat empty-output-exit-0 as a failure. **Unsupported
  on Windows** (the `-p` argv path is unreliable there) — fall back to `gemini`.

- **Spawning a non-claude provider from inside Claude Code.** Strip Claude session
  markers so the child doesn't detect/inherit the active session:
  `CLAUDECODE`, `CLAUDE_CODE_ENTRYPOINT`, plus the session-id vars
  (`CLAUDE_CODE_SESSION_ID` here; oh-my-claude's list also names
  `CLAUDE_SESSION_ID` / `CLAUDECODE_SESSION_ID`). For **codex** also strip
  `RUST_LOG` / `RUST_BACKTRACE` / `RUST_LIB_BACKTRACE`.
  - For spawning a **child claude**, stripping is **not** needed (verified 2026-06-28
    on 2.1.181): Claude Code already isolates child sessions via
    `CLAUDE_CODE_CHILD_SESSION`.

- **Security gate.** oh-my-claude blocks every non-claude provider when an
  external-LLM-disable policy is set. A yolo mode here should have an equivalent
  opt-in/opt-out.
