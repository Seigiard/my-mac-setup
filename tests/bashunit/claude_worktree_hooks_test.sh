#!/usr/bin/env bash
# post-apply: 23 host-safe
# Claude Code calls these scripts before it enters a nested worktree. The suite
# exercises that command boundary against Git's worktree and ref state.
source "$(dirname "${BASH_SOURCE[0]}")/test-dsl.bash"
_bats_file_init "${BASH_SOURCE[0]}"

load 'helpers/common'

setup() {
  CREATE_HOOK="$SOURCE_ROOT/private_dot_claude/hooks/executable_claude-worktree-create.sh"
  REMOVE_HOOK="$SOURCE_ROOT/private_dot_claude/hooks/executable_claude-worktree-remove.sh"
  GIT_HOME="$BATS_TEST_TMPDIR/git-home"
  MAIN="$BATS_TEST_TMPDIR/project"
  ORIGIN="$BATS_TEST_TMPDIR/origin.git"
  SETUP_CLI="$GIT_HOME/.local/bin/worktree-setup"
  FAKE_BIN="$BATS_TEST_TMPDIR/bin"
  SETUP_CONFIG="$BATS_TEST_TMPDIR/setup-config"
  SETUP_ARGS="$BATS_TEST_TMPDIR/setup-args"
  SETUP_CALLS="$BATS_TEST_TMPDIR/setup-calls"
  HERDR_CALLS="$BATS_TEST_TMPDIR/herdr-calls"
  mkdir -p "$GIT_HOME/.local/bin" "$FAKE_BIN"
  : > "$SETUP_CALLS"
  : > "$HERDR_CALLS"
  install_recording_setup
  create_git_fixture
}

fgit() {
  env HOME="$GIT_HOME" GIT_CONFIG_NOSYSTEM=1 git "$@"
}

registered_worktree_paths() {
  fgit -C "$1" worktree list --porcelain |
    awk '/^worktree / { print substr($0, 10) }'
}

create_git_fixture() {
  fgit init -q "$MAIN"
  fgit -C "$MAIN" config user.name 'Claude Worktree Test'
  fgit -C "$MAIN" config user.email 'claude-worktree@example.invalid'
  fgit -C "$MAIN" config commit.gpgsign false
  fgit -C "$MAIN" checkout -q -b main
  printf 'base\n' > "$MAIN/base.txt"
  fgit -C "$MAIN" add base.txt
  fgit -C "$MAIN" commit -q -m 'base commit'
  fgit init -q --bare "$ORIGIN"
  fgit -C "$MAIN" remote add origin "$ORIGIN"
  fgit -C "$MAIN" push -q -u origin main
  fgit --git-dir="$ORIGIN" symbolic-ref HEAD refs/heads/main
  fgit -C "$MAIN" remote set-head origin -a
  # Keep local HEAD ahead so the origin/HEAD choice differs from the fallback.
  printf 'local only\n' > "$MAIN/local-only.txt"
  fgit -C "$MAIN" add local-only.txt
  fgit -C "$MAIN" commit -q -m 'local-only commit'
  mkdir -p "$MAIN/nested/cwd"
}

install_recording_setup() {
  ln -s /usr/bin/true "$FAKE_BIN/bun"
  cat > "$SETUP_CLI" <<'SH'
#!/usr/bin/env bash
printf '%s\n' "${WORKTREE_SETUP_CONFIG_DIR-unset}" > "$WORKTREE_HOOK_TEST_CONFIG"
printf '%s\n' "$#" "$@" > "$WORKTREE_HOOK_TEST_ARGS"
printf 'called\n' >> "$WORKTREE_HOOK_TEST_CALLS"
printf 'setup output\n'
exit "${WORKTREE_HOOK_TEST_STATUS:-0}"
SH
  chmod +x "$SETUP_CLI"
}

install_recording_herdr() {
  cat > "$FAKE_BIN/herdr" <<'SH'
#!/usr/bin/env bash
printf '%s\n' "$*" >> "$WORKTREE_HOOK_TEST_HERDR_CALLS"
SH
  chmod +x "$FAKE_BIN/herdr"
}

install_fake_jq() {
  cat > "$FAKE_BIN/jq" <<'SH'
#!/usr/bin/env bash
printf '%s\n' '{}'
SH
  chmod +x "$FAKE_BIN/jq"
}

