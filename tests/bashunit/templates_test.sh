#!/usr/bin/env bash
# post-apply: excluded
# templates post-apply suite — bashunit source. Vocabulary (run, assert_*,
# skip, BATS_* contract) comes from tests/bashunit/test-dsl.bash.
# Migrated from templates.bats; parity evidence: docs/benchmarks/bashunit-full-suite-experiment.md.
source "$(dirname "${BASH_SOURCE[0]}")/test-dsl.bash"
_bats_file_init "${BASH_SOURCE[0]}"


load 'helpers/common'

setup() {
  skip_if_no_chezmoi
  # Unset, write_test_config()'s `execute-template --init` render would fall
  # through to promptStringOnce, which execute-template cannot prompt for.
  export CHEZMOI_NAME="Test User"
  export CHEZMOI_EMAIL="test@example.com"
}

teardown() {
  [[ -n "${BATS_TEST_TMPFILE:-}" ]] && rm -f "$BATS_TEST_TMPFILE" || true
}

# ===========================================
# python3 -- the declared interpreter
# ===========================================

# First, so JSON validation below fails with the repository-level requirement
# message rather than a bare `python3: command not found`.
function test_templates_001_python3_is_present_and_at_least_3_9_the_floor_re() {
  _bats_test_init 1 'python3 is present and at least 3.9, the floor README.md declares'
  run assert_python3_available
  assert_success
}

# ===========================================
# .chezmoi.yaml.tmpl
# ===========================================

# CHEZMOI_NAME/CHEZMOI_EMAIL bind at `chezmoi init`, not at render time, so
# the setup() exports above are inert here — each value needs its own
# init-time config. The second render is the control against ambient host
# state.
function test_templates_002_chezmoi_init_binds_name_from_env_var() {
  _bats_test_init 2 'chezmoi init binds name from env var'
  local tmpl="$BATS_TEST_TMPDIR/name.tmpl"
  printf '{{ .name }}' > "$tmpl"

  CHEZMOI_NAME="Alpha Tester" write_test_config "$BATS_TEST_TMPDIR/name-a.yaml"
  run render_with_config "$BATS_TEST_TMPDIR/name-a.yaml" "$tmpl"
  assert_success
  assert_output "Alpha Tester"

  CHEZMOI_NAME="Beta Tester" write_test_config "$BATS_TEST_TMPDIR/name-b.yaml"
  run render_with_config "$BATS_TEST_TMPDIR/name-b.yaml" "$tmpl"
  assert_success
  assert_output "Beta Tester"
}

function test_templates_003_chezmoi_init_binds_email_from_env_var() {
  _bats_test_init 3 'chezmoi init binds email from env var'
  local tmpl="$BATS_TEST_TMPDIR/email.tmpl"
  printf '{{ .email }}' > "$tmpl"

  CHEZMOI_EMAIL="alpha@example.net" write_test_config "$BATS_TEST_TMPDIR/email-a.yaml"
  run render_with_config "$BATS_TEST_TMPDIR/email-a.yaml" "$tmpl"
  assert_success
  assert_output "alpha@example.net"

  CHEZMOI_EMAIL="beta@example.net" write_test_config "$BATS_TEST_TMPDIR/email-b.yaml"
  run render_with_config "$BATS_TEST_TMPDIR/email-b.yaml" "$tmpl"
  assert_success
  assert_output "beta@example.net"
}

function test_templates_032_chezmoi_init_binds_and_persists_the_machine_role() {
  _bats_test_init 32 'chezmoi init binds and persists the machine role'
  local cfg="$BATS_TEST_TMPDIR/machine-role.yaml"
  local probe="$BATS_TEST_TMPDIR/machine-role.tmpl"
  local role
  printf '{{ get . "machine_role" }}' > "$probe"

  case "$(get_os)" in
    darwin) role="mbp2026" ;;
    linux) role="server" ;;
    *) skip "unsupported test OS" ;;
  esac

  MMS_MACHINE_ROLE="$role" write_test_config "$cfg"
  export MMS_MACHINE_ROLE="invalid-after-init"

  run render_with_config "$cfg" "$probe"
  assert_success
  assert_output "$role"
}

function test_templates_033_unattended_init_requires_a_machine_role() {
  _bats_test_init 33 'unattended init requires a machine role'
  export MMS_MACHINE_ROLE=""

  run write_test_config "$BATS_TEST_TMPDIR/missing-machine-role.yaml"
  assert_failure
  # One match on the whole message. Split across two partials, the variable
  # name and the accepted list could come from two different gates -- the
  # unattended one and the invalid-value one both mention MMS_MACHINE_ROLE.
  # Partial only because chezmoi wraps the message in template-error framing.
  assert_output --partial 'MMS_MACHINE_ROLE must be agents, mbp2021, mbp2026, or server during unattended init'
}

function test_templates_034_chezmoi_init_rejects_an_unknown_machine_role() {
  _bats_test_init 34 'chezmoi init rejects an unknown machine role'
  export MMS_MACHINE_ROLE="workstation"

  run write_test_config "$BATS_TEST_TMPDIR/unknown-machine-role.yaml"
  assert_failure
  # The operator has to learn which value was refused and what is accepted
  # instead; a message that names neither leaves them guessing. Partial only
  # because chezmoi wraps the message in its own template-error framing.
  assert_output --partial 'invalid MMS_MACHINE_ROLE "workstation": expected agents, mbp2021, mbp2026, or server'
}

function test_templates_035_chezmoi_init_rejects_a_role_for_the_wrong_os() {
  _bats_test_init 35 'chezmoi init rejects a machine role for the wrong OS'
  # The runner's OS is an environment precondition, so each arm carries the
  # message it must produce literally. Without the role and the OS in the
  # match, a message naming the opposite pair would pass here too.
  local expected
  case "$(get_os)" in
    darwin)
      export MMS_MACHINE_ROLE="server"
      expected='machine role "server" is not supported on darwin'
      ;;
    linux)
      export MMS_MACHINE_ROLE="mbp2026"
      expected='machine role "mbp2026" is not supported on linux'
      ;;
    *) skip "unsupported test OS" ;;
  esac

  run write_test_config "$BATS_TEST_TMPDIR/wrong-os-machine-role.yaml"
  assert_failure
  assert_output --partial "$expected"
}

make_ssh_policy_fixture() {
  local source="$1"
  mkdir -p "$source/.chezmoidata" "$source/.chezmoitemplates" "$source/private_dot_ssh"
  cp "$SOURCE_ROOT/.chezmoiignore" "$source/.chezmoiignore"
  cp "$SOURCE_ROOT/.chezmoidata/machines.yaml" "$source/.chezmoidata/machines.yaml"
  cp "$SOURCE_ROOT/.chezmoitemplates/machine-role" "$source/.chezmoitemplates/machine-role"
  cp "$SOURCE_ROOT/.chezmoitemplates/resolve-machine-role.sh" \
    "$source/.chezmoitemplates/resolve-machine-role.sh"
  printf 'managed config\n' > "$source/private_dot_ssh/private_config"
  printf 'managed authorization\n' > "$source/private_dot_ssh/private_authorized_keys"
  printf 'managed mbp2026 public key\n' > "$source/private_dot_ssh/mbp2026.pub"
  printf 'managed mbp2021 public key\n' > "$source/private_dot_ssh/mbp2021.pub"
}

plant_ssh_policy_sentinels() {
  local dest="$1"
  mkdir -p "$dest/.ssh"
  printf 'existing config\n' > "$dest/.ssh/config"
  printf 'existing authorization\n' > "$dest/.ssh/authorized_keys"
  printf 'existing mbp2026 public key\n' > "$dest/.ssh/mbp2026.pub"
  printf 'existing mbp2021 public key\n' > "$dest/.ssh/mbp2021.pub"
}

assert_ssh_policy_sentinels() {
  local dest="$1"
  assert_file_contains "$dest/.ssh/config" '^existing config$'
  assert_file_contains "$dest/.ssh/authorized_keys" '^existing authorization$'
  assert_file_contains "$dest/.ssh/mbp2026.pub" '^existing mbp2026 public key$'
  assert_file_contains "$dest/.ssh/mbp2021.pub" '^existing mbp2021 public key$'
}

function test_templates_036_apply_resolves_and_persists_a_missing_machine_role() {
  _bats_test_init 36 'apply resolves and persists a missing machine role'
  local source="$BATS_TEST_TMPDIR/missing-role-source"
  local dest="$BATS_TEST_TMPDIR/missing-role-dest"
  local cfg="$BATS_TEST_TMPDIR/config/chezmoi.yaml"
  local role
  make_ssh_policy_fixture "$source"
  plant_ssh_policy_sentinels "$dest"
  mkdir -p "${cfg%/*}"
  write_test_config "$cfg"
  sed -i.bak '/machine_role/d' "$cfg"

  case "$(get_os)" in
    darwin) role="mbp2026" ;;
    linux) role="server" ;;
    *) skip "unsupported test OS" ;;
  esac
  export MMS_MACHINE_ROLE="$role"

  run chezmoi_full_fixture apply \
    --source "$source" --destination "$dest" --config "$cfg"
  assert_success
  assert_file_contains "${cfg%/*}/machine-role" "^$role$"
  assert_file_contains "$dest/.ssh/config" '^managed config$'
  assert_file_contains "$dest/.ssh/authorized_keys" '^managed authorization$'

  export MMS_MACHINE_ROLE="workstation"
  run chezmoi_full_fixture apply \
    --source "$source" --destination "$dest" --config "$cfg"
  assert_success
  assert_file_contains "${cfg%/*}/machine-role" "^$role$"
}

function test_templates_037_an_invalid_persisted_role_fails_before_ssh_policy_changes() {
  _bats_test_init 37 'an invalid persisted role fails before SSH policy changes'
  local source="$BATS_TEST_TMPDIR/invalid-source"
  local dest="$BATS_TEST_TMPDIR/invalid-dest"
  local cfg="$BATS_TEST_TMPDIR/invalid-role.yaml"
  make_ssh_policy_fixture "$source"
  plant_ssh_policy_sentinels "$dest"
  write_test_config "$cfg"
  sed -i.bak 's/machine_role:.*/machine_role: "workstation"/' "$cfg"

  run chezmoi_full_fixture apply \
    --source "$source" --destination "$dest" --config "$cfg"
  assert_failure
  # Names the refused value and the accepted set: 'invalid machine_role' alone
  # also matches the ignore file refusing some other role.
  assert_output --partial 'invalid machine_role "workstation": expected agents, mbp2021, mbp2026, or server'
  assert_ssh_policy_sentinels "$dest"
}

