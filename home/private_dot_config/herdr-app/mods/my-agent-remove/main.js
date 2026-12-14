import { View, div } from "gpui-kit";
import { agents, terminals, spaces, panes, exec, run, shared, setShared, props, closeOverlay, openOverlay, notify } from "herdr";
import { agentTask, place } from "./shared.js";
import { removalLine, removalPlan } from "./removal.js";

const KEY = "my-agent-remove.request";

// A request that Cancel left behind dies with this; nothing clears it at Cancel.
const REQUEST_LIFE = 60000;

async function git(cwd, args, on) {
  const result = await exec("git", args, { cwd, on });

  if (result.code !== 0) throw new Error((result.stderr || result.stdout || `git ${args.join(" ")} failed`).trim());

  return (result.stdout ?? "").trim();
}

async function factsFor(address) {
  const all = agents();
  const agent = all.find((a) => a.address === address);
  const space = spaces().find((s) => s.id === agent?.space);

  if (!agent || !space || !agent.pane) throw new Error("Agent or its space is no longer available.");
  const terms = terminals();
  const terminal = terms.find((t) => t.address === address);
  const byAddress = new Map(terms.map((t) => [t.address, t]));
  const listed = new Set(all.map((a) => a.address));
  const others = all.filter((a) => a.space === space.id && a.address !== address && !listed.has(byAddress.get(a.address)?.parent)).length;

  const facts = {
    title: agentTask({ ...agent, ...terminal }) || address,
    pane: agent.pane,
    space: space.id,
    on: space.machine,
    linked: false,
    top: null,
    main: null,
    branch: null,
    commits: 0,
    files: 0,
    others,
  };

  const folder = place(space, panes());

  if (!folder) return facts;

  const paths = await exec("git", ["rev-parse", "--show-toplevel", "--path-format=absolute", "--git-common-dir", "--git-dir"], {
    cwd: folder,
    on: space.machine,
  });

  if (paths.code !== 0) {
    if (/not a git repository/i.test(paths.stderr ?? "")) return facts;

    throw new Error((paths.stderr || paths.stdout || "Couldn't check the repository.").trim());
  }

  const [top, common, gitDir] = (paths.stdout ?? "").trim().split("\n");

  if (!top || !common || !gitDir) throw new Error("Git did not return checkout paths.");
  const main = common.endsWith("/.git") ? common.slice(0, -5) : common;
  const branch = await git(top, ["branch", "--show-current"], space.machine);
  const commits = await git(top, ["rev-list", "--count", "HEAD", "--not", "--remotes"], space.machine);
  const files = await git(top, ["status", "--porcelain", "--untracked-files=all"], space.machine);

  // The checkout is the one the space's first terminal is in. It goes only when the space
  // was opened on it: a terminal that changed folder into another checkout must not take
  // that checkout, or this space, away. A submodule has its own git dir but is no worktree.
  const slashed = (path) => (path ?? "").replace(/\\/g, "/").replace(/\/+$/, "");
  const own = slashed(space.folder) === slashed(top);

  return {
    ...facts,
    top,
    main,
    linked: gitDir !== common && own,
    branch: branch || null,
    commits: Number(commits),
    files: files ? files.split("\n").length : 0,
  };
}

export default class AgentRemove extends View {
  init(_props, cx) {
    const p = props() ?? {};

    cx.spawn(async () => {
      const ask = (address, facts, title) => {
        setShared(KEY, { address, line: removalLine(facts), at: Date.now() });
        closeOverlay(p.overlay);
        openOverlay({
          mod: "confirm",
          kind: "dialog",
          width: 440,
          height: 200,
          props: { title, detail: removalLine(facts), command: { name: "mod.open", args: { name: "my-agent-remove" } } },
        });
      };

      try {
        if (p.address) {
          setShared(KEY, null);
          ask(p.address, await factsFor(p.address), "Remove agent?");

          return;
        }

        const request = shared(KEY);

        setShared(KEY, null);

        if (request && Date.now() - request.at > REQUEST_LIFE)
          throw new Error("The confirmation is older than a minute. Nothing was removed; choose Remove agent… again.");

        if (request) {
          // The dialog can stay open while the agent works. Read the checkout again, and
          // ask again when what would be lost is no longer what the dialog said.
          const facts = await factsFor(request.address);

          if (removalLine(facts) !== request.line) {
            ask(request.address, facts, "The checkout changed. Remove agent?");

            return;
          }

          for (const step of removalPlan(facts).steps) {
            const name = step.run ?? `git ${step.git.join(" ")}`;

            try {
              if (step.run) await run(step.run, step.args);
              else await git(step.cwd, step.git, facts.on);
            } catch (error) {
              throw new Error(`${name}: ${String(error.message ?? error)}`);
            }
          }
        }
      } catch (error) {
        notify({ title: "Couldn't remove agent", body: String(error.message ?? error), level: "error" });
      }

      closeOverlay(p.overlay);
    });
  }

  render() {
    return div();
  }
}
