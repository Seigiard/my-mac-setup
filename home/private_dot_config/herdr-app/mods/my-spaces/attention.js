// Which status the agents list shows. Herdr turns `blocked` and `done` into
// `idle` once the agent is viewed, so the list would drop it under the pointer.
// An agent keeps its attention status while it has focus. Herdr cannot say
// whether a question was answered: an agent that was `blocked` still asks until
// it works again. A mark lasts until the agent is opened and left.
export function createAttention(saved) {
  const unread = new Set(Array.isArray(saved?.unread) ? saved.unread : []);
  const asking = new Set(Array.isArray(saved?.asking) ? saved.asking : []);
  const statuses = new Map();
  let held = null;
  let focused = null;
  let observed = false;

  function observe(list) {
    const current = list.find((agent) => agent.focused);
    const same = current && current.address === held?.address;
    const wasUnread = current && unread.has(current.address);
    // Herdr can turn `done` into `idle` in the same update that reports the focus.
    const wasDone = current && statuses.get(current.address) === "done";

    for (const agent of list) {
      statuses.set(agent.address, agent.status);

      if (agent.status === "blocked") asking.add(agent.address);
      else if (agent.status === "working" || agent.status === "done") asking.delete(agent.address);
    }

    if (observed && current && current.address !== focused) unread.delete(current.address);

    if (!same || current.status !== "idle") {
      const opened = current?.status === "idle" ? (wasUnread ? "blocked" : wasDone ? "done" : "idle") : current?.status;

      held = current ? { address: current.address, status: opened } : null;
    }

    focused = current?.address ?? null;

    if (list.length > 0) observed = true;
  }

  function statusOf(agent) {
    if (unread.has(agent.address) || asking.has(agent.address)) return "blocked";

    const heldStatus = agent.address === held?.address && agent.status === "idle" ? held.status : null;

    return heldStatus === "blocked" || heldStatus === "done" ? heldStatus : agent.status;
  }

  function toggleUnread(address) {
    if (unread.has(address)) {
      unread.delete(address);
    }
    else if (asking.has(address) && statuses.get(address) !== "blocked") {
      asking.delete(address);

      if (held?.address === address && held.status === "blocked") held = null;
    }
    else unread.add(address);
  }

  function isUnread(address) {
    return unread.has(address) || (asking.has(address) && statuses.get(address) !== "blocked");
  }

  function snapshot() {
    return {
      unread: [...unread].sort(),
      asking: [...asking].sort(),
    };
  }

  return { observe, statusOf, toggleUnread, isUnread, snapshot };
}
