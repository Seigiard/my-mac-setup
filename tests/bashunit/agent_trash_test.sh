#!/usr/bin/env bash
# post-apply: 24 host-safe
# agent-trash against a disposable $HOME. Every refusal runs with stub `mv` and
# `rm` first on PATH, so a broken guard records a call instead of losing a file.
source "$(dirname "${BASH_SOURCE[0]}")/test-dsl.bash"
_bats_file_init "${BASH_SOURCE[0]}"

load 'helpers/common'

setup() {
  command_exists bun || skip "bun not available"
  SCRIPT="$SOURCE_ROOT/dot_local/bin/executable_agent-trash"
  FAKE_HOME="$BATS_TEST_TMPDIR/at-home"
  REPO="$FAKE_HOME/Projects/app"
  CALLS="$BATS_TEST_TMPDIR/removal-calls"
  mkdir -p "$REPO/.git/refs" "$REPO/build" "$FAKE_HOME/Dropbox/photos" "$FAKE_HOME/Library/App" \
    "$FAKE_HOME/stub" "$REPO/nested/.git" "$FAKE_HOME/Documents/notes/old" "$FAKE_HOME/.local/lib"
  ln -s "$SOURCE_ROOT/dot_local/lib/agent-hooks" "$FAKE_HOME/.local/lib/agent-hooks"
  printf '#!/bin/sh\necho "$0 $*" >> "%s"\n' "$CALLS" > "$FAKE_HOME/stub/mv"
  chmod +x "$FAKE_HOME/stub/mv"
  cp "$FAKE_HOME/stub/mv" "$FAKE_HOME/stub/rm"
}

trash() {
  run env HOME="$FAKE_HOME" bash "$SCRIPT" "$@"
}

assert_refused() {
  run env HOME="$FAKE_HOME" PATH="$FAKE_HOME/stub:$PATH" bash "$SCRIPT" "$@"
  assert_failure 1
  assert_output --partial 'agent-trash: refused, nothing was removed'
  [ ! -e "$CALLS" ] || fail "a removal ran: $(cat "$CALLS")"
}

function test_agent_trash_73201_moves_a_folder_inside_a_project() {
  _bats_test_init 73201 'agent-trash moves a folder inside a project and keeps its content'
  printf 'kept\n' > "$REPO/build/file"
  trash "$REPO/build/"
  assert_success
  [ ! -e "$REPO/build" ] || fail 'the folder is still in the project'
  run cat "$FAKE_HOME"/.scratchpad/build-*/file
  assert_success
  assert_output 'kept'
}

function test_agent_trash_73202_deletes_a_folder_in_a_temporary_directory() {
  _bats_test_init 73202 'agent-trash deletes a folder in a temporary directory'
  local made
  made="$(mktemp -d /tmp/agent-trash-test.XXXXXX)"
  mkdir "$made/full"
  ln -s "$FAKE_HOME/Dropbox" "$made/full/link"
  trash "$made"
  assert_success
  [ ! -e "$made" ] || fail 'the folder is still there'
  [ -d "$FAKE_HOME/Dropbox/photos" ] || fail 'deletion followed a symlink'
  run ls -A "$FAKE_HOME/.scratchpad"
  assert_success
  assert_output ''
}

function test_agent_trash_73203_refuses_home_folders() {
  _bats_test_init 73203 'agent-trash refuses home, its folders, and a whole project'
  local target
  for target in "$FAKE_HOME" "$FAKE_HOME/Dropbox" "$FAKE_HOME/Dropbox/photos" "$FAKE_HOME/Library/App" \
    "$FAKE_HOME/Projects" "$FAKE_HOME/Documents" "$FAKE_HOME/Documents/notes" "$REPO" "$REPO/../../Dropbox" "$REPO/build/../../../Library/App"; do
    assert_refused "$target"
  done
}

function test_agent_trash_73204_refuses_system_folders() {
  _bats_test_init 73204 'agent-trash refuses system folders and temporary roots'
  local target
  for target in / /usr /usr/bin /etc /tmp /var /usr/share ''; do
    assert_refused "$target"
  done
}

function test_agent_trash_73205_refuses_git_data_and_nested_checkouts() {
  _bats_test_init 73205 'agent-trash refuses Git data and a nested checkout'
  assert_refused "$REPO/.git"
  assert_refused "$REPO/.GIT"
  assert_refused "$REPO/.git/refs"
  assert_refused "$REPO/nested"
}

function test_agent_trash_73206_one_refused_path_moves_nothing() {
  _bats_test_init 73206 'agent-trash moves nothing when one of several paths is refused'
  assert_refused "$REPO/build" "$FAKE_HOME/Dropbox"
  [ -d "$REPO/build" ] || fail 'the permitted path was moved'
}

function test_agent_trash_73207_a_symlink_never_reaches_its_destination() {
  _bats_test_init 73207 'agent-trash moves a symlink itself and refuses a path through it'
  ln -s "$FAKE_HOME/Dropbox" "$REPO/link"
  assert_refused "$REPO/link/photos"
  trash "$REPO/link/"
  assert_success
  [ ! -L "$REPO/link" ] || fail 'the symlink is still in the project'
  [ -d "$FAKE_HOME/Dropbox/photos" ] || fail 'the destination was moved'
}

function test_agent_trash_73208_an_absent_path_is_not_an_error() {
  _bats_test_init 73208 'agent-trash accepts an absent path, like rm -rf'
  trash "$REPO/missing" "$REPO/missing/deeper"
  assert_success
}

function test_agent_trash_73210_runs_no_code_from_the_working_directory() {
  _bats_test_init 73210 'agent-trash takes a relative path and runs no code from the working directory'
  printf 'preload = ["./planted.ts"]\n' > "$REPO/bunfig.toml"
  printf 'await Bun.write("%s", "ran");\n' "$FAKE_HOME/planted-ran" > "$REPO/planted.ts"
  cd "$REPO" || return 1
  trash build
  assert_success
  [ ! -e "$REPO/build" ] || fail 'the folder is still in the project'
  [ ! -e "$FAKE_HOME/planted-ran" ] || fail 'the preload ran'
}

function test_agent_trash_73209_moves_the_content_of_a_documents_folder() {
  _bats_test_init 73209 'agent-trash moves the content of a Documents folder'
  trash "$FAKE_HOME/Documents/notes/old"
  assert_success
  [ ! -e "$FAKE_HOME/Documents/notes/old" ] || fail 'the folder is still in Documents'
  run ls -d "$FAKE_HOME"/.scratchpad/old-*
  assert_success
}
