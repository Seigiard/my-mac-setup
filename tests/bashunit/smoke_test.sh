#!/usr/bin/env bash
# post-apply: 10 host-safe
# smoke post-apply suite — bashunit source. Vocabulary (run, assert_*,
# skip, BATS_* contract) comes from tests/bashunit/test-dsl.bash.
# Migrated from smoke.bats; parity evidence: docs/benchmarks/bashunit-full-suite-experiment.md.
source "$(dirname "${BASH_SOURCE[0]}")/test-dsl.bash"
_bats_file_init "${BASH_SOURCE[0]}"


load 'helpers/common'

# ===========================================
# python3 -- the declared interpreter
# ===========================================

# This file loses no skip guard, but it holds eight of the nine bare `run
# python3` call sites, so a contributor running it alone still needs the cause
# named rather than inferred from the failures.
function test_smoke_001_python3_is_present_and_at_least_3_9_the_floor_re() {
  _bats_test_init 1 'python3 is present and at least 3.9, the floor README.md declares'
  run assert_python3_available
  assert_success
}

function test_smoke_003_post_apply_suite_wrapper_rejects_an_unknown_mode() {
  _bats_test_init 3 'post-apply suite wrapper rejects an unknown mode with usage'
  local repository_root
  repository_root="$(cd "$BATS_TEST_DIRNAME/.." && pwd)"
  [[ -x "$repository_root/tests/run-post-apply.sh" ]] || skip "repository checkout is not mounted"

  run "$repository_root/tests/run-post-apply.sh" unknown
  assert_failure 2
  # The whole block, not a leading substring: the wrapper's own usage is short
  # and deterministic, and a partial match hides a stray error printed before
  # or after it.
  assert_output - <<'USAGE'
usage: tests/run-post-apply.sh full|host-safe

full      Run the complete post-apply suite against a disposable home.
host-safe Run only the files that do not execute real chezmoi apply commands.
USAGE
}

# ===========================================
# Chezmoi-managed files exist
# ===========================================

# One manifest replaces the per-file existence tests. A file that falls out of
# management (a .chezmoiignore edit, a lost dot_ prefix) keeps `chezmoi verify`
# green — verify only checks what is still managed — so deployment (test 004)
# and management membership (test 1071) are both asserted against this curated
# list. The helper assigns the caller's `paths` via bash dynamic scoping.
_smoke_critical_paths() {
  paths=(
    .zshrc
    .aliases
    .gitconfig
    .gitignore
    .editorconfig
    .config/starship.toml
    .config/yazi
    .claude
    .claude/CLAUDE.md
    .pi/agent/extensions/agents-local.ts
    .pi/agent/extensions/agent-hooks.ts
    .claude/hooks/agent-hooks-dispatch.sh
    .local/lib/agent-hooks/index.ts
    .local/lib/agent-hooks/claude.ts
    .local/lib/agent-hooks/registry.ts
    .local/lib/agent-hooks/selfcheck.ts
    .local/lib/agent-hooks/policies/index.ts
    .local/lib/agent-hooks/local-instructions.ts
    .config/opencode/plugins/agent-hooks.ts
    .config/opencode/plugins/agents-local.ts
    .local/lib/herdr-worktree-setup/setup.ts
    .config/herdr-worktree-setup/config.toml
  )
  if is_macos; then
    paths+=(
      .hammerspoon
      .config/ghostty
      .config/kitty/kitty.conf
      .config/kitty/herdr.conf
      .config/karabiner
      "Library/Application Support/winc/config.json"
    )
  fi
}

function test_smoke_004_critical_managed_files_are_deployed() {
  _bats_test_init 4 'critical managed files are deployed'
  local paths
  _smoke_critical_paths

  local p missing=""
  for p in "${paths[@]}"; do
    [ -e "$HOME/$p" ] || missing="$missing $p"
  done
  [ -z "$missing" ] || fail "missing from \$HOME:$missing"
  # Reached only when nothing is missing; registers the counted assertion the
  # fail-with-message path above cannot, so bashunit does not flag this test
  # as assertion-free (risky).
  assert_equal "$missing" ""
}

