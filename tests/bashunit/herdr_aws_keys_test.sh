#!/usr/bin/env bash
# post-apply: excluded
source "$(dirname "${BASH_SOURCE[0]}")/test-dsl.bash"
_bats_file_init "${BASH_SOURCE[0]}"
load 'helpers/common'

setup() {
  AWS_HOME="$BATS_TEST_TMPDIR/home"
  AWS_BIN="$BATS_TEST_TMPDIR/bin"
  mkdir -p "$AWS_HOME/.config/herdr-aws-keys" "$AWS_BIN"
  cat > "$AWS_BIN/aws" <<'STUB'
#!/bin/bash
if [[ "$2" == export-credentials ]]; then
  [[ "${FAIL_PROFILE:-}" != "$4" ]] || exit 1
  printf '{"AccessKeyId":"%s-key","SecretAccessKey":"%s-secret","SessionToken":"%s-token","Expiration":"2030-01-01T00:00:00Z"}\n' "$4" "$4" "$4"
else
  printf 'region-%s\n' "$5"
fi
STUB
  chmod +x "$AWS_BIN/aws"
}

run_refresher() {
  env HOME="$AWS_HOME" FAIL_PROFILE="${FAIL_PROFILE:-}" PATH="$AWS_BIN:$PATH" \
    bash "$SOURCE_ROOT/dot_local/bin/executable_herdr-aws-keys"
}

prepare_profiles() {
  printf 'alpha\nbeta\n' > "$AWS_HOME/.config/herdr-aws-keys/profiles"
}

function test_herdr_aws_keys_4811_exports_each_profile() {
  _bats_test_init 4811 'exports both profiles with their own credentials and regions'
  # #given
  prepare_profiles
  # #when
  run run_refresher
  # #then
  assert_success
  assert_equal "$(cat "$AWS_HOME/.local/state/herdr-aws-keys/credentials")" "$(printf '[alpha]\naws_access_key_id = alpha-key\naws_secret_access_key = alpha-secret\naws_session_token = alpha-token\n[beta]\naws_access_key_id = beta-key\naws_secret_access_key = beta-secret\naws_session_token = beta-token')"
  assert_equal "$(cat "$AWS_HOME/.local/state/herdr-aws-keys/config")" "$(printf '[profile alpha]\nregion = region-alpha\n[profile beta]\nregion = region-beta')"
}

function test_herdr_aws_keys_4812_failed_export_removes_stale_profile() {
  _bats_test_init 4812 'failed export removes its old section and retains the other profile'
  # #given
  prepare_profiles
  run run_refresher
  assert_success
  FAIL_PROFILE=beta
  # #when
  run run_refresher
  # #then
  assert_success
  assert_equal "$(cat "$AWS_HOME/.local/state/herdr-aws-keys/credentials")" "$(printf '[alpha]\naws_access_key_id = alpha-key\naws_secret_access_key = alpha-secret\naws_session_token = alpha-token')"
  assert_equal "$(cat "$AWS_HOME/.local/state/herdr-aws-keys/config")" "$(printf '[profile alpha]\nregion = region-alpha')"
}

function test_herdr_aws_keys_4813_missing_profiles_writes_nothing() {
  _bats_test_init 4813 'missing profile list leaves state absent'
  # #given
  # #when
  run run_refresher
  # #then
  assert_success
  assert_dir_not_exists "$AWS_HOME/.local/state/herdr-aws-keys"
}

function test_herdr_aws_keys_4817_deleted_profiles_revokes_keys() {
  _bats_test_init 4817 'deleting the profile list removes existing keys'
  # #given
  prepare_profiles
  run run_refresher
  assert_success
  assert_file_exists "$AWS_HOME/.local/state/herdr-aws-keys/credentials"
  assert_file_exists "$AWS_HOME/.local/state/herdr-aws-keys/config"
  rm "$AWS_HOME/.config/herdr-aws-keys/profiles"
  # #when
  run run_refresher
  # #then
  assert_success
  assert_file_not_exists "$AWS_HOME/.local/state/herdr-aws-keys/credentials"
  assert_file_not_exists "$AWS_HOME/.local/state/herdr-aws-keys/config"
}

function test_herdr_aws_keys_4818_empty_profiles_revokes_keys() {
  _bats_test_init 4818 'a comment-only profile list removes existing keys'
  # #given
  prepare_profiles
  run run_refresher
  assert_success
  assert_file_exists "$AWS_HOME/.local/state/herdr-aws-keys/credentials"
  assert_file_exists "$AWS_HOME/.local/state/herdr-aws-keys/config"
  printf '# no profiles\n' > "$AWS_HOME/.config/herdr-aws-keys/profiles"
  # #when
  run run_refresher
  # #then
  assert_success
  assert_file_not_exists "$AWS_HOME/.local/state/herdr-aws-keys/credentials"
  assert_file_not_exists "$AWS_HOME/.local/state/herdr-aws-keys/config"
}

function test_herdr_aws_keys_4819_duplicate_profile_exported_once() {
  _bats_test_init 4819 'duplicate profile names produce one section each'
  # #given
  printf 'alpha\nbeta\nalpha\n' > "$AWS_HOME/.config/herdr-aws-keys/profiles"
  # #when
  run run_refresher
  # #then
  assert_success
  assert_equal "$(cat "$AWS_HOME/.local/state/herdr-aws-keys/credentials")" "$(printf '[alpha]\naws_access_key_id = alpha-key\naws_secret_access_key = alpha-secret\naws_session_token = alpha-token\n[beta]\naws_access_key_id = beta-key\naws_secret_access_key = beta-secret\naws_session_token = beta-token')"
  assert_equal "$(cat "$AWS_HOME/.local/state/herdr-aws-keys/config")" "$(printf '[profile alpha]\nregion = region-alpha\n[profile beta]\nregion = region-beta')"
}

function test_herdr_aws_keys_4814_secrets_are_private() {
  _bats_test_init 4814 'directory and credentials files have private permissions'
  # #given
  prepare_profiles
  # #when
  run run_refresher
  # #then
  assert_success
  local dir="$AWS_HOME/.local/state/herdr-aws-keys"
  if [[ "$(uname -s)" == Darwin ]]; then
    run stat -f '%Lp' "$dir" "$dir/credentials" "$dir/config"
  else
    run stat -c '%a' "$dir" "$dir/credentials" "$dir/config"
  fi
  assert_success
  assert_output "$(printf '700\n600\n600')"
}
