import { afterEach, expect, test } from "bun:test";
import { spawnSync } from "node:child_process";
import { mkdirSync, mkdtempSync, rmSync, symlinkSync } from "node:fs";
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