function test_templates_0371_a_wrong_os_persisted_role_fails_before_ssh_policy_changes() {
  _bats_test_init 371 'a persisted role for the wrong OS fails before SSH policy changes'
  local source="$BATS_TEST_TMPDIR/wrong-os-source"
  local dest="$BATS_TEST_TMPDIR/wrong-os-dest"
  local cfg="$BATS_TEST_TMPDIR/wrong-os-role.yaml"
  local role
  make_ssh_policy_fixture "$source"
  plant_ssh_policy_sentinels "$dest"
  write_test_config "$cfg"

  case "$(get_os)" in
    darwin) role="server" ;;
    linux) role="mbp2026" ;;
    *) skip "unsupported test OS" ;;
  esac
  sed -i.bak "s/machine_role:.*/machine_role: \"$role\"/" "$cfg"

  run chezmoi_full_fixture apply \
    --source "$source" --destination "$dest" --config "$cfg"
  assert_failure
  # The role and the OS both belong in the match: without them a message about
  # the opposite pair satisfies this arm.
  assert_output --partial "machine role \"$role\" is not supported on $(get_os)"
  assert_ssh_policy_sentinels "$dest"
}

# Applies the SSH policy fixture under a name of its own and leaves the
# rendered destination in SSH_POLICY_DEST. Called directly, never in a command
# substitution, so an assertion failure inside it still ends its caller.
SSH_POLICY_DEST=""
apply_valid_role_ssh_policy() {
  local name="$1"
  local source="$BATS_TEST_TMPDIR/$name-source"
  local cfg="$BATS_TEST_TMPDIR/$name-role.yaml"
  SSH_POLICY_DEST="$BATS_TEST_TMPDIR/$name-dest"
  make_ssh_policy_fixture "$source"
  plant_ssh_policy_sentinels "$SSH_POLICY_DEST"
  write_test_config "$cfg"

  run chezmoi_full_fixture apply \
    --source "$source" --destination "$SSH_POLICY_DEST" --config "$cfg"
  assert_success
}

function test_templates_038_a_valid_role_manages_its_ssh_policy_files() {
  _bats_test_init 38 'a valid role manages its SSH policy files'
  apply_valid_role_ssh_policy valid

  assert_file_contains "$SSH_POLICY_DEST/.ssh/config" '^managed config$'
  assert_file_contains "$SSH_POLICY_DEST/.ssh/authorized_keys" '^managed authorization$'
  assert_file_contains "$SSH_POLICY_DEST/.ssh/mbp2026.pub" '^managed mbp2026 public key$'
  assert_file_contains "$SSH_POLICY_DEST/.ssh/mbp2021.pub" '^managed mbp2021 public key$'
}

write_role_config() {
  local role="$1"
  local cfg="$2"
  write_test_config "$cfg"
  sed -i.bak "s/machine_role:.*/machine_role: \"$role\"/" "$cfg"
}

render_role_file() {
  local role="$1"
  local template="$2"
  local output_file="$3"
  local cfg="$BATS_TEST_TMPDIR/$role.yaml"
  write_role_config "$role" "$cfg"
  run render_with_config "$cfg" "$template"
  assert_success
  printf '%s\n' "$output" > "$output_file"
}

function test_templates_039_laptop_public_keys_match_the_committed_fingerprints() {
  _bats_test_init 39 'laptop public keys match the committed fingerprints'
  command_exists ssh-keygen || skip "ssh-keygen not installed"

  run ssh-keygen -lf "$SOURCE_ROOT/private_dot_ssh/mbp2026.pub"
  assert_success
  assert_output --partial 'SHA256:i1+gX+0ai2jgE0ovOq6lxX59NwDqoUrLS8KizkWpA2Y'

  run ssh-keygen -lf "$SOURCE_ROOT/private_dot_ssh/mbp2021.pub"
  assert_success
  assert_output --partial 'SHA256:EHMTK4CF46qEsk/z2atgPgQdsXThJX55V7J+/lPLUNY'

  run ssh-keygen -lf "$SOURCE_ROOT/private_dot_ssh/agents.pub"
  assert_success
  assert_output --partial 'SHA256:a+PK48FxllGwvHs3CvrQ821r514bI9t9OCGaubtIazY'
}

# The private key path is the runbook contract (docs/machine-secrets.md): the
# role's key is placed at ~/.ssh/<role> by hand and never committed, so the
# rendered config must name exactly that file and no agent.
function test_templates_040_laptop_ssh_configs_use_the_role_key_on_disk() {
  _bats_test_init 40 'laptop SSH configs use the role private key on disk and no agent'
  command_exists ssh || skip "ssh not installed"
  local role config target expected_host expected_user

  for role in mbp2026 mbp2021; do
    config="$BATS_TEST_TMPDIR/$role-ssh-config"
    if [[ "$role" == "mbp2026" ]]; then
      target="mbp2021"
      expected_host="mbp2021.tailc9825c.ts.net"
      expected_user="seigiard"
    else
      target="mbp2026"
      expected_host="mbp2026.tailc9825c.ts.net"
      expected_user="andrew.b"
    fi
    render_role_file "$role" "$SOURCE_ROOT/private_dot_ssh/private_config.tmpl" "$config"

    run ssh -G -F "$config" "$target"
    assert_success
    assert_line "hostname $expected_host"
    assert_line "user $expected_user"
    assert_line "identityfile ~/.ssh/$role"
    assert_line 'identitiesonly yes'
    assert_line 'forwardagent no'
    refute_line --regexp '^identityagent '

    run ssh -G -F "$config" server
    assert_success
    assert_line 'hostname home.tailc9825c.ts.net'
    assert_line 'user seigiard'
    assert_line "identityfile ~/.ssh/$role"
    assert_line 'identitiesonly yes'
    assert_line 'forwardagent no'
    refute_line --regexp '^identityagent '
  done
}

# The agents VM has no tailnet address: the only route from a laptop is a hop
# through the server to the VM's bridge address (ADR-0027).
function test_templates_0401_laptop_ssh_configs_reach_the_agents_vm_through_the_server() {
  _bats_test_init 401 'laptop SSH configs reach the agents VM through the server with the role key'
  command_exists ssh || skip "ssh not installed"
  local role config

  for role in mbp2026 mbp2021; do
    config="$BATS_TEST_TMPDIR/$role-ssh-config"
    render_role_file "$role" "$SOURCE_ROOT/private_dot_ssh/private_config.tmpl" "$config"

    run ssh -G -F "$config" agents
    assert_success
    assert_line 'hostname 10.218.0.10'
    assert_line 'user agent'
    assert_line 'proxyjump server'
    assert_line "identityfile ~/.ssh/$role"
    assert_line 'identitiesonly yes'
    assert_line 'forwardagent no'

    # Control: a tailnet role is reached directly.
    run ssh -G -F "$config" server
    assert_success
    refute_line --regexp '^proxyjump '
  done
}

function test_templates_0411_agents_ssh_config_uses_its_own_key_for_github_only() {
  _bats_test_init 411 'agents VM SSH config offers its own key to GitHub and forwards no agent'
  command_exists ssh || skip "ssh not installed"
  local config="$BATS_TEST_TMPDIR/agents-ssh-config"
  render_role_file agents "$SOURCE_ROOT/private_dot_ssh/private_config.tmpl" "$config"

  run ssh -G -F "$config" github.com
  assert_success
  assert_line 'identityfile ~/.ssh/agents'
  assert_line 'identitiesonly yes'
  assert_line 'forwardagent no'

  run ssh -G -F "$config" example.org
  assert_success
  assert_line 'identitiesonly no'
  assert_line 'forwardagent no'
  refute_line 'identityfile ~/.ssh/agents'
}

function test_templates_043_memex_config_lists_the_other_laptop_as_a_ssh_peer() {
  _bats_test_init 34512 'memex config on each laptop lists only the other laptop, by an alias its SSH config resolves'
  command_exists ssh || skip "ssh not installed"
  local role peer ssh_config memex_config

  for role in mbp2026 mbp2021; do
    peer=$([[ "$role" == "mbp2026" ]] && echo mbp2021 || echo mbp2026)
    ssh_config="$BATS_TEST_TMPDIR/$role-ssh-config"
    memex_config="$BATS_TEST_TMPDIR/$role-memex.toml"
    render_role_file "$role" "$SOURCE_ROOT/private_dot_ssh/private_config.tmpl" "$ssh_config"
    render_role_file "$role" "$SOURCE_ROOT/dot_memex/config.toml.tmpl" "$memex_config"

    run python3 -c '
import sys, tomllib
cfg = tomllib.load(open(sys.argv[1], "rb"))
print(cfg["token_usage"])
print(cfg["multi_machine"]["default"])
for m in cfg["machines"]:
    print(m["id"], m["control"]["host"])
' "$memex_config"
    assert_success
    assert_line 'True'
    assert_line "['local', '$peer']"
    assert_line "$peer $peer"

    run ssh -G -F "$ssh_config" "$peer"
    assert_success
    assert_line --regexp '^hostname .+\.ts\.net$'
  done
}

function test_templates_041_server_ssh_config_uses_only_a_forwarded_agent() {
  _bats_test_init 41 'server SSH config uses only a forwarded agent'
  command_exists ssh || skip "ssh not installed"
  local config="$BATS_TEST_TMPDIR/server-ssh-config"
  render_role_file server "$SOURCE_ROOT/private_dot_ssh/private_config.tmpl" "$config"

  run ssh -G -F "$config" github.com
  assert_success
  assert_line 'identityfile none'
  assert_line 'identitiesonly no'
  assert_line 'forwardagent no'
  refute_line --regexp '^identityagent '
}

function test_templates_042_authorized_keys_render_the_required_access_matrix() {
  _bats_test_init 42 'authorized_keys render the required access matrix'
  command_exists ssh-keygen || skip "ssh-keygen not installed"
  local role keys

  for role in mbp2026 mbp2021 server agents; do
    keys="$BATS_TEST_TMPDIR/$role-authorized-keys"
    render_role_file "$role" \
      "$SOURCE_ROOT/private_dot_ssh/private_authorized_keys.tmpl" "$keys"

    run ssh-keygen -lf "$keys"
    assert_success
    case "$role" in
      mbp2026)
        assert_output --partial 'SHA256:EHMTK4CF46qEsk/z2atgPgQdsXThJX55V7J+/lPLUNY'
        assert_output --partial 'SHA256:XzdmUVMW2ReuuXlbyOMlWG2LHbElPizP8PVAPnRSJC4'
        refute_output --partial 'SHA256:i1+gX+0ai2jgE0ovOq6lxX59NwDqoUrLS8KizkWpA2Y'
        ;;
      mbp2021)
        assert_output --partial 'SHA256:i1+gX+0ai2jgE0ovOq6lxX59NwDqoUrLS8KizkWpA2Y'
        assert_output --partial 'SHA256:XzdmUVMW2ReuuXlbyOMlWG2LHbElPizP8PVAPnRSJC4'
        refute_output --partial 'SHA256:EHMTK4CF46qEsk/z2atgPgQdsXThJX55V7J+/lPLUNY'
        ;;
      server | agents)
        assert_output --partial 'SHA256:i1+gX+0ai2jgE0ovOq6lxX59NwDqoUrLS8KizkWpA2Y'
        assert_output --partial 'SHA256:EHMTK4CF46qEsk/z2atgPgQdsXThJX55V7J+/lPLUNY'
        refute_output --partial 'SHA256:XzdmUVMW2ReuuXlbyOMlWG2LHbElPizP8PVAPnRSJC4'
        ;;
    esac
  done
}

