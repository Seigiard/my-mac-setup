// The single home for the shared event corpus: the core suite and both
// adapter suites import these instead of keeping per-suite copies, so a dialect
// drift shows up everywhere at once.
//
// Each raw event is written in the wire shape the shipped adapters read, not
// generated from the normalizer, so it stays an independent statement of what a
// client sends.

import type { ClientId, EventPayload, ToolKind, ToolEventValue } from "../../../home/dot_local/lib/agent-hooks/types.ts";

type DialectFixture = {
  name: string;
  tool: ToolKind;
  payload: Partial<EventPayload>;
  /** Absent client = that client has no wire shape for this tool. */
  raw: Partial<Record<ClientId, ToolEventValue>>;
};

const TEST_FILE = "/repo/tests/example_test.sh";

const WRITE_BODY = "assert_file_not_exists /tmp/gone\n";

const EDIT_BODY = "expect(result).toBe(1);";

const MULTI_EDIT_BODY = "first replacement\nsecond replacement";

const COMMAND = "status=$? && exit $status";

const CODEX_COMMAND = "make test-ubuntu; status=$?; print -- FINAL_EXIT:$status; exit $status";

const URL = "https://example.com/docs";

export const DIALECT_FIXTURES: DialectFixture[] = [
  {
    // A full-file write carries its text only in `content`; a normalizer that
    // reads edit fields alone would let every Write past the content policies.
    name: "write with content only",
    tool: "write",
    payload: { filePath: TEST_FILE, content: WRITE_BODY },
    raw: {
      claude: { tool_name: "Write", tool_input: { file_path: TEST_FILE, content: WRITE_BODY } },
      opencode: { tool: "write", input: { path: TEST_FILE, content: WRITE_BODY } },
      pi: { toolName: "write", input: { path: TEST_FILE, content: WRITE_BODY } },
    },
  },
  {
    name: "single edit replacement",
    tool: "edit",
    payload: { filePath: TEST_FILE, content: EDIT_BODY },
    raw: {
      claude: { tool_name: "Edit", tool_input: { file_path: TEST_FILE, new_string: EDIT_BODY } },
      opencode: { tool: "edit", input: { path: TEST_FILE, newString: EDIT_BODY } },
      pi: { toolName: "edit", input: { path: TEST_FILE, edits: [{ newText: EDIT_BODY }] } },
    },
  },
  {
    name: "multi-edit aggregation",
    tool: "edit",
    payload: { filePath: TEST_FILE, content: MULTI_EDIT_BODY },
    raw: {
      claude: {
        tool_name: "MultiEdit",
        tool_input: {
          file_path: TEST_FILE,
          edits: [{ new_string: "first replacement" }, { new_string: "second replacement" }],
        },
      },
      opencode: { tool: "edit", input: { path: TEST_FILE, newString: MULTI_EDIT_BODY } },
      pi: {
        toolName: "edit",
        input: {
          path: TEST_FILE,
          edits: [{ newText: "first replacement" }, { newText: "second replacement" }],
        },
      },
    },
  },
  {
    name: "bash command",
    tool: "bash",
    payload: { command: COMMAND },
    raw: {
      claude: { tool_name: "Bash", tool_input: { command: COMMAND } },
      opencode: { tool: "shell", input: { command: COMMAND } },
      pi: { toolName: "bash", input: { command: COMMAND } },
    },
  },
  {
    // Observed in pi 0.84.4 with npm:@howaboua/pi-codex-conversion and the
    // openai-codex provider selected. The extension replaces builtin `bash`
    // with `exec_command` and names its command field `cmd`.
    name: "codex exec command",
    tool: "bash",
    payload: { command: CODEX_COMMAND },
    raw: {
      pi: { toolName: "exec_command", input: { cmd: CODEX_COMMAND } },
    },
  },
  {
    name: "web fetch url",
    tool: "web-fetch",
    payload: { url: URL },
    raw: {
      claude: { tool_name: "WebFetch", tool_input: { url: URL } },
    },
  },
];

export function fixture(name: string): DialectFixture {
  const found = DIALECT_FIXTURES.find((candidate) => candidate.name === name);

  if (!found) throw new Error(`unknown fixture: ${name}`);

  return found;
}