write_create_input() {
  local name="$1" cwd="$2"
  CREATE_INPUT="$BATS_TEST_TMPDIR/create-input.json"
  printf '{"name":"%s","cwd":"%s"}\n' "$name" "$cwd" > "$CREATE_INPUT"
}

run_create() {
  local name="$1" cwd="$2"
  write_create_input "$name" "$cwd"
  run --separate-stderr env \
    HOME="$GIT_HOME" \
    WORKTREE_HOOK_TEST_CONFIG="$SETUP_CONFIG" \
    WORKTREE_HOOK_TEST_ARGS="$SETUP_ARGS" \
    WORKTREE_HOOK_TEST_CALLS="$SETUP_CALLS" \
    WORKTREE_HOOK_TEST_HERDR_CALLS="$HERDR_CALLS" \
    WORKTREE_HOOK_TEST_STATUS="${WORKTREE_HOOK_TEST_STATUS:-0}" \
    PATH="$FAKE_BIN:/usr/bin:/bin" \
    bash -c 'bash "$1" < "$2"' _ "$CREATE_HOOK" "$CREATE_INPUT"
}

run_remove() {
  local path="$1"
  REMOVE_INPUT="$BATS_TEST_TMPDIR/remove-input.json"
  printf '{"worktree_path":"%s"}\n' "$path" > "$REMOVE_INPUT"
  run --separate-stderr bash -c 'bash "$1" < "$2"' _ "$REMOVE_HOOK" "$REMOVE_INPUT"
}

assert_record_equals() {
  local path="$1" expected="$2"
  run cat "$path"
  assert_success
  assert_output "$expected"
}

assert_setup_did_not_run() {
  assert_record_equals "$SETUP_CALLS" ''
}

function test_claude_worktree_hooks_001_create_uses_origin_head_and_keeps_stdout_to_the_path() {
  _bats_test_init 54001 'create hook creates the named linked worktree from origin HEAD'
  local name='bright-otter' expected_path="$MAIN/.claude/worktrees/bright-otter" base
  base="$(fgit -C "$MAIN" rev-parse origin/HEAD)"

  # #given
  # The fixture has a bare origin whose symbolic HEAD points at main.
  # #when
  run_create "$name" "$MAIN/nested/cwd"
  # #then
  assert_success
  assert_output "$expected_path"
  assert_dir_exists "$expected_path"
  run fgit -C "$expected_path" rev-parse HEAD
  assert_success
  assert_output "$base"
  run fgit -C "$expected_path" branch --show-current
  assert_success
  assert_output 'worktree-bright-otter'
}

function test_claude_worktree_hooks_002_create_reentry_returns_the_registered_path_without_setup() {
  _bats_test_init 54002 'create hook does not recreate or set up a registered worktree'
  local name='quiet-lynx' expected_path="$MAIN/.claude/worktrees/quiet-lynx"

  # #given
  run_create "$name" "$MAIN/nested/cwd"
  assert_success
  assert_record_equals "$SETUP_CALLS" 'called'
  # #when
  run_create "$name" "$MAIN/nested/cwd"
  # #then
  assert_success
  assert_output "$expected_path"
  assert_record_equals "$SETUP_CALLS" 'called'
}

function test_claude_worktree_hooks_003_create_falls_back_to_head_without_origin_head() {
  _bats_test_init 54003 'create hook uses HEAD when origin HEAD cannot resolve'
  local expected_path="$MAIN/.claude/worktrees/head-fallback" base
  base="$(fgit -C "$MAIN" rev-parse HEAD)"
  fgit -C "$MAIN" remote remove origin

  # #given
  # The checkout has no origin/HEAD but has a valid local HEAD.
  # #when
  run_create 'head-fallback' "$MAIN/nested/cwd"
  # #then
  assert_success
  assert_output "$expected_path"
  run fgit -C "$expected_path" rev-parse HEAD
  assert_success
  assert_output "$base"
}

function test_claude_worktree_hooks_004_create_fails_without_a_worktree_and_prints_no_path() {
  _bats_test_init 54004 'create hook rejects a branch already checked out elsewhere'
  local occupied="$BATS_TEST_TMPDIR/occupied"
  local ready_path="$MAIN/.claude/worktrees/ready-before-conflict"
  run_create 'ready-before-conflict' "$MAIN/nested/cwd"
  assert_success
  assert_output "$ready_path"
  fgit -C "$MAIN" worktree add -q -b worktree-occupied "$occupied" origin/HEAD

  # #given
  # A successful control proves the hook reached creation before Git rejects the occupied branch.
  # #when
  run_create 'occupied' "$MAIN/nested/cwd"
  # #then
  assert_failure
  assert_output ''
}

