# Dispatch

Write the child's prompt to `<role>-<n>.prompt.md`. It carries pointers only, never pasted history:

```text
Role: <test writer | implementer>, attempt <n>.
Mode: <prepare | calibrate>   <- test writer only
Rows: <the false-green risk rows to calibrate>   <- calibrate only
Read your brief first and follow it: <absolute path to test-writer.md or implementer.md>.
Ticket: <run-dir>/ticket.md (its Verdicts section lists earlier attempts and why they were rejected).
Lock: <run-dir>/lock.json   <- when a lock exists: implementer, or a test writer that re-locks or extends it
Targeted fix: <diagnosis ID in Verdicts>   <- targeted fix only
Exclusive file scope: <allowed test paths and fixtures | production paths a mutation may touch | the whole checkout>   <- prepare | calibrate | implementer
Report: <run-dir>/<role>-<n>.report.md; write it by the atomic-write rule and follow the Child rules, both in <absolute path to run-directory.md>.
Work in <checkout> on branch <branch>. Calibration state: <calibration_sha>   <- calibrate only
```

Every child runs on OpenCode, its tier mapped through the OpenCode column of `~/.claude/shared/model-tiers.md`. Keep each attempt in the ticket checkout so the child sees the current lock and working tree.

In T3 Code, follow **Child agents** in `~/.claude/shared/long-running-work.md`. Delegate to OpenCode with shared isolation from the ticket checkout. Pass the prompt contents, model and variant. Record the task ID with the attempt. Collect the terminal result and check the report and diff before judging the attempt. For a failed task, use **When a child fails** in `tdd/SKILL.md`.

Outside T3 Code, choose the first available launch mode:

1. In an hc terminal, use **Ticket children** in `~/.claude/shared/hc-agent-contract.md`.
2. `opencode` is on `PATH`: headless mode. Run the following in the background launch form of `~/.claude/shared/long-running-work.md`, which also owns its supervision. The stdin redirect prevents `opencode run` from waiting for EOF.

   ```bash
   (
     cd <checkout> || exit
     exec opencode run -m <model>#<variant of tier> --standalone --auto --format json "$(cat <prompt>)"
   ) < /dev/null > <run-dir>/<role>-<n>.jsonl 2>&1
   ```

   Keep the process exit status and the JSONL events separate; an `error` event or a log without a final answer is incomplete work.
3. Otherwise no child can start. Stop.

**Resuming a child** for missing work keeps its session, tier, and attempt number. In T3 Code, resume only through a continuation the host offers for that task. If the session ended without a continuation, record the missing report in Verdicts and follow the diagnosis rules for a fresh attempt. In headless mode: the same subshell command with `--session <id>` added and `'<the missing work>'` as the prompt, appending to `<run-dir>/<role>-<n>-resume.jsonl`, where the id is the `sessionID` in the attempt's JSONL log. For hc, follow **Ticket children** in the contract above.
