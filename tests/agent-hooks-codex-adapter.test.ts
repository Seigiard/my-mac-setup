import { afterEach, expect, test } from "bun:test";
import { spawnSync } from "node:child_process";
import { mkdirSync, mkdtempSync, rmSync, symlinkSync, writeFileSync, realpathSync } from "node:fs";
import { tmpdir } from "node:os";
import { dirname, join } from "node:path";

const root = join(import.meta.dir, "..");

const modifier = join(root, "home/private_dot_codex/modify_private_hooks.json");

const homes: string[] = [];

afterEach(() => {
  for (const home of homes.splice(0)) rmSync(home, { recursive: true, force: true });
});

test("repeated installation preserves user hooks and registers one working Bash policy", () => {
  // #given a user configuration with independent Bash and lifecycle handlers
  const home = mkdtempSync(join(tmpdir(), "codex-hooks-"));
  homes.push(home);
  mkdirSync(join(home, ".local/lib"), { recursive: true });
  symlinkSync(join(root, "home/dot_local/lib/agent-hooks"), join(home, ".local/lib/agent-hooks"));

  const original = {
    description: "user hooks",
    hooks: {
      PreToolUse: [
        { matcher: "^Bash$", hooks: [{ type: "command", command: "user-bash-hook" }] },
        { matcher: "^Bash$", hooks: [{ type: "command", command: "another-user-hook" }] },
      ],
      Stop: [{ hooks: [{ type: "command", command: "user-stop-hook" }] }],
    },
  };

  const bin = join(home, "bin");
  mkdirSync(bin);
  const python = Bun.which("python3");

  if (!python) throw new Error("Python 3 is required for bootstrap");
  symlinkSync(python, join(bin, "python3"));
  let contents = JSON.stringify(original);

  // #when the chezmoi modifier is applied twice
  for (let i = 0; i < 2; i++) {
    const result = spawnSync("/bin/sh", [modifier], { input: contents, encoding: "utf8", env: { ...process.env, HOME: home, PATH: bin } });
    expect(result.status).toBe(0);
    contents = result.stdout;
  }

  const installed = JSON.parse(contents);
  expect(installed.description).toBe(original.description);
  expect(installed.hooks.Stop).toEqual(original.hooks.Stop);
  expect(installed.hooks.PreToolUse.slice(0, 2)).toEqual(original.hooks.PreToolUse);

  const handlers = installed.hooks.PreToolUse.slice(2).flatMap((group: { matcher?: string; hooks: { type: string; command: string }[] }) =>
    !group.matcher || group.matcher === "*" || new RegExp(group.matcher).test("Bash")
      ? group.hooks.filter((handler) => handler.type === "command")
      : [],
  );

  // #then Codex sees exactly one new matching command, and its real response denies a reserved assignment
  expect(handlers.length).toBe(1);

  const result = spawnSync("/bin/sh", ["-c", handlers[0].command], {
    input: JSON.stringify({ hook_event_name: "PreToolUse", tool_name: "Bash", tool_input: { command: "status=$?" }, cwd: home }),
    encoding: "utf8",
    env: { ...process.env, HOME: home, SHELL: "/bin/zsh", PATH: `${dirname(process.execPath)}:${process.env.PATH}` },
  });

  expect(result.status).toBe(0);
  expect(JSON.parse(result.stdout)).toEqual({
    hookSpecificOutput: {
      hookEventName: "PreToolUse",
      permissionDecision: "deny",
      permissionDecisionReason: `zsh-reserved-name-guard: this command assigns to a parameter zsh reserves:
  line 1: status=$?
zsh makes status readonly. The assignment fails AND leaves $? at 1, so a following \`exit $status\` or \`FINAL_EXIT:$status\` marker reports a fabricated failure for a command that actually succeeded.
Fix: rename the variable — \`rc\`, \`st\`, \`exit_code\`, \`dir\`. Reading $status is legal zsh and is not blocked, only assignment is. If this assignment genuinely runs under bash rather than this zsh, add a "zsh-ok:" comment to the command and retry.`,
    },
  });
});