function test_templates_0421_authorized_keys_reject_an_empty_role_allowlist() {
  _bats_test_init 421 'authorized_keys rejects an empty role allowlist'
  local source="$BATS_TEST_TMPDIR/empty-authorized-keys-source"
  local cfg="$BATS_TEST_TMPDIR/empty-authorized-keys.yaml"
  local role data template
  mkdir -p "$source/.chezmoidata" "$source/.chezmoitemplates" "$source/private_dot_ssh"
  data="$source/.chezmoidata/machines.yaml"
  template="$source/private_dot_ssh/private_authorized_keys.tmpl"
  cp "$SOURCE_ROOT/.chezmoidata/machines.yaml" "$data"
  cp "$SOURCE_ROOT/.chezmoitemplates/machine-role" "$source/.chezmoitemplates/machine-role"
  cp "$SOURCE_ROOT/.chezmoitemplates/resolve-machine-role.sh" \
    "$source/.chezmoitemplates/resolve-machine-role.sh"
  cp "$SOURCE_ROOT/private_dot_ssh/private_authorized_keys.tmpl" "$template"

  case "$(get_os)" in
    darwin) role="mbp2026" ;;
    linux) role="server" ;;
    *) skip "unsupported test OS" ;;
  esac
  write_role_config "$role" "$cfg"
  python3 -c '
import sys

path, role = sys.argv[1:]
lines = open(path).readlines()
in_role = False
skip_keys = False
with open(path, "w") as output:
    for line in lines:
        if line.startswith("    ") and not line.startswith("      "):
            in_role = line == "    %s:\n" % role
            skip_keys = False
        if in_role and line == "      authorized_keys:\n":
            output.write("      authorized_keys: []\n")
            skip_keys = True
            continue
        if skip_keys and line.startswith("        - "):
            continue
        skip_keys = False
        output.write(line)
' "$data" "$role"

  run chezmoi_full_fixture --config "$cfg" --source "$source" \
    execute-template --file "$template"
  assert_failure
  # Names the template and the role: the bare phrase cannot tell an empty
  # authorized_keys list for this role from one for any other.
  assert_output --partial "cannot render authorized_keys: machine_role \"$role\" has no authorized keys"
}

# ===========================================
# dot_gitconfig.tmpl
# ===========================================

# "name = " / "email = " are unconditional boilerplate in the template;
# asserting them proves nothing about substitution — hence the probe values.
function test_templates_005_gitconfig_renders_the_config_name_into_user_name() {
  _bats_test_init 5 'gitconfig renders the config name into user.name'
  local cfg="$BATS_TEST_TMPDIR/gitconfig-name.yaml"
  CHEZMOI_NAME="Gitconfig Name Probe" write_test_config "$cfg"

  run render_with_config "$cfg" "$SOURCE_ROOT/dot_gitconfig.tmpl"
  assert_success
  assert_output --partial "name = Gitconfig Name Probe"
  refute_output --partial '{{'
}

function test_templates_006_gitconfig_renders_the_config_email_into_user_ema() {
  _bats_test_init 6 'gitconfig renders the config email into user.email'
  local cfg="$BATS_TEST_TMPDIR/gitconfig-email.yaml"
  CHEZMOI_EMAIL="gitconfig-probe@env.example" write_test_config "$cfg"

  run render_with_config "$cfg" "$SOURCE_ROOT/dot_gitconfig.tmpl"
  assert_success
  assert_output --partial "email = gitconfig-probe@env.example"
  refute_output --partial '{{'
}

# ===========================================
# zsh init-cache generation (concurrency safety)
#
# Several shells can start at once — a terminal restoring its panes, or a
# multiplexer opening a tab. Each one regenerates a stale cache. Writing the
# cache path directly with `>` lets one shell's tail survive past the end of
# another shell's shorter output, leaving a spliced file that the next shell
# sources. That is how ~/.cache/zsh/mise-activate.zsh grew five orphan lines
# and every new shell printed "zsh: command not found: ".
# ===========================================

function test_templates_009_zshenv_mise_cache_does_not_freeze_the_generating() {
  _bats_test_init 9 'zshenv mise cache does not freeze the generating shell'\''s PATH into later shells'
  command_exists zsh || skip "zsh not installed"

  local work="$BATS_TEST_TMPDIR/mise-freeze"
  mkdir -p "$work/bin" "$work/home" "$work/marker" "$work/toolbin"

  # A fake mise shaped like the real activate output: line 1 is an absolute
  # snapshot of the generating shell's PATH; the second line mutates PATH at
  # source time, standing in for the trailing `_mise_hook` call that real
  # activate output performs via `mise hook-env`.
  cat > "$work/bin/mise" <<MISE
#!/bin/sh
if [ "\$1" = "activate" ]; then
  printf "export PATH='%s'\n" "\$PATH"
  printf 'export PATH="%s/toolbin:\$PATH"\n' "$work"
  printf 'export CACHE_MARKER=new\n'
fi
MISE
  chmod +x "$work/bin/mise"

  run render_template "$SOURCE_ROOT/dot_zshenv.tmpl"
  assert_success
  printf '%s\n' "$output" > "$work/zshenv.rendered"

  # The shim is a function, not a PATH entry, because the rendered zshenv
  # prepends the homebrew dirs before the mise block: on a host with a real
  # mise install, any PATH-based fake would be shadowed by it. zsh's
  # `command -v` resolves functions, so `has mise` and the activate call both
  # hit the fake, and the `-ot` regeneration probe against the nonexistent
  # path "mise" is simply false.
  # Shell 1 generates the cache while a marker directory is on its PATH.
  cat > "$work/gen.zsh" <<GEN
mise() { "$work/bin/mise" "\$@" }
export HOME="$work/home"
export PATH="$work/marker:/usr/bin:/bin"
source "$work/zshenv.rendered"
print -r -- "marker=\${CACHE_MARKER-unset}"
GEN
  run zsh -df "$work/gen.zsh"
  assert_success
  assert_output 'marker=new'
  assert_file_exists "$work/home/.cache/zsh/mise-activate.zsh"

  printf 'export PATH="%s/toolbin:$PATH"\nexport CACHE_MARKER=new\n' "$work" > "$work/expected"
  run cmp "$work/expected" "$work/home/.cache/zsh/mise-activate.zsh"
  assert_success

  # The generating shell's PATH (with the marker) must not be in the cache;
  # the runtime PATH-mutation line must survive the strip.
  run grep -F "$work/marker" "$work/home/.cache/zsh/mise-activate.zsh"
  assert_failure
  run grep -F "$work/toolbin" "$work/home/.cache/zsh/mise-activate.zsh"
  assert_success

  # Shell 2 starts with a normal PATH against the same cache: the marker must
  # not leak in, while the runtime hook line must still mutate PATH.
  cat > "$work/probe.zsh" <<PROBE
mise() { "$work/bin/mise" "\$@" }
export HOME="$work/home"
export PATH="/usr/bin:/bin"
source "$work/zshenv.rendered"
print -r -- "\$PATH"
PROBE
  run zsh -df "$work/probe.zsh"
  assert_success
  refute_output --partial "$work/marker"
  assert_output --partial "$work/toolbin"
}

mise_cache_failure_probe() {
  local mode="$1" work="$BATS_TEST_TMPDIR/mise-failure"
  local cache="$work/home/.cache/zsh/mise-activate.zsh"
  command_exists zsh || skip "zsh not installed"
  mkdir -p "$work/bin" "${cache%/*}"
  printf 'export CACHE_MARKER=old\n' > "$work/expected"
  cp "$work/expected" "$cache"
  touch -t 200001010000 "$cache"
  cat > "$work/bin/mise" <<'MISE'
#!/bin/sh
printf "export PATH='/frozen-snapshot'\n"
printf '#%02000d\nexport CACHE_MARKER=new\n' 0
if [ "$MISE_FAILURE_MODE" = producer ]; then exit 7; fi
MISE
  chmod +x "$work/bin/mise"
  run render_template "$SOURCE_ROOT/dot_zshenv.tmpl"
  assert_success
  printf '%s\n' "$output" > "$work/zshenv.rendered"

  cat > "$work/probe.zsh" <<'PROBE'
work=$1
export MISE_FAILURE_MODE=$2
real_sed=$3
export HOME="$work/home"
export PATH=/usr/bin:/bin
unset CACHE_MARKER
# Functions avoid Homebrew shadowing the fixture. The file named `mise` in
# this directory also makes the template's command-v mtime check regenerate.
cd "$work/bin" || exit 1
mise() { "$work/bin/mise" "$@" }
sed() {
  if [[ $MISE_FAILURE_MODE == filter ]]; then
    /bin/cat >/dev/null
    print -r -- '# partial filter output'
    return 7
  fi
  "$real_sed" "$@"
}
if [[ $MISE_FAILURE_MODE == write ]]; then
  ulimit -c 0 || exit 1
  ulimit -f 1 || exit 1
fi
source "$work/zshenv.rendered"
print -r -- "marker=${CACHE_MARKER-unset}"
temporary=("$HOME/.cache/zsh/mise-activate.zsh."*(N))
print -r -- "temporary=${#temporary}"
bytes=$(wc -c < "$HOME/.cache/zsh/mise-activate.zsh")
print -r -- "bytes=$((bytes))"
PROBE
  run zsh -df "$work/probe.zsh" "$work" "$mode" "$(command -v sed)"
  assert_success
  assert_output $'marker=old\ntemporary=0\nbytes=24'
  run cmp "$work/expected" "$cache"
  assert_success
}

function test_templates_0092_zshenv_mise_cache_preserves_producer_failure() {
  _bats_test_init 92 'zshenv mise cache preserves and sources old bytes after producer failure'
  mise_cache_failure_probe producer
}

function test_templates_0093_zshenv_mise_cache_preserves_filter_failure() {
  _bats_test_init 93 'zshenv mise cache preserves and sources old bytes after filter failure'
  mise_cache_failure_probe filter
}

function test_templates_0094_zshenv_mise_cache_preserves_real_write_failure() {
  _bats_test_init 94 'zshenv mise cache preserves and sources old bytes after real sed write failure'
  mise_cache_failure_probe write
}

