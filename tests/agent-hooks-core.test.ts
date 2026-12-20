import { afterEach, describe, expect, test } from "bun:test";
import { chmodSync, cpSync, mkdirSync, mkdtempSync, readdirSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";

const CORE_DIR = process.env.AGENT_HOOKS_CORE_PATH ?? join(import.meta.dir, "../home/dot_local/lib/agent-hooks");

const core: any = await import(join(CORE_DIR, "index.ts"));

const normalize: any = await import(join(CORE_DIR, "normalize.ts"));

const selfcheck: any = await import(join(CORE_DIR, "selfcheck.ts"));

import * as corpus from "./fixtures/agent-hooks/fixtures.ts";
import { OPENCODE_V2_CAPTURED_EVENTS } from "./fixtures/agent-hooks/opencode-v2.ts";

const CLIENTS = ["claude", "opencode", "pi"] as const;

const temporaryPaths: string[] = [];

function temporaryDir(prefix: string): string {
  const dir = mkdtempSync(join(tmpdir(), prefix));
  temporaryPaths.push(dir);

  return dir;
}

afterEach(() => {
  for (const path of temporaryPaths.splice(0)) rmSync(path, { recursive: true, force: true });
});

// --- fixture policies -------------------------------------------------------
//
// U1 ships no real policies, so every registry-driven scenario below runs
// against this injected set. U2 registers the real policies and inherits the
// same coverage without new test code.

const RESERVED_COMMAND = "status=$? && exit $status";

type Invocations = Record<string, number>;

function countingPolicy(policy: any, invocations: Invocations): any {
  invocations[policy.name] = 0;

  return {
    ...policy,
    evaluate: (event: any) => {
      invocations[policy.name] += 1;

      return policy.evaluate(event);
    },
  };
}

function reservedNameGuard(): any {
  return {
    name: "fixture-reserved-guard",
    tools: ["bash"],
    outcomes: ["block"],
    escapeHatch: "fixture-ok:",
    canary: { tool: "bash", payload: { command: RESERVED_COMMAND } },
    evaluate: (event: any) => {
      if (event.command.includes("fixture-ok:")) return undefined;

      if (!event.command.includes("status=")) return undefined;

      return core.block(
        `fixture-reserved-guard: this command assigns to a parameter zsh reserves. ` +
          `Use rc=$? instead, or prefix the command with fixture-ok: to override.`,
      );
    },
  };
}

function contentGuard(): any {
  return {
    name: "fixture-content-guard",
    tools: ["write", "edit"],
    outcomes: ["block"],
    canary: { tool: "write", payload: { filePath: "/repo/tests/a_test.sh", content: "assert_absent x" } },
    evaluate: (event: any) => {
      if (!event.content.includes("assert_absent")) return undefined;

      return core.block(
        `fixture-content-guard: an absence assertion has no oracle here. ` +
          `Assert the capability that remains, or exercise the real transition instead.`,
      );
    },
  };
}

function contextOnlyPolicy(): any {
  return {
    name: "fixture-context-hint",
    tools: ["bash"],
    outcomes: ["context"],
    evaluate: () => core.context("fixture-context-hint: consider the shorter path first."),
  };
}

function throwingPolicy(): any {
  return {
    name: "fixture-throws",
    tools: ["bash"],
    outcomes: ["block"],
    canary: { tool: "bash", payload: { command: RESERVED_COMMAND } },
    evaluate: () => {
      throw new Error("policy blew up on this input");
    },
  };
}

function registryWith(policies: any[]): any {
  return core.createRegistry({ policies });
}

const TEST_REGISTRY = registryWith([reservedNameGuard(), contentGuard(), contextOnlyPolicy()]);

// --- scenario 1: dialect normalization --------------------------------------

// The canonical payload every policy's `evaluate()` reads, spelled out rather
// than taken from `core.emptyPayload()`. Building the expectation from the same
// function the normalizer fills means a field added to one side and never read
// from any dialect arrives on both sides as "", and the loop below stays green
// for a field no client can actually deliver. A new canonical field has to be
// added here and given a dialect fixture before this suite accepts it.
const EMPTY_PAYLOAD = { filePath: "", content: "", command: "", query: "", url: "" };

describe("normalization of the three arg dialects", () => {
  test("every dialect of a fixture normalizes to one canonical payload", () => {
    // #given the shared corpus, written in the wire shapes the shipped adapters read.
    // The whole fixture-to-dialect map first: every assertion below sits inside
    // two nested loops over it, so a corpus that lost a fixture -- or a fixture
    // that lost a client -- would run fewer assertions and stay green.
    expect(corpus.DIALECT_FIXTURES.map((fixture: any) => `${fixture.name}: ${Object.keys(fixture.raw).join(" ")}`)).toEqual([
      "write with content only: claude opencode pi",
      "single edit replacement: claude opencode pi",
      "multi-edit aggregation: claude opencode pi",
      "bash command: claude opencode pi",
      "codex exec command: pi",
      "fff grep query: claude",
      "web fetch url: claude",
    ]);
    // The shipped payload record and the literal above name the same fields.
    expect(Object.keys(core.emptyPayload()).sort()).toEqual(Object.keys(EMPTY_PAYLOAD).sort());

    for (const fixture of corpus.DIALECT_FIXTURES) {
      const expected = { ...EMPTY_PAYLOAD, ...fixture.payload };
      const clients = Object.keys(fixture.raw);

      for (const client of clients) {
        // #when the client's raw event goes through the core normalizer
        const event = normalize.normalizeEvent(client, fixture.raw[client], TEST_REGISTRY);

        // #then the canonical payload and tool kind are identical across dialects
        expect(`${fixture.name}/${client}: ${event?.tool}`).toBe(`${fixture.name}/${client}: ${fixture.tool}`);
        expect(core.payloadOf(event)).toEqual(expected);
      }
    }
  });

  test("a full-file write reaches the policies through content alone", () => {
    // #given a Write-shaped fixture whose text lives only in `content`
    const fixture = corpus.fixture("write with content only");
    expect(Object.keys(fixture.raw).sort()).toEqual([...CLIENTS].sort());

    // #when each dialect is normalized
    const contents = CLIENTS.map((client) => normalize.normalizeEvent(client, fixture.raw[client], TEST_REGISTRY).content);

    // #then all three carry the same non-empty content
    expect(contents[0]).toBe(fixture.payload.content);
    expect(new Set(contents).size).toBe(1);
  });

  test("an unmapped tool or malformed event normalizes to nothing", () => {
    // #given events the registry has no tool mapping for
    const unmapped = { tool_name: "Glob", tool_input: { pattern: "*" } };

    // #when and #then normalization declines rather than inventing an event
    expect(normalize.normalizeEvent("claude", unmapped, TEST_REGISTRY)).toBeUndefined();
    expect(normalize.normalizeEvent("claude", null, TEST_REGISTRY)).toBeUndefined();
    expect(normalize.normalizeEvent("nosuchclient", {}, TEST_REGISTRY)).toBeUndefined();
  });

  for (const [name, raw, tool, payload] of [
    ["shell", OPENCODE_V2_CAPTURED_EVENTS.shell, "bash", { ...EMPTY_PAYLOAD, command: "printf 'shell-control\\n' > shell-effect.txt" }],
    [
      "write",
      OPENCODE_V2_CAPTURED_EVENTS.write,
      "write",
      { ...EMPTY_PAYLOAD, filePath: "/tmp/agent-hooks-v2/write-effect.txt", content: "write-control\n" },
    ],
    [
      "edit",
      OPENCODE_V2_CAPTURED_EVENTS.edit,
      "edit",
      { ...EMPTY_PAYLOAD, filePath: "/tmp/agent-hooks-v2/edit-effect.txt", content: "edit-after\n" },
    ],
    ["nested FFF grep", OPENCODE_V2_CAPTURED_EVENTS.nestedFffGrep, "fff-grep", { ...EMPTY_PAYLOAD, query: "TDD_FFF_CONTROL" }],
  ] as const) {
    test(`the captured V2 ${name} input preserves its canonical policy fields`, () => {
      // #given a native or nested event captured from OpenCode 2.0.28
      // #when it is normalized at the core boundary
      const normalized = normalize.normalizeEvent("opencode", raw, TEST_REGISTRY);

      // #then its V2 tool name and payload reach one exact canonical event
      expect(normalized).toEqual({
        client: "opencode",
        clientToolName: raw.tool,
        tool,
        ...payload,
      });
    });
  }
});

describe("encoded OpenCode events", () => {
  // The selfcheck canary and the parity test obtain their OpenCode event from
  // `encodeEvent`; the reader accepts whatever the writer emits, so only the
  // captured OpenCode 2.0.28 events can say what the wire shape must be.
  for (const [name, tool, payload, expected] of [
    [
      "shell",
      "bash",
      { command: OPENCODE_V2_CAPTURED_EVENTS.shell.input.command },
      {
        tool: OPENCODE_V2_CAPTURED_EVENTS.shell.tool,
        input: { command: OPENCODE_V2_CAPTURED_EVENTS.shell.input.command },
      },
    ],
    [
      "write",
      "write",
      { filePath: OPENCODE_V2_CAPTURED_EVENTS.write.input.path, content: OPENCODE_V2_CAPTURED_EVENTS.write.input.content },
      OPENCODE_V2_CAPTURED_EVENTS.write,
    ],
    [
      "edit",
      "edit",
      { filePath: OPENCODE_V2_CAPTURED_EVENTS.edit.input.path, content: OPENCODE_V2_CAPTURED_EVENTS.edit.input.newString },
      {
        tool: OPENCODE_V2_CAPTURED_EVENTS.edit.tool,
        input: {
          path: OPENCODE_V2_CAPTURED_EVENTS.edit.input.path,
          newString: OPENCODE_V2_CAPTURED_EVENTS.edit.input.newString,
        },
      },
    ],
    [
      "nested FFF grep",
      "fff-grep",
      { query: OPENCODE_V2_CAPTURED_EVENTS.nestedFffGrep.input.query },
      {
        tool: OPENCODE_V2_CAPTURED_EVENTS.nestedFffGrep.tool,
        input: { query: OPENCODE_V2_CAPTURED_EVENTS.nestedFffGrep.input.query },
      },
    ],
  ] as const) {
    test(`the ${name} event is encoded in the wire shape OpenCode 2 sends`, () => {
      // #given a canonical payload for the tool that OpenCode 2.0.28 was captured calling
      // #when it is encoded for opencode against the shipped registry
      const encoded = normalize.encodeEvent("opencode", tool, payload, core.CORE_REGISTRY);

      // #then the tool name and input fields are the ones OpenCode 2 sends
      expect(encoded).toEqual(expected);
    });
  }
});

// --- scenario 2: first deny wins --------------------------------------------

describe("dispatch ordering", () => {
  test("the first deny stops later policies from running", () => {
    // #given two denying policies for the same tool, in declaration order
    const invocations: Invocations = {};

    const deny = (name: string) => ({
      name,
      tools: ["bash"],
      outcomes: ["block"],
      canary: { tool: "bash", payload: { command: RESERVED_COMMAND } },
      evaluate: () => core.block(`${name}: denied. Use a different command instead.`),
    });

    const first = countingPolicy(deny("fixture-deny-first"), invocations);
    const second = countingPolicy(deny("fixture-deny-second"), invocations);
    const registry = registryWith([first, second]);

    // #when a command both would deny is dispatched
    const trace = core.dispatchTraced("claude", corpus.fixture("bash command").raw.claude, {
      registry,
      env: {},
    });

    // #then only the first ran and its reason is the verdict
    expect(trace.decision).toEqual({
      verdict: "block",
      reason: "fixture-deny-first: denied. Use a different command instead.",
    });
    expect(trace.invoked).toEqual(["fixture-deny-first"]);
    expect(invocations["fixture-deny-second"]).toBe(0);
  });
});

// --- scenario 3: fail-open bias, pinned by mutation -------------------------

describe("fail-open bias (R4)", () => {
  // Calibrated by mutation on 2026-09-25: replacing the `decision = ALLOW;`
  // line in runPolicies' catch clause (index.ts) with a block makes this test
  // fail with `Expected: "allow" / Received: "block"`. The mutation is a
  // one-time red-state proof, not a permanent test: a resident copy of it
  // greps index.ts for one exact line and breaks on any harmless re-indent or
  // rename while proving nothing about the shipped core.
  test("a policy that throws yields allow", () => {
    // #given a policy that raises on the event
    const registry = registryWith([throwingPolicy()]);

    // #when it is dispatched
    const decision = core.dispatch("pi", corpus.fixture("bash command").raw.pi, { registry, env: {} });

    // #then the tool call proceeds
    expect(decision).toEqual({ verdict: "allow" });
  });
});

// --- scenario 4: AGENT_HOOKS_DISABLE ----------------------------------------

describe("AGENT_HOOKS_DISABLE (R8)", () => {
  const bashEvent = corpus.fixture("bash command").raw.claude;
  const registry = registryWith([reservedNameGuard()]);

  test("disabling by name skips exactly that policy", () => {
    // #given the policy named in the process environment
    // #when the guarded command is dispatched
    const disabled = core.dispatch("claude", bashEvent, {
      registry,
      env: { AGENT_HOOKS_DISABLE: "fixture-reserved-guard" },
    });

    const other = core.dispatch("claude", bashEvent, {
      registry,
      env: { AGENT_HOOKS_DISABLE: "fixture-content-guard" },
    });

    // #then only the named policy stops enforcing
    expect(disabled.verdict).toBe("allow");
    expect(other.verdict).toBe("block");
  });

  test("an unknown policy name is ignored", () => {
    // #given a name no policy carries
    // #when dispatching
    const decision = core.dispatch("claude", bashEvent, {
      registry,
      env: { AGENT_HOOKS_DISABLE: "no-such-policy, " },
    });

    // #then enforcement is unchanged
    expect(decision.verdict).toBe("block");
  });

  test("the assignment inside the intercepted command disables nothing", () => {
    // #given the disable assignment appearing in the tool call's own command text
    const selfDisabling = {
      tool_name: "Bash",
      tool_input: { command: `AGENT_HOOKS_DISABLE=fixture-reserved-guard ${RESERVED_COMMAND}` },
    };

    // #when it is dispatched with a clean environment
    const decision = core.dispatch("claude", selfDisabling, { registry, env: {} });

    // #then the policy still denies: only the process environment is read
    expect(decision).toEqual({
      verdict: "block",
      reason:
        "fixture-reserved-guard: this command assigns to a parameter zsh reserves. " +
        "Use rc=$? instead, or prefix the command with fixture-ok: to override.",
    });
  });
});

// --- scenario 5: applicability derivation (KTD8) ----------------------------

describe("applicability derivation", () => {
  test("a pair with no applicable policy allows without invoking a policy", () => {
    // #given a registry whose only policy watches bash
    const invocations: Invocations = {};
    const registry = registryWith([countingPolicy(reservedNameGuard(), invocations)]);

    // #when a write event is dispatched
    const trace = core.dispatchTraced("opencode", corpus.fixture("write with content only").raw.opencode, {
      registry,
      env: {},
    });

    // #then the call proceeds and nothing ran
    expect(trace.decision.verdict).toBe("allow");
    expect(trace.invoked).toEqual([]);
    expect(invocations["fixture-reserved-guard"]).toBe(0);
  });

  test("a context-only policy is inapplicable where the outcome is unsupported", () => {
    // #given a policy whose only outcome is context, on a tool every client has
    const invocations: Invocations = {};
    const policy = countingPolicy(contextOnlyPolicy(), invocations);
    const registry = registryWith([policy]);
    const fixture = corpus.fixture("bash command");

    // #when the same command is dispatched through each client
    const decisions = CLIENTS.map((client) => core.dispatch(client, fixture.raw[client], { registry, env: {} }));

    // #then only the profile that supports context runs it at all
    expect(decisions[0].verdict).toBe("context");
    expect(decisions[1].verdict).toBe("allow");
    expect(decisions[2].verdict).toBe("allow");
    expect(invocations["fixture-context-hint"]).toBe(1);
    expect(core.applicableClients(registry, policy)).toEqual(["claude", "codex"]);
  });

  test("the fff grep policy is applicable through every shipped profile", () => {
    // #given a block policy for the fff grep tool
    const policy = {
      name: "fixture-query-guard",
      tools: ["fff-grep"],
      outcomes: ["block"],
      evaluate: () => core.block("fixture-query-guard: unreachable in this test."),
    };

    // #when applicability is derived
    const clients = core.applicableClients(registryWith([policy]), policy);

    // #then each verified spelling is declared statically
    expect(clients).toEqual(["claude", "opencode", "pi"]);
  });
});

// --- scenario 6: cross-client decision parity -------------------------------

describe("cross-client parity (KTD8)", () => {
  test("every multi-client policy yields one verdict and one reason everywhere", () => {
    // #given each registry policy applicable in more than one client
    const registries = [TEST_REGISTRY, core.CORE_REGISTRY];
    const compared: string[] = [];

    for (const registry of registries) {
      for (const policy of registry.policies) {
        const clients = core.applicableClients(registry, policy);

        if (clients.length < 2 || !policy.canary) continue;

        // #when its canary fixture is encoded into each applicable dialect.
        // `encodeEvent` is the writers half feeding the readers half, which
        // cannot adjudicate a wire spelling: a writer and a reader agreeing on
        // `args.cmd` would keep all three decisions identically wrong. That
        // half is owned by the dialect loop above, whose `raw` samples are
        // hand-written per client; here the encoder is only the way to obtain
        // N dialects of one payload, and the assertion is their agreement.
        const decisions = clients.map((client: string) => {
          const raw = normalize.encodeEvent(client, policy.canary.tool, policy.canary.payload, registry);
          expect(raw).toBeDefined();

          return core.dispatch(client, raw, { registry, env: {} });
        });

        // #then the decision object is identical across dialects
        for (const decision of decisions) expect(decision).toEqual(decisions[0]);
        compared.push(`${policy.name}: ${clients.join("/")}`);
      }
    }

    // Which routes were actually compared, not how many: the selection above
    // is a filter, so a policy that lost a client -- or a registry that lost a
    // policy -- drops silently out of the loop and every assertion in it.
    expect(compared).toEqual([
      "fixture-reserved-guard: claude/opencode/pi/codex",
      "fixture-content-guard: claude/opencode/pi",
      "zsh-reserved-name-guard: claude/opencode/pi/codex",
      "fff-grep-guard: claude/opencode/pi",
      "protected-paths-guard: claude/opencode/pi/codex",
      "worktree-setup-guard: claude/opencode/pi/codex",
    ]);
  });
});

// --- scenario 7: reason contract (R9) ---------------------------------------

// R9: a denial names a concrete alternative action. For a policy with an
// escape hatch that is the hatch token; for one without, it is the literal
// alternative its reason must carry. A block-capable policy missing from this
// map reports `alternative=unlisted` and fails the exact list below, so a new
// policy has to declare its alternative here rather than inherit a pass.
const R9_ALTERNATIVES = {
  "fixture-reserved-guard": "fixture-ok:",
  "fixture-content-guard": "Assert the capability that remains",
  "zsh-reserved-name-guard": "zsh-ok:",
  "fff-grep-guard": "Pick one: search a single identifier",
  "protected-paths-guard": "give the user the exact command",
  "worktree-setup-guard": "mise exec -- make setup",
};

describe("reason contract (R9)", () => {
  // The exact reason text of every shipped policy is owned by the corpus loop
  // below. What R9 adds here is the two properties that hold for any policy:
  // the reason opens with the policy's own name, and a policy that declares an
  // escape hatch repeats that token in the reason it denies with.
  test("every block-capable policy names itself and repeats its escape hatch", () => {
    // #given the block-capable policies of each registry
    const registries = [TEST_REGISTRY, core.CORE_REGISTRY];
    const observed: string[] = [];

    for (const registry of registries) {
      for (const policy of registry.policies) {
        if (!core.isBlockCapable(policy)) continue;
        const canary = policy.canary ?? { tool: "no-canary-declared", payload: {} };

        for (const client of core.applicableClients(registry, policy)) {
          const raw = normalize.encodeEvent(client, canary.tool, canary.payload, registry);

          // #when the known-bad canary is dispatched
          const decision = core.dispatch(client, raw, {
            registry,
            env: {},
            setup: policy.canarySetup,
          });

          // #then every route denies, names itself, and names its alternative
          const alternative = R9_ALTERNATIVES[policy.name];

          const named = alternative === undefined ? "unlisted" : String(decision.reason?.includes(alternative));

          observed.push(
            `${policy.name}@${client}: ${decision.verdict}` +
              ` prefixed=${decision.reason?.startsWith(`${policy.name}:`)}` +
              ` alternative=${named}`,
          );
        }
      }
    }

    expect(observed).toEqual([
      "fixture-reserved-guard@claude: block prefixed=true alternative=true",
      "fixture-reserved-guard@opencode: block prefixed=true alternative=true",
      "fixture-reserved-guard@pi: block prefixed=true alternative=true",
      "fixture-reserved-guard@codex: block prefixed=true alternative=true",
      "fixture-content-guard@claude: block prefixed=true alternative=true",
      "fixture-content-guard@opencode: block prefixed=true alternative=true",
      "fixture-content-guard@pi: block prefixed=true alternative=true",
      "zsh-reserved-name-guard@claude: block prefixed=true alternative=true",
      "zsh-reserved-name-guard@opencode: block prefixed=true alternative=true",
      "zsh-reserved-name-guard@pi: block prefixed=true alternative=true",
      "zsh-reserved-name-guard@codex: block prefixed=true alternative=true",
      "fff-grep-guard@claude: block prefixed=true alternative=true",
      "fff-grep-guard@opencode: block prefixed=true alternative=true",
      "fff-grep-guard@pi: block prefixed=true alternative=true",
      "protected-paths-guard@claude: block prefixed=true alternative=true",
      "protected-paths-guard@opencode: block prefixed=true alternative=true",
      "protected-paths-guard@pi: block prefixed=true alternative=true",
      "protected-paths-guard@codex: block prefixed=true alternative=true",
      "worktree-setup-guard@claude: block prefixed=true alternative=true",
      "worktree-setup-guard@opencode: block prefixed=true alternative=true",
      "worktree-setup-guard@pi: block prefixed=true alternative=true",
      "worktree-setup-guard@codex: block prefixed=true alternative=true",
    ]);
  });
});

// --- scenario 8: layering (KTD1) --------------------------------------------

const CLIENT_NAME_PATTERN = /\b(claude|opencode|pi|codex)\b/i;

function policyModules(dir: string): string[] {
  return readdirSync(dir, { withFileTypes: true, recursive: true })
    .filter((entry: any) => entry.isFile() && entry.name.endsWith(".ts"))
    .map((entry: any) => join(entry.parentPath ?? entry.path ?? dir, entry.name));
}

function clientNameViolations(dir: string): string[] {
  return policyModules(dir).filter((path) => CLIENT_NAME_PATTERN.test(readFileSync(path, "utf8")));
}

describe("layering (KTD1)", () => {
  // Control, not coverage: the unit under test here is this file's own
  // `clientNameViolations` helper. It exists so that the empty result of the
  // next test is a discriminating verdict rather than a scanner that reports
  // nothing whatever it reads.
  test("the scan detects a policy module that names a client", () => {
    // #given one compliant and one offending policy module
    const dir = temporaryDir("agent-hooks-layering-");
    writeFileSync(join(dir, "clean.ts"), "export const policy = { name: 'x', tools: ['bash'] };\n");
    writeFileSync(join(dir, "leaky.ts"), "// only applies on OpenCode\nexport const policy = {};\n");

    // #when the directory is scanned
    const violations = clientNameViolations(dir);

    // #then exactly the offender is reported
    expect(violations.map((path) => path.endsWith("leaky.ts"))).toEqual([true]);
  });

  // A layering lint over source text, not a behavior test: the literal shape
  // *is* the contract KTD1 states. Its two known limits: `\bpi\b` also flags a
  // harmless mention in a comment, and client knowledge spelled without the
  // word (a tool name such as `mcp__fff__grep`) passes. It belongs with
  // `make lint` rather than here once shellcheck gains a TypeScript sibling.
  test("no shipped policy module references a client", () => {
    // #given the core's policy directory
    const dir = join(CORE_DIR, "policies");
    expect(policyModules(dir).length).toBeGreaterThan(0);

    // #when it is scanned
    // #then nothing names a client: client knowledge lives in the registry only
    expect(clientNameViolations(dir)).toEqual([]);
  });
});

// --- scenario 9: selfcheck ---------------------------------------------------

describe("selfcheck canary", () => {
  test("a live route blocks and a dead one is reported as a failure", () => {
    // #given one policy that enforces and one whose canary no longer trips it
    const live = reservedNameGuard();

    const dead = {
      ...contentGuard(),
      name: "fixture-dead-route",
      evaluate: () => undefined,
    };

    // #when the registry-derived canaries run
    const results = selfcheck.runCanaries(registryWith([live, dead]));

    // #then every route of the live policy blocks and every dead route is named
    expect(results.map((result: any) => `${result.policy}@${result.client}: ${result.ok} ${result.detail}`)).toEqual([
      "fixture-reserved-guard@claude: true blocked",
      "fixture-reserved-guard@opencode: true blocked",
      "fixture-reserved-guard@pi: true blocked",
      "fixture-reserved-guard@codex: true blocked",
      "fixture-dead-route@claude: false expected block, got allow",
      "fixture-dead-route@opencode: false expected block, got allow",
      "fixture-dead-route@pi: false expected block, got allow",
    ]);
  });

  test("a session-level disable cannot make a dead route look alive", () => {
    // #given the selfcheck process itself running with the policy disabled
    const registry = registryWith([reservedNameGuard()]);
    const previous = process.env.AGENT_HOOKS_DISABLE;
    process.env.AGENT_HOOKS_DISABLE = "fixture-reserved-guard";

    try {
      // #when the canaries run, and the same event is dispatched with the
      // process environment the canary deliberately ignores
      const results = selfcheck.runCanaries(registry);

      const withProcessEnv = core.dispatch("claude", corpus.fixture("bash command").raw.claude, {
        registry,
        env: process.env,
      });

      // #then the disable was live in this process, and the canary blocked anyway
      expect(withProcessEnv).toEqual({ verdict: "allow" });
      expect(results.map((result: any) => `${result.policy}@${result.client}: ${result.ok} ${result.detail}`)).toEqual([
        "fixture-reserved-guard@claude: true blocked",
        "fixture-reserved-guard@opencode: true blocked",
        "fixture-reserved-guard@pi: true blocked",
        "fixture-reserved-guard@codex: true blocked",
      ]);
    } finally {
      if (previous === undefined) delete process.env.AGENT_HOOKS_DISABLE;
      else process.env.AGENT_HOOKS_DISABLE = previous;
    }
  });
});

describe("selfcheck loaded-identity markers (KTD5)", () => {
  const DEPLOYED = "deployedhash000";
  const OLD = "oldhash111";
  const alive = (pids: number[]) => (pid: number) => pids.includes(pid);
  const start = (pid: number) => `start-${pid}`;

  function inspect(stateDir: string, isAlive: (pid: number) => boolean, getProcessStart = start) {
    return selfcheck.inspectIdentity({
      stateDir,
      deployedHash: DEPLOYED,
      clients: ["claude", "opencode", "pi"],
      markerlessClients: ["claude"],
      isAlive,
      getProcessStart,
    });
  }

  function statusOf(report: any, client: string) {
    return report.clients.find((entry: any) => entry.client === client);
  }

  test("a reused live PID cannot lend its identity to an old marker", () => {
    // #given a marker naming a different start of a PID that is alive now
    const stateDir = temporaryDir("agent-hooks-state-");
    const marker = selfcheck.writeMarker("opencode", { stateDir, hash: DEPLOYED });
    writeFileSync(
      join(stateDir, readdirSync(stateDir)[0]),
      JSON.stringify({
        ...marker,
        processStartedAt: "Mon Jan  1 00:00:00 2001",
      }),
    );

    // #when the actual OS process identity is inspected
    const report = selfcheck.inspectIdentity({ stateDir, deployedHash: DEPLOYED });

    // #then the old marker proves no live OpenCode session
    expect(statusOf(report, "opencode")).toEqual({
      client: "opencode",
      status: "unknown",
      live: [],
      stale: [],
      uncertain: [],
    });
  });

  test("startup collects a marker whose PID now belongs to a different process", () => {
    // #given an old marker under a live parent's PID
    const stateDir = temporaryDir("agent-hooks-state-");
    writeFileSync(
      join(stateDir, `opencode-${process.ppid}.json`),
      JSON.stringify({
        client: "opencode",
        pid: process.ppid,
        hash: OLD,
        processStartedAt: "Mon Jan  1 00:00:00 2001",
        identityFormat: "ps-lstart-c-utc-v1",
      }),
    );

    // #when a new session starts
    selfcheck.writeMarker("opencode", { stateDir, hash: DEPLOYED });

    // #then only the new session's marker remains
    expect(selfcheck.readMarkers(stateDir).map((marker: any) => marker.pid)).toEqual([process.pid]);
  });

  test("cleanup cannot delete a replacement session published during the start-time probe", () => {
    // #given an old marker and a replacement that publishes at the cleanup boundary
    const stateDir = temporaryDir("agent-hooks-state-");
    writeFileSync(
      join(stateDir, "opencode-4242.json"),
      JSON.stringify({
        client: "opencode",
        pid: 4242,
        hash: OLD,
        processStartedAt: "old-start",
        identityFormat: "ps-lstart-c-utc-v1",
      }),
    );

    const getProcessStart = (pid: number) => {
      if (pid === 4242) {
        selfcheck.writeMarker("opencode", {
          stateDir,
          pid,
          hash: OLD,
          isAlive: () => true,
          getProcessStart: () => "new-start",
        });

        return "new-start";
      }

      return "writer-start";
    };

    // #when another startup collects the old record after the replacement publishes
    selfcheck.writeMarker("opencode", {
      stateDir,
      pid: 4243,
      hash: DEPLOYED,
      isAlive: () => true,
      getProcessStart,
    });

    // #then both active sessions keep their identity evidence
    expect(
      selfcheck
        .readMarkers(stateDir)
        .map((marker: any) => marker.pid)
        .sort(),
    ).toEqual([4242, 4243]);
  });

  test("restarting replaces the process's own legacy marker with verified evidence", () => {
    // #given an unverifiable record under this process's PID
    const stateDir = temporaryDir("agent-hooks-state-");
    writeFileSync(
      join(stateDir, `opencode-${process.pid}.json`),
      JSON.stringify({
        client: "opencode",
        pid: process.pid,
        hash: OLD,
      }),
    );

    // #when the process publishes its verified identity again
    selfcheck.writeMarker("opencode", { stateDir, hash: DEPLOYED });
    const report = selfcheck.inspectIdentity({ stateDir, deployedHash: DEPLOYED });

    // #then the legacy record no longer masks the current session
    expect(statusOf(report, "opencode").status).toBe("current");
    expect(selfcheck.readMarkers(stateDir).map((marker: any) => marker.pid)).toEqual([process.pid]);
  });

  for (const unavailable of ["legacy", "legacy-format", "unreadable"] as const) {
    test(`${unavailable} start identity is unknown and is not grounds for deletion`, () => {
      // #given a live marker without verifiable start evidence
      const stateDir = temporaryDir("agent-hooks-state-");
      const marker = selfcheck.writeMarker("opencode", { stateDir, hash: DEPLOYED });

      if (unavailable === "legacy") delete marker.processStartedAt;

      if (unavailable === "legacy-format") delete marker.identityFormat;
      writeFileSync(join(stateDir, readdirSync(stateDir)[0]), JSON.stringify(marker));
      const options = unavailable === "unreadable" ? { getProcessStart: () => null } : {};

      // #when another session starts and the report is read
      selfcheck.writeMarker("opencode", { stateDir, pid: process.ppid, hash: DEPLOYED, ...options });
      const report = selfcheck.inspectIdentity({ stateDir, deployedHash: DEPLOYED, ...options });

      // #then missing evidence is neither current nor a deletion authorization
      expect(statusOf(report, "opencode").status).toBe("unknown");
      expect(
        selfcheck
          .readMarkers(stateDir)
          .map((marker: any) => marker.pid)
          .sort(),
      ).toEqual([process.pid, process.ppid].sort());
    });
  }

  test("a real process with a matching start time keeps its stale loaded-core identity", () => {
    // #given a real live session running the old core
    const stateDir = temporaryDir("agent-hooks-state-");
    selfcheck.writeMarker("opencode", { stateDir, hash: OLD });

    // #when the OS confirms the marker's process identity
    const report = selfcheck.inspectIdentity({ stateDir, deployedHash: DEPLOYED });

    // #then it remains stale rather than unknown
    expect(statusOf(report, "opencode").stale.map((marker: any) => marker.pid)).toEqual([process.pid]);
    expect(statusOf(report, "opencode").status).toBe("stale");
  });

  test("an unavailable ps leaves identity unknown without failing selfcheck", () => {
    // #given a valid marker that the OS can normally confirm
    const stateDir = temporaryDir("agent-hooks-state-");
    selfcheck.writeMarker("opencode", { stateDir, hash: OLD });

    // #when a diagnostic process cannot execute ps
    const result = Bun.spawnSync(
      [
        process.execPath,
        "-e",
        `
      const { inspectIdentity } = await import(${JSON.stringify(join(CORE_DIR, "selfcheck.ts"))});
      const report = inspectIdentity({stateDir: ${JSON.stringify(stateDir)}, deployedHash: ${JSON.stringify(DEPLOYED)}});
      console.log(report.clients.find(entry => entry.client === "opencode").status);
    `,
      ],
      { env: { ...process.env, PATH: temporaryDir("agent-hooks-no-ps-") } },
    );

    // #then the probe fails closed for identity without breaking diagnostics
    expect(result.exitCode).toBe(0);
    expect(result.stdout.toString().trim()).toBe("unknown");
  });

  test("a confirmed stale session remains stale beside an unverifiable session", () => {
    // #given one confirmed stale session and one legacy marker
    const stateDir = temporaryDir("agent-hooks-state-");
    selfcheck.writeMarker("opencode", { stateDir, hash: OLD });
    writeFileSync(
      join(stateDir, `opencode-${process.ppid}.json`),
      JSON.stringify({
        client: "opencode",
        pid: process.ppid,
        hash: DEPLOYED,
      }),
    );

    // #when both live processes are inspected
    const report = selfcheck.inspectIdentity({ stateDir, deployedHash: DEPLOYED });

    // #then the unknown session does not hide confirmed core skew
    expect(statusOf(report, "opencode").status).toBe("stale");
    expect(statusOf(report, "opencode").live.map((marker: any) => marker.pid)).toEqual([process.pid]);
  });

  test("starting a session removes dead same-client markers but preserves live and foreign files", async () => {
    // #given a real exited process, a live stale session, and unrelated files
    const stateDir = temporaryDir("agent-hooks-state-");

    const child = Bun.spawn(
      [
        process.execPath,
        "-e",
        `
      const { writeMarker } = await import(${JSON.stringify(join(CORE_DIR, "selfcheck.ts"))});
      writeMarker("opencode", {stateDir: ${JSON.stringify(stateDir)}, hash: ${JSON.stringify(OLD)}});
    `,
      ],
      { stdout: "ignore", stderr: "inherit" },
    );

    expect(await child.exited).toBe(0);
    expect(selfcheck.processIsAlive(child.pid)).toBe(false);
    expect(selfcheck.processStartTime(child.pid)).toBe(null);
    const deadName = `opencode-${child.pid}.json`;
    const liveName = `opencode-${process.ppid}.json`;
    const foreignName = `pi-${child.pid}.json`;

    for (const [name, client, pid] of [
      [deadName, "opencode", child.pid],
      [liveName, "opencode", process.ppid],
      [foreignName, "pi", child.pid],
    ] as const) {
      writeFileSync(
        join(stateDir, name),
        JSON.stringify({
          client,
          pid,
          hash: OLD,
          processStartedAt: selfcheck.processStartTime(pid),
          identityFormat: "ps-lstart-c-utc-v1",
        }),
      );
    }

    writeFileSync(join(stateDir, "opencode-not-a-pid.json"), "foreign data");

    // #when a new session writes its marker
    selfcheck.writeMarker("opencode", { stateDir, hash: DEPLOYED });

    // #then only the dead same-client marker is collected; the live old core stays stale
    expect(
      selfcheck
        .readMarkers(stateDir)
        .map((entry: any) => [entry.client, entry.pid])
        .sort(),
    ).toEqual(
      [
        ["opencode", process.pid],
        ["opencode", process.ppid],
        ["pi", child.pid],
      ].sort(),
    );
    expect(readFileSync(join(stateDir, "opencode-not-a-pid.json"), "utf8")).toBe("foreign data");
    expect(
      statusOf(inspect(stateDir, selfcheck.processIsAlive, selfcheck.processStartTime), "opencode").stale.map((marker: any) => marker.pid),
    ).toEqual([process.ppid]);
  });

  test("failed marker cleanup does not prevent a new session from recording its identity", () => {
    // #given an entry that cannot be unlinked as a file
    const stateDir = temporaryDir("agent-hooks-state-");
    mkdirSync(join(stateDir, "opencode-4242.json"));

    // #when cleanup fails during startup
    selfcheck.writeMarker("opencode", {
      stateDir,
      pid: 4243,
      hash: DEPLOYED,
      isAlive: alive([]),
      getProcessStart: start,
    });

    // #then the new session still has a readable identity marker
    expect(
      selfcheck.readMarkers(stateDir).map(({ client, pid, hash, processStartedAt }: any) => ({
        client,
        pid,
        hash,
        processStartedAt,
      })),
    ).toEqual([{ client: "opencode", pid: 4243, hash: DEPLOYED, processStartedAt: "start-4243" }]);
  });

  test.skipIf(process.getuid?.() === 0)("a non-root session can record identity in a writable but unlistable directory", () => {
    // #given a directory where file creation is allowed but listing is denied
    const stateDir = temporaryDir("agent-hooks-state-");
    chmodSync(stateDir, 0o300);

    try {
      expect(() => readdirSync(stateDir)).toThrow("EACCES");

      // #when startup cannot list old markers for cleanup
      selfcheck.writeMarker("opencode", { stateDir, hash: DEPLOYED });
    } finally {
      chmodSync(stateDir, 0o700);
    }

    // #then the new marker was still recorded
    expect(selfcheck.readMarkers(stateDir).map((marker: any) => [marker.client, marker.pid, marker.hash])).toEqual([
      ["opencode", process.pid, DEPLOYED],
    ]);
  });

  test("no live marker reports unknown, never current", () => {
    // #given a state dir with no markers
    const stateDir = temporaryDir("agent-hooks-state-");

    // #when identity is inspected
    const report = inspect(stateDir, () => true);

    // #then resident clients are unknown and nothing claims to be current.
    // The whole client list rather than a `some(...)` over it: an empty report
    // has no entry claiming to be current either, so the search alone cannot
    // tell "nothing is current" from "nothing was inspected".
    expect(report.clients.map((entry: any) => `${entry.client}: ${entry.status}`)).toEqual([
      "claude: per-call",
      "opencode: unknown",
      "pi: unknown",
    ]);
  });

  test("a live marker older than the deployed core names the stale session", () => {
    // #given one stale and one current live session
    const stateDir = temporaryDir("agent-hooks-state-");
    selfcheck.writeMarker("opencode", { stateDir, pid: 4242, hash: OLD, getProcessStart: start });
    selfcheck.writeMarker("opencode", {
      stateDir,
      pid: 4243,
      hash: DEPLOYED,
      isAlive: alive([4242]),
      getProcessStart: start,
    });
    selfcheck.writeMarker("pi", { stateDir, pid: 4244, hash: DEPLOYED, getProcessStart: start });

    // #when identity is inspected with both processes alive
    const report = inspect(stateDir, alive([4242, 4243, 4244]));

    // #then the stale session is named and the fully current client says so
    expect(statusOf(report, "opencode").status).toBe("stale");
    expect(statusOf(report, "opencode").stale.map((marker: any) => marker.pid)).toEqual([4242]);
    expect(statusOf(report, "pi").status).toBe("current");
  });

  test("a dead process's marker is not evidence", () => {
    // #given a stale marker whose process has exited
    const stateDir = temporaryDir("agent-hooks-state-");
    selfcheck.writeMarker("opencode", { stateDir, pid: 4242, hash: OLD });

    // #when identity is inspected with that pid dead
    const report = inspect(stateDir, alive([]));

    // #then the marker is ignored and the client falls back to unknown
    expect(statusOf(report, "opencode").status).toBe("unknown");
    expect(statusOf(report, "opencode").live).toEqual([]);
    expect(selfcheck.readMarkers(stateDir).map((marker: any) => marker.pid)).toEqual([4242]);
  });

  test("the per-call client is never given a loaded identity", () => {
    // #given a state dir holding no marker for the subprocess client
    const stateDir = temporaryDir("agent-hooks-state-");

    // #when identity is inspected
    const report = inspect(stateDir, () => true);

    // #then it reports per-call rather than borrowing another client's evidence
    expect(statusOf(report, "claude").status).toBe("per-call");
  });

  test("a leftover deployed test corpus does not change the core identity", () => {
    // #given a deployed core without the retired corpus
    const dir = temporaryDir("agent-hooks-hash-");
    cpSync(CORE_DIR, dir, { recursive: true });
    rmSync(join(dir, "fixtures.ts"), { force: true });
    const before = selfcheck.coreHash(dir);

    // #when an older installation leaves its test corpus behind
    writeFileSync(join(dir, "fixtures.ts"), "export const fixtures = ['old corpus'];\n");

    // #then runtime identity stays the same
    expect(selfcheck.coreHash(dir)).toBe(before);
  });

  test("the deployed hash changes when the core changes", () => {
    // #given a copy of the deployed core
    const dir = temporaryDir("agent-hooks-hash-");
    cpSync(CORE_DIR, dir, { recursive: true });
    const before = selfcheck.coreHash(dir);

    // #when one core file changes
    writeFileSync(join(dir, "registry.ts"), `${readFileSync(join(dir, "registry.ts"), "utf8")}\n// drift\n`);

    // #then the identity a marker records differs
    expect(selfcheck.coreHash(dir)).not.toBe(before);
  });
});

describe("selfcheck report", () => {
  for (const [name, processStartedAt, getProcessStart] of [
    ["legacy", undefined, () => "current-start"],
    ["null start", null, () => "current-start"],
    ["empty start", "", () => "current-start"],
    ["malformed start", 42, () => "current-start"],
    ["unreadable start", "recorded-start", () => null],
  ] as const) {
    test(`the report exposes ${name} evidence without treating it as a confirmed session`, () => {
      // #given a live PID whose old-core marker cannot be verified
      const stateDir = temporaryDir("agent-hooks-state-");
      writeFileSync(
        join(stateDir, "opencode-4242.json"),
        JSON.stringify({
          client: "opencode",
          pid: 4242,
          hash: "old-core",
          processStartedAt,
          identityFormat: "ps-lstart-c-utc-v1",
        }),
      );

      // #when JSON and human-readable reports are built
      const report = selfcheck.selfcheck(registryWith([]), {
        stateDir,
        deployedHash: "new-core",
        clients: ["opencode"],
        isAlive: () => true,
        getProcessStart,
      });

      const identity = JSON.parse(JSON.stringify(report)).identity.clients[0];

      // #then unverified evidence is visible, but neither live nor stale is claimed
      expect({
        status: identity.status,
        live: identity.live,
        stale: identity.stale,
        uncertain: identity.uncertain?.map((marker: any) => [marker.pid, marker.hash]),
      }).toEqual({ status: "unknown", live: [], stale: [], uncertain: [[4242, "old-core"]] });
      expect(selfcheck.formatReport(report).split("\n").slice(3)).toEqual([
        "policies: 0",
        "canaries: none registered",
        "loaded identity:",
        "  opencode: unknown — unverified sessions: pid 4242 (old-core)",
        "result: ok",
      ]);
    });
  }

  test("the report shows confirmed stale and unverified evidence together", () => {
    // #given a verified stale session and an unverified legacy record
    const stateDir = temporaryDir("agent-hooks-state-");
    writeFileSync(
      join(stateDir, "opencode-4242.json"),
      JSON.stringify({
        client: "opencode",
        pid: 4242,
        hash: "legacy-core",
      }),
    );
    writeFileSync(
      join(stateDir, "opencode-4243.json"),
      JSON.stringify({
        client: "opencode",
        pid: 4243,
        hash: "confirmed-old-core",
        processStartedAt: "known-start",
        identityFormat: "ps-lstart-c-utc-v1",
      }),
    );

    // #when both kinds of evidence are rendered
    const report = selfcheck.selfcheck(registryWith([]), {
      stateDir,
      deployedHash: "new-core",
      clients: ["opencode"],
      isAlive: () => true,
      getProcessStart: () => "known-start",
    });

    // #then neither evidence class hides the other or changes the confirmed stale status
    expect(selfcheck.formatReport(report).split("\n").slice(3)).toEqual([
      "policies: 0",
      "canaries: none registered",
      "loaded identity:",
      "  opencode: stale — stale sessions: pid 4243 (confirmed-old-core) — unverified sessions: pid 4242 (legacy-core)",
      "result: ok",
    ]);
  });

  test("the JSON entry point exposes the registry the union test consumes", () => {
    // #given the shipped registry
    const snapshot = core.registrySnapshot(core.CORE_REGISTRY);

    // #when the client profiles are read back
    const claude = snapshot.clients.find((entry: any) => entry.client === "claude");

    // #then the whole profile survives the JSON round-trip, spelling for spelling
    expect(JSON.parse(JSON.stringify(snapshot))).toEqual(snapshot);
    expect(claude.tools).toEqual({
      Edit: "edit",
      MultiEdit: "edit",
      Write: "write",
      Bash: "bash",
      mcp__fff__grep: "fff-grep",
      WebFetch: "web-fetch",
    });
    expect(claude.outcomes).toEqual(["block", "context"]);
    expect(snapshot.clients.map((entry: any) => entry.client)).toEqual([...CLIENTS, "codex"]);
  });

  test("the human-readable report names each failing route", () => {
    // #given a registry with one dead route
    const registry = registryWith([{ ...contentGuard(), name: "fixture-dead-route", evaluate: () => undefined }]);

    // #when the report is rendered
    const report = selfcheck.selfcheck(registry, { stateDir: temporaryDir("agent-hooks-state-") });
    const text = selfcheck.formatReport(report);

    // #then the report is not ok and every dead route has its own line.
    // The first three lines carry the core path, the bun version and the
    // deployed hash, which are properties of the machine rather than of the
    // registry under test; everything below them is fixed by this fixture.
    expect(report.ok).toBe(false);
    expect(text.split("\n").slice(3)).toEqual([
      "policies: 1",
      "canaries:",
      "  [FAIL] fixture-dead-route @ claude: expected block, got allow",
      "  [FAIL] fixture-dead-route @ opencode: expected block, got allow",
      "  [FAIL] fixture-dead-route @ pi: expected block, got allow",
      "loaded identity:",
      "  claude: per-call",
      "  opencode: unknown",
      "  pi: unknown",
      "  codex: per-call",
      "result: FAILED",
    ]);
  });
});

// --- scenario 10: the ported policy corpus (U2, KTD3) -----------------------
//
// The fixtures come from the two bashunit suites that predate the port, plus
// the two inline hook rules; the expected strings are transcribed from the
// shipped engines' stdout. Both sides of every comparison below are therefore
// independent of the policy modules under test.

function policyByName(name: string): any {
  const found = core.CORE_REGISTRY.policies.find((policy: any) => policy.name === name);

  if (!found) throw new Error(`policy not registered in CORE_POLICIES: ${name}`);

  return found;
}

function dispatchFixture(fixture: any): any[] {
  const policy = policyByName(fixture.policy);
  const clients = core.applicableClients(core.CORE_REGISTRY, policy);
  expect(clients.length).toBeGreaterThan(0);

  return clients.map((client: string) => {
    const raw = normalize.encodeEvent(client, fixture.tool, fixture.payload, core.CORE_REGISTRY);
    expect(raw).toBeDefined();

    return core.dispatch(client, raw, { registry: core.CORE_REGISTRY, env: {} });
  });
}

// Registry membership is not frozen by a list here: `policyByName` throws for
// every fixture whose policy is missing, the canary test below pins the exact
// block-capable route set, and the applicability test pins webfetch's.
describe("ported policy corpus (KTD3)", () => {
  for (const fixture of corpus.POLICY_FIXTURES) {
    test(fixture.name, () => {
      // #given a fixture translated from the pre-existing corpus
      // #when it is dispatched through every client route the registry derives
      const decisions = dispatchFixture(fixture);

      // #then every route reaches the shipped verdict and the shipped text
      for (const decision of decisions) {
        expect(`${fixture.name}: ${decision.verdict}`).toBe(`${fixture.name}: ${fixture.verdict}`);

        if (fixture.verdict === "block") expect(decision.reason).toBe(fixture.text);

        if (fixture.verdict === "context") expect(decision.text).toBe(fixture.text);
        expect(decision).toEqual(decisions[0]);
      }
    });
  }
});

type ShellDecision = { verdict: string; reason?: string };

type ShellDispatchOptions = { env: Record<string, string>; shell?: string };

function dispatchWithShell(command: string, shell?: string): ShellDecision {
  const options: ShellDispatchOptions = { env: {} };

  if (shell !== undefined) options.shell = shell;

  return core.dispatch("claude", { tool_name: "Bash", tool_input: { command } }, options);
}

describe("zsh reserved names respect the observed shell", () => {
  test("bash allows a status capture while zsh and an unknown shell deny it", () => {
    // #given the status-capture idiom under each possible adapter observation
    const command = "make lint; status=$?; exit $status";

    // #when it enters the core through the Claude shell boundary
    const decisions = [dispatchWithShell(command, "/bin/bash"), dispatchWithShell(command, "/bin/zsh"), dispatchWithShell(command)];

    // #then only the bash execution proceeds, while every assumed zsh reason names that shell
    expect(decisions.map((decision) => decision.verdict)).toEqual(["allow", "block", "block"]);
    expect(decisions.slice(1).map((decision) => decision.reason?.includes("zsh") === true)).toEqual([true, true]);
  });

  test("bash allows commands passed to Herdr tools", () => {
    // #given commands whose arguments may contain names that only zsh reserves
    const commands = [
      'hc send t3 "make test; status=$?"',
      'hc run t3 "make test; status=$?"',
      'hc-run reviewer "read path handling in foo.ts"',
      "herdr-run check -- bash -c 'make test; status=$?; exit $status'",
      "cat > /tmp/x <<'EOF'\nhc exec t3 'status=0'\nEOF",
    ];

    // #when bash dispatches them through the core
    const decisions = commands.map((command) => dispatchWithShell(command, "/bin/bash"));

    // #then the observed bash boundary allows every command
    expect(decisions.map((decision) => decision.verdict)).toEqual(["allow", "allow", "allow", "allow", "allow"]);
  });

  test("zsh denies reserved loop and read variables but preserves its documented bypasses", () => {
    // #given the incident loop, the related zsh forms, and nearby ordinary and bypass controls
    const commands = [
      "for path in a.ts b.ts; do git show HEAD:$path > $path; done",
      "for status; do print -- $status; done",
      "select status in a b; do print -- $status; done",
      "read -r path",
      "while read -r path; do print -- $path; done",
      "for dir in a b; do print -- $dir; done",
      "cat > /tmp/probe.sh <<EOF\nfor path in a b; do print -- $path; done\nEOF",
      "for path in a b; do print -- $path; done # zsh-ok: this runs in bash",
    ];

    // #when the known zsh environment receives every form
    const decisions = commands.map((command) => dispatchWithShell(command, "/bin/zsh"));

    // #then the tied and readonly names deny, while the ordinary name, heredoc, and escape hatch pass
    expect(decisions.map((decision) => decision.verdict)).toEqual(["block", "block", "block", "block", "block", "allow", "allow", "allow"]);
    expect(
      decisions.slice(0, 5).map((decision) => decision.reason?.includes("path") === true || decision.reason?.includes("status") === true),
    ).toEqual([true, true, true, true, true]);
  });

  test("zsh blocks indented and prefixed loop and read variables", () => {
    // #given reserved names behind whitespace and command prefixes, plus nearby safe controls
    const commands = [
      "  for path in a b; do :; done",
      "\tread -r path",
      "IFS= read -r path",
      "{ for path in a b; do :; done; }",
      "(for status in a b; do :; done)",
      "if true; then for path in a; do :; done; fi",
      "  for dir in a b; do :; done",
      "IFS= read -r line",
    ];

    // #when the assumed zsh boundary receives each form
    const decisions = commands.map((command) => dispatchWithShell(command, "/bin/zsh"));

    // #then every reserved form is blocked while the one-name controls pass
    expect(decisions.map((decision) => decision.verdict)).toEqual(["block", "block", "block", "block", "block", "block", "allow", "allow"]);
    expect(
      decisions.slice(0, 6).map((decision) => decision.reason?.includes("path") === true || decision.reason?.includes("status") === true),
    ).toEqual([true, true, true, true, true, true]);
  });

  for (const fixture of corpus.ZSH_QUOTED_DATA_FIXTURES) {
    test(fixture.name, () => {
      // #given a recovered false block, an issue allow-list construction, or an
      // observed executable quoted launcher whose original assignment must deny
      const expected = fixture.verdict === "block" ? { verdict: "block", reason: fixture.text } : { verdict: "allow" };

      // #when both zsh and an absent shell observation dispatch the command
      const decisions = [dispatchWithShell(fixture.payload.command ?? "", "/bin/zsh"), dispatchWithShell(fixture.payload.command ?? "")];

      // #then inert quoted data passes, while real assignments retain their
      // original-line reason under both zsh and absent-shell observations
      expect(decisions).toEqual([expected, expected]);
    });
  }
});

// The protected places are the user's own statement: an agent may remove things
// inside Projects, Documents, worktrees and temporary directories, nowhere else.
describe("protected-paths-guard", () => {
  const CWD = "/Users/dev/Projects/app/src";

  for (const [command, verdict] of [
    ["mv ~/Dropbox /tmp/d", "block"],
    ["mv ~/Dropbox/photos/a.jpg ~/Documents/photos/", "block"],
    ["rm -Rf ~/Library/Caches", "block"],
    ["rm /etc/hosts", "block"],
    ["rm -f /Users/dev/.zshrc", "block"],
    ['rm -f "$HOME/Library/Application Support/x"', "block"],
    ["sudo rm -f /usr/local/bin/x", "block"],
    ["rm -f ~/Projects/../.zshrc", "block"],
    ["rm -f notes.txt ~/.zshrc", "block"],
    ["cd ~/Downloads && rm -f a.zip", "block"],
    ["D=~/Dropbox; mv $D /tmp/d", "block"],
    ["mv ~/Projects/app /tmp/app", "block"],
    ["mv ~/Documents/Notes /tmp/notes", "block"],
    ["rm -f /tmp/claude-501/-project/session", "block"],
    ["rm -f ../../../.zshrc", "block"],
    ["rm -f 2>/dev/null ~/.zshrc", "block"],
    ["rm -f notes.txt &>/dev/null ~/.zshrc", "block"],
    ["mv >/tmp/log ~/Dropbox /tmp/d", "block"],
    ["mv -t /tmp ~/Dropbox", "block"],
    ["cd ~/Downloads; cd /tmp/x; cd - && rm -f a.zip", "block"],
    ["pushd ~/Downloads; rm -f a.zip", "block"],
    ["(cd /tmp/x && ls); rm -f ../../../.zshrc", "block"],
    ["rm -Rf /tmp/Claude-501", "block"],
    ["rm -f notes.txt", "allow"],
    ["rm -f notes.txt > ~/log.txt", "allow"],
    ["(cd /tmp/x && rm -f a.zip); rm -f notes.txt", "allow"],
    ["rm -f ~/Projects/app/notes.txt 2>/dev/null", "allow"],
    ["rm -rf build ~/Documents/Notes/old", "allow"],
    ["rm -rf $UNKNOWN", "allow"],
    ["/bin/rm -rf build", "block"],
    ["command rm -rf build", "block"],
    ["sudo rm -rf build", "block"],
    ["timeout 5 rm -rf build", "block"],
    ["ls | head | xargs rm -rf; ls", "block"],
    ["ls | xargs -n 1 -I {} rm {}", "block"],
    ["ls | xargs -I % rm %", "block"],
    ["sudo -n rm -rf ~/Library/x", "block"],
    ["sudo -n mv -f ~/Dropbox /tmp/d", "block"],
    ["mv -t ~/.scratchpad $D", "block"],
    ["cd ~ && mv $D .scratchpad/d", "block"],
    ["mv ~/.scratchpad/x-1 ~/Projects/app/.scratchpad/x", "allow"],
    ["grm -rf build", "block"],
    ["exec rm -rf build", "block"],
    ["/opt/homebrew/opt/coreutils/libexec/gnubin/rm -rf build", "block"],
    ["unlink notes.txt", "block"],
    ["bash -c 'cd build && rm -rf out'", "block"],
    ["ls | xargs sh -c 'rm \"$@\"' _", "block"],
    ["find . -name x -ok rm {} +", "block"],
    ["find . -type d -exec sh -c 'rm -rf \"$1\"' _ {} +", "block"],
    ["fd -e tmp -x rm", "block"],
    ["find . -name '*.tmp' -delete", "block"],
    ["find $UNKNOWN -type f -delete", "block"],
    ["(cd /tmp/x && ls); find . -delete", "block"],
    ["find /tmp/x -name '*.tmp' -delete", "allow"],
    ["cd /tmp/x && find . \\( -name a -o -name b \\) -delete", "allow"],
    ["zsh -c 'rm -rf build'", "allow"],
    ["eval 'rm -rf build'", "allow"],
    ["\\rm -rf build", "allow"],
    ["bash -c 'echo rm; ls'", "allow"],
    ["find . -name rm -print", "allow"],
    ["exec > /tmp/log 2>&1; rm -rf build", "allow"],
    ["docker run --rm alpine sh -c 'rm -rf /d'", "allow"],
    ["sudo -u root nohup rm -rf build", "block"],
    ["find . -name '*.tmp' -exec rm {} +", "block"],
    ["find . -exec /usr/bin/rm {} +", "block"],
    ["mkdir -p ~/.scratchpad && mv $D ~/.scratchpad/d-$(date +%s)", "block"],
    ['mv "$D" "$HOME/.scratchpad/d"', "block"],
    ["mv out /private/tmp/claude-501/x/scratchpad/out", "allow"],
    ["ls | xargs ~/.local/bin/agent-rm -rf", "allow"],
    ["command -v rm; ls | xargs grep rm x", "allow"],
    ["echo '/bin/rm -rf build'", "allow"],
    ["mv ~/Documents/Notes/a.md ~/Documents/Notes/b.md", "allow"],
    ["mv /tmp/tool ~/.local/bin/tool", "allow"],
    ["rm -f /tmp/claude-501/-project/session/scratchpad/x", "allow"],
    ["rm -f ~/.herdr/worktrees/app/branch/x", "allow"],
    ["mv ~/.scratchpad/x-1 ~/Projects/app/x", "allow"],
    ["cd ~/Downloads && ls; cd /tmp/x && rm -f a.zip", "allow"],
    ["git rm ~/.zshrc; echo rm ~/.zshrc", "allow"],
  ] as const) {
    test(`${verdict}: ${command}`, () => {
      // #given a command started inside a project
      const raw = { tool_name: "Bash", tool_input: { command } };

      // #when it is dispatched through the client whose shell runs agent-rm for rm
      const decision = core.dispatch("claude", raw, { cwd: CWD, env: {} });

      // #then removal outside the listed places, or past agent-rm, is refused
      expect(decision.verdict).toBe(verdict);
    });
  }

  test("Codex delegates Documents cleanup only to the zsh rm function", () => {
    // #given a personal file the managed shell moves to the scratchpad
    const file = "~/Documents/Notes/a.md";

    const dispatch = (shell: string | undefined, command: string) =>
      core.dispatch("codex", { tool_name: "Bash", tool_input: { command } }, { shell, cwd: CWD, env: {} }).verdict;

    // #when the agent invokes the function or the system binary
    const verdicts = [
      dispatch("/bin/zsh", `rm ${file}`),
      dispatch("/bin/zsh", `/bin/rm ${file}`),
      dispatch("/bin/bash", `rm ${file}`),
      dispatch(undefined, `rm ${file}`),
    ];

    // #then only the function can move the file safely
    expect(verdicts).toEqual(["allow", "block", "block", "block"]);
  });

  test("a client that runs commands in bash gets no proxy, so Documents stays protected", () => {
    // #given rm in Documents from the client whose zsh runs agent-rm for rm
    const raw = { tool_name: "Bash", tool_input: { command: "rm -f ~/Documents/Notes/a.md" } };

    // #when it is dispatched from each shell
    const verdicts = ["/bin/zsh", "/bin/bash"].map((shell) => core.dispatch("claude", raw, { shell, env: {} }).verdict);

    // #then only the shell without the proxy refuses
    expect(verdicts).toEqual(["allow", "block"]);
  });

  for (const [command, verdict] of [
    ["rm -f ~/Documents/Notes/a.md", "block"],
    ["cd ~/Documents/Notes && rm a.md", "block"],
    ["mv ~/Documents/Notes/a.md ~/Documents/Notes/b.md", "allow"],
    ["/bin/rm -rf build", "allow"],
  ] as const) {
    test(`${verdict} where rm deletes for good: ${command}`, () => {
      // #given the same command for each client whose shell runs the real rm
      const raws = ["opencode", "pi"].map((client) => [client, normalize.encodeEvent(client, "bash", { command }, core.CORE_REGISTRY)]);

      // #when it is dispatched
      const verdicts = raws.map(([client, raw]) => core.dispatch(client, raw, { cwd: CWD, env: {} }).verdict);

      // #then Documents is protected from deletion too
      expect(verdicts).toEqual([verdict, verdict]);
    });
  }
});

describe("escape hatches (KTD3)", () => {
  test("removing the escape token flips each escaped fixture to a deny", () => {
    // #given the fixture the corpus expects to pass only because it is escaped
    const escaped = [{ fixture: corpus.fixture, name: "zsh/zsh-ok comment releases the command", field: "command", token: "zsh-ok:" }];

    for (const entry of escaped) {
      const original = corpus.POLICY_FIXTURES.find((candidate: any) => candidate.name === entry.name);
      expect(original.verdict).toBe("allow");
      expect(policyByName(original.policy).escapeHatch).toBe(entry.token);

      // #when the escape token alone is replaced by an ordinary word
      const mutated = {
        ...original,
        payload: {
          ...original.payload,
          [entry.field]: original.payload[entry.field].replace(entry.token, "note-only:"),
        },
      };

      const decisions = dispatchFixture(mutated);

      // #then the same content denies, so the token is what admitted it
      for (const decision of decisions) {
        expect(`${entry.name}: ${decision.verdict}`).toBe(`${entry.name}: block`);
        expect(decision.reason).toContain(entry.token);
      }
    }
  });
});

describe("fff-grep-guard fail-open (R4)", () => {
  test("a non-string query reaches the policy as empty text and allows", () => {
    // #given a wire event whose query field is not a string
    const malformed = { tool_name: "mcp__fff__grep", tool_input: { query: 42 } };

    // #when it is dispatched
    const trace = core.dispatchTraced("claude", malformed, {
      registry: core.CORE_REGISTRY,
      env: {},
    });

    // #then the normalizer coerced the number to "" rather than declining the
    // event, the guard still ran on it, and the call proceeds
    expect(trace.invoked).toEqual(["fff-grep-guard"]);
    expect(trace.decision).toEqual({ verdict: "allow" });
  });
});

type SetupState =
  | { status: "absent" }
  | { status: "running"; alive: boolean; elapsedMs: number }
  | { status: "done"; exit: number; alreadyDenied: boolean };

describe("Codex Bash policy routing", () => {
  function dispatchCodex(command: string, setup: SetupState = { status: "absent" }) {
    return core.dispatch(
      "codex",
      { tool_name: "Bash", tool_input: { command } },
      {
        env: {},
        shell: "/bin/zsh",
        cwd: "/Users/dev/Projects/app",
        setup,
      },
    );
  }

  test("a build waits for a running setup while a harmless command proceeds", () => {
    // #given
    const setup: SetupState = { status: "running", alive: true, elapsedMs: 42_900 };
    // #when
    const decisions = [dispatchCodex("make test", setup), dispatchCodex("git status", setup)];
    // #then
    expect(decisions).toEqual([
      { verdict: "block", reason: "worktree-setup-guard: worktree setup is running for 42 s; wait and retry." },
      { verdict: "allow" },
    ]);
  });

  test("a failed setup denies the first build but permits an acknowledged failure", () => {
    // #given
    const first: SetupState = { status: "done", exit: 7, alreadyDenied: false };
    const acknowledged: SetupState = { status: "done", exit: 7, alreadyDenied: true };
    // #when
    const decisions = [dispatchCodex("npm test", first), dispatchCodex("npm test", acknowledged)];
    // #then
    expect(decisions).toEqual([
      {
        verdict: "block",
        reason: "worktree-setup-guard: setup failed with 7; run `mise exec -- make setup`. If that also fails, report and stop.",
      },
      { verdict: "allow" },
    ]);
  });

  test("a five-minute setup produces model-visible context without a block", () => {
    // #given
    const setup: SetupState = { status: "running", alive: true, elapsedMs: 300_000 };
    // #when
    const decision = dispatchCodex("make test", setup);
    // #then
    expect(decision).toEqual({
      verdict: "context",
      text: "worktree-setup-stuck-hint: worktree setup looks stuck after 300 s; the command will run.",
    });
  });

  test("a reserved zsh variable is denied while an ordinary variable proceeds", () => {
    // #given
    const commands = ["status=$?", "rc=$?"];
    // #when
    const decisions = commands.map((command) => dispatchCodex(command));
    // #then
    expect(decisions).toEqual([{ verdict: "block", reason: expect.stringContaining("zsh-reserved-name-guard:") }, { verdict: "allow" }]);
  });

  test("moving a protected directory is denied while a temporary file move proceeds", () => {
    // #given
    const commands = ["mv /usr/local/bin/x /tmp/x", "mv /tmp/a /tmp/b"];
    // #when
    const decisions = commands.map((command) => dispatchCodex(command));
    // #then
    expect(decisions).toEqual([{ verdict: "block", reason: expect.stringContaining("protected-paths-guard:") }, { verdict: "allow" }]);
  });
});

const RUNNING_SETUP: SetupState = { status: "running", alive: true, elapsedMs: 42_900 };

const FAILED_SETUP: SetupState = { status: "done", exit: 7, alreadyDenied: false };

const FAILED_SETUP_REASON =
  "worktree-setup-guard: setup failed with 7; run `mise exec -- make setup`. If that also fails, report and stop.";

function dispatchWithSetup(command: string, setup: SetupState) {
  return core.dispatch("claude", { tool_name: "Bash", tool_input: { command } }, { env: {}, setup });
}

describe("worktree setup gate", () => {
  test("every build command spelling and command segment blocks while setup runs", () => {
    // #given a live setup state and commands whose executable position varies
    const commands = [
      "bun test",
      "bunx vitest",
      "make test",
      "tsc --noEmit",
      "turbo run build",
      "npm test",
      "npx eslint .",
      "CI=1 make test",
      "mise exec -- make test",
      "mise x -- tsc --noEmit",
      "git status; make test",
      "git status && npm test",
      "git status || npx eslint .",
      "git status | turbo run build",
      "git status\nbun test",
      "ls",
      "git status",
      "cat package.json",
    ];

    // #when the core receives each command in its Claude bash transport
    const decisions = commands.map((command) => dispatchWithSetup(command, RUNNING_SETUP));

    // #then every build/test/install/dev entry point blocks and harmless commands remain untouched
    expect(decisions).toEqual([
      { verdict: "block", reason: "worktree-setup-guard: worktree setup is running for 42 s; wait and retry." },
      { verdict: "block", reason: "worktree-setup-guard: worktree setup is running for 42 s; wait and retry." },
      { verdict: "block", reason: "worktree-setup-guard: worktree setup is running for 42 s; wait and retry." },
      { verdict: "block", reason: "worktree-setup-guard: worktree setup is running for 42 s; wait and retry." },
      { verdict: "block", reason: "worktree-setup-guard: worktree setup is running for 42 s; wait and retry." },
      { verdict: "block", reason: "worktree-setup-guard: worktree setup is running for 42 s; wait and retry." },
      { verdict: "block", reason: "worktree-setup-guard: worktree setup is running for 42 s; wait and retry." },
      { verdict: "block", reason: "worktree-setup-guard: worktree setup is running for 42 s; wait and retry." },
      { verdict: "block", reason: "worktree-setup-guard: worktree setup is running for 42 s; wait and retry." },
      { verdict: "block", reason: "worktree-setup-guard: worktree setup is running for 42 s; wait and retry." },
      { verdict: "block", reason: "worktree-setup-guard: worktree setup is running for 42 s; wait and retry." },
      { verdict: "block", reason: "worktree-setup-guard: worktree setup is running for 42 s; wait and retry." },
      { verdict: "block", reason: "worktree-setup-guard: worktree setup is running for 42 s; wait and retry." },
      { verdict: "block", reason: "worktree-setup-guard: worktree setup is running for 42 s; wait and retry." },
      { verdict: "block", reason: "worktree-setup-guard: worktree setup is running for 42 s; wait and retry." },
      { verdict: "allow" },
      { verdict: "allow" },
      { verdict: "allow" },
    ]);
  });

  test("the setup-state matrix preserves the recovery path and fail-open input", () => {
    // #given each normalized state from the setup-status marker contract
    const interrupted: SetupState = { status: "running", alive: false, elapsedMs: 42_900 };
    const stale: SetupState = { status: "running", alive: true, elapsedMs: 300_000 };
    const alreadyDenied: SetupState = { status: "done", exit: 7, alreadyDenied: true };

    // #when the core dispatches ordinary and recovery build commands
    const decisions = [
      dispatchWithSetup("make test", { status: "absent" }),
      dispatchWithSetup("make test", { status: "done", exit: 0, alreadyDenied: false }),
      dispatchWithSetup("make test", FAILED_SETUP),
      dispatchWithSetup("make test", alreadyDenied),
      dispatchWithSetup("mise exec -- make setup", FAILED_SETUP),
      dispatchWithSetup("mise exec -- make setup", RUNNING_SETUP),
      dispatchWithSetup("make test", interrupted),
      dispatchWithSetup("make test", stale),
      core.dispatch(
        "claude",
        { tool_name: "Bash", tool_input: { command: "make test" } },
        {
          env: {},
          setup: { status: "unknown" },
        },
      ),
    ];

    // #then only a live short setup or the first failed marker denies; stale and unknown states do not block
    expect(decisions).toEqual([
      { verdict: "allow" },
      { verdict: "allow" },
      { verdict: "block", reason: FAILED_SETUP_REASON },
      { verdict: "allow" },
      { verdict: "allow" },
      { verdict: "block", reason: "worktree-setup-guard: worktree setup is running for 42 s; wait and retry." },
      {
        verdict: "block",
        reason: "worktree-setup-guard: worktree setup was interrupted; run `mise exec -- make setup`. If that also fails, report and stop.",
      },
      { verdict: "context", text: "worktree-setup-stuck-hint: worktree setup looks stuck after 300 s; the command will run." },
      { verdict: "allow" },
    ]);
  });

  test("only the named recovery command is allowed after setup fails", () => {
    // #given a setup marker that failed before the agent's first build command
    const setup: SetupState = { status: "done", exit: 7, alreadyDenied: false };

    // #when the agent tries a different make command and the named recovery command
    const decisions = [dispatchWithSetup("mise exec -- make test", setup), dispatchWithSetup("mise exec -- make setup", setup)];

    // #then only the command named in the recovery advice proceeds
    expect(decisions).toEqual([{ verdict: "block", reason: FAILED_SETUP_REASON }, { verdict: "allow" }]);
  });

  test("recovery exemption requires every gated segment and permits its output plumbing", () => {
    // #given a failed setup before its first guarded command
    const setup: SetupState = { status: "done", exit: 7, alreadyDenied: false };

    // #when a build is chained with recovery, including through a line continuation, or recovery sends output to a non-gated filter
    const decisions = [
      dispatchWithSetup("npm test; mise exec -- make setup", setup),
      dispatchWithSetup("mise exec -- make setup && \\\nmake test", setup),
      dispatchWithSetup("mise exec -- make setup 2>&1 | tail -40", setup),
    ];

    // #then each chained build receives the failure denial and the usable recovery command proceeds
    expect(decisions).toEqual([
      { verdict: "block", reason: FAILED_SETUP_REASON },
      { verdict: "block", reason: FAILED_SETUP_REASON },
      { verdict: "allow" },
    ]);
  });

  test("plain shell splitting blocks build tokens in quoted, escaped, and heredoc text", () => {
    // #given a live setup and commands with build tokens in contexts the quote-aware scan excludes
    const setup: SetupState = { status: "running", alive: true, elapsedMs: 42_900 };

    // #when the core dispatches each command through the bash boundary
    const decisions = [
      dispatchWithSetup("TEST_FILTER='unit|integration' npm test", setup),
      dispatchWithSetup('echo "a && npm install"', setup),
      dispatchWithSetup("echo a \\&\\& npm install", setup),
      dispatchWithSetup("git commit -F - <<'EOF'\nmake test\nEOF", setup),
    ];

    // #then the conservative gate holds every build token while setup is running
    expect(decisions).toEqual([
      { verdict: "block", reason: "worktree-setup-guard: worktree setup is running for 42 s; wait and retry." },
      { verdict: "block", reason: "worktree-setup-guard: worktree setup is running for 42 s; wait and retry." },
      { verdict: "block", reason: "worktree-setup-guard: worktree setup is running for 42 s; wait and retry." },
      { verdict: "block", reason: "worktree-setup-guard: worktree setup is running for 42 s; wait and retry." },
    ]);
  });

  test("plain shell splitting finds builds after line continuations and comments", () => {
    // #given a live setup and syntax whose quote-aware scanner can treat the build as plain text
    const setup: SetupState = { status: "running", alive: true, elapsedMs: 42_900 };

    // #when a continued or commented line is followed by a build command
    const decisions = [dispatchWithSetup("cd x && \\\nmake test", setup), dispatchWithSetup("echo hi # don't won't\nmake test", setup)];

    // #then the conservative split prevents either form from bypassing the running-setup block
    expect(decisions).toEqual([
      { verdict: "block", reason: "worktree-setup-guard: worktree setup is running for 42 s; wait and retry." },
      { verdict: "block", reason: "worktree-setup-guard: worktree setup is running for 42 s; wait and retry." },
    ]);
  });

  test("shell constructs cannot hide build commands after their executable boundary", () => {
    // #given a live setup and shell constructs followed by executable build commands
    const setup: SetupState = { status: "running", alive: true, elapsedMs: 42_900 };

    // #when the core dispatches heredocs, here-strings, arithmetic, and a single-quoted path
    const decisions = [
      dispatchWithSetup("cat > f <<'EOF'\nx\nEOF\nbun test", setup),
      dispatchWithSetup("cat <<EOF > a\nx\nEOF\nmake test", setup),
      dispatchWithSetup("cat <<-EOF\n\tx\n\tEOF\nmake test", setup),
      dispatchWithSetup("cat <<< 'hello'\nmake test", setup),
      dispatchWithSetup('grep x <<< "$v"\nbun test', setup),
      dispatchWithSetup("echo $((1<<2))\nmake test", setup),
      dispatchWithSetup("echo 'C:\\' ; make test", setup),
    ];

    // #then each executable build command is held while setup is running
    expect(decisions).toEqual([
      { verdict: "block", reason: "worktree-setup-guard: worktree setup is running for 42 s; wait and retry." },
      { verdict: "block", reason: "worktree-setup-guard: worktree setup is running for 42 s; wait and retry." },
      { verdict: "block", reason: "worktree-setup-guard: worktree setup is running for 42 s; wait and retry." },
      { verdict: "block", reason: "worktree-setup-guard: worktree setup is running for 42 s; wait and retry." },
      { verdict: "block", reason: "worktree-setup-guard: worktree setup is running for 42 s; wait and retry." },
      { verdict: "block", reason: "worktree-setup-guard: worktree setup is running for 42 s; wait and retry." },
      { verdict: "block", reason: "worktree-setup-guard: worktree setup is running for 42 s; wait and retry." },
    ]);
  });

  test("unterminated shell constructs fall back to blocking visible build commands", () => {
    // #given a live setup and commands whose quote or heredoc never closes
    const setup: SetupState = { status: "running", alive: true, elapsedMs: 42_900 };

    // #when the core encounters a build command after the incomplete construct
    const decisions = [dispatchWithSetup("echo 'unfinished\nmake test", setup), dispatchWithSetup("cat <<'EOF'\ntext\nbun test", setup)];

    // #then it fails safe by blocking the visible build command
    expect(decisions).toEqual([
      { verdict: "block", reason: "worktree-setup-guard: worktree setup is running for 42 s; wait and retry." },
      { verdict: "block", reason: "worktree-setup-guard: worktree setup is running for 42 s; wait and retry." },
    ]);
  });

  test("the named recovery command is allowed after setup is interrupted", () => {
    // #given a running marker whose process is no longer alive
    const setup: SetupState = { status: "running", alive: false, elapsedMs: 1000 };

    // #when the agent tries the named recovery command and an ordinary build command
    const decisions = [dispatchWithSetup("mise exec -- make setup", setup), dispatchWithSetup("make test", setup)];

    // #then recovery proceeds while the ordinary command tells the agent what to do
    expect(decisions).toEqual([
      { verdict: "allow" },
      {
        verdict: "block",
        reason: "worktree-setup-guard: worktree setup was interrupted; run `mise exec -- make setup`. If that also fails, report and stop.",
      },
    ]);
  });

  test("Claude and Codex receive a stuck setup note", () => {
    // #given a running setup at the five-minute boundary
    const raw = {
      claude: { tool_name: "Bash", tool_input: { command: "make test" } },
      codex: { tool_name: "Bash", tool_input: { command: "make test" } },
      opencode: { tool: "shell", input: { command: "make test" } },
      pi: { toolName: "bash", input: { command: "make test" } },
    };

    const setup: SetupState = { status: "running", alive: true, elapsedMs: 300_000 };

    // #when each adapter dialect enters the core with the same setup state
    const decisions = Object.entries(raw).map(([client, event]) => core.dispatch(client, event, { env: {}, setup }));

    // #then Claude and Codex receive context and all clients allow the command
    expect(decisions).toEqual([
      { verdict: "context", text: "worktree-setup-stuck-hint: worktree setup looks stuck after 300 s; the command will run." },
      { verdict: "context", text: "worktree-setup-stuck-hint: worktree setup looks stuck after 300 s; the command will run." },
      { verdict: "allow" },
      { verdict: "allow" },
    ]);
  });
});

const CONTEXT_ONLY_POLICIES = ["webfetch-markdown-hint", "agent-doc-writing-hint", "worktree-setup-stuck-hint"];

describe("context-only policy applicability (KTD8)", () => {
  test("the hints are the only shipped policies that are not block-capable", () => {
    // #given the shipped registry
    // #when all policies outside the block-capable checks are listed,
    // including context-only policies that declare a canary
    const unobserved = core.CORE_REGISTRY.policies.filter((policy: any) => !core.isBlockCapable(policy)).map((policy: any) => policy.name);

    // #then a context-only policy added to policies/index.ts has to be named
    // here, because nothing else in this suite would notice it shipping
    expect(unobserved).toEqual(CONTEXT_ONLY_POLICIES);
  });

  test("only the setup hint also applies to Codex", () => {
    // #given the shipped registry
    // #when applicability is derived for each context-only policy
    const derived = CONTEXT_ONLY_POLICIES.map((name) => core.applicableClients(core.CORE_REGISTRY, policyByName(name)));

    // #then each profile needs both the tool and the context outcome
    expect(derived).toEqual([["claude"], ["claude"], ["claude", "codex"]]);
  });

  test("a profile that has the tool but not the outcome never runs it", () => {
    // #given a profile carrying a web-fetch spelling but only the block outcome
    const policy = policyByName("webfetch-markdown-hint");
    let calls = 0;

    const counted = {
      ...policy,
      evaluate: (event: any) => {
        calls += 1;

        return policy.evaluate(event);
      },
    };

    const base = core.CORE_REGISTRY.profiles.find((profile: any) => profile.client === "opencode");

    const registry = core.createRegistry({
      policies: [counted],
      profiles: [{ ...base, tools: { ...base.tools, webfetch: "web-fetch" }, outcomes: ["block"] }],
    });

    // #when a hint-worthy url is dispatched there
    const raw = normalize.encodeEvent("opencode", "web-fetch", { url: "https://example.com/docs" }, registry);
    const decision = core.dispatch("opencode", raw, { registry, env: {} });

    // #then the policy never ran and the call proceeds
    expect(decision.verdict).toBe("allow");
    expect(calls).toBe(0);
  });

  // The verdict of every hint fixture is asserted exactly by the corpus loop
  // above; what remains here is the declaration that keeps the policy off the
  // block path — and out of the selfcheck canary set — in the first place.
  test("a hint policy is not block-capable, so it can never deny", () => {
    for (const name of CONTEXT_ONLY_POLICIES) {
      // #given a shipped hint policy
      const policy = policyByName(name);

      // #when its outcomes are read
      // #then block is not among them
      expect(`${name}: ${policy.outcomes.join(",")}`).toBe(`${name}: context`);
      expect(core.isBlockCapable(policy)).toBe(false);
    }
  });
});

// --- scenario 11: selfcheck canary over the shipped policies ----------------

describe("selfcheck canary over the shipped registry (R8)", () => {
  test("every block-capable route of the shipped registry blocks", () => {
    // #given the shipped registry
    // #when its registry-derived canaries run
    const results = selfcheck.runCanaries(core.CORE_REGISTRY);

    // #then every derived route exists and blocks
    expect(results.map((result: any) => `${result.policy}@${result.client}`).sort()).toEqual([
      "fff-grep-guard@claude",
      "fff-grep-guard@opencode",
      "fff-grep-guard@pi",
      "protected-paths-guard@claude",
      "protected-paths-guard@codex",
      "protected-paths-guard@opencode",
      "protected-paths-guard@pi",
      "worktree-setup-guard@claude",
      "worktree-setup-guard@codex",
      "worktree-setup-guard@opencode",
      "worktree-setup-guard@pi",
      "zsh-reserved-name-guard@claude",
      "zsh-reserved-name-guard@codex",
      "zsh-reserved-name-guard@opencode",
      "zsh-reserved-name-guard@pi",
    ]);
    expect(results.filter((result: any) => !result.ok).map((result: any) => `${result.policy}@${result.client}: ${result.detail}`)).toEqual(
      [],
    );
  });

  test("a deliberately broken route is reported as a failure", () => {
    // #given the shipped registry with one policy's evaluation removed
    const broken = core.CORE_REGISTRY.policies.map((policy: any) =>
      policy.name === "zsh-reserved-name-guard" ? { ...policy, evaluate: () => undefined } : policy,
    );

    // #when the canaries run against it
    const results = selfcheck.runCanaries(core.createRegistry({ policies: broken }));

    // #then exactly that policy's routes are named as failures
    const failures = results.filter((result: any) => !result.ok);
    expect(failures.map((result: any) => `${result.policy}@${result.client}`)).toEqual([
      "zsh-reserved-name-guard@claude",
      "zsh-reserved-name-guard@opencode",
      "zsh-reserved-name-guard@pi",
      "zsh-reserved-name-guard@codex",
    ]);
    expect(failures[0].detail).toBe("expected block, got allow");
  });
});
