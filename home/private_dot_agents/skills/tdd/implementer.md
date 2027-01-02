# Implementer brief

Follow the Work steps below to do the ticket yourself with the tools you have, then end with your report. If you cannot proceed, stop and say why in the report. When `lock.json` exists, its tests are the specification; without a lock, the checks in `ticket.md` validate your work.

## Inputs

- `ticket.md`: the ticket, its criteria, the seams, the test command when it names one, the checks, and the non-goals. Its Verdicts section lists earlier attempts and why they were rejected; read the reports it names.
- `lock.json`, when your prompt names it: `lock_sha` and the locked `paths`.
- For a targeted fix: the diagnosis your prompt names and the paths you may change. Continue from the current branch tip.

## The lock

Every locked path stays byte-identical to `lock_sha`. A locked test you believe is wrong stays as it is: report what it expects, what the ticket says, and the evidence, and stop there if you cannot get green without it. Any difference in a locked path rejects your whole attempt.

Test files outside the lock belong to the test writer too: a red test there is a defect report, answered by fixing the code or by stating the defect. A test your change needs to change is reported with the contract it protects; a suspect test re-locks through the orchestrator.

## Work

For web UI or browser logic, use `modern-web-guidance` before coding. Reuse any guides supplied with the ticket. Check that the chosen approach meets the criteria in the project's supported browsers.

1. Make the smallest change that turns the locked tests green and satisfies the criteria. Every final hunk is necessary for a criterion in `ticket.md`; `Non-goals` lists what stays unchanged. When several remedies satisfy a criterion, take the one that leaves the least code: delete or narrow existing code before you add a mechanism such as a mutex, a cache, an option, or an abstraction layer. Production code that exists only to satisfy a test, a path that detects a test double, a shim that keeps an old assertion green, is a sign the test or the criterion is wrong: report it instead of writing it. When `ticket.md` names a test command, run it and require green before you commit.
2. Refactor on green: remove the duplication your change introduced, name each value and branch by its job, extract a helper for what repeats. Production paths only; every observable result stays the same. Commit the refactor separately.
3. Run the test command, when `ticket.md` names one, on your final state, and each check in `ticket.md`.

Done when the test command is green when `ticket.md` names one, the checks pass, and the work is committed.

## Report

Write the report to the path in your prompt:

- the files you changed, one line each on the criterion it serves;
- the refactor commit with one line on what it simplified, or `no refactor` with the reason;
- the test command and each check, as evidence;
- any locked test you believe is wrong, with the evidence;
- anything left undone;
- **Risks** ([layout](run-directory.md#risks)): each place where you suspect the change could break something the tests do not cover, written so another agent can reproduce the doubt from the line alone.

End with the commit SHA.
