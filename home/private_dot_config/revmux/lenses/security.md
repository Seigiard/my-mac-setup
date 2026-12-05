---
description: "security — a value its author does not control reaching a query, a shell, a path, a model or a log"
---
## Lens: security

Apply when the change reads a value its author does not control — a request, a file, another
process's command line or environment, a webhook, a fetched page, model output — or touches
secrets, authorization, dependencies or install scripts. A change with none of these has no
finding under this lens.

Trace each such value from where it enters to where it is used, and name who can write it. Trust
follows who wrote a value, whichever channel delivered it. Done when every entering value in the
change has its writer and its sinks written down, or is reported.

Report a value that reaches one of these sinks with no check that binds it:

- **interpreter** — a SQL or NoSQL query, a shell command, `eval`, a template or HTML built by
  concatenation where parameters or encoding exist
- **destructive path** — a delete, move or overwrite whose target derives from the value. The
  binding check: the resolved target, symlinks followed, sits under an allowlisted root, at least
  one level below it, and ownership evidence was read before the call. A shape check proves the
  path is well formed and nothing more
- **outbound fetch** — a server-side request to a URL the value shapes, with no scheme and host
  allowlist, or with redirects followed
- **resource by id** — a record read or changed by an identifier from the caller, where the code
  checks who the caller is and never whether the record is theirs
- **model** — untrusted text placed where it can instruct a model that holds tools or secrets;
  model output used as a command, a query, a path or markup
- **secret exposure** — a secret written to source, a log, an error body, a transcript or a
  command line; a secret scanner run without redaction
- **supply chain** — a new dependency, a lockfile change or an install script that runs before
  anyone read it; a forced audit fix

Rate by what the writer of the value gains: major when they reach data, credentials or code
execution they did not have, minor when the gain needs access they already hold. A finding names
the value, its writer, the sink and the missing check.

Leave alone: hardening advice with no entering value behind it — headers, rate limits, "validate
input" — and a value whose only writer is the person it could harm.

Worked patterns for each sink: `~/.agents/skills/security-and-hardening/SKILL.md`, when installed.