function test_templates_0091_zshenv_full_fixture_exports_fixture_canaries_without_op() {
  _bats_test_init 91 'zshenv full fixture randomly selects a Tavily canary without invoking op'
  command_exists zsh || skip "zsh not installed"
  local work="$BATS_TEST_TMPDIR/zshenv-full"
  local cfg="$work/chezmoi.yaml"
  mkdir -p "$work/bin" "$work/home"
  write_test_config "$cfg"
  cat > "$work/bin/op" <<'FAKE_OP'
#!/bin/sh
printf launched > "$FAKE_OP_MARKER"
exit 99
FAKE_OP
  chmod +x "$work/bin/op"

  export HOME="$work/home"
  export PATH="$work/bin:$PATH"
  export FAKE_OP_MARKER="$work/op-launched"
  run chezmoi_full_fixture \
    apply --source "$SOURCE_ROOT" --destination "$work/home" --config "$cfg" \
    --refresh-externals=never "$work/home/.zshenv"
  assert_success
  assert_file_exists "$work/home/.zshenv"
  run grep -F '{{' "$work/home/.zshenv"
  assert_failure
  # oracle: fake op creates this marker only if template rendering launches it.
  assert_file_not_exists "$work/op-launched"

  run env HOME="$work/home" PATH="/usr/bin:/bin" zsh -f -c '
    RANDOM=2
    source "$1"
    print -r -- "$LINEAR_API_KEY|$TAVILY_API_KEY|${+_tavily_api_keys}"
  ' _ "$work/home/.zshenv"
  assert_success
  assert_output 'mms-test-linear-canary|mms-test-tavily-canary|0'

  run env HOME="$work/home" PATH="/usr/bin:/bin" zsh -f -c '
    RANDOM=1
    source "$1"
    print -r -- "$TAVILY_API_KEY|${+_tavily_api_keys}"
  ' _ "$work/home/.zshenv"
  assert_success
  assert_output 'mms-test-tavily-2-canary|0'
}

function test_templates_0092_zshenv_host_partial_diff_preserves_secret_target_and_reports_work() {
  _bats_test_init 92 'zshenv host partial diff preserves its sentinel while reporting omission and ordinary work'
  local work="$BATS_TEST_TMPDIR/zshenv-host-diff"
  local launcher="$BATS_TEST_DIRNAME/helpers/chezmoi-unattended"
  local cfg="$work/chezmoi.yaml"
  mkdir -p "$work/home"
  printf 'zshenv-host-sentinel\n' > "$work/home/.zshenv"
  write_test_config "$cfg"

  # A full host diff against an empty destination runs to ~180k lines. Narrow
  # it to the two facts this test owns inside the run, so the lines below are
  # whole-line matches and a failure prints three lines instead of five
  # megabytes. pipefail keeps the diff's own status in front of the match: a
  # launcher that died still prints text a grep would accept, and an empty
  # grep result fails here rather than passing as "nothing unexpected".
  run bash -c '
    set -o pipefail
    env HOME="$1" MMS_CHEZMOI_UNATTENDED=1 "$2" --profile host-partial -- \
      diff --source "$3" --destination "$1" --config "$4" --color=false 2>&1 \
      | grep -E "^(chezmoi-unattended: partial coverage;|diff --git a/\.zprofile )"
  ' _ "$work/home" "$launcher" "$SOURCE_ROOT" "$cfg"
  assert_success

  # The omission notice in full. 'partial coverage' on its own never says which
  # target was skipped, so a launcher omitting the wrong file passes it.
  assert_line 'chezmoi-unattended: partial coverage; omitted source home/dot_zshenv.tmpl -> destination ~/.zshenv'
  # Ordinary work still reported, as a diff header. A bare mention of the name
  # also occurs in ~/.zshrc's own cfgfiles list and in Homebrew's shellenv
  # advice, both of which land in this diff long before any .zprofile target.
  assert_line 'diff --git a/.zprofile b/.zprofile'

  assert_file_contains "$work/home/.zshenv" '^zshenv-host-sentinel$'
  assert_equal "$(wc -l < "$work/home/.zshenv" | tr -d ' ')" 1
}

# Machine-secrets fixture: a scratch home with its own age identity and a
# source tree whose encrypted secrets file was produced by the age CLI, not by
# chezmoi, for the recipient named in $2 (defaults to the scratch identity).
# The real source file is unreadable here by design: it is encrypted only for
# the enrolled laptops.
make_machine_secrets_fixture() {
  local work="$1"
  local recipient="${2:-}"
  local identity="$work/home/.config/chezmoi/key.txt"
  mkdir -p "$work/home/.config/chezmoi" "$work/src/private_dot_config/secrets"
  age-keygen -o "$identity" 2>/dev/null
  [[ -n "$recipient" ]] || recipient="$(age-keygen -y "$identity")"
  cp "$SOURCE_ROOT/dot_zshenv.tmpl" "$work/src/dot_zshenv.tmpl"
  # A missing template key stays a render failure: an incomplete secrets file
  # must fail apply loudly rather than silently omit a shell credential.
  sed -nE 's/.*\$secrets\.([A-Z0-9_]+).*/\1/p' "$work/src/dot_zshenv.tmpl" \
    | sort -u \
    | while IFS= read -r key; do
        printf '%s: "%s-age-canary"\n' "$key" "$key"
      done \
    | age -r "$recipient" -o "$work/src/private_dot_config/secrets/encrypted_private_api-keys.yaml.age"
  # HOME selects the identity path the config template writes, so the scratch
  # key is the one chezmoi reads; nothing here touches the host's key.
  HOME="$work/home" write_test_config "$work/chezmoi.yaml"
}

# The attended render, outside the unattended launcher on purpose: both of its
# profiles bypass the branch under test (full-fixture renders canaries from
# env, host-partial passes --skip-secrets, which makes `decrypt` return "skip
# template"). This is the one path that decrypts with an identity, and it is
# exactly what `chezmoi apply` runs on a laptop. Nothing here can prompt: the
# identity is a scratch key, the source is a scratch tree, --no-tty is set.
render_zshenv_attended() {
  local work="$1"
  env -u MMS_CHEZMOI_UNATTENDED -u MMS_CHEZMOI_UNATTENDED_PROFILE \
    HOME="$work/home" chezmoi --no-tty --no-pager execute-template \
    --config "$work/chezmoi.yaml" --source "$work/src" \
    --file "$work/src/dot_zshenv.tmpl" < /dev/null
}

function test_templates_0095_zshenv_exports_the_age_decrypted_machine_secrets() {
  _bats_test_init 95 'zshenv exports the machine secrets decrypted with the local age identity'
  command_exists age || skip "age not installed"
  command_exists zsh || skip "zsh not installed"
  local work="$BATS_TEST_TMPDIR/zshenv-age"
  make_machine_secrets_fixture "$work"

  run render_zshenv_attended "$work"
  assert_success
  printf '%s\n' "$output" > "$work/zshenv.rendered"

  run env HOME="$work/home" PATH="/usr/bin:/bin" zsh -f -c '
    RANDOM=2
    source "$1"
    print -r -- "$LINEAR_API_KEY|$TAVILY_API_KEY|${+_tavily_api_keys}"
  ' _ "$work/zshenv.rendered"
  assert_success
  assert_output 'LINEAR_API_KEY-age-canary|TAVILY_API_KEY-age-canary|0'

  run env HOME="$work/home" PATH="/usr/bin:/bin" zsh -f -c '
    RANDOM=1
    source "$1"
    print -r -- "$TAVILY_API_KEY|${+_tavily_api_keys}"
  ' _ "$work/zshenv.rendered"
  assert_success
  assert_output 'TAVILY_API_KEY_2-age-canary|0'
}

function test_templates_0096_zshenv_renders_without_secrets_where_no_identity_exists() {
  _bats_test_init 96 'zshenv renders a key-less shell where no machine identity exists'
  command_exists age || skip "age not installed"
  command_exists zsh || skip "zsh not installed"
  local work="$BATS_TEST_TMPDIR/zshenv-no-identity"
  make_machine_secrets_fixture "$work"
  rm "$work/home/.config/chezmoi/key.txt"

  run render_zshenv_attended "$work"
  assert_success
  printf '%s\n' "$output" > "$work/zshenv.rendered"

  # The host shell that runs the suite may itself export these names; unset
  # them so only the rendered file can define them.
  run env -u LINEAR_API_KEY -u VRT_R2_SECRET_ACCESS_KEY \
    HOME="$work/home" PATH="/usr/bin:/bin" zsh -f -c '
    source "$1"
    print -r -- "[${LINEAR_API_KEY-unset}|${VRT_R2_SECRET_ACCESS_KEY-unset}|$VRT_R2_BUCKET]"
  ' _ "$work/zshenv.rendered"
  assert_success
  assert_output '[unset|unset|membrane-visual-regression-testing]'
}

function test_templates_0097_zshenv_fails_when_the_identity_cannot_decrypt_the_secrets() {
  _bats_test_init 97 'zshenv fails the render when the local identity is not a recipient of the secrets'
  command_exists age || skip "age not installed"
  local work="$BATS_TEST_TMPDIR/zshenv-foreign-recipient"
  local foreign
  foreign="$(age-keygen 2>/dev/null | sed -n 's/^# public key: //p')"
  [[ -n "$foreign" ]] || foreign="$(age-keygen 2>/dev/null | grep -o 'age1[a-z0-9]*')"
  make_machine_secrets_fixture "$work" "$foreign"

  run render_zshenv_attended "$work"
  assert_failure
  # chezmoi's own wording for a template function that returned an error; the
  # bare age message would also appear on a missing binary.
  assert_output --partial 'error calling decrypt'
}

# The agents VM fixture: the laptop file is encrypted for a foreign recipient,
# so a render that touched it would fail the way test 0097 does, and the
# agents file is encrypted for the scratch identity with the YAML in $2.
make_agents_secrets_fixture() {
  local work="$1"
  local yaml="$2"
  local foreign
  foreign="$(age-keygen 2>/dev/null | sed -n 's/^# public key: //p')"
  [[ -n "$foreign" ]] || foreign="$(age-keygen 2>/dev/null | grep -o 'age1[a-z0-9]*')"
  make_machine_secrets_fixture "$work" "$foreign"
  printf '%s\n' "$yaml" \
    | age -r "$(age-keygen -y "$work/home/.config/chezmoi/key.txt")" \
      -o "$work/src/private_dot_config/secrets/encrypted_private_agents-api-keys.yaml.age"
  sed -i.bak 's/machine_role:.*/machine_role: "agents"/' "$work/chezmoi.yaml"
}

function test_templates_0098_agents_zshenv_exports_only_the_agents_secrets() {
  _bats_test_init 98 'agents VM zshenv exports every entry of the agents secrets and reads no laptop secret'
  command_exists age || skip "age not installed"
  command_exists zsh || skip "zsh not installed"
  local work="$BATS_TEST_TMPDIR/zshenv-agents"
  make_agents_secrets_fixture "$work" "AGENTS_CANARY_ONE: \"one-canary\"
AGENTS_CANARY_TWO: \"two \$canary it's\""

  run render_zshenv_attended "$work"
  assert_success
  printf '%s\n' "$output" > "$work/zshenv.rendered"

  run env -u LINEAR_API_KEY HOME="$work/home" PATH="/usr/bin:/bin" zsh -f -c '
    source "$1"
    print -r -- "[$AGENTS_CANARY_ONE|$AGENTS_CANARY_TWO|${LINEAR_API_KEY-unset}]"
  ' _ "$work/zshenv.rendered"
  assert_success
  assert_output "[one-canary|two \$canary it's|unset]"
}

