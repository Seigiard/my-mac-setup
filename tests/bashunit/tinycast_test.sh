#!/usr/bin/env bash
# post-apply: 32 host-safe
source "$(dirname "${BASH_SOURCE[0]}")/test-dsl.bash"
_bats_file_init "${BASH_SOURCE[0]}"
load 'helpers/common'

function test_tinycast_9031_only_saves_the_local_settings_after_confirmation() {
  _bats_test_init 9031 'Tinycast only saves local settings after confirmation'
  # #given
  local script="$SOURCE_ROOT/.chezmoitemplates/tinycast/backup.sh"
  local backup="$BATS_TEST_TMPDIR/backup.json" current="$BATS_TEST_TMPDIR/settings.json"
  echo '{"gap":0}' > "$backup"
  echo '{"gap":14}' > "$current"

  # #when
  run bash "$script" "$backup" "$current" <<< 'n'
  assert_success
  assert_output --partial '-{"gap":0}'
  assert_output --partial '+{"gap":14}'
  assert_equal '{"gap":0}' "$(cat "$backup")"
  assert_equal '{"gap":14}' "$(cat "$current")"

  run bash "$script" "$backup" "$current" <<< 'y'
  assert_success
  assert_equal '{"gap":14}' "$(cat "$backup")"

  # #then
  run bash "$script" "$backup" "$current" </dev/null
  assert_success
  assert_output ''
}