function test_smoke_1071_critical_deployed_files_are_still_chezmoi_manag() {
  _bats_test_init 1071 'critical deployed files are still chezmoi-managed'
  skip_if_no_chezmoi
  local paths
  _smoke_critical_paths

  local p managed unmanaged=""
  run chezmoi_host_partial managed
  assert_success
  managed="$output"
  for p in "${paths[@]}"; do
    case $'\n'"$managed"$'\n' in
      *$'\n'"$p"$'\n'*) ;;
      *$'\n'"$p"/*) ;;
      *) unmanaged="$unmanaged $p" ;;
    esac
  done
  [ -z "$unmanaged" ] || fail "deployed but no longer chezmoi-managed:$unmanaged"
}

function test_smoke_005_gitignore_ignores_the_agent_trash_directory() {
  _bats_test_init 5 '.gitignore ignores the agent trash directory'
  local repo="$BATS_TEST_TMPDIR/gitignore-probe"
  mkdir -p "$repo/.scratchpad"
  run git -C "$repo" init --quiet
  assert_success
  run git -C "$repo" check-ignore --quiet .scratchpad/probe
  assert_success
}

# ===========================================
# Claude Code configuration
# ===========================================

function test_smoke_016_pi_settings_include_all_managed_packages() {
  _bats_test_init 16 'pi settings include all managed packages'
  local settings="$HOME/.pi/agent/settings.json"
  assert_file_exists "$settings"

  # Derive the expected set from the modifier itself (the chezmoi source of
  # truth) instead of a hardcoded copy, so this test cannot drift from it.
  local modifier="$SOURCE_ROOT/dot_pi/private_agent/modify_settings.json"
  [[ -f "$modifier" ]] || skip "repository checkout is not mounted"

  run bash "$modifier" <<< '{}'
  assert_success

  local expected
  expected="$(jq -c '.packages' <<< "$output")"

  # An empty selection would let the subset assertion below pass vacuously.
  run jq -e 'length > 0' <<< "$expected"
  assert_success

  # Subset by design, not exact equality. The transform itself belongs to
  # scripts_test.sh's `Pi settings modifier` pair -- test_scripts_250 ("Pi
  # settings modifier uses portable skills and the managed package set") and
  # test_scripts_251 ("Pi settings modifier is idempotent") -- which run the
  # modifier against fixtures and assert that the caller's package array is
  # replaced, that no git: spec survives, and that a second pass is a no-op.
  # Named rather than cited by line, because the earlier line citation here had
  # already rotted onto unrelated tests.
  #
  # This test owns delivery completeness -- that apply reached the live
  # settings.json -- and a real machine can legitimately carry an extra package
  # installed directly through Pi between applies, so it asserts containment
  # rather than equality.
  run jq -e --argjson expected "$expected" '
    ($expected - .packages) == []
  ' "$settings"
  assert_success
}

# Which palette each client names is a preference; pinning the names failed
# every intended theme edit. The contract is referential integrity: a settings
# value naming a file-backed theme must resolve to a deployed theme file, or
# the client falls back to a broken default. Two independent sides: the
# settings value and the deployed theme file tree.
#
# One test per client, because the three clients do not offer the same
# evidence. The two that can be adjudicated here assert it; the one that cannot
# says so in its name instead of hiding an unassertable arm behind a passing
# case branch.
function test_smoke_017_pi_theme_resolves_to_a_deployed_theme_file() {
  _bats_test_init 17 'pi theme setting resolves to a deployed theme file'
  run jq -re '.theme' "$HOME/.pi/agent/settings.json"
  assert_success
  assert_file_exists "$HOME/.pi/agent/themes/$output.json"
}

function test_smoke_0171_claude_theme_resolves_to_a_deployed_theme_file() {
  _bats_test_init 171 'claude theme setting resolves to a deployed theme file'
  # This repository ships its own Claude palette, so the setting must be
  # file-backed: Claude marks those with a custom: prefix. `select` drops a
  # bare builtin name, and jq -e then exits non-zero, so the unresolvable case
  # fails here rather than taking a second, assertion-free path.
  run jq -re '.theme | select(startswith("custom:")) | ltrimstr("custom:")' \
    "$HOME/.claude/settings.json"
  assert_success
  assert_file_exists "$HOME/.claude/themes/$output.json"
}

function test_smoke_0172_opencode_tui_names_a_theme_with_no_local_file_side() {
  _bats_test_init 172 'opencode tui.json names a theme, whose resolution is upstream-owned'
  # OpenCode builtin names carry no marker separating them from custom themes
  # and it deploys no theme files here, so the name has no local oracle and the
  # resolution side stays untested on purpose (~/.claude/shared/testing.md:
  # upstream-owned behavior). What this repository does own is that tui.json
  # parses and carries a non-empty theme string; a null or missing one drops
  # OpenCode onto its fallback palette.
  run jq -r 'if (.theme | type) == "string" and (.theme | length) > 0
             then "names a theme" else "theme is " + (.theme | tojson) end' \
    "$HOME/.config/opencode/tui.json"
  assert_success
  assert_output 'names a theme'
}

function test_smoke_019_clients_resolve_model_invocable_skills_from_agents() {
  _bats_test_init 19 'clients resolve model-invocable skills from canonical .agents trees'
  local source_skills="$SOURCE_ROOT/private_dot_agents/skills"
  local skill_dir skill
  local skill_count=0
  [[ -d "$source_skills" ]] || skip "repository checkout is not mounted"

  for skill_dir in "$source_skills"/*; do
    skill="$(basename "$skill_dir")"
    run readlink "$HOME/.claude/skills/$skill"
    assert_success
    assert_output "$HOME/.agents/skills/$skill"
    assert_file_exists "$HOME/.agents/skills/$skill/SKILL.md"
    assert_file_exists "$HOME/.claude/skills/$skill/SKILL.md"
    skill_count=$((skill_count + 1))
  done
  assert test "$skill_count" -gt 0
}

function test_smoke_020_opencode_keeps_skill_discovery_boundaries() {
  _bats_test_init 20 'OpenCode keeps skill discovery boundaries'
  run zsh -dfc 'unset OPENCODE_DISABLE_EXTERNAL_SKILLS OPENCODE_DISABLE_CLAUDE_CODE_SKILLS; source "$1"; zsh -dfc "$2"' _ "$HOME/.zshenv" '[[ -z "${OPENCODE_DISABLE_EXTERNAL_SKILLS:-}" && "$OPENCODE_DISABLE_CLAUDE_CODE_SKILLS" == 1 ]]'
  assert_success
}

# The one link no checkout test reaches: an agent's shell finds agent-rm behind
# rm, and an ordinary shell does not.
function test_smoke_1071_agent_shells_run_agent_rm_in_place_of_rm() {
  _bats_test_init 1071 'agent shells run agent-rm in place of rm'
  mkdir -p "$BATS_TEST_TMPDIR/project"
  local probe='whence -w rm; cd "$1" && : > file && rm file && [[ ! -e file ]]'
  run env -u CODEX_THREAD_ID -u CODEX_TOOL_CALL_ID AI_AGENT=test zsh -c "$probe" _ "$BATS_TEST_TMPDIR/project"
  assert_success
  assert_output 'rm: function'
  # Outside every removable place. An empty file of this test's own, because on
  # a machine that has not applied yet the real rm answers here.
  local kept
  kept="$(mktemp "$HOME/.mms-agent-rm-probe.XXXXXX")"
  run env -u CODEX_THREAD_ID -u CODEX_TOOL_CALL_ID AI_AGENT=test zsh -c 'rm -rf "$1"' _ "$kept"
  local survived=no
  [ -e "$kept" ] && survived=yes && command rm -f "$kept"
  assert_failure 1
  assert_equal "$survived" yes
  run env -u AI_AGENT -u CODEX_THREAD_ID -u CODEX_TOOL_CALL_ID zsh -c "$probe" _ "$BATS_TEST_TMPDIR/project"
  assert_success
  assert_output 'rm: command'
}

function test_smoke_021_explicit_only_workflow_keeps_manual_invocation_b() {
  _bats_test_init 21 'explicit-only workflow keeps manual invocation boundaries'
  local workflow claude_skill pi_skill opencode_command opencode_skill

  for workflow in better wait-what; do
    claude_skill="$HOME/.claude/skills/$workflow/SKILL.md"
    pi_skill="$HOME/.pi/agent/skills/$workflow"
    opencode_command="$HOME/.config/opencode/commands/$workflow.md"
    opencode_skill="$HOME/.config/opencode/skills/$workflow"

    assert_file_exists "$claude_skill"
    run awk '
      NR == 1 { if ($0 != "---") exit 1; frontmatter = 1; next }
      frontmatter && $0 == "---" { frontmatter = 0; closed = 1; next }
      frontmatter && /^disable-model-invocation:/ { keys++ }
      frontmatter && $0 == "disable-model-invocation: true" { valid++ }
      END { exit !(closed && keys == 1 && valid == 1) }
    ' "$claude_skill"
    assert_success

    run readlink "$pi_skill"
    assert_success
    assert_output "$HOME/.claude/skills/$workflow"
    assert_file_exists "$pi_skill/SKILL.md"

    assert_file_exists "$opencode_command"
    run awk '
      NR == 1 { if ($0 != "---") exit 1; frontmatter = 1; next }
      frontmatter && $0 == "---" { frontmatter = 0; closed = 1; next }
      frontmatter && /^description: ".+"$/ { description = 1 }
      closed && NF { body = 1 }
      END { exit !(closed && description && body) }
    ' "$opencode_command"
    assert_success

    if [[ -e "$opencode_skill" || -L "$opencode_skill" ]]; then
      fail "explicit-only workflow exposed as native OpenCode skill: $opencode_skill"
    fi
  done
}

# A hand-copied list of shared filenames here can only restate the pointers the
# deployed surface already writes; it drifts silently when a shared file is
# renamed and its entry here is forgotten. Cross-check both independent sides
# instead: every ~/.claude/shared/*.md pointer written in the deployed surface
# (CLAUDE.md, skills, agents, hooks, output-styles, and the herdr
# child-launch lib) must resolve to a real file, and conversely every deployed
# shared file except the directory's own README index must be reachable from
# at least one such pointer, or it is dead weight nothing loads. The scanned
# paths are chezmoi-managed content dirs only (see home/private_dot_claude/*)
# — runtime state like sessions or telemetry is deliberately excluded, since a
# pointer written only there was never part of the wiring this repo deploys.
function test_smoke_022_shared_references_form_a_closed_reference_set() {
  _bats_test_init 22 'shared references form a closed reference set with the deployed agent surface'
  local shared_dir="$HOME/.claude/shared"
  assert_dir_exists "$shared_dir"

  local pointers
  pointers="$(grep -rho '~/\.claude/shared/[A-Za-z0-9._-]*\.md' \
    "$HOME/.claude/CLAUDE.md" "$HOME/.agents" "$HOME/.local/lib" \
    "$HOME/.claude/agents" "$HOME/.claude/hooks" "$HOME/.claude/output-styles" \
    "$HOME/.claude/skills" 2>/dev/null | sort -u)"
  [ -n "$pointers" ] || fail "no ~/.claude/shared pointer found in the deployed agent surface"

  local pointer missing=""
  while IFS= read -r pointer; do
    [ -f "$HOME/${pointer#\~/}" ] || missing="$missing $pointer"
  done <<< "$pointers"
  [ -z "$missing" ] || fail "dangling ~/.claude/shared pointers:$missing"

  local f name orphans=""
  for f in "$shared_dir"/*.md; do
    name="$(basename "$f")"
    [ "$name" = "README.md" ] && continue
    grep -qF "shared/$name" <<< "$pointers" || orphans="$orphans $name"
  done
  [ -z "$orphans" ] || fail "orphaned ~/.claude/shared files referenced by nothing:$orphans"
}

# ===========================================
# macOS-only configs (skipped on Linux)
# ===========================================

function test_smoke_024_kitty_includes_its_herdr_bindings_and_keeps_the() {
  _bats_test_init 24 'kitty includes its herdr bindings and every include resolves (macOS only)'
  is_macos || skip "Not on macOS"
  local config="$HOME/.config/kitty/kitty.conf"
  # The herdr include is cross-component wiring (tests 26-28 assert herdr.conf
  # content that only matters if kitty loads it). Which theme is included is a
  # preference; the contract is referential — kitty silently skips a missing
  # include, so a dangling one drops its theme or bindings without an error.
  # Two independent sides: the include statements vs the deployed config dir.
  assert_file_contains "$config" "^include herdr.conf$"
  local include target
  run grep -o '^include .*$' "$config"
  assert_success
  while IFS= read -r include; do
    target="${include#include }"
    assert_file_exists "$HOME/.config/kitty/$target"
  done <<< "$output"
}

function test_smoke_025_kitty_font_family_is_one_kitty_accepts_as_monosp() {
  _bats_test_init 25 'kitty font family is one kitty accepts as monospaced (macOS only)'
  is_macos || skip "Not on macOS"
  # kitty rejects the non-Mono "IosevkaTerm Nerd Font" that ghostty uses and
  # falls back to Menlo without failing, so pin the Mono family explicitly.
  assert_file_contains "$HOME/.config/kitty/kitty.conf" \
    "^font_family  *IosevkaTerm Nerd Font Mono$"
}

function test_smoke_026_kitty_auto_launches_herdr_without_exec_ing_it_ma() {
  _bats_test_init 26 'kitty auto-launches herdr without exec'\''ing it (macOS only)'
  is_macos || skip "Not on macOS"
  local config="$HOME/.config/kitty/herdr.conf"
  # Detaching from herdr must return to a plain login shell, so herdr is run
  # as a normal command and the shell is exec'd afterwards.
  assert_file_contains "$config" "^shell /bin/zsh -lc .*herdr"
  assert_file_contains "$config" "^shell /bin/zsh -lc .*exec /bin/zsh -l"
}

function test_smoke_028_kitty_herdr_bindings_survive_a_non_latin_keyboard() {
  _bats_test_init 28 'kitty herdr bindings survive a non-Latin keyboard layout (macOS only)'
  is_macos || skip "Not on macOS"
  local config="$HOME/.config/kitty/herdr.conf"
  # Without --allow-fallback=shifted,ascii kitty drops a letter-key override
  # from the physical-key lookup on a non-Latin layout, and its own built-in
  # action fires instead: cmd+t would open a kitty tab, not a herdr tab.
  # This is the kitty counterpart of ghostty's cmd+KeyT physical-key syntax.
  assert_file_contains "$config" \
    "^map --allow-fallback=shifted,ascii cmd+t send_text all "
  assert_file_contains "$config" \
    "^map --allow-fallback=shifted,ascii ctrl+shift+h send_text all "
  # Every letter, digit and bracket binding needs the flag. Arrow, Tab and
  # Enter keys do not, because the keyboard layout does not change them.
  local risky
  risky=$(grep '^map [^-]' "$config" \
    | grep ' send_text ' \
    | grep -vE '[+ ](enter|tab|left|right|up|down) send_text ' || true)
  [ -z "$risky" ] || fail "bindings missing --allow-fallback: $risky"
}

function test_smoke_030_lazygit_config_keeps_russian_layout_keybindings() {
  _bats_test_init 30 'lazygit config keeps Russian-layout keybindings and popup exit (macOS only)'
  is_macos || skip "Not on macOS"
  local config="$HOME/Library/Application Support/lazygit/config.yml"
  # One -alt binding stands in for the whole Russian-layout section; losing the
  # section drops them all together, so a single marker catches it.
  assert_file_contains "$config" "^    prevBlock-alt: р$"
  assert_file_contains "$config" "^quitOnTopLevelReturn: true$"
}

function test_smoke_1064_deployed_settings_wire_the_context_threshold_handoff() {
  _bats_test_init 1064 'deployed settings wire the compaction handoff hooks'
  local settings="$HOME/.claude/settings.json"
  assert_file_exists "$settings"

  # Rendering a template proves the source is right; only the applied home
  # proves the hooks a running session will actually load. A registration that
  # renders but never lands is the defect this scenario exists to catch.
  run python3 - "$settings" <<'HOOKCHECK'
import json, sys

hooks = json.load(open(sys.argv[1]))["hooks"]


def commands(event):
    return [h["command"] for entry in hooks.get(event, []) for h in entry["hooks"]]


for event, script in (
    ("PreCompact", "handoff-pre-compact.sh"),
    ("SessionStart", "handoff-session-start.sh"),
):
    found = commands(event)
    assert any(script in c for c in found), (event, script, found)
HOOKCHECK
  assert_success

  assert_file_executable "$HOME/.claude/hooks/handoff-pre-compact.sh"
  assert_file_executable "$HOME/.claude/hooks/handoff-session-start.sh"
  assert_file_exists "$HOME/.local/lib/context-usage.sh"
}

function test_smoke_1055_pi_local_private_instructions_focused_tests_pass() {
  _bats_test_init 1055 'Pi local private instructions focused tests pass'
  run env PI_AGENTS_LOCAL_EXTENSION_PATH="$HOME/.pi/agent/extensions/agents-local.ts" \
    AGENT_HOOKS_CORE_PATH="$HOME/.local/lib/agent-hooks" \
    bun test "$BATS_TEST_DIRNAME/pi-agents-local-extension.test.ts"
  assert_success
}

# Same reasoning as 1068 for the other opencode plugin: the checkout suite
# proves the plugin source, only the applied home proves the plugin opencode
# will actually load against the shared selection module it will actually
# import.
function test_smoke_1070_deployed_opencode_agents_local_plugin_injects_from_the_sh() {
  _bats_test_init 1070 'deployed opencode agents-local plugin injects from the deployed shared module'
  local plugin="$HOME/.config/opencode/plugins/agents-local.ts"
  local core="$HOME/.local/lib/agent-hooks"
  assert_file_exists "$plugin"
  assert_file_exists "$core/local-instructions.ts"
  run env AGENTS_LOCAL_OPENCODE_PLUGIN_PATH="$plugin" \
    PI_AGENTS_LOCAL_EXTENSION_PATH="$HOME/.pi/agent/extensions/agents-local.ts" \
    AGENT_HOOKS_CORE_PATH="$core" \
    bun test "$BATS_TEST_DIRNAME/agents-local-opencode-plugin.test.ts"
  assert_success
}

# Same reasoning as 1065/1068-1070: `make test-pi-brew-auto-update` proves the
# checkout's extension, only the applied home proves the extension Pi will
# actually load. The bun suite parameterizes its subject through SOURCE_ROOT in
# chezmoi source layout (dot_pi/...), so a symlink shim maps that layout onto
# the deployed ~/.pi tree.
function test_smoke_1056_pi_brew_auto_updater_is_deployed() {
  _bats_test_init 1056 'deployed Pi brew auto updater passes the focused suite'
  local ext="$HOME/.pi/agent/extensions/brew-auto-update/index.ts"
  assert_file_exists "$ext"
  local shim_root="$BATS_TEST_TMPDIR/deployed-pi-source-root"
  mkdir -p "$shim_root/dot_pi"
  ln -s "$HOME/.pi/agent" "$shim_root/dot_pi/private_agent"
  run env SOURCE_ROOT="$shim_root" bun test "$BATS_TEST_DIRNAME/pi-brew-auto-update.test.ts"
  assert_success
}

# The focused suite proves the checkout's core. Only the applied home proves
# the core a Claude tool call will actually load: chezmoi drops a file from
# management, an ignore rule fires, a template stops rendering, and the
# checkout stays green while every deployed policy is gone.
function test_smoke_1065_deployed_agent_hooks_core_passes_the_dispatch_suite() {
  _bats_test_init 1065 'deployed agent-hooks core passes the focused dispatch suite'
  local core="$HOME/.local/lib/agent-hooks"
  assert_file_exists "$core/index.ts"
  run env AGENT_HOOKS_CORE_PATH="$core" bun test "$BATS_TEST_DIRNAME/agent-hooks-core.test.ts"
  assert_success
}

# Liveness, not introspection (R8): every block-capable route dispatches its own
# known-bad fixture and must come back with a block. A registry that lists four
# policies while all four are dead passes introspection and fails this.
function test_smoke_1066_deployed_agent_hooks_selfcheck_reports_live_routes() {
  _bats_test_init 1066 'deployed agent-hooks selfcheck reports every block route live'
  local selfcheck="$HOME/.local/lib/agent-hooks/selfcheck.ts"
  assert_file_exists "$selfcheck"
  run bun "$selfcheck" --json
  assert_success
  local report="$BATS_TEST_TMPDIR/agent-hooks-selfcheck.json"
  printf '%s' "$output" > "$report"
  run python3 - "$report" <<'PY'
import json, sys

report = json.load(open(sys.argv[1]))
canaries = report["canaries"]
assert canaries, report
failed = [(c["policy"], c["client"], c["detail"]) for c in canaries if not c["ok"]]
assert not failed, failed
assert report["ok"], report
PY
  assert_success
}

# The end-to-end path a tool call really takes: Claude's JSON into the deployed
# shim, bun into the deployed core, the deny envelope back out. The control
# below differs from the denied command only in the variable name, so a shim
# that answered nothing at all could not pass both halves.
function test_smoke_1067_deployed_claude_shim_denies_the_known_bad_fixture() {
  _bats_test_init 1067 'deployed Claude shim denies the known-bad zsh fixture and clears its control'
  local shim="$HOME/.claude/hooks/agent-hooks-dispatch.sh"
  assert_file_exists "$shim"

  run env -u CLAUDE_CODE_SHELL SHELL=/bin/zsh bash "$shim" <<'EOF'
{"tool_name":"Bash","tool_input":{"command":"make check; status=$?; exit $status"}}
EOF
  assert_success
  # Through jq, not through the envelope's pretty-printed text: the decision
  # and the policy name are knowable values, while '": "' is jq's spacing.
  local envelope="$output"
  run jq -r '.hookSpecificOutput.permissionDecision' <<< "$envelope"
  assert_success
  assert_output 'deny'
  run jq -r '.hookSpecificOutput.permissionDecisionReason | split(":")[0]' <<< "$envelope"
  assert_success
  assert_output 'zsh-reserved-name-guard'

  run env -u CLAUDE_CODE_SHELL SHELL=/bin/zsh bash "$shim" <<'EOF'
{"tool_name":"Bash","tool_input":{"command":"make check; rc=$?; exit $rc"}}
EOF
  assert_success
  assert_output ""
}

# The checkout suite proves the adapter source. Only the applied home proves the
# plugin opencode will actually load against the core it will actually import:
# a .chezmoiignore rule, a lost plugin directory, or a core that stopped
# rendering leaves the checkout green while every deployed policy is gone.
function test_smoke_1068_deployed_opencode_agent_hooks_plugin_enforces_the_core() {
  _bats_test_init 1068 'deployed opencode agent-hooks plugin enforces the deployed core'
  local plugin="$HOME/.config/opencode/plugins/agent-hooks.ts"
  local core="$HOME/.local/lib/agent-hooks"
  assert_file_exists "$plugin"
  assert_file_exists "$core/index.ts"
  run env AGENT_HOOKS_OPENCODE_PLUGIN_PATH="$plugin" AGENT_HOOKS_CORE_PATH="$core" \
    bun test "$BATS_TEST_DIRNAME/agent-hooks-opencode-adapter.test.ts"
  assert_success
}

# Same reasoning as 1068 one client over: the checkout suite proves the adapter
# source, only the applied home proves the extension pi will actually load
# against the core it will actually import.
function test_smoke_1069_deployed_pi_agent_hooks_extension_enforces_the_core() {
  _bats_test_init 1069 'deployed pi agent-hooks extension enforces the deployed core'
  local extension="$HOME/.pi/agent/extensions/agent-hooks.ts"
  local core="$HOME/.local/lib/agent-hooks"
  assert_file_exists "$extension"
  assert_file_exists "$core/index.ts"
  run env AGENT_HOOKS_PI_EXTENSION_PATH="$extension" AGENT_HOOKS_CORE_PATH="$core" \
    bun test "$BATS_TEST_DIRNAME/agent-hooks-pi-adapter.test.ts"
  assert_success
}

# ===========================================

# ===========================================
# zsh cached_init consumers
#
# ~/.zshrc caches the output of these tools via cached_init and sources the
# cache in every later shell. An absolute `export PATH=...` line in any of
# them would freeze the generating shell PATH into every shell that sources
# the cache -- the exact bug mise activate had. As of 2026-08-21 none of them
# emits one; these guards keep it that way across tool upgrades.
# ===========================================

function test_smoke_072_starship_init_output_embeds_no_absolute_path_exp() {
  _bats_test_init 72 'starship init output embeds no absolute PATH export'
  command_exists starship || skip "starship not installed"
  run starship init zsh
  assert_success
  refute_line --regexp '^export PATH='
}

function test_smoke_073_zoxide_init_output_embeds_no_absolute_path_expor() {
  _bats_test_init 73 'zoxide init output embeds no absolute PATH export'
  command_exists zoxide || skip "zoxide not installed"
  run zoxide init zsh --cmd cd
  assert_success
  refute_line --regexp '^export PATH='
}

function test_smoke_074_rgrc_aliases_output_embeds_no_absolute_path_expo() {
  _bats_test_init 74 'rgrc aliases output embeds no absolute PATH export'
  command_exists rgrc || skip "rgrc not installed"
  run rgrc --aliases
  assert_success
  refute_line --regexp '^export PATH='
}

function set_up_before_script() {
  :
}

function tear_down_after_script() {
  _bats_file_cleanup
}
