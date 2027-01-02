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

Start a fresh subagent for each attempt. Use the OpenAI model and effort for the assigned tier in `~/.claude/shared/model-tiers.md`. Follow **Child agents** in `~/.claude/shared/long-running-work.md`. Give the child the prompt contents and the ticket checkout, including the current lock and uncommitted changes.

Record the child's estimate and handle with the attempt. Collect the terminal result and check the report and diff. Treat a failed launch, failed turn, unsuccessful exit or missing final answer as incomplete. Follow **When a child fails** in `tdd/SKILL.md`. One state is terminal before the child exits: its commit is the branch tip, and the test command and checks have the results its brief requires on that commit: green for an implementer, the required red for a test writer in prepare mode. Accept the child on that evidence and stop it; the diff and the check logs then stand in for its exit and its report, and Verdicts records a Risks section the child did not write as missing. On the turn at twice the estimate, a child that is not terminal is reported to the caller or cancelled.

**Resuming a child** for missing work keeps the same session, tier, checkout and attempt number. Send the missing work through the original handle. If continuation is unavailable, record the missing report in Verdicts and follow the diagnosis rules for a fresh attempt.