function test_templates_0102_agents_zshenv_rotates_numbered_tavily_keys() {
  _bats_test_init 102 'agents VM zshenv picks TAVILY_API_KEY per shell from the numbered Tavily entries'
  command_exists age || skip "age not installed"
  command_exists zsh || skip "zsh not installed"
  # #given an agents secrets file with a bare Tavily key and two numbered ones
  local work="$BATS_TEST_TMPDIR/zshenv-agents-tavily"
  make_agents_secrets_fixture "$work" 'TAVILY_API_KEY: "k-one"
TAVILY_API_KEY_1: "k-one"
TAVILY_API_KEY_2: "k-two"'
  run render_zshenv_attended "$work"
  assert_success
  printf '%s\n' "$output" > "$work/zshenv.rendered"

  # #when forty fresh shells source the rendered file
  run env HOME="$work/home" PATH="/usr/bin:/bin" zsh -f -c '
    for _ in {1..40}; do
      zsh -f -c "source \"\$1\"; print -r -- \"\$TAVILY_API_KEY \${TAVILY_API_KEY_1-unset} \${TAVILY_API_KEY_2-unset}\"" _ "$1"
    done | sort -u
  ' _ "$work/zshenv.rendered"

  # #then both distinct keys were picked, and the numbered names stay out of the environment
  assert_success
  assert_output 'k-one unset unset
k-two unset unset'
}

function test_templates_0099_agents_zshenv_rejects_an_entry_that_is_not_a_variable_name() {
  _bats_test_init 99 'agents VM zshenv fails the render on a secrets entry that is not an environment variable name'
  command_exists age || skip "age not installed"
  local work="$BATS_TEST_TMPDIR/zshenv-agents-bad-name"
  make_agents_secrets_fixture "$work" 'AGENTS_CANARY_ONE: "one-canary"
"X; touch pwned": "value"'

  run render_zshenv_attended "$work"
  assert_failure
  assert_output --partial 'agents secrets: "X; touch pwned" is not an environment variable name'
}

# The laptop secrets must never be encrypted for the agents VM: the recipient
# list a laptop's config carries is what `chezmoi encrypt` and
# `make reencrypt-secrets` use (ADR-0027).
function test_templates_0100_laptop_scope_recipients_exclude_the_agents_vm() {
  _bats_test_init 100 'the recipients of a role without a secrets scope exclude the agents VM identity'
  local cfg="$BATS_TEST_TMPDIR/recipients.yaml"
  local probe="$BATS_TEST_TMPDIR/recipients.tmpl"
  local agents_recipient laptop_recipient
  write_test_config "$cfg"

  printf '%s' '{{ (index .machines.roles "agents").age_recipient }}' > "$probe"
  run render_with_config "$cfg" "$probe"
  assert_success
  agents_recipient="$output"
  [[ "$agents_recipient" == age1* ]] || fail "agents role has no age recipient: $agents_recipient"

  printf '%s' '{{ (index .machines.roles "mbp2026").age_recipient }}' > "$probe"
  run render_with_config "$cfg" "$probe"
  assert_success
  laptop_recipient="$output"

  printf '%s' '{{ .chezmoi.config.age.recipients | join "\n" }}' > "$probe"
  run render_with_config "$cfg" "$probe"
  assert_success
  assert_line "$laptop_recipient"
  refute_line "$agents_recipient"
}

# The homelab setup step runs `chezmoi init --apply` in the VM with only
# MMS_MACHINE_ROLE and no terminal, so the role must bind without a prompt and
# carry the VM identity among the recipients of its own secrets file.
function test_templates_0101_agents_role_binds_without_name_email_or_a_prompt() {
  _bats_test_init 101 'the agents role binds its git identity and recipients with only MMS_MACHINE_ROLE set'
  [[ "$(get_os)" == "linux" ]] || skip "the agents role binds only on Linux"
  local cfg="$BATS_TEST_TMPDIR/agents-init.yaml"
  local probe="$BATS_TEST_TMPDIR/agents-init.tmpl"

  CHEZMOI_NAME="" CHEZMOI_EMAIL="" MMS_MACHINE_ROLE="agents" write_test_config "$cfg"

  printf '%s' '{{ .name }}|{{ .email }}|{{ .machine_role }}|{{ has (index .machines.roles "agents").age_recipient .chezmoi.config.age.recipients }}|{{ has (index .machines.roles "mbp2026").age_recipient .chezmoi.config.age.recipients }}' > "$probe"
  run render_with_config "$cfg" "$probe"
  assert_success
  assert_output 'Andrew Borisenko|seigiard@gmail.com|agents|true|true'
}

prepare_zshenv_dialect_fixture() {
  ZSHENV_DIALECT_DIR="$BATS_TEST_TMPDIR/zshenv-dialect"
  mkdir -p "$ZSHENV_DIALECT_DIR/home"
  render_template "$SOURCE_ROOT/dot_zshenv.tmpl" > "$ZSHENV_DIALECT_DIR/.zshenv"
}

# Runs a shell through the same $ZDOTDIR/.zshenv path that zsh uses in an
# agent's non-interactive shell. A marker is optional so the same rendered
# fixture controls the agent and ordinary-shell cases.
zshenv_dialect_probe() {
  local marker="$1"
  shift

  if [[ -n "$marker" ]]; then
    env -i HOME="$ZSHENV_DIALECT_DIR/home" ZDOTDIR="$ZSHENV_DIALECT_DIR" PATH="/usr/bin:/bin" \
      "$marker" /bin/zsh --no-globalrcs "$@"
  else
    env -i HOME="$ZSHENV_DIALECT_DIR/home" ZDOTDIR="$ZSHENV_DIALECT_DIR" PATH="/usr/bin:/bin" \
      /bin/zsh --no-globalrcs "$@"
  fi
}

function test_templates_098_agent_noninteractive_zsh_accepts_bash_dialect_words() {
  _bats_test_init 98 'agent non-interactive zsh accepts bash dialect word splitting, globs, and equals words'
  command_exists zsh || skip "zsh not installed"
  prepare_zshenv_dialect_fixture

  # AI_AGENT covers Claude Code, OpenCode, and Pi. CODEX_THREAD_ID is Codex's
  # shell-tool marker, so both marker families must activate the same options.
  local marker
  for marker in "AI_AGENT=claude-code_test" "CODEX_THREAD_ID=codex-test"; do
    run zshenv_dialect_probe "$marker" -c 'P="a b"; printf "[%s]" $P'
    assert_success
    assert_output '[a][b]'

    run zshenv_dialect_probe "$marker" -c 'printf "%s" --include=*.ts'
    assert_success
    assert_output '--include=*.ts'

    run zshenv_dialect_probe "$marker" -c 'echo ====='
    assert_success
    assert_output '====='
  done
}

function test_templates_099_nonagent_and_interactive_zsh_keep_default_dialect() {
  _bats_test_init 99 'non-agent and interactive zsh keep default bash dialect failures'
  command_exists zsh || skip "zsh not installed"
  prepare_zshenv_dialect_fixture

  # No marker and an interactive shell with a marker are paired controls: only
  # a marked, non-interactive shell may receive the compatibility options.
  local marker interactive
  for marker in "" "AI_AGENT=claude-code_test"; do
    interactive=()
    [[ -n "$marker" ]] && interactive=(-i)

    run zshenv_dialect_probe "$marker" "${interactive[@]}" -c 'P="a b"; printf "[%s]" $P'
    assert_success
    assert_output '[a b]'

    run zshenv_dialect_probe "$marker" "${interactive[@]}" -c 'printf "%s" --include=*.ts'
    assert_failure 1
    assert_output 'zsh:1: no matches found: --include=*.ts'

    run zshenv_dialect_probe "$marker" "${interactive[@]}" -c 'echo ====='
    assert_failure 1
    assert_output 'zsh:1: ==== not found'
  done
}

function test_templates_010_zshrc_cached_init_never_splices_two_concurrent_g() {
  _bats_test_init 10 'zshrc cached_init never splices two concurrent generators'
  command_exists zsh || skip "zsh not installed"

  local work="$BATS_TEST_TMPDIR/cached_init"
  mkdir -p "$work/bin" "$work/cache"

  # Two generators with the same line count but different line lengths: the
  # splice is only observable when the outputs differ in byte length.
  cat > "$work/bin/genlong" <<'GEN'
#!/bin/sh
i=0; while [ $i -lt 400 ]; do echo "# long-generator-line-$i-padding-padding-padding"; i=$((i+1)); done
GEN
  cat > "$work/bin/genshort" <<'GEN'
#!/bin/sh
i=0; while [ $i -lt 400 ]; do echo "# short-$i"; i=$((i+1)); done
GEN
  chmod +x "$work/bin/genlong" "$work/bin/genshort"

  render_template "$SOURCE_ROOT/dot_zshrc.tmpl" > "$work/zshrc.rendered"
  sed -n '/^cached_init() {/,/^}/p' "$work/zshrc.rendered" > "$work/cached_init.zsh"
  [[ -s "$work/cached_init.zsh" ]] || fail "cached_init not found in the rendered .zshrc"

  cat > "$work/probe.zsh" <<PROBE
export PATH="$work/bin:\$PATH"
_zsh_cache_dir="$work/cache"
source "$work/cached_init.zsh"
corrupt=0
for i in {1..15}; do
  rm -f "\$_zsh_cache_dir/probe.zsh"
  ( cached_init probe genlong genlong >/dev/null 2>&1 ) &
  ( cached_init probe genshort genshort >/dev/null 2>&1 ) &
  wait
  cache="\$_zsh_cache_dir/probe.zsh"
  lines=\$(wc -l < "\$cache")
  if [[ \$lines -ne 400 ]]; then
    corrupt=\$((corrupt+1))
    echo "round \$i: \$lines lines, expected 400"
  elif grep -q "long-generator" "\$cache" && grep -q "# short-" "\$cache"; then
    corrupt=\$((corrupt+1))
    echo "round \$i: output of both generators spliced into one file"
  fi
done
exit \$corrupt
PROBE

  run zsh "$work/probe.zsh"
  assert_success
}

# ===========================================
# opencode.json.tmpl
# ===========================================

function test_templates_4805_herdr_nono_profile_allows_the_executor_host() {
  _bats_test_init 4805 'Herdr nono profile renders JSON with the executor host'
  # #given
  local profile="$SOURCE_ROOT/private_dot_config/nono/profiles/herdr-claude.json.tmpl"
  # #when
  run render_template "$profile"
  # #then
  assert_success
  run jq -r '.network.allow_domain[0]' <<< "$output"
  assert_success
  assert_output 'home.tailc9825c.ts.net'
  run render_template "$profile"
  assert_success
  run jq -c '[(.filesystem.read | any(. == "$HOME/.bun")), (.filesystem.allow | any(. == "$HOME/.bun/install/cache")), .network.listen_port, .network.credentials, .open_urls.allow_origins]' <<< "$output"
  assert_success
  assert_output '[true,true,[3118],["linear"],["https://api.membrane.agency"]]'
}