// --- per-policy calibration corpus (KTD3) -----------------------------------
//
// Translated from the two bashunit suites that predate the port
// (tests/bashunit/oracle_guard_test.sh, zsh_reserved_name_guard_test.sh, both
// retired with the engines they drove — the `// <suite> NNN` markers below name
// their case numbers, readable in git history) plus the two inline hook rules.
// The expected strings below are transcribed from the shipped engines' stdout,
// not generated from the policy modules, so the two sides of every comparison
// stay independent.
//
// The `<policy-name>:` prefix on every non-allow text is pinned, not incidental.
// Its consumer used to be the opencode guard plugins, which rethrew engine
// stdout only when it passed `startsWith("<policy-name>:")`; those plugins are
// gone. What reads the prefix now is the contract itself: R3 requires a policy
// to deny with the same prefixed reason in every client where its target tool
// exists, and R9's reason-contract test in tests/agent-hooks-core.test.ts
// asserts `decision.reason.startsWith(`${policy.name}:`)` for every
// block-capable policy in every client it is applicable to. Drop a prefix here
// and the corpus stops agreeing with the cross-client parity check that keeps
// one client from silently diverging. The rest of each text is prose for a
// human reader; only the prefix is machine-load-bearing.

type PolicyFixture = {
  name: string;
  policy: string;
  tool: ToolKind;
  payload: Partial<EventPayload>;
  verdict: "allow" | "block" | "context";
  /** Exact decision text for a non-allow verdict. */
  text?: string;
};

const ZSH_READONLY_SENTENCE =
  "readonly. The assignment fails AND leaves $? at 1, so a following `exit $status` or `FINAL_EXIT:$status` marker reports a fabricated failure for a command that actually succeeded.";

const ZSH_TIED_SENTENCE = "to PATH and the positional parameters. Assigning it silently destroys them for the rest of the command.";

const ZSH_FIX_SENTENCE =
  'Fix: rename the variable — `rc`, `st`, `exit_code`, `dir`. Reading $status is legal zsh and is not blocked, only assignment is. If this assignment genuinely runs under bash rather than this zsh, add a "zsh-ok:" comment to the command and retry.';

// Shorthand for the plain single-name cases below. It re-derives the shipped
// composition rule (line order, joiner, conditional sentences) from the same
// formula the policy uses, so it cannot adjudicate that rule. The three cases
// that exercise composition — readonly only, tied only, and both at once —
// spell their whole text out as a literal instead, and those are what keep the
// rule honest.
function zshReason(lines: string[], readonlyNames: string, tiedNames: string): string {
  const parts = ["zsh-reserved-name-guard: this command assigns to a parameter zsh reserves:", ...lines];

  if (readonlyNames !== "") parts.push(`zsh makes ${readonlyNames} ${ZSH_READONLY_SENTENCE}`);

  if (tiedNames !== "") parts.push(`zsh ties ${tiedNames} ${ZSH_TIED_SENTENCE}`);
  parts.push(ZSH_FIX_SENTENCE);

  return parts.join("\n");
}

function zshFixture(name: string, command: string, verdict: PolicyFixture["verdict"], text?: string): PolicyFixture {
  const fixture: PolicyFixture = {
    name: `zsh/${name}`,
    policy: "zsh-reserved-name-guard",
    tool: "bash",
    payload: { command },
    verdict,
  };

  if (text !== undefined) fixture.text = text;

  return fixture;
}

function ghApiLoop(body: string): string {
  return `for p in x; do ${body}; done`;
}

const WEBFETCH_HINT_TEXT =
  "Reminder: /markdown-new returns cleaner markdown for this URL, needs no API key, and handles JS-heavy pages that WebFetch renders as an empty shell. Keep WebFetch only if the skill already failed on this page or the content is plain HTML.";

const AGENT_DOC_HINT_TEXT =
  "Reminder: this file is a document an agent reads, so the `writing-for-agents` skill governs its prose. Read the skill before writing or rewriting prose here. Skip it for an edit that touches no prose: a rename, a path fix, a frontmatter field.";