function test_claude_worktree_hooks_005_create_rejects_a_cwd_outside_git() {
  _bats_test_init 54005 'create hook rejects a cwd outside a Git checkout'
  local outside="$BATS_TEST_TMPDIR/not-a-repository"
  local ready_path="$MAIN/.claude/worktrees/ready-before-non-git"
  mkdir -p "$outside"
  run_create 'ready-before-non-git' "$MAIN/nested/cwd"
  assert_success
  assert_output "$ready_path"

  # #given
  # A successful control proves the JSON reaches the hook before cwd has no Git root.
  # #when
  run_create 'no-repository' "$outside"
  # #then
  assert_failure
  assert_output ''
}

function test_claude_worktree_hooks_006_create_passes_the_worktree_path_and_redirects_setup_stdout() {
  _bats_test_init 54006 'create hook passes the whole checkout path to the standalone command'
  # #given
  mv "$MAIN" "$MAIN with spaces"
  MAIN="$MAIN with spaces"
  local expected_path="$MAIN/.claude/worktrees/path-check"

  # #when
  run_create 'path-check' "$MAIN/nested/cwd"
  # #then
  assert_success
  assert_output "$expected_path"
  assert_stderr 'setup output'
  assert_record_equals "$SETUP_ARGS" "1"$'\n'"$expected_path"
}

function test_claude_worktree_hooks_007_create_keeps_the_base_tip_when_the_project_enables_fresh_base() {
  _bats_test_init 54007 'create hook omits the branch to prevent a fresh-base reset'
  local expected_path="$MAIN/.claude/worktrees/fresh-base" base
  # #given
  base="$(fgit -C "$MAIN" rev-parse origin/HEAD)"
  # #when
  run_create 'fresh-base' "$MAIN/nested/cwd"
  # #then
  assert_success
  assert_record_equals "$SETUP_ARGS" "1"$'\n'"$expected_path"
  run fgit -C "$expected_path" rev-parse HEAD
  assert_success
  assert_output "$base"
}

function test_claude_worktree_hooks_008_create_keeps_creation_success_when_setup_is_missing() {
  _bats_test_init 54008 'create hook keeps the checkout when the setup link is broken'
  local expected_path="$MAIN/.claude/worktrees/missing-cli"

  # #given
  ln -sf "$GIT_HOME/missing/setup.ts" "$SETUP_CLI"
  # #when
  run_create 'missing-cli' "$MAIN/nested/cwd"
  # #then
  assert_success
  assert_output "$expected_path"
  assert_stderr 'claude worktree create: setup skipped (worktree-setup not found)'
}

function test_claude_worktree_hooks_009_create_keeps_creation_success_when_bun_is_missing() {
  _bats_test_init 54009 'create hook leaves a missing bun outside the creation result'
  local expected_path="$MAIN/.claude/worktrees/missing-bun"

  # #given
  rm "$FAKE_BIN/bun"
  # #when
  run_create 'missing-bun' "$MAIN/nested/cwd"
  # #then
  assert_success
  assert_output "$expected_path"
  assert_stderr 'claude worktree create: setup skipped (bun not found)'
}

function test_claude_worktree_hooks_010_create_keeps_creation_success_when_setup_fails() {
  _bats_test_init 54010 'create hook leaves a setup exit outside the creation result'
  local expected_path="$MAIN/.claude/worktrees/failing-setup"

  # #given
  # Setup exits with a nonzero status after Git creates the checkout.
  # #when
  WORKTREE_HOOK_TEST_STATUS=42 run_create 'failing-setup' "$MAIN/nested/cwd"
  # #then
  assert_success
  assert_output "$expected_path"
  assert_stderr $'setup output\nclaude worktree create: setup failed (creation retained)'
}

