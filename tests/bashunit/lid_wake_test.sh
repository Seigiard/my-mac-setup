#!/usr/bin/env bash
# post-apply: 31 host-safe
source "$(dirname "${BASH_SOURCE[0]}")/test-dsl.bash"
_bats_file_init "${BASH_SOURCE[0]}"
load 'helpers/common'

function test_lid_wake_9030_wakes_only_on_closing_a_sleeping_mirrored_display() {
  _bats_test_init 9030 'lid wake requests one wake per close while asleep and mirrored'
  is_macos || skip "Requires the macOS Swift toolchain"
  # #given
  run /usr/bin/swiftc "$SOURCE_ROOT/.chezmoitemplates/lid-wake/WakeTrigger.swift" \
    "$BATS_TEST_DIRNAME/lid-wake/main.swift" -o "$BATS_TEST_TMPDIR/lid-test"
  assert_success
  # #when
  run "$BATS_TEST_TMPDIR/lid-test"
  # #then
  assert_success
  assert_output "[[69], [], [], [], [], [69], [69, 60], [1], [48], [], [], [48, 65]]
[true, true, false, false, false, false]"
}
