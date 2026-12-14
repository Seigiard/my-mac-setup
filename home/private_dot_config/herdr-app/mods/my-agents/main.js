import { View, div } from "gpui-kit";
import { agents, terminals, panes, spaces, machines, run, shared, setShared } from "herdr";
import { agentTask } from "./shared.js";

const bare = (address) => address.split("/").pop();

const addressSet = (list) => new Set(list.map(bare));

// A mod-owned tab part is an address (optionally followed by its task), or "~".
const addressPart = (part, addresses) => part === "~" || addresses.has(bare(part.split(": ")[0]));

// Each window spells the addresses its own way; renaming over the other spelling
// would make two windows rename the same tab back and forth.
const sameTabName = (a, b) => {
  const canon = (name) =>
    name
      .split(" · ")
      .map((part) => part.replace(/^[^:\s]*\//, ""))
      .join(" · ");

  return canon(a) === canon(b);
};

// A tab carrying an address is not a person's name: hc-run and other windows use it too.
function handName(tab, program, owned, addresses) {
  if (!tab?.named || tab.name === owned || tab.name === program || tab.name.split(" · ").every((part) => addressPart(part, addresses)))
    return null;

  return tab.name;
}

// One agent's part of a tab name: its address, then its task when available.
function tabNameFor(address, task) {
  return task ? `${address}: ${task}` : address;
}

const TAB_NAMES_KEY = "my-agents.tabNames";

const META_KEY = "my-agents.meta";

function decodeTabName(value) {
  const encoded = JSON.stringify(value);

  if (encoded?.startsWith('"')) return { space: null, machine: null, name: JSON.parse(encoded), migrated: true };

  if (!encoded?.startsWith("{") || Array.isArray(value)) return null;

  const name = JSON.stringify(value.name);
  const space = JSON.stringify(value.space);
  const hasMachine = Object.prototype.hasOwnProperty.call(value, "machine");
  const machine = hasMachine ? JSON.stringify(value.machine) : "null";

  if (!name?.startsWith('"') || !(space === "null" || space?.startsWith('"')) || !(machine === "null" || machine?.startsWith('"')))
    return null;

  return {
    space: space === "null" ? null : JSON.parse(space),
    machine: machine === "null" ? null : JSON.parse(machine),
    name: JSON.parse(name),
    migrated: !hasMachine,
  };
}

export default class Agents extends View {
  init(_props, cx) {
    this.changed = JSON.parse(localStorage.getItem("changed") ?? "{}");
    const storedTabNames = JSON.parse(JSON.stringify(shared(TAB_NAMES_KEY) ?? {}));
    this.tabNames = {};
    const storedTabEntries = JSON.stringify(storedTabNames).startsWith("{") ? Object.entries(storedTabNames) : [];
    this.tabNamesChanged = storedTabEntries.length !== Object.keys(storedTabNames).length;

    for (const [id, value] of storedTabEntries) {
      const decoded = decodeTabName(value);

      if (!decoded) this.tabNamesChanged = true;
      else {
        this.tabNames[id] = { space: decoded.space, machine: decoded.machine, name: decoded.name };

        if (decoded.migrated) this.tabNamesChanged = true;
      }
    }

    this.pendingTabRenames = new Map();
    this.sentTabRenames = new Map();
    this.blockedTabRenames = new Map();
    this.tabRenameFlushQueued = false;
    this.publishedMeta = JSON.stringify(shared(META_KEY) ?? {});
    cx.timer.every(1000, (cx) => this.update(cx));
  }

  publishMeta(list) {
    const meta = Object.fromEntries(list.map((a) => [a.address, { since: this.since(a) || null }]));
    const encoded = JSON.stringify(meta);

    if (encoded === this.publishedMeta) return;
    this.publishedMeta = encoded;
    setShared(META_KEY, meta);
  }

  // Stamps agents whose state changed. Done and idle count as one: looking at a
  // finished agent turns done into idle, and looking isn't the agent doing anything.
  track(list, now) {
    let dirty = false;

    for (const a of list) {
      const s = a.status === "done" ? "idle" : a.status;

      if (this.changed[a.address]?.s === s) continue;
      this.changed[a.address] = { s, at: now };
      dirty = true;
    }

    if (!dirty) return;
    // Gone and old: the list alone is empty right after a start.
    const listed = new Set(list.map((a) => a.address));

    for (const [k, c] of Object.entries(this.changed)) if (!listed.has(k) && now - c.at > 30 * 86400000) delete this.changed[k];
    localStorage.setItem("changed", JSON.stringify(this.changed));
  }

  since(a) {
    return this.changed[a.address]?.at ?? 0;
  }

  syncTabNames(spaceList, paneList, agentList, terminalsByAddress, cx) {
    const tabs = spaceList.flatMap((space) => space.tabs);
    const liveTabs = new Set(tabs.map((tab) => tab.id));
    const tabSpaces = new Map(spaceList.flatMap((space) => space.tabs.map((tab) => [tab.id, space])));

    const readyMachines = new Set(
      machines()
        .filter((machine) => machine.layout === "ready")
        .map((machine) => machine.name ?? null),
    );

    const machineReady = (entry) => readyMachines.has(entry.machine ?? null);

    const agentsByPane = new Map(agentList.map((agent) => [agent.pane, agent]));
    const addresses = addressSet([...terminalsByAddress.keys(), ...agentList.map((agent) => agent.address)]);
    // A tab this mod may rename: unnamed, or named with agent addresses.
    const ours = (tab) => handName(tab, null, this.tabNames[tab.id]?.name, addresses) === null;

    for (const id of Object.keys(this.tabNames)) {
      const space = tabSpaces.get(id);

      if (space) {
        const machine = space.machine ?? null;

        if (this.tabNames[id].space !== space.id || this.tabNames[id].machine !== machine) {
          this.tabNames[id].space = space.id;
          this.tabNames[id].machine = machine;
          this.tabNamesChanged = true;
        }
      } else if (machineReady(this.tabNames[id])) {
        delete this.tabNames[id];
        this.tabNamesChanged = true;
      }
    }

    for (const [id, pending] of this.pendingTabRenames) {
      if (!liveTabs.has(id) && machineReady(pending)) this.pendingTabRenames.delete(id);
    }

    for (const [id, sent] of this.sentTabRenames) {
      const tab = tabs.find((candidate) => candidate.id === id);

      if (!tab) {
        if (machineReady(sent)) this.sentTabRenames.delete(id);
        continue;
      }

      const space = tabSpaces.get(id);
      const machine = space.machine ?? null;

      if (sent.name === "" && (!tab.named || !ours(tab))) {
        delete this.tabNames[id];
        this.tabNamesChanged = true;
        this.sentTabRenames.delete(id);
        this.blockedTabRenames.delete(id);
      } else if (tab.name === sent.name) {
        this.tabNames[id] = { space: space.id, machine, name: sent.name };
        this.tabNamesChanged = true;
        this.sentTabRenames.delete(id);
        this.blockedTabRenames.delete(id);
      } else if (!ours(tab)) this.sentTabRenames.delete(id);
      else {
        sent.renders += 1;

        if (sent.renders >= 20) {
          this.sentTabRenames.delete(id);
          this.blockedTabRenames.set(id, { space: space.id, machine, name: sent.name });
        }
      }
    }

    for (const [id, blocked] of this.blockedTabRenames) {
      const tab = tabs.find((candidate) => candidate.id === id);

      if (!tab) {
        if (machineReady(blocked)) this.blockedTabRenames.delete(id);
        continue;
      }

      const space = tabSpaces.get(id);

      if (tab.name === blocked.name) {
        this.tabNames[id] = { space: space.id, machine: space.machine ?? null, name: blocked.name };
        this.tabNamesChanged = true;
        this.blockedTabRenames.delete(id);
      } else if (!ours(tab)) this.blockedTabRenames.delete(id);
    }

    for (const tab of tabs) {
      const panesInTab = paneList.filter((pane) => pane.tab === tab.id && pane.terminal);
      const agentPanes = panesInTab.filter((pane) => agentsByPane.has(pane.pane));

      const space = tabSpaces.get(tab.id);
      const machine = space.machine ?? null;
      const sent = this.sentTabRenames.get(tab.id);
      const blocked = this.blockedTabRenames.get(tab.id);

      if (!agentPanes.length) {
        if (blocked && blocked.name !== "") this.blockedTabRenames.delete(tab.id);

        if (tab.named && ours(tab) && !sent && (!blocked || blocked.name !== "") && machineReady({ machine })) {
          this.pendingTabRenames.set(tab.id, { space: space.id, machine, name: "" });
        }

        continue;
      }

      const intended = panesInTab
        .map((pane) => {
          const agent = agentsByPane.get(pane.pane);

          if (!agent) return "~";

          return tabNameFor(agent.address, agentTask({ ...agent, ...terminalsByAddress.get(agent.address) }));
        })
        .join(" · ");

      if (blocked && blocked.name !== intended) this.blockedTabRenames.delete(tab.id);

      if (ours(tab) && !sameTabName(tab.name, intended) && !sent && (!blocked || blocked.name !== intended) && machineReady({ machine })) {
        this.pendingTabRenames.set(tab.id, { space: space.id, machine, name: intended });
      }
    }

    this.flushTabRenames(cx);
  }

  flushTabRenames(cx) {
    if (this.tabRenameFlushQueued || (!this.pendingTabRenames.size && !this.tabNamesChanged)) return;

    this.tabRenameFlushQueued = true;
    cx.spawn(async () => {
      const renames = [...this.pendingTabRenames.entries()];
      this.pendingTabRenames.clear();
      let changed = this.tabNamesChanged;
      this.tabNamesChanged = false;

      try {
        for (const [id, pending] of renames) {
          const { name, space, machine } = pending;

          run("tab.rename", { id, name });
          this.sentTabRenames.set(id, { space, machine, name, renders: 0 });
        }

        if (changed) setShared(TAB_NAMES_KEY, this.tabNames);
      } finally {
        this.tabRenameFlushQueued = false;
      }
    });
  }

  update(cx) {
    const list = agents();
    const all = terminals();
    const listed = new Map(list.map((a) => [a.address, a.status]));

    const children = (address) =>
      all
        .filter((terminal) => terminal.parent === address && terminal.state === "live")
        .flatMap((terminal) => [terminal, ...children(terminal.address)]);

    const kids = list.flatMap((agent) =>
      children(agent.address).map((child) => {
        const raw = listed.get(child.address) ?? child.status;

        return { address: child.address, status: raw === "error" ? "blocked" : raw === "done" ? "idle" : raw };
      }),
    );

    const tracked = [...list, ...kids];

    this.track(tracked, Date.now());
    this.syncTabNames(spaces(), panes(), list, new Map(all.map((terminal) => [terminal.address, terminal])), cx);
    this.publishMeta(tracked);
  }

  render(cx) {
    this.update(cx);

    return div();
  }
}
