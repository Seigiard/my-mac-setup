import { afterEach, expect, mock, spyOn, test } from "bun:test";

type HostArgs = { folder?: string; machine?: string; tab?: string; argv?: string[]; space?: string; focus?: boolean };

type HostCall = { command: string; args: HostArgs };

type Notification = { title: string; body: string; level: string };

function fixture(visibleAfter: number) {
  const calls: HostCall[] = [];
  const notifications: Notification[] = [];
  let elapsed = 0;
  let spawned: Promise<void> = Promise.resolve();
  const folder = "/Users/remote/project";
  const checkout = "/Users/remote/.herdr/worktrees/project/worktree-amber-brook-0000";
  const space = { id: "mbp2026/space-42", folder: checkout, machine: "mbp2026" };
  let created = false;

  mock.module("herdr", () => ({
    props: () => ({ folder, machine: "mbp2026", argv: ["claude"] }),
    spaces: () => created && elapsed >= visibleAfter ? [space] : [],
    panes: () => [],
    focused: () => null,
    home: () => "/Users/local",
    theme: () => ({}),
    closeOverlay: () => {},
    notify: (message: Notification) => notifications.push(message),
    run: (command: string, args: HostArgs) => {
      calls.push({ command, args });

      if (command === "space.new") created = true;

      return null;
    },
    exec: async (command: string, args: string[]) => {
      if (command === "sh") return { code: 0, stdout: "/Users/remote" };

      if (args[0] === "rev-parse") return { code: 0, stdout: `${folder}\n${folder}/.git` };

      if (args[0] === "show-ref") return { code: 1, stdout: "" };

      if (args[0] === "worktree") return { code: 0, stdout: "" };

      throw new Error(`Unexpected command: ${command} ${args.join(" ")}`);
    },
  }));
  mock.module("gpui-kit", () => ({ View: class {}, div: () => ({}) }));
  mock.module("gpui-base", () => ({
    InputState: { new: () => ({ on: () => {}, focus: () => {}, value: () => "" }) },
    Input: {}, Scrollbar: {}, v_flex: () => ({}), h_flex: () => ({}),
  }));
  mock.module("../home/private_dot_config/herdr-app/mods/my-worktree/shared.js", () => ({ place: () => undefined }));

  spyOn(Date, "now").mockImplementation(() => elapsed);
  spyOn(Math, "random").mockReturnValue(0);

  const cx = {
    timer: { after: () => {} },
    focus_handle: () => ({ focus: () => {} }),
    notify: () => {},
    sleep: async (ms: number) => {
      if (ms <= 0 || elapsed + ms > 15000) throw new Error("Wait exceeded fake clock cap");
      elapsed += ms;
    },
    spawn: (fn: (context: typeof cx) => Promise<void>) => { spawned = fn(cx); },
  };

  return { calls, notifications, cx, completion: () => spawned, elapsed: () => elapsed };
}

afterEach(() => {
  mock.restore();
});

test("remote setup opens in the space that appears after the creation call", async () => {
  // #given
  const host = fixture(1000);
  const { default: Worktree } = await import("../home/private_dot_config/herdr-app/mods/my-worktree/main.js");

  // #when
  new Worktree().init({}, host.cx);
  await host.completion();

  // #then
  expect({ calls: host.calls, notifications: host.notifications }).toEqual({
    calls: [
      { command: "space.new", args: { folder: "/Users/remote/.herdr/worktrees/project/worktree-amber-brook-0000", machine: "mbp2026", tab: undefined, argv: ["claude"] } },
      { command: "tab.new", args: { space: "mbp2026/space-42", folder: "/Users/remote/.herdr/worktrees/project/worktree-amber-brook-0000", argv: ["/Users/remote/.local/bin/herdr-worktree-setup-run", "/Users/remote/.herdr/worktrees/project/worktree-amber-brook-0000", "worktree/amber-brook-0000"], focus: false } },
    ],
    notifications: [],
  });
});

test("remote setup warns once after waiting for a space that never appears", async () => {
  // #given
  const host = fixture(Infinity);
  const { default: Worktree } = await import("../home/private_dot_config/herdr-app/mods/my-worktree/main.js");

  // #when
  new Worktree().init({}, host.cx);
  await host.completion();

  // #then
  expect({ calls: host.calls, notifications: host.notifications, waitedAboutTenSeconds: host.elapsed() >= 9500 && host.elapsed() <= 11000 }).toEqual({
    calls: [
      { command: "space.new", args: { folder: "/Users/remote/.herdr/worktrees/project/worktree-amber-brook-0000", machine: "mbp2026", tab: undefined, argv: ["claude"] } },
    ],
    notifications: [
      { title: "Worktree setup skipped", body: "Created /Users/remote/.herdr/worktrees/project/worktree-amber-brook-0000, but Herdr could not place its setup tab on mbp2026.", level: "warning" },
    ],
    waitedAboutTenSeconds: true,
  });
});