function test_templates_4806_repository_nono_profile_contains_base_and_extras() {
  _bats_test_init 4806 'repository nono profile contains base and extras'
  # #given
  local fixture="$BATS_TEST_TMPDIR/repository-profile.tmpl"
  cat > "$fixture" <<'TMPL'
{{ includeTemplate ".chezmoitemplates/nono-herdr-profile.json" (dict "name" "herdr-claude-example" "description" "Example repository" "extra" (dict "allow" (list "$HOME/extra-write") "allow_file" (list "$HOME/extra-file") "read" (list "$HOME/extra-read") "read_file" (list "$HOME/extra-read-file") "allow_domain" (list "extra.example.org") "allow_vars" (list "EXTRA_VAR"))) }}
TMPL
  # #when
  run render_template "$fixture"
  # #then
  assert_success
  run jq -c '[
    .meta.name,
    [.filesystem.allow[] | select(. == "$HOME/.claude" or . == "$HOME/extra-write")],
    [.filesystem.allow_file[] | select(. == "$HOME/.claude.json" or . == "$HOME/extra-file")],
    [.filesystem.read[] | select(. == "$HOME/.bun" or . == "$HOME/extra-read")],
    [.filesystem.read_file[] | select(. == "$HOME/.gitignore" or . == "$HOME/extra-read-file")],
    [.network.allow_domain[] | select(. == "api.membrane.agency" or . == "extra.example.org")],
    [.environment.allow_vars[] | select(. == "HOME" or . == "EXTRA_VAR")],
    .network.listen_port, .network.credentials, .network.custom_credentials.linear.env_var, .open_urls.allow_origins
  ]' <<< "$output"
  assert_success
  assert_output '["herdr-claude-example",["$HOME/.claude","$HOME/extra-write"],["$HOME/.claude.json","$HOME/extra-file"],["$HOME/.bun","$HOME/extra-read"],["$HOME/.gitignore","$HOME/extra-read-file"],["api.membrane.agency","extra.example.org"],["HOME","EXTRA_VAR"],[3118],["linear"],"LINEAR_API_KEY",["https://api.membrane.agency"]]'
}

function test_templates_4807_unknown_repository_nono_profile_fails_render() {
  _bats_test_init 4807 'unknown repository nono profile fails render'
  # #given
  local fixture="$BATS_TEST_TMPDIR/repository-profile.tmpl"
  cat > "$fixture" <<'TMPL'
{{ includeTemplate ".chezmoitemplates/nono-herdr-repository.json" (dict "name" "example" "repos" (dict "example" (dict "read" (list "$HOME/extra-read")))) }}
TMPL
  run render_template "$fixture"
  assert_success
  run jq -c '[.meta.name, [.filesystem.read[] | select(. == "$HOME/.bun" or . == "$HOME/extra-read")]]' <<< "$output"
  assert_success
  assert_output '["herdr-claude-example",["$HOME/.bun","$HOME/extra-read"]]'
  cat > "$fixture" <<'TMPL'
{{- $repo := "missing-project" -}}
{{ includeTemplate ".chezmoitemplates/nono-herdr-repository.json"
   (dict "name" $repo "repos" .nono.repos) }}
TMPL
  # #when
  run render_template "$fixture"
  # #then
  assert_failure
  assert_output --partial 'nono repository "missing-project" not configured'
}

function test_templates_4815_platform_profile_includes_aws_and_base() {
  _bats_test_init 4815 'platform profile adds AWS settings to the base profile'
  # #given
  local profile="$SOURCE_ROOT/private_dot_config/nono/profiles/herdr-claude-platform.json.tmpl"
  # #when
  run render_template "$profile"
  # #then
  assert_success
  run jq -c '[
    [.filesystem.allow[] | select(. == "$HOME/.claude")],
    [.filesystem.allow_file[] | select(. == "$HOME/.claude.json")],
    [.filesystem.read[] | select(. == "$HOME/.bun" or . == "$HOME/.config/nono/aws")],
    [.filesystem.read_file[] | select(. == "$HOME/.gitignore")],
    [.network.allow_domain[] | select(. == "api.membrane.agency" or contains("amazonaws.com"))],
    [.environment.allow_vars[] | select(. == "HOME" or . == "AWS_PROFILE" or . == "AWS_REGION" or . == "AWS_DEFAULT_REGION" or . == "AWS_PAGER")],
    .environment.set_vars,
    .network.credentials,
    [.network.credentials[1:][] as $name | .network.custom_credentials[$name] |
      [$name, .upstream, .aws_auth.service,
       (.aws_auth.profiles | {"AKIADF5F396D102CFF85": .AKIADF5F396D102CFF85, "AKIA6FB817D48EF48A21": .AKIA6FB817D48EF48A21})]],
    .network.custom_credentials.linear.env_var
  ]' <<< "$output"
  assert_success
  assert_output '[["$HOME/.claude"],["$HOME/.claude.json"],["$HOME/.bun","$HOME/.config/nono/aws"],["$HOME/.gitignore"],["api.membrane.agency"],["HOME","AWS_PROFILE","AWS_REGION","AWS_DEFAULT_REGION","AWS_PAGER"],{"AWS_CONFIG_FILE":"$HOME/.config/nono/aws/platform.config","AWS_SHARED_CREDENTIALS_FILE":"$HOME/.config/nono/aws/none"},["linear","aws-sts","aws-secretsmanager","aws-rds","aws-eks","aws-monitoring","aws-logs","aws-s3","aws-s3-bucket","aws-ecr"],[["aws-sts","https://sts.*.amazonaws.com","sts",{"AKIADF5F396D102CFF85":"membrane-dev","AKIA6FB817D48EF48A21":"membrane-prod-db"}],["aws-secretsmanager","https://secretsmanager.*.amazonaws.com","secretsmanager",{"AKIADF5F396D102CFF85":"membrane-dev","AKIA6FB817D48EF48A21":"membrane-prod-db"}],["aws-rds","https://rds.*.amazonaws.com","rds",{"AKIADF5F396D102CFF85":"membrane-dev","AKIA6FB817D48EF48A21":"membrane-prod-db"}],["aws-eks","https://eks.*.amazonaws.com","eks",{"AKIADF5F396D102CFF85":"membrane-dev","AKIA6FB817D48EF48A21":"membrane-prod-db"}],["aws-monitoring","https://monitoring.*.amazonaws.com","monitoring",{"AKIADF5F396D102CFF85":"membrane-dev","AKIA6FB817D48EF48A21":"membrane-prod-db"}],["aws-logs","https://logs.*.amazonaws.com","logs",{"AKIADF5F396D102CFF85":"membrane-dev","AKIA6FB817D48EF48A21":"membrane-prod-db"}],["aws-s3","https://s3.*.amazonaws.com","s3",{"AKIADF5F396D102CFF85":"membrane-dev","AKIA6FB817D48EF48A21":"membrane-prod-db"}],["aws-s3-bucket","https://*.s3.*.amazonaws.com","s3",{"AKIADF5F396D102CFF85":"membrane-dev","AKIA6FB817D48EF48A21":"membrane-prod-db"}],["aws-ecr","https://api.ecr.*.amazonaws.com","ecr",{"AKIADF5F396D102CFF85":"membrane-dev","AKIA6FB817D48EF48A21":"membrane-prod-db"}]],"LINEAR_API_KEY"]'
}

function test_templates_4820_aws_config_matches_signer_profiles() {
  _bats_test_init 4820 'AWS config profile ids match the signer profile'
  # #given
  local profile="$SOURCE_ROOT/private_dot_config/nono/profiles/herdr-claude-platform.json.tmpl"
  local config="$SOURCE_ROOT/private_dot_config/nono/aws/platform.config.tmpl"
  # #when
  assert_file_exists "$config"
  run render_template "$profile"
  assert_success
  printf '%s\n' "$output" > "$BATS_TEST_TMPDIR/profile.json"
  run render_template "$config"
  assert_success
  printf '%s\n' "$output" > "$BATS_TEST_TMPDIR/aws.config"
  run python3 - "$BATS_TEST_TMPDIR/profile.json" "$BATS_TEST_TMPDIR/aws.config" <<'PY'
import configparser
import json
import re
import sys

with open(sys.argv[1]) as f:
    profile = json.load(f)
config = configparser.ConfigParser()
config.read(sys.argv[2])
expected = {"membrane-dev", "membrane-prod-db"}
assert set(config.sections()) == {"profile " + name for name in expected}
mapping = profile["network"]["custom_credentials"]["aws-sts"]["aws_auth"]["profiles"]
assert set(mapping.values()) == expected
for name in expected:
    section = config["profile " + name]
    key = section["aws_access_key_id"]
    assert re.fullmatch(r"AKIA[A-Z0-9]{16}", key), key
    assert mapping[key] == name
    assert section["region"] == "eu-central-1"
    assert section["aws_secret_access_key"] == "placeholder"
print("matched")
PY
  # #then
  assert_success
  assert_output 'matched'
}

function test_templates_4821_aws_config_rejects_repository_without_aws() {
  _bats_test_init 4821 'AWS config rejects a repository without AWS settings'
  # #given
  local fixture="$BATS_TEST_TMPDIR/aws-config.tmpl"
  cat > "$fixture" <<'TMPL'
{{ includeTemplate ".chezmoitemplates/nono-herdr-aws-config" (dict "name" "example" "repos" (dict "example" (dict))) }}
TMPL
  # #when
  run render_template "$fixture"
  # #then
  assert_failure
  assert_output --partial 'nono repository "example" has no AWS configuration'
}

function test_templates_4816_aws_launch_agent() {
  _bats_test_init 4816 'launch agent renders the refresher watch and interval'
  # #given
  local plist="$SOURCE_ROOT/private_Library/LaunchAgents/local.herdr-aws-keys.plist.tmpl"
  # #when
  if [[ "$(uname -s)" == Darwin ]]; then
    run render_template "$plist"
    assert_success
    printf '%s\n' "$output" > "$BATS_TEST_TMPDIR/aws.plist"
    run plutil -lint "$BATS_TEST_TMPDIR/aws.plist"
    assert_success
    run plutil -extract ProgramArguments.0 raw "$BATS_TEST_TMPDIR/aws.plist"
    assert_success
    assert_output "$HOME/.local/bin/herdr-aws-keys"
    run plutil -extract WatchPaths.0 raw "$BATS_TEST_TMPDIR/aws.plist"
    assert_success
    assert_output "$HOME/.aws/sso/cache"
    run plutil -extract StartInterval raw "$BATS_TEST_TMPDIR/aws.plist"
    assert_success
    assert_output '600'
    run plutil -extract StandardErrorPath raw "$BATS_TEST_TMPDIR/aws.plist"
    assert_success
    assert_output "$HOME/Library/Logs/herdr-aws-keys.log"
  else
    run render_template "$SOURCE_ROOT/.chezmoiignore"
    assert_success
    assert_output --partial 'Library/**'
  fi
}

