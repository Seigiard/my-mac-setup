const { execFileSync, spawnSync } = require("node:child_process");

const { join } = require("node:path");

const [, , workspace, session, action] = process.argv;

if (action !== "get") process.exit(0);

const home = require("node:os").homedir();

const { plugins } = require(join(home, ".claude/plugins/installed_plugins.json"));

const plugin = plugins["membrane-operator@membrane.private"].find((p) => p.scope === "user");

const operator = join(plugin.installPath, "bin/membrane-operator");

const args = [operator, "credential", "--workspace", workspace];

function fetchingOrigin() {
  // Git gives helpers the same get request for fetch and push. Require both the transport and the command.
  let origin = false;
  let pid = process.ppid;

  for (let i = 0; i < 6 && pid > 1; i++) {
    const row = execFileSync("/bin/ps", ["-ww", "-p", String(pid), "-o", "ppid=,command="], { encoding: "utf8" }).trim();
    const [parent, program, ...params] = row.split(/\s+/);
    pid = Number(parent);

    if (/(^|\/)git-remote-https?$/.test(program)) origin = params[0] === "origin";

    if (!/(^|\/)git$/.test(program)) continue;

    while (params[0] === "-c" || params[0] === "-C") params.splice(0, 2);

    if (/^remote-https?$/.test(params[0])) continue;

    return origin && params[0] === "fetch";
  }

  return false;
}

if (fetchingOrigin()) args.push("--session", session);

process.exit(spawnSync(process.execPath, [...args, "get"], { stdio: "inherit" }).status ?? 1);
