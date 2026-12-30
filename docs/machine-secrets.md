# Machine secrets

How API keys and SSH keys reach a machine without a password manager in the
loop. The decision and its trade-offs are in
[ADR-0023](adr/0023-deliver-machine-secrets-with-age-and-per-machine-identities.md);
the vocabulary (Machine identity, Enrollment, Revocation) is in
[`GLOSSARY.md`](../GLOSSARY.md).

## The model in one screen

```text
home/private_dot_config/secrets/encrypted_private_api-keys.yaml.age   (git: ciphertext)
        │  chezmoi apply, decrypted with ~/.config/chezmoi/key.txt
        ▼
~/.config/secrets/api-keys.yaml   (plaintext, mode 0600)
~/.zshenv                         (the same values, as `export` lines)
```

- **One secrets file per scope.** On the laptops, `api-keys.yaml` is a flat
  YAML map, `NAME: "value"`, and the single source of truth for every API key
  the shell exports. It is encrypted for every enrolled laptop at once. The
  agents VM reads a second file instead: see "The agents VM" below.
- **One identity per laptop.** `~/.config/chezmoi/key.txt` is an `age` key
  pair generated on that laptop. It never leaves the laptop and is never
  committed. Its public half is the `age_recipient` of the laptop's role in
  `home/.chezmoidata/machines.yaml`.
- **No identity, no secrets.** The server, CI, Docker, and a laptop before
  enrollment have no identity. There `.chezmoiignore` drops the decrypted
  target and `.zshenv` renders without the keys; apply still succeeds.
- **Identity present but unable to decrypt** (the file was encrypted before
  this laptop was enrolled): apply fails on `.zshenv`. That is deliberate. A
  shell silently missing its keys is harder to notice than a failed apply.
- **SSH keys are not secrets of the store.** Each laptop's private key sits at
  `~/.ssh/<role>` on that laptop only, with no passphrase. chezmoi manages the
  public keys and `authorized_keys`; the private key is placed by hand.

## Keylet release signing

Chezmoi copies the encrypted signing bundle to
`~/Library/Application Support/Keylet Signing/release.pem.age` on enrolled Macs.
The source is `home/private_Library/private_Application Support/private_Keylet Signing/private_release.pem.age`.
Keep the source name free of the `encrypted_` prefix so the deployed file remains encrypted.
Keylet's release script decrypts it only for signing. The app itself needs no access to the key.

Follow the laptop enrollment steps below before retiring the last enrolled Mac.
`make reencrypt-secrets` updates both the API keys and the Keylet bundle.
On the replacement Mac, run `make release` in the Keylet repository to check the signing identity.
Losing every enrolled identity makes the Git copies unusable. If a laptop identity leaks,
rotate the signing certificate too. Revocation cannot protect earlier commits.

## Day to day

### Change or add a value

```sh
make edit-secrets        # decrypts into $EDITOR, re-encrypts on save
chezmoi apply            # re-renders ~/.zshenv and ~/.config/secrets/api-keys.yaml
git commit -am "Rotate <name>" && git push
```

On the other laptop: `chezmoi update`. Open a new shell to pick up the values.

`make edit-secrets` edits the file in this checkout (`--source=./home`), so the
commit lands here. It reads the identity and the recipients from the host
chezmoi config, which `chezmoi init` regenerates; see the enrollment note on
stale recipients below.

### Add a new exported variable

A new key needs more than a line in the secrets file:
the unattended full-fixture profile renders `.zshenv` from canary values for
the fixtures the inventory lists, and `make test-python` (`tests/test_docker_contract.py`) checks that
each inventory row lists exactly the fixtures its source template reads:

1. Add `NAME: "value"` through `make edit-secrets`.
2. Add `export NAME={{ $secrets.NAME | quote }}` to the age branch of
   `home/dot_zshenv.tmpl`, and the matching
   `export NAME={{ env "MMS_CHEZMOI_FIXTURE_NAME" | quote }}` to its
   full-fixture branch.
3. Register `MMS_CHEZMOI_FIXTURE_NAME` in
   `tests/helpers/chezmoi-unattended-targets.tsv`, and set the canary in
   `tests/helpers/common.bash`, `.github/workflows/test-dotfiles.yml`,
   `docker/docker-compose.yml` and `docker/Dockerfile.ubuntu`.
4. No per-key canary assertion list needs a manual update. The age-branch
   fixture derives its keys from the `$secrets.NAME` references in the copied
   template, and the contract test checks that the fixture inventory matches
   the template. A template key missing from the secrets file fails the
   render with `map has no entry for key`, so the problem is reported instead
   of being silently omitted.