function test_claude_worktree_hooks_011_remove_deletes_a_merged_branch_with_its_worktree() {
  _bats_test_init 54011 'remove hook deletes a worktree branch contained by main'
  local path="$MAIN/.claude/worktrees/merged"
  fgit -C "$MAIN" worktree add -q -b worktree-merged "$path" origin/HEAD

  # #given
  # worktree-merged points at main, so another local branch contains its tip.
  # #when
  run_remove "$path"
  # #then
  assert_success
  assert_dir_not_exists "$path"
  run fgit -C "$MAIN" branch --list --format='%(refname:short)'
  assert_success
  assert_output 'main'
}

function test_claude_worktree_hooks_012_remove_keeps_an_unmerged_branch_after_removing_its_worktree() {
  _bats_test_init 54012 'remove hook preserves a worktree branch not contained elsewhere'
  local path="$MAIN/.claude/worktrees/unmerged"
  fgit -C "$MAIN" worktree add -q -b worktree-unmerged "$path" origin/HEAD
  printf 'unmerged\n' > "$path/unmerged.txt"
  fgit -C "$path" add unmerged.txt
  fgit -C "$path" commit -q -m 'unmerged work'

  # #given
  # No local or remote-tracking ref contains the worktree branch tip.
  # #when
  run_remove "$path"
  # #then
  assert_success
  assert_dir_not_exists "$path"
  assert_stderr --partial 'worktree-unmerged'
  run fgit -C "$MAIN" branch --list --format='%(refname:short)'
  assert_success
  assert_output $'main\nworktree-unmerged'
}

function test_claude_worktree_hooks_013_remove_ignores_a_missing_path_and_rejects_a_plain_directory() {
  _bats_test_init 54013 'remove hook does not delete a non-worktree directory'
  local missing="$BATS_TEST_TMPDIR/missing"
  local plain="$BATS_TEST_TMPDIR/plain-directory"
  mkdir -p "$plain"
  printf 'keep\n' > "$plain/keep.txt"

  # #given
  # Claude may ask removal after a directory has gone, but a plain directory is not its worktree.
  # #when
  run_remove "$missing"
  # #then
  assert_success
  run_remove "$plain"
  assert_failure
  assert_dir_exists "$plain"
  assert_file_exists "$plain/keep.txt"
}

function test_claude_worktree_hooks_015_create_skips_setup_without_calling_herdr_when_the_cli_is_missing() {
  _bats_test_init 54015 'create hook skips setup without calling herdr when the CLI is missing'
  local expected_path="$MAIN/.claude/worktrees/no-cli"

  # #given
  rm "$SETUP_CLI"
  install_recording_herdr
  install_fake_jq
  # #when
  run_create 'no-cli' "$MAIN/nested/cwd"
  # #then
  assert_success
  assert_output "$expected_path"
  assert_stderr 'claude worktree create: setup skipped (worktree-setup not found)'
  assert_record_equals "$HERDR_CALLS" ''
  assert_setup_did_not_run
}

function test_claude_worktree_hooks_028_create_preserves_the_shared_policy_override() {
  _bats_test_init 54028 'create hook preserves the shared configuration override'
  # #given
  local config_dir="$GIT_HOME/custom policy"
  mkdir -p "$config_dir"

  # #when
  WORKTREE_SETUP_CONFIG_DIR="$config_dir" run_create 'custom-policy' "$MAIN/nested/cwd"
  # #then
  assert_success
  assert_output "$MAIN/.claude/worktrees/custom-policy"
  assert_record_equals "$SETUP_CONFIG" "$config_dir"
}

function test_claude_worktree_hooks_029_create_leaves_default_policy_selection_to_the_cli() {
  _bats_test_init 54029 'create hook leaves the default configuration to the CLI despite a legacy policy'
  # #given
  unset WORKTREE_SETUP_CONFIG_DIR
  local old_config_dir="$GIT_HOME/.config/herdr-worktree-setup"
  mkdir -p "$old_config_dir"
  printf '[repositories]\n' > "$old_config_dir/config.toml"

  # #when
  run_create 'old-policy' "$MAIN/nested/cwd"
  # #then
  assert_success
  assert_output "$MAIN/.claude/worktrees/old-policy"
  assert_record_equals "$SETUP_CONFIG" 'unset'
}

