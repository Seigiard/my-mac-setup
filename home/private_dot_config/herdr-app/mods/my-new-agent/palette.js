export function paletteRows(spaces, origins, query, current) {
  const rows = [];
  const repos = new Map();
  let currentKey = null;

  for (const space of spaces) {
    const origin = origins[space.id];

    if (!origin) {
      rows.push({ kind: "space", key: space.id, name: space.name, machine: space.machine, folder: space.folder, space: space.id });

      if (space.id === current) currentKey = space.id;
      continue;
    }

    let row = repos.get(origin.repo);

    if (!row) {
      row = { kind: "repo", key: origin.repo, name: origin.main.replace(/\\/g, "/").split("/").filter(Boolean).pop() ?? "", machine: space.machine, folder: origin.main, main: null };
      repos.set(origin.repo, row);
      rows.push(row);
    }

    if (!origin.linked && row.main === null) {
      row.main = space.id;
      row.name = space.name;
    }

    if (space.id === current) currentKey = origin.repo;
  }

  rows.sort((a, b) => a.machine === b.machine ? 0 : a.machine === null ? -1 : b.machine === null ? 1 : a.machine.localeCompare(b.machine));
  const needle = query.trim().toLowerCase();
  const filtered = rows.filter(row => !needle || row.name.toLowerCase().includes(needle) || (row.folder ?? "").toLowerCase().includes(needle));
  const selected = filtered.findIndex(row => row.key === currentKey);

  return { rows: filtered, selected: filtered.length ? Math.max(0, selected) : -1 };
}

export function startPlan(row, mode, claude, sandbox = "host", launcher) {
  if (sandbox === "nono") claude = [launcher, ...claude];

  if (row.kind === "space") {
    if (mode === "worktree") return { kind: "worktree", props: { space: row.space, argv: claude } };

    const args = { space: row.space, argv: claude };

    if (row.folder) args.folder = row.folder;

    return { kind: "run", command: "tab.new", args };
  }

  if (mode === "worktree") return { kind: "worktree", props: { folder: row.folder, machine: row.machine, argv: claude } };

  if (row.main !== null) return { kind: "run", command: "tab.new", args: { space: row.main, folder: row.folder, argv: claude } };

  return { kind: "run", command: "space.new", args: { folder: row.folder, machine: row.machine ?? "", argv: claude } };
}

export function nextSandbox(choice) {
  return { auto: "nono", nono: "host", host: "auto" }[choice];
}

export function sandboxFor(row, mode, choice) {
  if (row?.machine) return "host";

  return choice === "auto" ? (mode === "worktree" ? "nono" : "host") : choice;
}