## Enrollment: a new laptop, or a reinstalled one

On the **new laptop**, after its first `chezmoi apply` (the Brewfile installs
`age`; a first apply without an identity succeeds and simply brings no keys):

```sh
age-keygen -o ~/.config/chezmoi/key.txt
chmod 600 ~/.config/chezmoi/key.txt
age-keygen -y ~/.config/chezmoi/key.txt      # prints age1...
```

Put the printed public key into the laptop's role in
`home/.chezmoidata/machines.yaml` as `age_recipient`, commit, push.

On an **already enrolled laptop**:

```sh
git pull
chezmoi init                 # refreshes the recipient list in the host config
make reencrypt-secrets       # decrypts with this laptop's key, encrypts for all recipients
make reencrypt-agent-secrets # the agents file is encrypted for every laptop too
git commit -am "Enroll <role>" && git push
```

Back on the new laptop: `chezmoi init && chezmoi apply`. Until this step, the
new laptop has no API keys, and an apply there fails on `.zshenv` if a stale
secrets file is present with the identity already in place; pull first.

A reinstalled laptop is a new laptop: its old identity is gone with the disk.
Replace the role's `age_recipient` and re-encrypt the same way.

## Revocation: a lost or retired laptop

1. Remove `age_recipient` from the role in `machines.yaml`.
2. `chezmoi init && make reencrypt-secrets && make reencrypt-agent-secrets` on
   an enrolled laptop; commit, push.
3. Remove the role's public key from the other machines' `authorized_keys`
   lists in `machines.yaml` and from GitHub; apply on each machine.

Revocation stops the laptop from reading **future** versions. Every earlier
version in git history is still readable with its identity. For a lost or
compromised laptop, rotate the values themselves afterwards, in both files: a
laptop identity also reads the agents file. For a laptop that
was retired in your hands, revocation alone is enough.

## SSH keys

| Role | Private key | Public key | Committed |
|---|---|---|---|
| `mbp2026` | `~/.ssh/mbp2026` | `~/.ssh/mbp2026.pub` | public key only |
| `mbp2021` | `~/.ssh/mbp2021` | `~/.ssh/mbp2021.pub` | public key only |
| `server` | none | none | nothing |
| `agents` | `~/.ssh/agents`, on the VM only | `~/.ssh/agents.pub` | public key only |

`~/.ssh/config` names the role's private key with `IdentitiesOnly yes` and no
agent, so every ssh and git-over-ssh call works in a remote session without a
prompt. The key has no passphrase: a passphrase in the macOS keychain is
unreachable from an SSH session with no GUI login, which is the situation this
model exists for. FileVault and file mode 0600 are the protection at rest; a
lost laptop is handled by revocation above.

To replace a laptop's key: `ssh-keygen -t ed25519 -f ~/.ssh/<role> -N ""`,
copy the new public key over `home/private_dot_ssh/<role>.pub`, replace the
matching entries in the other roles' `authorized_keys` lists in
`machines.yaml`, register it on GitHub, and apply on every machine. Keep one
session open to each machine until a fresh login succeeds.

The server keeps no outbound key (ADR-0004). Attended git access from the
server uses a dedicated forwarded session: `ssh -A server`.

GitHub HTTPS remotes use the `gh` token (`home/dot_gitconfig.tmpl`); that path
needs neither the SSH key nor an agent.

The 1Password app's SSH agent is not referenced anywhere any more. Keep it
turned off (**Settings → Developer → Use the SSH agent**) so nothing still
pointed at it brings its approval prompts back.

## The agents VM

The `agents` role is the Incus VM on the homelab server where agents and
herdr-core run. It is an exception to the keyless, secret-less server rule
([ADR-0027](adr/0027-give-the-agents-vm-its-own-key-and-secrets.md)): it holds
its own SSH key and its own Machine identity, and it reads a secrets file of
its own.

```text
home/private_dot_config/secrets/encrypted_private_agents-api-keys.yaml.age   (git: ciphertext)
        │  chezmoi apply on the VM, decrypted with its ~/.config/chezmoi/key.txt
        ▼
~/.config/secrets/agents-api-keys.yaml   (plaintext, mode 0600, VM only)
~/.zshenv                                (every entry, as an `export` line)
```

