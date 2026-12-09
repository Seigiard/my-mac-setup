#!/usr/bin/env bash
# post-apply: 21 host-safe
source "$(dirname "${BASH_SOURCE[0]}")/test-dsl.bash"
_bats_file_init "${BASH_SOURCE[0]}"

load 'helpers/common'

setup() {
  NONO_LAUNCHER="$SOURCE_ROOT/dot_local/bin/executable_herdr-nono-run"
  NONO_HOME="$BATS_TEST_TMPDIR/home"
  NONO_BIN="$BATS_TEST_TMPDIR/bin"
  NONO_LOG="$BATS_TEST_TMPDIR/nono.log"
  mkdir -p "$NONO_HOME" "$NONO_BIN" "$BATS_TEST_TMPDIR/outside"
  : > "$NONO_LOG"
  cat > "$NONO_BIN/nono" <<'STUB'
#!/bin/bash
printf '%s\n' 'CALL' "$@" >> "$NONO_LOG"
if [ "${NONO_FAIL:-0}" = 1 ]; then
  printf 'sandbox refused access\nmore detail\n' >&2
  exit 42
fi
while [ "$#" -gt 0 ] && [ "$1" != -- ]; do shift; done
[ "$#" -gt 0 ] || exit 64
shift
exec "$@"
STUB
  chmod +x "$NONO_BIN/nono"
  cat > "$NONO_BIN/claude" <<'STUB'
#!/bin/bash
printf '%s\n' "$@" > "$NONO_AGENT_LOG"
STUB
  chmod +x "$NONO_BIN/claude"
}

launch_nono() {
  local directory="$1"
  shift
  cd "$directory" || return
  env HOME="$NONO_HOME" NONO_LOG="$NONO_LOG" NONO_AGENT_LOG="$BATS_TEST_TMPDIR/agent.log" NONO_FAIL="${NONO_FAIL:-0}" \
    PATH="$NONO_BIN:/usr/bin:/bin" "$NONO_LAUNCHER" "$@" < /dev/null
}

function test_herdr_nono_4801_linked_worktree_grants_common_git_directory() {
  _bats_test_init 4801 'linked worktree grants common git directory'
  # #given
  local repo="$BATS_TEST_TMPDIR/repo" tree="$BATS_TEST_TMPDIR/linked"
  mkdir -p "$repo"
  git -C "$repo" init -q
  git -C "$repo" -c user.name=Test -c user.email=test@example.invalid commit -qm initial --allow-empty
  git -C "$repo" worktree add -q -b linked "$tree"
  local common
  common="$(git -C "$tree" rev-parse --path-format=absolute --git-common-dir)"
  # #when
  run launch_nono "$tree" claude --continue 'argument with spaces'
  # #then
  assert_success
  assert_equal "$(cat "$NONO_LOG")" "$(printf '%s\n' \
    CALL run -s --profile herdr-claude --allow-cwd --allow "$common" --allow-unix-socket "$NONO_HOME/.local/state/herdr-core/default/default.sock" -- /usr/bin/true \
    CALL run -s --profile herdr-claude --allow-cwd --allow "$common" --allow-unix-socket "$NONO_HOME/.local/state/herdr-core/default/default.sock" -- claude --continue 'argument with spaces')"
  assert_equal "$(cat "$BATS_TEST_TMPDIR/agent.log")" "$(printf '%s\n' --continue 'argument with spaces')"
}

function test_herdr_nono_4802_outside_git_omits_common_directory_grant() {
  _bats_test_init 4802 'outside git omits common directory grant'
  # #given
  # #when
  run launch_nono "$BATS_TEST_TMPDIR/outside" claude --continue
  # #then
  assert_success
  assert_equal "$(cat "$NONO_LOG")" "$(printf '%s\n' \
    CALL run -s --profile herdr-claude --allow-cwd --allow-unix-socket "$NONO_HOME/.local/state/herdr-core/default/default.sock" -- /usr/bin/true \
    CALL run -s --profile herdr-claude --allow-cwd --allow-unix-socket "$NONO_HOME/.local/state/herdr-core/default/default.sock" -- claude --continue)"
  assert_equal "$(cat "$BATS_TEST_TMPDIR/agent.log")" '--continue'
}

assert_blocked_report() {
  printf '%s' "$output" | python3 -c '
import base64, re, sys
data = sys.stdin.buffer.read()
match = re.search(rb"\x1b\]7501;state=blocked:app=nono:msg=([A-Za-z0-9+/=]+)\x07", data)
assert match, repr(data)
reason = base64.b64decode(match.group(1), validate=True)
assert reason == sys.argv[1].encode(), (reason, sys.argv[1])
assert reason in data[:match.start()] + data[match.end():], repr(data)
' "$1"
}

function test_herdr_nono_4803_failed_preflight_reports_reason_without_starting_agent() {
  _bats_test_init 4803 'failed preflight reports reason without starting agent'
  # #given
  NONO_FAIL=1
  # #when
  run launch_nono "$BATS_TEST_TMPDIR/outside" claude --continue
  # #then
  assert_failure
  assert_blocked_report 'sandbox refused access'
  assert_equal "$(cat "$NONO_LOG")" "$(printf '%s\n' \
    CALL run -s --profile herdr-claude --allow-cwd --allow-unix-socket "$NONO_HOME/.local/state/herdr-core/default/default.sock" -- /usr/bin/true)"
  assert_file_not_exists "$BATS_TEST_TMPDIR/agent.log"
}

