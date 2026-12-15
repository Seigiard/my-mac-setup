import { execFile } from "node:child_process";
import { existsSync } from "node:fs";

const BUNDLED_CLI = "/Applications/Orca.app/Contents/Resources/bin/orca";

// Removal stops the workspace's terminals and agents first, which can take a while.
const REMOVE_TIMEOUT_MS = 120_000;

function runOrcaCli(args) {
  const cli = existsSync(BUNDLED_CLI) ? BUNDLED_CLI : "orca";

  return new Promise((resolve) => {
    execFile(cli, args, { timeout: REMOVE_TIMEOUT_MS }, (error, stdout, stderr) => {
      resolve({ failed: error !== null, stdout: String(stdout), stderr: String(stderr) });
    });
  });
}

function failureReason(result) {
  try {
    const reply = JSON.parse(result.stdout);

    if (reply?.ok === true) return null;

    if (reply?.error?.message) return String(reply.error.message);
  } catch {
    // Not JSON: the CLI did not start or crashed; stderr carries the reason.
  }

  if (!result.failed) return null;

  return result.stderr.trim() || "orca worktree rm failed without a message";
}

// Without --force the CLI refuses a workspace with uncommitted or unpushed work,
// which is the only guard here: unlike Orca's sidebar action there is no dialog.
export async function deleteFocusedWorkspace({ host, runOrca = runOrcaCli }) {
  const context = await host.call("workspace.readContext", {});

  if (!context?.workspaceId) return "No workspace is open.";

  const result = await runOrca(["worktree", "rm", "--worktree", context.workspaceId, "--json"]);
  const reason = failureReason(result);

  if (reason === null) return `Deleted ${context.displayName}.`;

  await host.call("notifications.show", { title: `${context.displayName} was not deleted`, body: reason });

  return `${context.displayName} was not deleted: ${reason}`;
}
