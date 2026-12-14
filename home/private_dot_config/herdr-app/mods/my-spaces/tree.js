export function buildSidebar(spaces, agentsBySpace) {
  const repos = new Map();

  for (const [index, space] of spaces.entries()) {
    if (!space.origin) continue;

    let repo = repos.get(space.origin.repo);

    if (!repo) {
      repo = { first: index, mainIndex: null, spaces: [] };
      repos.set(space.origin.repo, repo);
    }

    repo.spaces.push(space);

    if (!space.origin.linked && repo.mainIndex === null) repo.mainIndex = index;
  }

  const groups = [];

  for (const [index, space] of spaces.entries()) {
    const agents = agentsBySpace[space.id] ?? [];
    const origin = space.origin;

    if (!origin) {
      groups.push({ kind: "space", space: space.id, agents });
      continue;
    }

    const repo = repos.get(origin.repo);

    const position = repo.mainIndex ?? repo.first;

    if (index !== position) continue;

    const mainSpace = repo.spaces.find((candidate) => !candidate.origin.linked);

    const group = {
      kind: "repo",
      repo: origin.repo,
      machine: space.machine,
      folder: origin.main,
      name: mainSpace?.name ?? origin.main.split("/").filter(Boolean).at(-1) ?? origin.main,
      main: mainSpace?.id ?? null,
      mainAgents: mainSpace ? (agentsBySpace[mainSpace.id] ?? []) : [],
      rows: [],
    };

    for (const candidate of repo.spaces) {
      if (candidate === mainSpace) continue;
      const rowAgents = agentsBySpace[candidate.id] ?? [];
      group.rows.push(
        rowAgents.length === 1
          ? { kind: "agent", space: candidate.id, agent: rowAgents[0] }
          : { kind: "worktree", space: candidate.id, agents: rowAgents },
      );
    }

    groups.push(group);
  }

  return groups;
}

export function needsYou(agents) {
  return ["blocked", "done"].flatMap((status) => agents.filter((agent) => agent.status === status).map((agent) => agent.address));
}

// The same groups with working agents first: inside a space, and among a
// repository's rows. The order is otherwise kept.
export function workingFirst(groups, isWorking) {
  const first = (list, working) => [...list.filter(working), ...list.filter((item) => !working(item))];
  const agentsFirst = (agents) => first(agents, isWorking);

  return groups.map((group) => {
    if (group.kind === "space") return { ...group, agents: agentsFirst(group.agents) };

    const rows = group.rows.map((row) => (row.kind === "agent" ? row : { ...row, agents: agentsFirst(row.agents) }));

    return {
      ...group,
      mainAgents: agentsFirst(group.mainAgents),
      rows: first(rows, (row) => (row.kind === "agent" ? isWorking(row.agent) : row.agents.some(isWorking))),
    };
  });
}

// What the sidebar shows for a terminal an agent started. An error counts as
// blocked; done is the parent's news, so it shows as idle. A terminal that
// reports no status and isn't an agent is a command the agent is running.
export function childStatus(status, isAgent) {
  if (status === "blocked" || status === "error") return "blocked";

  if (status === "working") return "working";

  return status || isAgent ? "idle" : "command";
}

export function setupFailed(marker) {
  const line = marker?.split("\n", 1)[0]?.trim() ?? "";
  const match = /^done (-?\d+)\s+\S.*$/.exec(line);

  return Boolean(match && Number(match[1]) !== 0);
}
