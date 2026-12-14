// Machine load from plain command output, macOS or Linux. Pure: no app imports, so
// tests load it directly.

const number = (text) => Number.parseFloat(String(text ?? "").trim());

// The integer on a `Label:   123` line, as /proc/meminfo and vm_stat print them.
const field = (text, label) => Number.parseInt(new RegExp(`^${label}:\\s+(\\d+)`, "m").exec(text)?.[1] ?? "", 10);

// Linux memory in use: what the kernel can't hand out without swapping.
export function parseLinuxMem(meminfo) {
  const total = field(meminfo, "MemTotal");
  const available = field(meminfo, "MemAvailable");

  if (!(total > 0) || !(available >= 0)) return null;

  return ((total - available) / total) * 100;
}

// Linux CPU busy share between two `cpu` lines of /proc/stat.
export function cpuFromProcStat(previous, next) {
  const counters = (line) =>
    String(line ?? "")
      .trim()
      .split(/\s+/)
      .slice(1)
      .map(Number);

  const a = counters(previous);
  const b = counters(next);

  if (a.length < 4 || b.length < 4 || a.some(Number.isNaN) || b.some(Number.isNaN)) return null;
  // idle + iowait count as not busy.
  const idle = (c) => c[3] + (c[4] ?? 0);
  const total = (c) => c.reduce((sum, v) => sum + v, 0);
  const span = total(b) - total(a);

  if (!(span > 0)) return null;

  return (1 - (idle(b) - idle(a)) / span) * 100;
}

// macOS memory in use, as Activity Monitor counts it: active, wired and compressed pages.
export function parseDarwinMem(vmStat, memsize) {
  const page = Number.parseInt(/page size of (\d+) bytes/.exec(vmStat)?.[1] ?? "", 10);
  const used = field(vmStat, "Pages active") + field(vmStat, "Pages wired down") + field(vmStat, "Pages occupied by compressor");
  const total = number(memsize);

  if (!(page > 0) || Number.isNaN(used) || !(total > 0)) return null;

  return Math.min(100, ((used * page) / total) * 100);
}

// macOS CPU: every process's share of one core, over all cores.
export function darwinCpu(psOutput, ncpu) {
  const cores = number(ncpu);

  const sum = String(psOutput ?? "")
    .split("\n")
    .map(number)
    .filter((v) => !Number.isNaN(v))
    .reduce((s, v) => s + v, 0);

  if (!(cores > 0)) return null;

  return Math.min(100, sum / cores);
}

// One shell command that prints everything a sample needs, by OS.
export const SAMPLE =
  'os=$(uname -s); echo "$os"; echo @@; if [ "$os" = Darwin ]; then ps -A -o %cpu=; echo @@; sysctl -n hw.ncpu; echo @@; sysctl -n hw.memsize; echo @@; vm_stat; else head -1 /proc/stat; echo @@; cat /proc/meminfo; fi';

// Reads SAMPLE's output. `previous`: the last reading on that machine (Linux CPU needs two).
export function readSample(stdout, previous) {
  const [os, ...parts] = String(stdout ?? "")
    .split("@@\n")
    .map((s) => s.trim());

  if (os === "Darwin") {
    const [ps, ncpu, memsize, vmStat] = parts;

    return { cpu: darwinCpu(ps, ncpu), mem: parseDarwinMem(vmStat, memsize), stat: null };
  }

  if (os === "Linux") {
    const [stat, meminfo] = parts;

    return { cpu: previous?.stat ? cpuFromProcStat(previous.stat, stat) : null, mem: parseLinuxMem(meminfo), stat };
  }

  return null;
}