function test_claude_worktree_hooks_019_remove_refuses_a_worktree_that_contains_another_registered_worktree() {
  _bats_test_init 54019 'remove hook leaves nested registered worktrees untouched'
  local path="$MAIN/.claude/worktrees/parent"
  local nested="$path/.claude/worktrees/child"
  fgit -C "$MAIN" worktree add -q -b worktree-parent "$path" origin/HEAD
  mkdir -p "$(dirname "$nested")"
  fgit -C "$MAIN" worktree add -q -b worktree-child "$nested" origin/HEAD

  # #given
  # Git's registry has a child linked worktree below the requested parent path.
  # #when
  run_remove "$path"
  # #then
  assert_failure
  assert_stderr 'claude worktree remove: refusing to remove a path that contains another registered worktree'
  assert_dir_exists "$path"
  assert_dir_exists "$nested"
  run fgit -C "$MAIN" branch --list --format='%(refname:short)'
  assert_success
  assert_output $'main\nworktree-child\nworktree-parent'
}

function test_claude_worktree_hooks_020_create_reuses_an_existing_unchecked_out_worktree_branch() {
  _bats_test_init 54020 'create hook attaches an unoccupied worktree branch without resetting it'
  local expected_path="$MAIN/.claude/worktrees/reuse-branch"
  local edit_path="$BATS_TEST_TMPDIR/reuse-branch-edit" branch_tip
  fgit -C "$MAIN" branch worktree-reuse-branch origin/HEAD
  fgit -C "$MAIN" worktree add -q "$edit_path" worktree-reuse-branch
  printf 'branch work\n' > "$edit_path/branch-work.txt"
  fgit -C "$edit_path" add branch-work.txt
  fgit -C "$edit_path" commit -q -m 'branch work'
  branch_tip="$(fgit -C "$edit_path" rev-parse HEAD)"
  fgit -C "$MAIN" worktree remove --force "$edit_path"

  # #given
  # The target branch has an unmerged commit but Git reports no linked worktree
  # for it.
  # #when
  run_create 'reuse-branch' "$MAIN/nested/cwd"
  # #then
  assert_success
  assert_output "$expected_path"
  assert_record_equals "$SETUP_CALLS" 'called'
  run fgit -C "$expected_path" branch --show-current
  assert_success
  assert_output 'worktree-reuse-branch'
  run fgit -C "$expected_path" rev-parse HEAD
  assert_success
  assert_output "$branch_tip"
}

function test_claude_worktree_hooks_021_create_rejects_a_json_escaped_name_before_creating_a_worktree() {
  _bats_test_init 54021 'create hook rejects a JSON-escaped worktree name'
  local expected_path="$MAIN/.claude/worktrees/escaped-name"
  CREATE_INPUT="$BATS_TEST_TMPDIR/create-escaped-name.json"
  printf '%s\n' '{"name":"escaped\\u002dname","cwd":"'"$MAIN/nested/cwd"'"}' > "$CREATE_INPUT"

  # #given
  # The hook receives a JSON escape rather than a literal worktree name.
  # #when
  run --separate-stderr bash -c 'bash "$1" < "$2"' _ "$CREATE_HOOK" "$CREATE_INPUT"
  # #then
  assert_failure
  assert_output ''
  assert_stderr 'claude worktree create: input contains a JSON escape'
  assert_dir_not_exists "$expected_path"
}

function test_claude_worktree_hooks_022_create_rejects_a_json_escaped_cwd_before_creating_a_worktree() {
  _bats_test_init 54022 'create hook rejects a JSON-escaped cwd'
  local expected_path="$MAIN/.claude/worktrees/escaped-cwd"
  CREATE_INPUT="$BATS_TEST_TMPDIR/create-escaped-cwd.json"
  printf '%s\n' '{"name":"escaped-cwd","cwd":"'"$MAIN/nested/cwd"'\\u002fchild"}' > "$CREATE_INPUT"

  # #given
  # The cwd has a JSON escape which must not become a literal filesystem path.
  # #when
  run --separate-stderr bash -c 'bash "$1" < "$2"' _ "$CREATE_HOOK" "$CREATE_INPUT"
  # #then
  assert_failure
  assert_output ''
  assert_stderr 'claude worktree create: input contains a JSON escape'
  assert_dir_not_exists "$expected_path"
}