# opencode.json.tmpl has zero template directives, so asserting its other
# literals would only mirror the source. The external-directory grant is
# consumed verbatim as a security contract.
function test_templates_012_opencode_keeps_the_external_dir_grant() {
  _bats_test_init 12 'opencode keeps the external-directory grant'
  command_exists jq || skip "jq is required"
  BATS_TEST_TMPFILE="$(mktemp)"
  render_template "$SOURCE_ROOT/private_dot_config/opencode/opencode.json.tmpl" > "$BATS_TEST_TMPFILE"

  # OpenCode 2 schema: permissions is an ordered rule list, and MCP servers
  # sit under mcp.servers with `disabled` in place of `enabled`.
  run jq -r '[.permissions[] | select(.action == "external_directory" and .resource == "*") | .effect] | join(",")' "$BATS_TEST_TMPFILE"
  assert_success
  assert_output "allow"
}

# ===========================================
# private_settings.json.tmpl SessionStart hook
# ===========================================
function test_templates_0151_private_settings_registers_handoff_and_worktree_hooks() {
  _bats_test_init 151 'private settings register the handoff session-start and worktree hooks'
  local hooks_dir="$HOME/.claude/hooks"
  BATS_TEST_TMPFILE="$(mktemp)"
  render_template "$SOURCE_ROOT/private_dot_claude/private_settings.json.tmpl" > "$BATS_TEST_TMPFILE"
  run grep -F '{{' "$BATS_TEST_TMPFILE"
  assert_failure

  # The whole command line, not a substring of it: Claude runs this string, so
  # a commented-out entry or one carrying the wrong arguments is a dead hook
  # that a substring match still accepts.
  run jq -r '.hooks.SessionStart[]?.hooks[]?.command' "$BATS_TEST_TMPFILE"
  assert_success
  assert_line "bash '$hooks_dir/handoff-session-start.sh'"

  # A registration pointing at a script chezmoi does not manage is a dead hook
  # by another route.
  run chezmoi_host_partial source-path \
    --source "$SOURCE_ROOT" "$hooks_dir/handoff-session-start.sh"
  assert_success
  assert_file_exists "$output"

  # WorktreeCreate replaces Claude Code's default creation. Both hook commands
  # and their managed sources must exist or Claude cannot enter nested worktrees.
  run jq -r '.hooks.WorktreeCreate[]?.hooks[]?.command' "$BATS_TEST_TMPFILE"
  assert_success
  assert_line "bash '$hooks_dir/claude-worktree-create.sh'"
  run jq -r '.hooks.WorktreeRemove[]?.hooks[]?.command' "$BATS_TEST_TMPFILE"
  assert_success
  assert_line "bash '$hooks_dir/claude-worktree-remove.sh'"
  run chezmoi_host_partial source-path \
    --source "$SOURCE_ROOT" "$hooks_dir/claude-worktree-create.sh"
  assert_success
  assert_file_exists "$output"
  run chezmoi_host_partial source-path \
    --source "$SOURCE_ROOT" "$hooks_dir/claude-worktree-remove.sh"
  assert_success
  assert_file_exists "$output"
}

function test_templates_0154_private_settings_registers_hc_child_wake_stop_hook() {
  _bats_test_init 154 'private settings register the managed hc child wake stop hook'
  local hook="$HOME/.claude/hooks/hc-child-wake-stop.sh"
  BATS_TEST_TMPFILE="$(mktemp)"

  # given
  run render_template "$SOURCE_ROOT/private_dot_claude/private_settings.json.tmpl"
  assert_success
  printf '%s\n' "$output" > "$BATS_TEST_TMPFILE"

  # when
  run jq -r '.hooks.Stop[]?.hooks[]?.command' "$BATS_TEST_TMPFILE"
  # then
  assert_success
  assert_line "bash '$hook'"

  run chezmoi_host_partial source-path --source "$SOURCE_ROOT" "$hook"
  assert_success
  assert_file_exists "$output"
}

function test_templates_0152_private_settings_register_the_precompact_handoff_builder() {
  _bats_test_init 152 'private settings register the PreCompact handoff builder'
  BATS_TEST_TMPFILE="$(mktemp)"
  render_template "$SOURCE_ROOT/private_dot_claude/private_settings.json.tmpl" > "$BATS_TEST_TMPFILE"
  run grep -F '{{' "$BATS_TEST_TMPFILE"
  assert_failure

  # A hook deployed but never registered is a tracked defect class here, so the
  # registration is asserted alongside the hook rather than left to the smoke
  # suite. See the frozen source record at
  # https://github.com/Seigiard/my-mac-setup/blob/27f33a235548f19422b94565f6a14613219b5d5b/docs/issues/2026-09-03-004-user-prompt-skill-eval-hook-is-deployed-but-never-wired.md.
  run jq -r '.hooks.PreCompact[]?.hooks[]?.command' "$BATS_TEST_TMPFILE"
  assert_success
  assert_line "bash '$HOME/.claude/hooks/handoff-pre-compact.sh'"
  run chezmoi_host_partial source-path \
    --source "$SOURCE_ROOT" "$HOME/.claude/hooks/handoff-pre-compact.sh"
  assert_success
  assert_file_exists "$output"
}

# ===========================================
# Yazi plugin keymaps
# ===========================================

function test_templates_016_every_yazi_plugin_keymap_has_a_managed_plugin_en() {
  _bats_test_init 16 'every Yazi plugin keymap has a managed plugin entrypoint'
  local yazi_dir="$SOURCE_ROOT/private_dot_config/yazi"
  local plugin
  local plugins
  plugins="$(grep -o 'run = "plugin [^"]*"' "$yazi_dir/keymap.toml" \
    | sed 's/run = "plugin //; s/"$//' \
    | sort -u)"

  [[ -n "$plugins" ]] || fail "no Yazi plugin keymaps found"
  for plugin in $plugins; do
    assert_file_exists "$yazi_dir/plugins/$plugin.yazi/main.lua"
  done
}

# ===========================================
# CI-minimal Brewfile render guard
# private_dot_config/brewfiles/Brewfile.tmpl
# private_dot_config/brewfiles/empty_Brewfile.macos.tmpl
#
# The guard is driven by the chezmoi data key `ci_minimal`, which
# .chezmoi.yaml.tmpl reads from the MMS_CI_MINIMAL environment variable. It
# binds at `chezmoi init`, not at apply, so each mode needs its own config —
# hence write_test_config()/render_with_config() rather than render_template().
#
# These are the fast gate: a broken guard must fail here, before any package
# installs, rather than during the apply step minutes later.
# ===========================================

BREWFILE_TMPL="private_dot_config/brewfiles/Brewfile.tmpl"
BREWFILE_MACOS_TMPL="private_dot_config/brewfiles/empty_Brewfile.macos.tmpl"

# The entries the suite actually needs from the brew prefix: jq directly, node
# for the sqlite3 that gates seven tests, and bun because the macOS job's
# setup-bun step runs after the apply.
#
# git was on that list and is not any more. The deployed .gitconfig sets
# merge.conflictStyle = zdiff3, which needs git >= 2.35, and Ubuntu 22.04's apt
# git was 2.34.1 — so Homebrew's git was the only one that could read the config
# inside the image. docker/Dockerfile.ubuntu now builds on 24.04, whose apt git
# is 2.43.0, so the claim no longer holds. It is refuted below rather than left
# unasserted, or a later fold-back passes silently.
#
# Every other entry is here because removing it broke something observable.
# Anything added without that evidence is install time the CI runs pay for
# nothing — the point of the guard is that this list stays honest.
assert_minimal_brewfile() {
  assert_line 'tap "oven-sh/bun", trusted: true'
  assert_line 'brew "node"'
  assert_line --partial 'brew "oven-sh/bun/bun"'
  assert_line 'brew "jq"'

  refute_line 'brew "git"'
  # rgrc stays out of the minimal set: no test references it, and the shell
  # init in dot_zshrc.tmpl is guarded by `has rgrc`.
  refute_line 'brew "lazywalker/tap/rgrc"'
  refute_line 'brew "ffmpeg"'
  refute_line 'brew "poppler"'
  refute_line 'brew "imagemagick"'
  refute_line 'brew "shellcheck"'
  refute_line 'brew "nono"'
  refute_line 'brew "fzf"'
}

function test_templates_019_mms_ci_minimal_1_renders_only_the_entries_the_te() {
  _bats_test_init 19 'MMS_CI_MINIMAL=1 renders only the entries the test suite resolves from brew'
  local cfg="$BATS_TEST_TMPDIR/minimal.yaml"
  MMS_CI_MINIMAL=1 write_test_config "$cfg"

  run render_with_config "$cfg" "$SOURCE_ROOT/$BREWFILE_TMPL"
  assert_success
  assert_minimal_brewfile
}

function test_templates_020_mms_ci_minimal_1_renders_brewfile_macos_with_no() {
  _bats_test_init 20 'MMS_CI_MINIMAL=1 renders Brewfile.macos with no cask and no formula'
  local cfg="$BATS_TEST_TMPDIR/minimal.yaml"
  MMS_CI_MINIMAL=1 write_test_config "$cfg"

  run render_with_config "$cfg" "$SOURCE_ROOT/$BREWFILE_MACOS_TMPL"
  assert_success
  # No test resolves a macOS-only cask or formula, so the guard covers the
  # whole file. `brew bundle` accepts empty.
  refute_output --partial 'cask "'
  refute_output --partial 'brew "'
  refute_output --partial 'tap "'
}

function test_templates_021_an_unset_mms_ci_minimal_renders_the_full_brewfil() {
  _bats_test_init 21 'an unset MMS_CI_MINIMAL renders the full Brewfiles'
  local cfg="$BATS_TEST_TMPDIR/full-unset.yaml"
  unset MMS_CI_MINIMAL
  write_test_config "$cfg"

  run render_with_config "$cfg" "$SOURCE_ROOT/$BREWFILE_TMPL"
  assert_success
  assert_line 'brew "ffmpeg"'
  assert_line 'brew "shellcheck"'
  assert_line 'brew "jq"'
  # git and rgrc are refuted in the minimal render, so they need pinning here
  # too, or deleting either from the template outright would satisfy every
  # assertion in this file while real hosts silently stop getting it.
  assert_line 'brew "git"'
  assert_line --partial 'brew "lazywalker/tap/rgrc"'
  # node and bun are asserted only in the minimal render elsewhere,
  # so they need pinning here too, or moving any of them into the
  # ci_minimal-only branch would satisfy every assertion in this file while
  # real hosts silently stop installing them.
  assert_line 'brew "node"'
  assert_line --partial 'brew "oven-sh/bun/bun"'
  assert_line 'brew "nono"'

  run render_with_config "$cfg" "$SOURCE_ROOT/$BREWFILE_MACOS_TMPL"
  assert_success
  assert_line 'cask "spotify"'
}

