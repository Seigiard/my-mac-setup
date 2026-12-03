#!/usr/bin/env bash
# post-apply: 27 host-safe
source "$(dirname "${BASH_SOURCE[0]}")/test-dsl.bash"
_bats_file_init "${BASH_SOURCE[0]}"

load 'helpers/common'

setup() {
  mkdir -p "$BATS_TEST_TMPDIR/home" "$BATS_TEST_TMPDIR/bin"
  printf 'export PATH="$HOME/../bin:$PATH"\n' > "$BATS_TEST_TMPDIR/home/.zshenv"
  cat > "$BATS_TEST_TMPDIR/bin/opencode" <<'SH'
#!/bin/sh
printf 'program=opencode\nconfig=%s\n' "$OPENCODE_CONFIG_CONTENT"
printf 'arg=%s\n' "$@"
SH
  cat > "$BATS_TEST_TMPDIR/bin/claude" <<'SH'
#!/bin/sh
printf 'program=claude\n'
printf 'arg=%s\n' "$@"
SH
  chmod +x "$BATS_TEST_TMPDIR/bin/opencode" "$BATS_TEST_TMPDIR/bin/claude"
}

assert_template_command() {
  local template="$1" expected="$2" command
  command="$(sed -n 's/^command: //p' "$SOURCE_ROOT/private_dot_config/herdr-core/templates/$template.md")"
  run env -i HOME="$BATS_TEST_TMPDIR/home" PATH=/usr/bin:/bin sh -c "$command"
  assert_success
  assert_output "$expected"
}

test_implementer_low_loads_zshenv_and_preserves_command() {
  _bats_test_init 73101 'implementer low loads zshenv and preserves command'
  # #given
  local expected='program=opencode
config={"model":"openai/gpt-6-luna","default_agent":"build","permission":{"question":"deny","edit":"allow","shell":"allow"},"agent":{"build":{"model":"openai/gpt-6-luna","permission":{"question":"deny","edit":"allow","shell":"allow"},"variant":"high"}}}
arg=--standalone'
  # #when
  # #then
  assert_template_command implementer-low "$expected"
}

test_implementer_low_plus_loads_zshenv_and_preserves_command() {
  _bats_test_init 73102 'implementer low plus loads zshenv and preserves command'
  # #given
  local expected='program=opencode
config={"model":"openai/gpt-6-luna","default_agent":"build","permission":{"question":"deny","edit":"allow","shell":"allow"},"agent":{"build":{"model":"openai/gpt-6-luna","permission":{"question":"deny","edit":"allow","shell":"allow"},"variant":"xhigh"}}}
arg=--standalone'
  # #when
  # #then
  assert_template_command implementer-low-plus "$expected"
}

test_implementer_medium_loads_zshenv_and_preserves_command() {
  _bats_test_init 73103 'implementer medium loads zshenv and preserves command'
  # #given
  local expected='program=opencode
config={"model":"openai/gpt-6.1-terra","default_agent":"build","permission":{"question":"deny","edit":"allow","shell":"allow"},"agent":{"build":{"model":"openai/gpt-6.1-terra","permission":{"question":"deny","edit":"allow","shell":"allow"},"variant":"high"}}}
arg=--standalone'
  # #when
  # #then
  assert_template_command implementer-medium "$expected"
}

test_implementer_high_loads_zshenv_and_preserves_command() {
  _bats_test_init 73104 'implementer high loads zshenv and preserves command'
  # #given
  local expected='program=opencode
config={"model":"openai/gpt-6.2-sol","default_agent":"build","permission":{"question":"deny","edit":"allow","shell":"allow"},"agent":{"build":{"model":"openai/gpt-6.2-sol","permission":{"question":"deny","edit":"allow","shell":"allow"},"variant":"medium"}}}
arg=--standalone'
  # #when
  # #then
  assert_template_command implementer-high "$expected"
}

test_implementer_high_plus_loads_zshenv_and_preserves_command() {
  _bats_test_init 73105 'implementer high plus loads zshenv and preserves command'
  # #given
  local expected='program=opencode
config={"model":"openai/gpt-6.2-sol","default_agent":"build","permission":{"question":"deny","edit":"allow","shell":"allow"},"agent":{"build":{"model":"openai/gpt-6.2-sol","permission":{"question":"deny","edit":"allow","shell":"allow"},"variant":"high"}}}
arg=--standalone'
  # #when
  # #then
  assert_template_command implementer-high-plus "$expected"
}

test_reviewer_loads_zshenv_and_preserves_command() {
  _bats_test_init 73106 'reviewer loads zshenv and preserves command'
  # #given
  local expected='program=claude
arg=--model
arg=opus
arg=--effort
arg=medium
arg=--disallowed-tools
arg=Edit
arg=Write
arg=NotebookEdit
arg=AskUserQuestion'
  # #when
  # #then
  assert_template_command reviewer "$expected"
}