function test_claude_worktree_hooks_023_remove_rejects_a_json_escaped_worktree_path_without_removal() {
  _bats_test_init 54023 'remove hook rejects a JSON-escaped worktree path'
  local path="$MAIN/.claude/worktrees/escaped-remove"
  fgit -C "$MAIN" worktree add -q -b worktree-escaped-remove "$path" origin/HEAD
  REMOVE_INPUT="$BATS_TEST_TMPDIR/remove-escaped-path.json"
  printf '%s\n' '{"worktree_path":"'"$path"'\\u002fchild"}' > "$REMOVE_INPUT"

  # #given
  # The encoded child suffix must not make the hook act on an undecoded path.
  # #when
  run --separate-stderr bash -c 'bash "$1" < "$2"' _ "$REMOVE_HOOK" "$REMOVE_INPUT"
  # #then
  assert_failure
  assert_output ''
  assert_stderr 'claude worktree remove: input contains a JSON escape'
  assert_dir_exists "$path"
  run fgit -C "$MAIN" branch --show-current
  assert_success
  assert_output 'main'
}

function test_claude_worktree_hooks_024_remove_keeps_an_unmerged_branch_when_a_tag_has_its_short_name() {
  _bats_test_init 54024 'remove hook checks containment against the worktree branch ref'
  local path="$MAIN/.claude/worktrees/tag-collision" remove_stderr
  fgit -C "$MAIN" worktree add -q -b worktree-tag-collision "$path" origin/HEAD
  printf 'unmerged\n' > "$path/unmerged.txt"
  fgit -C "$path" add unmerged.txt
  fgit -C "$path" commit -q -m 'unmerged work'
  fgit -C "$MAIN" tag worktree-tag-collision origin/HEAD

  # #given
  # A tag with the branch's short name points at main, while the branch has an
  # unmerged commit.
  # #when
  run_remove "$path"
  remove_stderr="$stderr"
  # #then
  assert_success
  assert_dir_not_exists "$path"
  run fgit -C "$MAIN" for-each-ref --format='%(refname)' refs/heads
  assert_success
  assert_output $'refs/heads/main\nrefs/heads/worktree-tag-collision'
  assert_equal "$remove_stderr" 'claude worktree remove: kept branch worktree-tag-collision (tip is not contained)'
}

function test_claude_worktree_hooks_025_create_prunes_a_registered_path_that_no_longer_exists() {
  _bats_test_init 54025 'create hook recreates a prunable registered worktree'
  local name='prunable' expected_path="$MAIN/.claude/worktrees/prunable"
  fgit -C "$MAIN" worktree add -q -b worktree-prunable "$expected_path" origin/HEAD
  rm -rf "$expected_path"

  # #given
  # Git still registers the removed worktree path, but its directory is gone.
  # #when
  run_create "$name" "$MAIN/nested/cwd"
  # #then
  assert_success
  assert_output "$expected_path"
  assert_dir_exists "$expected_path"
  assert_record_equals "$SETUP_CALLS" 'called'
  run fgit -C "$expected_path" branch --show-current
  assert_success
  assert_output 'worktree-prunable'
}

function test_claude_worktree_hooks_026_create_recovers_only_its_own_prunable_registration() {
  _bats_test_init 54026 'create hook retains unrelated prunable worktree registrations'
  local name='recover-one' expected_path="$MAIN/.claude/worktrees/recover-one"
  local unrelated_path="$BATS_TEST_TMPDIR/unavailable-worktree"
  local main_real expected_registered_path unrelated_registered_path expected_registrations
  main_real="$(cd "$MAIN" && pwd -P)"
  expected_registered_path="$main_real/.claude/worktrees/recover-one"
  unrelated_registered_path="$(cd "$(dirname "$unrelated_path")" && pwd -P)/$(basename "$unrelated_path")"
  expected_registrations="$main_real"$'\n'"$expected_registered_path"$'\n'"$unrelated_registered_path"
  fgit -C "$MAIN" worktree add -q -b worktree-recover-one "$expected_path" origin/HEAD
  fgit -C "$MAIN" worktree add -q -b worktree-unavailable "$unrelated_path" origin/HEAD
  rm -rf "$expected_path" "$unrelated_path"

  # #given
  # Both missing directories remain Git worktree registrations before the hook
  # receives a request to recover only recover-one.
  run registered_worktree_paths "$MAIN"
  assert_success
  assert_output "$expected_registrations"
  # #when
  run_create "$name" "$MAIN/nested/cwd"
  # #then
  assert_success
  assert_output "$expected_path"
  run registered_worktree_paths "$MAIN"
  assert_success
  assert_output "$expected_registrations"
}
