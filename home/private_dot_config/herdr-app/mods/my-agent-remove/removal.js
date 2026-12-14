export function removalPlan(facts) {
  if (!facts.linked || facts.others > 0) return { kind: "agent", steps: [{ run: "pane.close", args: { pane: facts.pane } }] };

  const steps = [
    { run: "space.close", args: { id: facts.space, confirmed: true } },
    { git: ["worktree", "remove", "--force", facts.top], cwd: facts.main },
  ];

  if (facts.branch) steps.push({ git: ["branch", "-D", facts.branch], cwd: facts.main });

  return { kind: "worktree", steps };
}

export function removalLine(facts) {
  const start = `Stops "${facts.title}"`;

  if (removalPlan(facts).kind === "agent") {
    if (facts.linked && facts.others > 0)
      return `${start}. ${facts.others} other agent${facts.others === 1 ? " runs" : "s run"} in this worktree, so the worktree and its branch stay.`;

    return `${start}. No worktree or branch is removed.`;
  }

  const lost = [
    facts.commits && `${facts.commits} commit${facts.commits === 1 ? "" : "s"}`,
    facts.files && `${facts.files} file${facts.files === 1 ? "" : "s"}`,
  ]
    .filter(Boolean)
    .join(" and ");

  return `${start} and deletes the worktree ${facts.top}${facts.branch ? ` and the branch ${facts.branch}` : ""}.${lost ? ` ${lost} not on origin will be lost.` : ""}`;
}