function test_templates_022_an_empty_mms_ci_minimal_renders_the_full_brewfil() {
  _bats_test_init 22 'an empty MMS_CI_MINIMAL renders the full Brewfiles'
  # This is the state the scheduled and workflow_dispatch runs produce: the
  # workflow-level expression yields '' for every event that is not push or
  # pull_request, so empty must mean full, not minimal.
  local cfg="$BATS_TEST_TMPDIR/full-empty.yaml"
  MMS_CI_MINIMAL="" write_test_config "$cfg"

  run render_with_config "$cfg" "$SOURCE_ROOT/$BREWFILE_TMPL"
  assert_success
  assert_line 'brew "ffmpeg"'
  assert_line 'brew "git"'

  run render_with_config "$cfg" "$SOURCE_ROOT/$BREWFILE_MACOS_TMPL"
  assert_success
  assert_line 'cask "spotify"'
}

function test_templates_023_mms_ci_minimal_0_selects_the_minimal_render_beca() {
  _bats_test_init 23 'MMS_CI_MINIMAL=0 selects the minimal render, because 0 is non-empty'
  local cfg="$BATS_TEST_TMPDIR/zero.yaml"
  MMS_CI_MINIMAL=0 write_test_config "$cfg"

  run render_with_config "$cfg" "$SOURCE_ROOT/$BREWFILE_TMPL"
  assert_success
  assert_minimal_brewfile
}

function test_templates_024_a_config_with_no_ci_minimal_key_at_all_renders_t() {
  _bats_test_init 24 'a config with no ci_minimal key at all renders the full Brewfiles'
  # A host whose config was generated before this key existed. chezmoi's
  # default missingkey=error would abort on a bare .ci_minimal reference, so
  # the templates use `get`, which yields "" for a missing key.
  local cfg="$BATS_TEST_TMPDIR/legacy.yaml"
  unset MMS_CI_MINIMAL
  write_test_config "$cfg"
  sed -i.bak '/ci_minimal/d' "$cfg"
  run grep -c 'ci_minimal' "$cfg"
  assert_output "0"

  run render_with_config "$cfg" "$SOURCE_ROOT/$BREWFILE_TMPL"
  assert_success
  assert_line 'brew "ffmpeg"'

  run render_with_config "$cfg" "$SOURCE_ROOT/$BREWFILE_MACOS_TMPL"
  assert_success
  assert_line 'cask "spotify"'
}

function test_templates_025_a_config_initialised_with_mms_ci_minimal_1_keeps() {
  _bats_test_init 25 'a config initialised with MMS_CI_MINIMAL=1 keeps rendering minimal without it'
  # The binding is init-time, so a checkout initialised in CI-minimal mode stays
  # minimal on every later apply, even with the variable gone from the
  # environment. Intended, but surprising enough to pin: this is what a
  # contributor hits after reproducing the CI path locally. The recovery is
  # re-running `chezmoi init` without the variable.
  local cfg="$BATS_TEST_TMPDIR/sticky.yaml"
  MMS_CI_MINIMAL=1 write_test_config "$cfg"

  unset MMS_CI_MINIMAL
  run render_with_config "$cfg" "$SOURCE_ROOT/$BREWFILE_TMPL"
  assert_success
  assert_minimal_brewfile
}

function test_templates_026_no_rendered_brew_cask_or_tap_entry_is_indented_i() {
  _bats_test_init 26 'no rendered brew, cask or tap entry is indented in either mode'
  # Go template `{{ if }}` blocks do not indent their body, but a hand-indented
  # entry would still render indented, and `brew bundle` would keep working — so
  # without this nothing goes red.
  #
  local mode cfg tmpl out
  for mode in 1 ""; do
    cfg="$BATS_TEST_TMPDIR/indent-$mode.yaml"
    MMS_CI_MINIMAL="$mode" write_test_config "$cfg"
    for tmpl in "$BREWFILE_TMPL" "$BREWFILE_MACOS_TMPL"; do
      # Status first, like every sibling in this section: a failed render
      # produces no entries, so the grep below would find nothing and the
      # assert_failure would pass on an empty string.
      run render_with_config "$cfg" "$SOURCE_ROOT/$tmpl"
      assert_success
      out="$output"
      run grep -n '^[[:space:]][[:space:]]*\(brew\|cask\|tap\) ' <<< "$out"
      assert_failure
    done
  done
}

render_with_source() {
  local template_file="$1"
  chezmoi_full_fixture_finite_stdin --source "$SOURCE_ROOT" execute-template < "$template_file"
}

function test_templates_027_every_hash_trigger_include_in_the_install_script() {
  _bats_test_init 27 'every hash-trigger include in the install script resolves to a real file'
  # Derived from the script rather than hardcoded, so it cannot drift from it.
  # `include` errors on a missing path, so a successful render with a real
  # digest is the proof. Checked for both files on every OS: the macOS include
  # sits behind an `eq .chezmoi.os "darwin"` guard, so rendering the script
  # itself on Linux would skip it and miss a stale path there.
  local script="$SOURCE_ROOT/.chezmoiscripts/run_onchange_after_1-install-packages.sh.tmpl"
  local probe="$BATS_TEST_TMPDIR/include-probe.tmpl"
  local paths path
  paths="$(grep -o 'include "[^"]*"' "$script" | sed 's/^include "//; s/"$//')"
  [[ -n "$paths" ]] || fail "no include directives found in $script"

  while IFS= read -r path; do
    printf '{{ include "%s" | sha256sum }}' "$path" > "$probe"
    run render_with_source "$probe"
    assert_success
    assert_output --regexp '^[0-9a-f]{64}$'
  done <<< "$paths"
}

function test_templates_028_the_minimal_render_deploys_brewfile_macos_empty() {
  _bats_test_init 28 'the minimal render deploys Brewfile.macos empty rather than not at all'
  # This is the gap that let a green suite ship a broken apply. Every other test
  # in this section checks what `chezmoi execute-template` prints, and for the
  # minimal macOS render that is correctly nothing. What rendering cannot show is
  # that chezmoi *deletes* a file whose template renders to zero bytes, unless the
  # source name carries the `empty_` attribute. Without it the deployed
  # ~/.config/brewfiles/Brewfile.macos never appeared, and the apply died on the
  # next line of run_onchange_after_1 with "No Brewfile found" — on macOS only,
  # because Brewfile.macos is brew-bundled solely under darwin.
  #
  # So this one applies for real. It is safe and stays within the repo's rule
  # against applying on a host: the apply is scoped to .config/brewfiles, which
  # contains no run_ scripts, and --destination points at a throwaway directory,
  # so $HOME is never a target.
  local cfg="$BATS_TEST_TMPDIR/deploy.yaml"
  local dest="$BATS_TEST_TMPDIR/dest"
  MMS_CI_MINIMAL=1 write_test_config "$cfg"
  # chezmoi does not create ancestor directories for a scoped apply.
  mkdir -p "$dest/.config"

  run chezmoi_full_fixture apply \
    --source "$SOURCE_ROOT" --destination "$dest" --config "$cfg" \
    "$dest/.config/brewfiles"
  assert_success

  assert_file_exists "$dest/.config/brewfiles/Brewfile"
  assert_file_exists "$dest/.config/brewfiles/Brewfile.macos"
  # Empty is the intended state — the entries are guarded out, the file remains.
  [[ ! -s "$dest/.config/brewfiles/Brewfile.macos" ]] \
    || fail "Brewfile.macos should be empty in minimal mode"
  assert_file_contains "$dest/.config/brewfiles/Brewfile" '^brew "jq"'
}

function test_templates_030_agent_skills_sync_hash_changes_for_each_managed_input() {
  _bats_test_init 30 'agent-skills sync onchange hash changes when either managed input changes'
  skip_if_no_chezmoi
  local hook="$SOURCE_ROOT/.chezmoiscripts/run_onchange_after_9-sync-agent-skills.sh.tmpl"
  local source="$BATS_TEST_TMPDIR/source" first manifest_changed wrapper_changed
  mkdir -p "$source/private_dot_config/agent-skills" "$source/dot_local/bin"
  cp "$SOURCE_ROOT/private_dot_config/agent-skills/manifest" \
    "$source/private_dot_config/agent-skills/manifest"
  cp "$SOURCE_ROOT/dot_local/bin/executable_skills" "$source/dot_local/bin/executable_skills"

  run chezmoi_full_fixture_finite_stdin --source "$source" execute-template < "$hook"
  assert_success
  first="$output"
  printf '\n# manifest probe\n' >> "$source/private_dot_config/agent-skills/manifest"
  run chezmoi_full_fixture_finite_stdin --source "$source" execute-template < "$hook"
  assert_success
  manifest_changed="$output"
  printf '\n# wrapper probe\n' >> "$source/dot_local/bin/executable_skills"
  run chezmoi_full_fixture_finite_stdin --source "$source" execute-template < "$hook"
  assert_success
  wrapper_changed="$output"

  run test "$first" != "$manifest_changed"
  assert_success
  run test "$manifest_changed" != "$wrapper_changed"
  assert_success
}

function test_templates_0311_private_claude_plugins_are_scoped_to_mbp2026() {
  _bats_test_init 311 'private Claude plugins and marketplaces are scoped to mbp2026'
  [[ "$(get_os)" == "darwin" ]] || skip "mbp2021 and mbp2026 are macOS roles"
  local mbp2021_config="$BATS_TEST_TMPDIR/mbp2021.yaml"
  local mbp2026_config="$BATS_TEST_TMPDIR/mbp2026.yaml"
  local mbp2021_settings="$BATS_TEST_TMPDIR/mbp2021-settings.json"
  local mbp2026_settings="$BATS_TEST_TMPDIR/mbp2026-settings.json"
  local template="$SOURCE_ROOT/private_dot_claude/private_settings.json.tmpl"

  MMS_MACHINE_ROLE="mbp2021" write_test_config "$mbp2021_config"
  MMS_MACHINE_ROLE="mbp2026" write_test_config "$mbp2026_config"
  render_with_config "$mbp2021_config" "$template" > "$mbp2021_settings"
  render_with_config "$mbp2026_config" "$template" > "$mbp2026_settings"

  run jq -n \
    --slurpfile old "$mbp2021_settings" \
    --slurpfile current "$mbp2026_settings" '
      ($old[0] | (.enabledPlugins | has("membrane-operator@membrane.private") | not)
        and (.enabledPlugins | has("summit@summit-ai-notes") | not)
        and (.enabledPlugins | has("membrane@membrane") | not)
        and (.extraKnownMarketplaces | has("membrane.private") | not)
        and (.extraKnownMarketplaces | has("summit-ai-notes") | not)
        and (.extraKnownMarketplaces | has("membrane") | not))
      and
      ($current[0] | .enabledPlugins["membrane-operator@membrane.private"] == true
        and .enabledPlugins["summit@summit-ai-notes"] == true
        and .enabledPlugins["membrane@membrane"] == true
        and .extraKnownMarketplaces["membrane.private"].source.repo == "membranehq/platform"
        and .extraKnownMarketplaces["summit-ai-notes"].source.repo == "SummitNotes/mcp-markeplace"
        and .extraKnownMarketplaces["membrane"].source.repo == "membranehq/agent-skills")
    '
  assert_success
  assert_output "true"
}

function set_up_before_script() {
  :
}

function tear_down_after_script() {
  _bats_file_cleanup
}

function tear_down() { _bats_run_teardown; }