function install() {
  const home = realpathSync(mkdtempSync(join(tmpdir(), "codex-context-")));
  homes.push(home);
  mkdirSync(join(home, ".local"), { recursive: true });
  symlinkSync(join(root, "home/dot_local/lib"), join(home, ".local/lib"));
  mkdirSync(join(home, ".claude/hooks"), { recursive: true });

  for (const name of ["handoff-pre-compact.sh", "handoff-session-start.sh"]) {
    symlinkSync(join(root, "home/private_dot_claude/hooks/executable_" + name), join(home, ".claude/hooks", name));
  }

  const env = { ...process.env, HOME: home, PATH: home + ":" + dirname(process.execPath) + ":" + process.env.PATH };
  let config = "";

  for (let i = 0; i < 2; i++) {
    const result = spawnSync("/bin/sh", [modifier], { input: config, encoding: "utf8", env });
    expect(result.status).toBe(0);
    config = result.stdout;
  }

  const groups: Record<string, { matcher?: string; hooks: { command: string }[] }[]> = JSON.parse(config).hooks;

  function run(event: string, matcher: string, fields: Record<string, string | Record<string, string>>) {
    const outputs: string[] = [];

    for (const group of groups[event] ?? []) {
      if (group.matcher && !new RegExp(group.matcher).test(matcher)) continue;

      for (const { command } of group.hooks) {
        const result = spawnSync("/bin/sh", ["-c", command], {
          input: JSON.stringify({ hook_event_name: event, cwd: home, ...fields }),
          encoding: "utf8",
          env,
          cwd: home,
        });

        expect(result.status).toBe(0);

        if (result.stdout.trim()) {
          const output = JSON.parse(result.stdout).hookSpecificOutput;
          expect(output.hookEventName).toBe(event);
          outputs.push(output.additionalContext);
        }
      }
    }

    return outputs;
  }

  return { home, run };
}

test("a multi-file patch gets one writing reminder only for agent documents", () => {
  const { run } = install();

  const patch = (file: string) =>
    run("PreToolUse", "apply_patch", {
      tool_name: "apply_patch",
      tool_input: {
        command: `*** Begin Patch\n*** Add File: README.md\n+*** Update File: AGENTS.md\n*** Update File: notes.md\n*** Move to: ${file}\n@@\n-old\n+new\n*** End Patch`,
      },
    });

  expect(patch("docs/AGENTS.md")).toEqual([expect.stringContaining("writing-for-agents")]);
  expect(patch("docs/notes.md")).toEqual([]);
});

test("direct fetch gets the shared markdown reminder only off markdown.new", () => {
  const { run } = install();
  const fetchUrl = (url: string) => run("PreToolUse", "mcp__fetch__fetch", { tool_name: "mcp__fetch__fetch", tool_input: { url } });
  expect(fetchUrl("https://example.org")).toEqual([expect.stringContaining("/markdown-new")]);
  expect(fetchUrl("https://markdown.new/https://example.org")).toEqual([]);
});

test("session start selects the private project instructions again after compact", () => {
  const { home, run } = install();
  writeFileSync(join(home, "CLAUDE.local.md"), "fallback");
  writeFileSync(join(home, "AGENTS.local.md"), "private rule");
  const start = (source: string) => run("SessionStart", source, { source });
  expect(start("startup")).toEqual([expect.stringContaining("### AGENTS.local.md\n\nprivate rule")]);
  expect(start("compact")).toEqual(start("startup"));
  rmSync(join(home, "AGENTS.local.md"));
  expect(start("resume")).toEqual([expect.stringContaining("### CLAUDE.local.md\n\nfallback")]);
});

test("handoff survives only until the owning session compacts", () => {
  const { home, run } = install();
  const session_id = "01a292a0-183b-7830-b059-a121d205b75f";
  const note = "<handoff>\n## Goal\nfinish verification\n</handoff>";
  writeFileSync(join(home, "codex"), `#!/bin/sh\ncat >/dev/null\necho '${note}'\n`, { mode: 0o755 });
  expect(run("PreCompact", "manual", { trigger: "manual", session_id })).toEqual([]);
  const start = (source: string, id = session_id) => run("SessionStart", source, { source, session_id: id });
  expect(start("resume")).toEqual([]);
  expect(start("compact", "01a292a0-1946-7e93-92c9-293de959e0ec")).toEqual([]);
  expect(start("compact")).toEqual([note]);
  expect(start("compact")).toEqual([]);
});
