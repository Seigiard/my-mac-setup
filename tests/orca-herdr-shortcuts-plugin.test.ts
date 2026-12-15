import { expect, test } from "bun:test";
import { join } from "node:path";

const sourceRoot = process.env.SOURCE_ROOT ?? join(import.meta.dir, "../home");

const modulePath = join(sourceRoot, "private_dot_config/orca-plugins/herdr-shortcuts/delete-workspace.mjs");

interface CliResult {
  failed: boolean;
  stdout: string;
  stderr: string;
}

interface WorkspaceContext {
  workspaceId: string;
  branch: string;
  displayName: string;
  terminals: { id: string }[];
}

type HostParams = Record<string, string>;

type HostReply = WorkspaceContext | null | { delivered: boolean };

interface Host {
  call(method: string, params: HostParams): Promise<HostReply>;
}

type DeleteFocusedWorkspace = (dependencies: { host: Host; runOrca: (args: string[]) => Promise<CliResult> }) => Promise<string>;

// SAFETY: this test defines the public seam the implementation must export.
const { deleteFocusedWorkspace } = (await import(modulePath)) as {
  deleteFocusedWorkspace: DeleteFocusedWorkspace;
};

const FOCUSED: WorkspaceContext = {
  workspaceId: "identity:wt2:local:8912592d-fdef-45aa-b9c9-b3a62e27f870",
  branch: "fix-login",
  displayName: "fix-login",
  terminals: [],
};

function fakeHost(context: WorkspaceContext | null) {
  const notifications: HostParams[] = [];

  const host: Host = {
    async call(method, params) {
      if (method === "workspace.readContext") return context;

      if (method === "notifications.show") {
        notifications.push(params);

        return { delivered: true };
      }

      throw new Error(`unexpected host call ${method}`);
    },
  };

  return { host, notifications };
}

test("removes the focused workspace without --force, so the CLI keeps refusing dirty work", async () => {
  // #given a focused workspace and a CLI that removes it
  const { host, notifications } = fakeHost(FOCUSED);
  const calls: string[][] = [];

  const runOrca = async (args: string[]) => {
    calls.push(args);

    return { failed: false, stdout: '{"ok":true,"result":{"removing":true}}', stderr: "" };
  };

  // #when the command runs
  const message = await deleteFocusedWorkspace({ host, runOrca });

  // #then the CLI got the focused workspace's selector and nobody was notified
  expect(calls).toEqual([["worktree", "rm", "--worktree", FOCUSED.workspaceId, "--json"]]);
  expect(message).toBe("Deleted fix-login.");
  expect(notifications).toEqual([]);
});

test("notifies with the CLI's reason when it refuses a workspace with uncommitted work", async () => {
  // #given the reply `orca worktree rm` gave for a worktree with an untracked file
  const { host, notifications } = fakeHost(FOCUSED);
  const reason = "Failed to delete worktree at /trees/fix-login. ?? untracked.txt";

  const runOrca = async () => ({
    failed: true,
    stdout: JSON.stringify({ id: "local", ok: false, error: { code: "worktree_remove_failed", message: reason } }),
    stderr: "",
  });

  // #when the command runs
  const message = await deleteFocusedWorkspace({ host, runOrca });

  // #then the person sees why nothing was deleted
  expect(notifications).toEqual([{ title: "fix-login was not deleted", body: reason }]);
  expect(message).toBe(`fix-login was not deleted: ${reason}`);
});

test("notifies with stderr when the CLI fails without a JSON reply", async () => {
  // #given a CLI that cannot start
  const { host, notifications } = fakeHost(FOCUSED);
  const runOrca = async () => ({ failed: true, stdout: "", stderr: "spawn orca ENOENT\n" });

  // #when the command runs
  await deleteFocusedWorkspace({ host, runOrca });

  // #then the failure is not silent
  expect(notifications).toEqual([{ title: "fix-login was not deleted", body: "spawn orca ENOENT" }]);
});

test("does nothing when no workspace is focused", async () => {
  // #given Orca reports no focused workspace
  const { host, notifications } = fakeHost(null);
  const calls: string[][] = [];

  const runOrca = async (args: string[]) => {
    calls.push(args);

    return { failed: false, stdout: '{"ok":true}', stderr: "" };
  };

  // #when the command runs
  const message = await deleteFocusedWorkspace({ host, runOrca });

  // #then nothing is removed
  expect(calls).toEqual([]);
  expect(notifications).toEqual([]);
  expect(message).toBe("No workspace is open.");
});