// The three loop fixtures that open the list are #884: the quoted URL is the
// false block from that issue's transcript, and the two blocks beside it are its
// controls. The next four allow fixtures are quoted-data false blocks from the
// recovered #666 transcript corpus. The gh issue body and printf examples are #666 allow
// list constructions, not transcript occurrences. The original-line fixture
// checks message restoration. The two final blocks are executable quoted zsh
// bodies from blocked_commands.txt:14 and oc_blocked_commands.json entry 125;
// they keep observed launcher text denied without inventing parser rules.
export const ZSH_QUOTED_DATA_FIXTURES = [
  zshFixture(
    "allows quoted URL containing path in a loop",
    ghApiLoop('gh api "repos/membranehq/platform/commits?sha=656bde9&path=$p&per_page=6"'),
    "allow",
  ),
  zshFixture(
    "blocks unquoted path assignment in the same loop",
    ghApiLoop('gh api "repos/membranehq/platform/commits?sha=656bde9&path=$p&per_page=6"; path=/usr/bin'),
    "block",
    `zsh-reserved-name-guard: this command assigns to a parameter zsh reserves:
  line 1: for p in x; do gh api "repos/membranehq/platform/commits?sha=656bde9&path=$p&per_page=6"; path=/usr/bin; done
zsh ties path to PATH and the positional parameters. Assigning it silently destroys them for the rest of the command.
Fix: rename the variable — \`rc\`, \`st\`, \`exit_code\`, \`dir\`. Reading $status is legal zsh and is not blocked, only assignment is. If this assignment genuinely runs under bash rather than this zsh, add a "zsh-ok:" comment to the command and retry.`,
  ),
  zshFixture(
    "blocks quoted assignment passed to an unknown command in a loop",
    'for x in a; do mytool "a; status=1"; done',
    "block",
    `zsh-reserved-name-guard: this command assigns to a parameter zsh reserves:
  line 1: for x in a; do mytool "a; status=1"; done
zsh makes status readonly. The assignment fails AND leaves $? at 1, so a following \`exit $status\` or \`FINAL_EXIT:$status\` marker reports a fabricated failure for a command that actually succeeded.
Fix: rename the variable — \`rc\`, \`st\`, \`exit_code\`, \`dir\`. Reading $status is legal zsh and is not blocked, only assignment is. If this assignment genuinely runs under bash rather than this zsh, add a "zsh-ok:" comment to the command and retry.`,
  ),
  zshFixture(
    "allows quoted grep pattern from the transcript",
    'grep -aE "commit|exit_status|status=|control_exit" $C/control-no-release.log | head -20',
    "allow",
  ),
  zshFixture(
    "allows quoted sed program from the transcript",
    `sed -i '' 's|path="/mnt/ext1/Dropbox PocketBook"|path="/mnt/ext1/Books"|' "$V/applications/syncthing/config.xml"`,
    "allow",
  ),
  zshFixture(
    "allows quoted gh api URL from the transcript",
    `gh api 'repos/gdh1995/vimium-c/commits?per_page=1&path=content/scroller.ts' -q '.[0].sha + " " + .[0].commit.committer.date'`,
    "allow",
  ),
  zshFixture(
    "allows quoted jq program from the transcript",
    `jq -r '.sources[]? | "\\(.name) status=\\(.status // "-")"' file.json 2>/dev/null | head`,
    "allow",
  ),
  zshFixture(
    "allows multiline quoted gh issue body from the #666 allow list",
    "gh issue comment 1 --body 'Example:\n\n    make test; status=$?\n\nends here'",
    "allow",
  ),
  zshFixture("allows quoted printf data from the #666 allow list", "printf '%s\\n' 'a; status=1' 'b'", "allow"),
  zshFixture(
    "reports the original line when an unquoted assignment still blocks",
    "grep -n 'x; status=1' f; status=$?",
    "block",
    `zsh-reserved-name-guard: this command assigns to a parameter zsh reserves:
  line 1: grep -n 'x; status=1' f; status=$?
zsh makes status ${ZSH_READONLY_SENTENCE}
${ZSH_FIX_SENTENCE}`,
  ),
  zshFixture(
    "blocks the Claude corpus quoted zsh launcher body",
    `env | grep -E '^(CLAUDECODE|CLAUDE_CODE_[A-Z_]*|OPENCODE[A-Z_]*|CODEX[A-Z_]*|PI_[A-Z_]*)=' | sed 's/=.*/=…/'; echo "shell=$(ps -o comm= -p $$)"; setopt | grep -E 'shwordsplit|nomatch|equals' ; zsh -c 'emulate sh; status=1; echo ok' 2>&1; zsh -c 'emulate sh; path=x; echo "PATH=$PATH"' 2>&1`,
    "block",
    `zsh-reserved-name-guard: this command assigns to a parameter zsh reserves:
  line 1: env | grep -E '^(CLAUDECODE|CLAUDE_CODE_[A-Z_]*|OPENCODE[A-Z_]*|CODEX[A-Z_]*|PI_[A-Z_]*)=' | sed 's/=.*/=…/'; echo "s...
zsh makes status readonly. The assignment fails AND leaves $? at 1, so a following \`exit $status\` or \`FINAL_EXIT:$status\` marker reports a fabricated failure for a command that actually succeeded.
Fix: rename the variable — \`rc\`, \`st\`, \`exit_code\`, \`dir\`. Reading $status is legal zsh and is not blocked, only assignment is. If this assignment genuinely runs under bash rather than this zsh, add a "zsh-ok:" comment to the command and retry.`,
  ),
  zshFixture(
    "blocks the OpenCode corpus quoted zsh launcher body",
    `zsh -c 'make test-agents-local-opencode >/dev/null 2>&1; status=$?; printf "exit=%s\\n" "$status"'`,
    "block",
    `zsh-reserved-name-guard: this command assigns to a parameter zsh reserves:
  line 1: zsh -c 'make test-agents-local-opencode >/dev/null 2>&1; status=$?; printf "exit=%s\\n" "$status"'
zsh makes status readonly. The assignment fails AND leaves $? at 1, so a following \`exit $status\` or \`FINAL_EXIT:$status\` marker reports a fabricated failure for a command that actually succeeded.
Fix: rename the variable — \`rc\`, \`st\`, \`exit_code\`, \`dir\`. Reading $status is legal zsh and is not blocked, only assignment is. If this assignment genuinely runs under bash rather than this zsh, add a "zsh-ok:" comment to the command and retry.`,
  ),
];