- **Two files, two reader sets.** The laptop file is encrypted for the roles
  without a `secrets_scope` in `machines.yaml`: the laptops. The agents file
  is encrypted for every enrolled role: the VM reads it, the laptops edit it.
  The VM identity cannot decrypt the laptop file.
- **Every entry is exported.** The VM's `.zshenv` exports each `NAME: "value"`
  entry of the agents file, so a new key needs no template or fixture change.
  A name that is not an environment variable name fails the apply.
- **The file starts empty.** It holds an empty map until the owner adds
  values. Put in it only what an agent in the VM may use and lose.

Run a command in the VM from a laptop through the server host, until the
laptop's `~/.ssh/config` is applied and `ssh agents` works:

```sh
ssh server 'sudo incus exec agents -- sudo -iu agent <command>'
```

### Change or add an agents value

On an enrolled laptop:

```sh
make edit-agent-secrets      # decrypts into $EDITOR, re-encrypts for every enrolled role
git commit -am "Add <name> for the agents VM" && git push
```

On the VM: `chezmoi update`, then start a new shell. `make edit-agent-secrets`
calls age directly with the recipients from `machines.yaml`; `make
edit-secrets` and the host chezmoi config do not cover this file.

### The names the VM expects

The owner chose these entries for the agents file. The values are added with
`make edit-agent-secrets`; none is committed in plaintext.

| Name | Read by |
|---|---|
| `CLAUDE_CODE_OAUTH_TOKEN` | Claude Code. Create it on a laptop with `claude setup-token`. |
| `GH_TOKEN` | `gh` and git over HTTPS. A fine-grained token limited to the agents' repositories. |
| `OPENROUTER_API_KEY` | OpenCode and Pi model access |
| `TAVILY_API_KEY`, `TAVILY_API_KEY_1`, `TAVILY_API_KEY_2`, … | web search; the distinct values form one pool and each shell exports one of them as `TAVILY_API_KEY` |
| `LINEAR_API_KEY` | Linear CLI |

Codex keeps its own login and takes no entry: run `codex login --device-auth`
once in the VM. The login lives in `~/.codex/auth.json` on the VM disk and is
gone after a rebuild.

### Git access from the VM

The VM reaches GitHub over HTTPS with `GH_TOKEN`. The managed `~/.gitconfig`
makes `gh` the credential helper for `github.com` and rewrites
`git@github.com:` and `ssh://git@github.com/` remotes to HTTPS, so either
remote form uses the token. Check from the VM, in a new shell after the token
is in place:

```sh
gh auth status
git ls-remote git@github.com:<owner>/<repository>.git
```

The token belongs to the owner's account and reaches only the repositories it
was limited to. Because of the rewrite, GitHub never sees the VM's SSH key at
`~/.ssh/agents`; the key is unused until the owner grants it somewhere.

### Enrollment: a new or restored VM

The VM identity and the SSH key exist only on the VM disk. A VM rebuilt from
scratch, or restored from a snapshot taken before they were generated, has
neither. On the **VM**, before or after the first apply:

```sh
mkdir -p ~/.config/chezmoi ~/.ssh && chmod 700 ~/.config/chezmoi ~/.ssh
chezmoi age-keygen -o ~/.config/chezmoi/key.txt     # prints the public key
ssh-keygen -t ed25519 -f ~/.ssh/agents -N "" -C "SSH agents"
cat ~/.ssh/agents.pub
```

On an **enrolled laptop**:

1. Put the age public key into the `agents` role in
   `home/.chezmoidata/machines.yaml` as `age_recipient`, and the SSH public
   key into `home/private_dot_ssh/agents.pub`.
2. `make reencrypt-agent-secrets`
3. Update the fingerprint in `tests/bashunit/templates_test.sh` (test 039),
   commit, push.
4. Run `codex login --device-auth` in the VM again.

Back on the VM: `chezmoi update` (or the homelab setup step, which runs
`MMS_MACHINE_ROLE=agents chezmoi init --apply Seigiard/my-mac-setup`). An
apply on a VM whose identity is not a recipient of the agents file fails on
`.zshenv`, the same deliberate failure as on a laptop.

### Revocation: a compromised or retired VM

1. Revoke `GH_TOKEN` and `CLAUDE_CODE_OAUTH_TOKEN` at their issuers, and sign
   the VM's Codex session out of the OpenAI account.
2. Rotate every value in the agents file at its issuer. The VM could read
   every earlier version in git history.
3. Enroll the rebuilt VM as above; its new recipient replaces the old one.

The laptop secrets need no rotation: the VM was never a recipient.
