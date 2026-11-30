#!/usr/bin/env bash
# post-apply: 30 host-safe
source "$(dirname "${BASH_SOURCE[0]}")/test-dsl.bash"
_bats_file_init "${BASH_SOURCE[0]}"

load 'helpers/common'

setup() {
  HOOK="$SOURCE_ROOT/private_dot_claude/hooks/executable_hc-child-wake-stop.sh"
  HC_BIN="$BATS_TEST_TMPDIR/bin"
  HC_CALLS="$BATS_TEST_TMPDIR/hc.calls"
  mkdir -p "$HC_BIN"
  : > "$HC_CALLS"
  cat > "$HC_BIN/hc" <<'SH'
#!/usr/bin/env bash
printf '%s\n' "$*" >> "$HC_CALLS"
case "$*" in
  'get --json t3ff') printf '{"foreground":{"pid":%s}}\n' "$HC_OWNER_PID" ;;
  'ls --json') printf '%s\n' "$HC_LISTING" ;;
  *) exit 1 ;;
esac
SH
  chmod +x "$HC_BIN/hc"
  export HC_CALLS
  HC_LISTING='{"hidden_finished":0,"terminals":[{"address":"t51t","parent":"t3ff","state":"live","status":"working"},{"address":"t52u","parent":"t3ff","state":"live","status":"working"},{"address":"t53v","parent":"other","state":"live","status":"working"},{"address":"t54w","parent":"t3ff","state":"live","status":"idle"}]}'
  export HC_LISTING
}

stop_input() {
  printf '{"background_tasks":%s,"session_crons":%s}\n' "$1" "$2"
}

invoke_hook() {
  local input="$1"
  printf '%s\n' "$input" | env PATH="$HC_BIN:$PATH" HC_TERMINAL_ID=t3ff bash -c '
    export HC_OWNER_PID="${2:-$$}"
    bash "$1"
    exit "$?"
  ' _ "$HOOK" "${2:-}"
}

assert_quiet_stop() {
  assert_equal "$status" 0
  assert_equal "$output" ''
  assert_equal "$stderr" ''
}

function test_hc_stop_blocks_for_each_working_child_without_wake() {
  _bats_test_init 1 'stop names each working child and its background wait command'
  # given
  local input
  input="$(stop_input '[]' '[]')"
  # when
  run --separate-stderr invoke_hook "$input"
  # then
  assert_equal "$status" 2
  assert_equal "$output" ''
  printf '%s\n' "$stderr" | grep -E 'hc wait --json --timeout [^[:space:]]+ t51t' >/dev/null
  printf '%s\n' "$stderr" | grep -E 'hc wait --json --timeout [^[:space:]]+ t52u' >/dev/null
  assert_equal "$(printf '%s\n' "$stderr" | grep -Eo 't[0-9][[:alnum:]]*' | sort -u)" $'t51t\nt52u'
}

function test_hc_stop_allows_running_wait_for_child() {
  _bats_test_init 2 'a running hc wait arms the wake'
  # given
  local input
  input="$(stop_input '[{"id":"by6nyeu50","type":"shell","status":"running","description":"wait","command":"hc wait --json --timeout 600 t51t"}]' '[]')"
  # when
  run --separate-stderr invoke_hook "$input"
  # then
  assert_quiet_stop
}

function test_hc_stop_outside_hc_does_not_invoke_hc() {
  _bats_test_init 3 'outside hc the stop is quiet without invoking hc'
  # given
  local input
  input="$(stop_input '[]' '[]')"
  # when
  run --separate-stderr bash -c 'printf "%s\n" "$1" | env -u HC_TERMINAL_ID PATH="$2:$PATH" bash "$3"' _ "$input" "$HC_BIN" "$HOOK"
  # then
  assert_quiet_stop
  assert_equal "$(cat "$HC_CALLS")" ''
}

function test_hc_stop_allows_scheduled_wake() {
  _bats_test_init 4 'a session cron arms a wake'
  # given
  local input
  input="$(stop_input '[]' '[{"id":"wake"}]')"
  # when
  run --separate-stderr invoke_hook "$input"
  # then
  assert_quiet_stop
}

function test_hc_stop_allows_other_running_background_task() {
  _bats_test_init 5 'another running shell task arms a wake'
  # given
  local input
  input="$(stop_input '[{"id":"by6nyeu50","type":"shell","status":"running","description":"server","command":"bun dev"}]' '[]')"
  # when
  run --separate-stderr invoke_hook "$input"
  # then
  assert_quiet_stop
}

function test_hc_stop_blocks_when_only_subagent_is_running() {
  _bats_test_init 6 'a running subagent alone does not arm a wake'
  # given
  local input
  input="$(stop_input '[{"id":"a1","type":"subagent","status":"running","description":"agent"}]' '[]')"
  # when
  run --separate-stderr invoke_hook "$input"
  # then
  assert_equal "$status" 2
  assert_equal "$output" ''
  printf '%s\n' "$stderr" | grep -E 'hc wait --json --timeout [^[:space:]]+ t51t' >/dev/null
  printf '%s\n' "$stderr" | grep -E 'hc wait --json --timeout [^[:space:]]+ t52u' >/dev/null
  assert_equal "$(printf '%s\n' "$stderr" | grep -Eo 't[0-9][[:alnum:]]*' | sort -u)" $'t51t\nt52u'
}

function test_hc_stop_allows_nested_session_without_ownership() {
  _bats_test_init 7 'a nested session does not own the terminal children'
  # given
  local input
  input="$(stop_input '[]' '[]')"
  # when
  run --separate-stderr invoke_hook "$input" 1
  # then
  assert_quiet_stop
}
