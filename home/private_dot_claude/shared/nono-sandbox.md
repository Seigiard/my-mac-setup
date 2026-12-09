# Herdr's nono sandbox

You run inside a nono sandbox that Herdr started. Its profile is named in `$HERDR_NONO_PROFILE`: `herdr-claude`, or `herdr-claude-<repo>` when the repository has its own. The `nono-sandbox` skill explains the sandbox in general; this file carries what differs on this machine.

## The profile lives in `my-mac-setup`

`~/.config/nono/profiles/` is written by chezmoi. A draft accepted with `nono profile promote` is overwritten at the next `chezmoi apply`, so a grant that must last is a change in the repository `Seigiard/my-mac-setup`:

- every profile renders from `home/.chezmoitemplates/nono-herdr-profile.json`;
- a repository's additions are its entry in `home/.chezmoidata/nono.yaml`;
- `docs/herdr-worktrees.md`, section "Sandboxed agents", describes both.

Every profile is rendered complete. A profile that `extends` another user profile loses its ports, credentials, and URL grants, so derive nothing with `extends`.

## When access is denied

1. Find the cause: `nono why --self --path <path> --op <read|write>`, or for a host the proxy's refusal.
2. Tell the user what was denied, which list of which entry would grant it (`read`, `allow`, `allow_domain`, an AWS service), and that the grant takes effect when the agent starts again: a running sandbox keeps the profile it started with.
3. Continue with the work that does not need the grant. An agent that must have the access now is started by the user with the sandbox `host`.

A setuid program cannot start in the sandbox on macOS, under any profile: `ps`, `top`, and `sudo` fail with `Operation not permitted` (`EPERM` from `posix_spawn`). No grant fixes it. A tool that needs one, such as a script that reads the process list with `ps`, runs outside the sandbox: report it and ask the user to start the agent with the sandbox `host`.

## AWS

Only a repository whose data entry has `aws` reaches AWS, and only its listed profiles and services. nono signs the requests outside the sandbox; the keys in `$AWS_CONFIG_FILE` are placeholders.

- `Bad Gateway` from an `aws` command means the user's AWS sign-in has expired. Ask the user to run `aws sso login --profile <profile>`, then repeat the command; the sandbox needs no restart.
- `Failed to connect to proxy URL` from an `aws` command means the service is outside the profile's `aws.services`.
- A command that signs on the spot, with no request to AWS, returns a value signed by the placeholder keys, which AWS rejects: `aws rds generate-db-auth-token`, a presigned S3 URL. Work that needs one, such as a query against a database behind IAM authentication, runs outside the sandbox: ask the user to start the agent with the sandbox `host`.

## Other credentials

`LINEAR_API_KEY` is a placeholder that nono's proxy replaces on the way to Linear. The keychain and `~/.aws` are closed.
