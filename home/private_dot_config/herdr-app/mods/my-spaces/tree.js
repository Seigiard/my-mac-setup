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
      kind: "repo", repo: origin.repo, machine: space.machine, folder: origin.main,
      name: mainSpace?.name ?? origin.main.split("/").filter(Boolean).at(-1) ?? origin.main,
      main: mainSpace?.id ?? null,
      mainAgents: mainSpace ? agentsBySpace[mainSpace.id] ?? [] : [],
      rows: [],
    };

    for (const candidate of repo.spaces) {
      if (candidate === mainSpace) continue;
      const rowAgents = agentsBySpace[candidate.id] ?? [];
      group.rows.push(rowAgents.length === 1
        ? { kind: "agent", space: candidate.id, agent: rowAgents[0] }
        : { kind: "worktree", space: candidate.id, agents: rowAgents });
    }

    groups.push(group);
  }

  return groups;
}

export function needsYou(agents) {
  return ["blocked", "done"].flatMap((status) =>
    agents.filter((agent) => agent.status === status).map((agent) => agent.address));
}
