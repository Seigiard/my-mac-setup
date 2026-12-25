#!/usr/bin/env bash
# post-apply: 32 host-safe
source "$(dirname "${BASH_SOURCE[0]}")/test-dsl.bash"
_bats_file_init "${BASH_SOURCE[0]}"
load 'helpers/common'

function test_tinycast_9031_skips_by_default_and_copies_in_the_chosen_direction() {
  _bats_test_init 9031 'Tinycast skips by default and copies settings in the chosen direction'
  # #given
  local script="$SOURCE_ROOT/.chezmoitemplates/tinycast/backup.sh"
  local backup="$BATS_TEST_TMPDIR/backup.json" current="$BATS_TEST_TMPDIR/settings.json"
  echo '{"gap":0}' > "$backup"
  echo '{"gap":14}' > "$current"

  # #when
  run bash "$script" "$backup" "$current" <<< ''
  assert_success
  assert_output --partial '-{"gap":0}'
  assert_output --partial '+{"gap":14}'
  assert_equal '{"gap":0}' "$(cat "$backup")"
  assert_equal '{"gap":14}' "$(cat "$current")"

  run bash "$script" "$backup" "$current" <<< 'r'
  assert_success
  assert_equal '{"gap":0}' "$(cat "$backup")"
  assert_equal '{"gap":0}' "$(cat "$current")"

  echo '{"gap":14}' > "$current"
  run bash "$script" "$backup" "$current" <<< 's'
  assert_success
  assert_equal '{"gap":14}' "$(cat "$backup")"
  assert_equal '{"gap":14}' "$(cat "$current")"

  # #then
  run bash "$script" "$backup" "$current" </dev/null
  assert_success
  assert_output ''
}