function test_herdr_nono_4804_missing_nono_reports_reason_without_starting_agent() {
  _bats_test_init 4804 'missing nono reports reason without starting agent'
  # #given
  rm "$NONO_BIN/nono"
  # #when
  run launch_nono "$BATS_TEST_TMPDIR/outside" claude --continue
  # #then
  assert_failure
  printf '%s' "$output" | python3 -c '
import base64, re, sys
data = sys.stdin.buffer.read()
match = re.search(rb"\x1b\]7501;state=blocked:app=nono:msg=([A-Za-z0-9+/=]+)\x07", data)
assert match, repr(data)
reason = base64.b64decode(match.group(1), validate=True)
assert reason and b"nono" in reason.lower(), repr(reason)
assert reason in data[:match.start()] + data[match.end():], repr(data)
'
  assert_equal "$(cat "$NONO_LOG")" ''
  assert_file_not_exists "$BATS_TEST_TMPDIR/agent.log"
}

assert_repository_profile_calls() {
  local directory="$1" common="$2"
  run launch_nono "$directory" claude --continue
  assert_success
  assert_equal "$(cat "$NONO_LOG")" "$(printf '%s\n' \
    CALL run -s --profile herdr-claude-project --allow-cwd --allow "$common" --allow-unix-socket "$NONO_HOME/.local/state/herdr-core/default/default.sock" -- /usr/bin/true \
    CALL run -s --profile herdr-claude-project --allow-cwd --allow "$common" --allow-unix-socket "$NONO_HOME/.local/state/herdr-core/default/default.sock" -- claude --continue)"
}

prepare_profile_repo() {
  mkdir -p "$BATS_TEST_TMPDIR/project" "$NONO_HOME/.config/nono/profiles"
  git -C "$BATS_TEST_TMPDIR/project" init -q
  git -C "$BATS_TEST_TMPDIR/project" -c user.name=Test -c user.email=test@example.invalid commit -qm initial --allow-empty
  : > "$NONO_HOME/.config/nono/profiles/herdr-claude-project.json"
}

function test_herdr_nono_4806_primary_checkout_selects_repository_profile() {
  _bats_test_init 4806 'primary checkout selects repository profile for both calls'
  # #given
  prepare_profile_repo
  local common
  common="$(git -C "$BATS_TEST_TMPDIR/project" rev-parse --path-format=absolute --git-common-dir)"
  # #when
  # #then
  assert_repository_profile_calls "$BATS_TEST_TMPDIR/project" "$common"
}

function test_herdr_nono_4807_linked_worktree_selects_primary_repository_profile() {
  _bats_test_init 4807 'linked worktree selects primary repository profile for both calls'
  # #given
  prepare_profile_repo
  git -C "$BATS_TEST_TMPDIR/project" worktree add -q -b linked "$BATS_TEST_TMPDIR/other-name"
  local common
  common="$(git -C "$BATS_TEST_TMPDIR/other-name" rev-parse --path-format=absolute --git-common-dir)"
  # #when
  # #then
  assert_repository_profile_calls "$BATS_TEST_TMPDIR/other-name" "$common"
}

function test_herdr_nono_4808_unsafe_repository_name_uses_default_profile() {
  _bats_test_init 4808 'unsafe repository name uses default profile even when a matching file exists'
  # #given
  local repo="$BATS_TEST_TMPDIR/unsafe name" common
  mkdir -p "$repo" "$NONO_HOME/.config/nono/profiles"
  git -C "$repo" init -q
  : > "$NONO_HOME/.config/nono/profiles/herdr-claude-unsafe name.json"
  common="$(git -C "$repo" rev-parse --path-format=absolute --git-common-dir)"
  # #when
  run launch_nono "$repo" claude --continue
  # #then
  assert_success
  assert_equal "$(cat "$NONO_LOG")" "$(printf '%s\n' \
    CALL run -s --profile herdr-claude --allow-cwd --allow "$common" --allow-unix-socket "$NONO_HOME/.local/state/herdr-core/default/default.sock" -- /usr/bin/true \
    CALL run -s --profile herdr-claude --allow-cwd --allow "$common" --allow-unix-socket "$NONO_HOME/.local/state/herdr-core/default/default.sock" -- claude --continue)"
}

function test_herdr_nono_4809_started_program_sees_its_profile_name() {
  _bats_test_init 4809 'the started program sees the name of its sandbox profile'
  # #given
  prepare_profile_repo
  mkdir -p "$BATS_TEST_TMPDIR/plain"
  # #when
  run launch_nono "$BATS_TEST_TMPDIR/project" /usr/bin/printenv HERDR_NONO_PROFILE
  # #then
  assert_success
  assert_output 'herdr-claude-project'
  # #when
  run launch_nono "$BATS_TEST_TMPDIR/plain" /usr/bin/printenv HERDR_NONO_PROFILE
  # #then
  assert_success
  assert_output 'herdr-claude'
}