export const POLICY_FIXTURES: PolicyFixture[] = [
  // zsh_reserved_name_guard_test.sh 001
  {
    name: "zsh/flags the status capture idiom",
    policy: "zsh-reserved-name-guard",
    tool: "bash",
    payload: { command: "make test-ubuntu; status=$?; print -- FINAL_EXIT:$status; exit $status" },
    verdict: "block",
    // Literal, not composed: the readonly-only shape of the block text.
    text: `zsh-reserved-name-guard: this command assigns to a parameter zsh reserves:
  line 1: make test-ubuntu; status=$?; print -- FINAL_EXIT:$status; exit $status
zsh makes status ${ZSH_READONLY_SENTENCE}
${ZSH_FIX_SENTENCE}`,
  },
  // zsh_reserved_name_guard_test.sh 002
  {
    name: "zsh/reading status is not an assignment",
    policy: "zsh-reserved-name-guard",
    tool: "bash",
    payload: { command: "print -- ALIAS_MERGE_UBUNTU_FINAL_EXIT:$status; sleep 30; exit $status" },
    verdict: "allow",
  },
  // zsh_reserved_name_guard_test.sh 003
  {
    name: "zsh/reserved name outside command position passes",
    policy: "zsh-reserved-name-guard",
    tool: "bash",
    payload: { command: 'rc=$?; echo "status=$rc"; gh run view --status=completed' },
    verdict: "allow",
  },
  // zsh_reserved_name_guard_test.sh 004
  {
    name: "zsh/heredoc body passes",
    policy: "zsh-reserved-name-guard",
    tool: "bash",
    payload: {
      command: "cat > /tmp/probe.sh <<EOF\nmake check\nstatus=$?\nexit $status\nEOF",
    },
    verdict: "allow",
  },
  // zsh_reserved_name_guard_test.sh 005
  {
    name: "zsh/zsh-ok comment releases the command",
    policy: "zsh-reserved-name-guard",
    tool: "bash",
    payload: { command: 'bash -c "true; status=$?; exit $status"  # zsh-ok: bash -c body' },
    verdict: "allow",
  },
  // zsh_reserved_name_guard_test.sh 006
  {
    name: "zsh/empty input fails open",
    policy: "zsh-reserved-name-guard",
    tool: "bash",
    payload: { command: "" },
    verdict: "allow",
  },
  // zsh_reserved_name_guard_test.sh 007 — one fixture per name zsh rejects.
  {
    name: "zsh/blocks status",
    policy: "zsh-reserved-name-guard",
    tool: "bash",
    payload: { command: "status=1" },
    verdict: "block",
    text: zshReason(["  line 1: status=1"], "status", ""),
  },
  {
    name: "zsh/blocks ARGC",
    policy: "zsh-reserved-name-guard",
    tool: "bash",
    payload: { command: "ARGC=1" },
    verdict: "block",
    text: zshReason(["  line 1: ARGC=1"], "ARGC", ""),
  },
  {
    name: "zsh/blocks PPID",
    policy: "zsh-reserved-name-guard",
    tool: "bash",
    payload: { command: "PPID=1" },
    verdict: "block",
    text: zshReason(["  line 1: PPID=1"], "PPID", ""),
  },
  {
    name: "zsh/blocks HISTCMD",
    policy: "zsh-reserved-name-guard",
    tool: "bash",
    payload: { command: "HISTCMD=1" },
    verdict: "block",
    text: zshReason(["  line 1: HISTCMD=1"], "HISTCMD", ""),
  },
  {
    name: "zsh/blocks LINENO",
    policy: "zsh-reserved-name-guard",
    tool: "bash",
    payload: { command: "LINENO=1" },
    verdict: "block",
    text: zshReason(["  line 1: LINENO=1"], "LINENO", ""),
  },
  // zsh_reserved_name_guard_test.sh 008
  {
    name: "zsh/an ordinary name zsh accepts is not blocked",
    policy: "zsh-reserved-name-guard",
    tool: "bash",
    payload: { command: "make check; rc=$?; exit $rc" },
    verdict: "allow",
  },
  // zsh_reserved_name_guard_test.sh 009
  {
    name: "zsh/assigning path destroys PATH and is blocked",
    policy: "zsh-reserved-name-guard",
    tool: "bash",
    payload: { command: "path=/usr/bin; ls" },
    verdict: "block",
    // Literal, not composed: the tied-only shape of the block text.
    text: `zsh-reserved-name-guard: this command assigns to a parameter zsh reserves:
  line 1: path=/usr/bin; ls
zsh ties path ${ZSH_TIED_SENTENCE}
${ZSH_FIX_SENTENCE}`,
  },
  // Both conditional sentences at once, which no single bashunit case reaches.
  {
    name: "zsh/readonly and tied sentences compose",
    policy: "zsh-reserved-name-guard",
    tool: "bash",
    payload: { command: "path=/x\nstatus=1" },
    verdict: "block",
    // Literal, not composed: both conditional sentences, in the order the
    // block text must carry them, with the hit lines ahead of both.
    text: `zsh-reserved-name-guard: this command assigns to a parameter zsh reserves:
  line 1: path=/x
  line 2: status=1
zsh makes status ${ZSH_READONLY_SENTENCE}
zsh ties path ${ZSH_TIED_SENTENCE}
${ZSH_FIX_SENTENCE}`,
  },
  {
    name: "webfetch/ordinary url gets the hint",
    policy: "webfetch-markdown-hint",
    tool: "web-fetch",
    payload: { url: "https://example.com/docs/guide" },
    verdict: "context",
    text: WEBFETCH_HINT_TEXT,
  },
  {
    name: "webfetch/a markdown.new url is left alone",
    policy: "webfetch-markdown-hint",
    tool: "web-fetch",
    payload: { url: "https://markdown.new/https://example.com/docs/guide" },
    verdict: "allow",
  },
  {
    name: "webfetch/absent url fails open",
    policy: "webfetch-markdown-hint",
    tool: "web-fetch",
    payload: {},
    verdict: "allow",
  },
  // agent-doc-writing-hint. The four path classes the hint claims, each with a
  // near neighbour that must stay silent, so a matcher widened by accident is
  // caught by the control rather than by the positive case alone.
  {
    name: "agent-doc/a global instruction file gets the hint",
    policy: "agent-doc-writing-hint",
    tool: "edit",
    payload: { filePath: "/Users/dev/.claude/CLAUDE.md", content: "## Language" },
    verdict: "context",
    text: AGENT_DOC_HINT_TEXT,
  },
  {
    name: "agent-doc/a repository AGENTS.md gets the hint",
    policy: "agent-doc-writing-hint",
    tool: "write",
    payload: { filePath: "/repo/AGENTS.md", content: "# repo" },
    verdict: "context",
    text: AGENT_DOC_HINT_TEXT,
  },
  {
    name: "agent-doc/a skill entry point gets the hint",
    policy: "agent-doc-writing-hint",
    tool: "write",
    payload: { filePath: "/Users/dev/.agents/skills/revmux/SKILL.md", content: "---" },
    verdict: "context",
    text: AGENT_DOC_HINT_TEXT,
  },
  {
    // The chezmoi symlink spelling this repository uses for a shared skill.
    name: "agent-doc/a symlinked skill template gets the hint",
    policy: "agent-doc-writing-hint",
    tool: "write",
    payload: { filePath: "/repo/home/private_dot_claude/skills/code-review/symlink_SKILL.md.tmpl", content: "x" },
    verdict: "context",
    text: AGENT_DOC_HINT_TEXT,
  },
  {
    // Edited in the chezmoi source tree, where the live path does not exist yet.
    name: "agent-doc/a shared reference in the chezmoi source gets the hint",
    policy: "agent-doc-writing-hint",
    tool: "edit",
    payload: { filePath: "/repo/home/private_dot_claude/shared/testing.md", content: "## Tests" },
    verdict: "context",
    text: AGENT_DOC_HINT_TEXT,
  },
  {
    name: "agent-doc/an opencode command gets the hint",
    policy: "agent-doc-writing-hint",
    tool: "edit",
    payload: { filePath: "/Users/dev/.config/opencode/commands/open-questions.md", content: "x" },
    verdict: "context",
    text: AGENT_DOC_HINT_TEXT,
  },
  {
    name: "agent-doc/an explicit-only canonical body gets the hint",
    policy: "agent-doc-writing-hint",
    tool: "write",
    payload: { filePath: "/repo/home/.chezmoitemplates/explicit-only-open-questions-body.md", content: "x" },
    verdict: "context",
    text: AGENT_DOC_HINT_TEXT,
  },
  {
    // The control that keeps the agent trees from claiming everything under
    // them: same directory as a hinted file, but not prose.
    name: "agent-doc/settings json inside an agent tree stays silent",
    policy: "agent-doc-writing-hint",
    tool: "edit",
    payload: { filePath: "/Users/dev/.claude/settings.json", content: "{}" },
    verdict: "allow",
  },
  {
    name: "agent-doc/repository prose outside the agent trees stays silent",
    policy: "agent-doc-writing-hint",
    tool: "edit",
    payload: { filePath: "/repo/docs/adr/0004-agent-hooks.md", content: "# ADR" },
    verdict: "allow",
  },
  {
    name: "agent-doc/ordinary source stays silent",
    policy: "agent-doc-writing-hint",
    tool: "edit",
    payload: { filePath: "/repo/src/index.ts", content: "export const x = 1;" },
    verdict: "allow",
  },
  {
    name: "agent-doc/absent path fails open",
    policy: "agent-doc-writing-hint",
    tool: "write",
    payload: {},
    verdict: "allow",
  },
];

export function policyFixtures(policy: string): PolicyFixture[] {
  return POLICY_FIXTURES.filter((candidate) => candidate.policy === policy);
}
