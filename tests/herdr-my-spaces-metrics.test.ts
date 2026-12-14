import { expect, test } from "bun:test";
import { readFileSync } from "node:fs";
import { join } from "node:path";

const subjectPath =
  process.env.MY_SPACES_METRICS_PATH ?? join(import.meta.dir, "../home/private_dot_config/herdr-app/mods/my-spaces/metrics.js");

const { parseLinuxMem, cpuFromProcStat, parseDarwinMem, darwinCpu } = await import(subjectPath);

const fixture = (name: string): string => readFileSync(join(import.meta.dir, "fixtures/herdr-my-spaces-metrics", name), "utf8");

test("Linux memory uses available rather than free memory", () => {
  // #given
  const meminfo = fixture("linux-meminfo.txt");
  // #when
  const percent = parseLinuxMem(meminfo);
  // #then
  expect(Number(percent.toFixed(3))).toBe(7.826);
});

test("Linux CPU uses the difference between captured samples", () => {
  // #given
  const [previous, next] = fixture("linux-stat.txt").trim().split("\n");
  // #when
  const percent = cpuFromProcStat(previous, next);
  // #then
  expect(Number(percent.toFixed(3))).toBe(0.125);
});

test("Linux CPU reports a busy interval rather than a constant zero", () => {
  // #given
  const previous = "cpu  100 0 50 850 0 0 0 0 0 0";
  const next = "cpu  150 0 75 925 0 0 0 0 0 0";
  // #when
  const percent = cpuFromProcStat(previous, next);
  // #then
  expect(percent).toBe(50);
});

test("macOS memory uses active, wired and compressed pages at the reported page size", () => {
  // #given
  const vmStat = fixture("darwin-vm-stat.txt");
  const memsize = fixture("darwin-memsize.txt");
  // #when
  const percent = parseDarwinMem(vmStat, memsize);
  // #then
  expect(Number(percent.toFixed(3))).toBe(63.745);
});

test("macOS CPU divides captured process usage by the CPU count", () => {
  // #given
  const ps = fixture("darwin-ps.txt");
  const ncpu = fixture("darwin-ncpu.txt");
  // #when
  const percent = darwinCpu(ps, ncpu);
  // #then
  expect(Number(percent.toFixed(3))).toBe(11.47);
});

test("macOS CPU is capped at 100 percent", () => {
  // #given
  const ps = "  175.0\n  75.0\n";
  // #when
  const percent = darwinCpu(ps, "2\n");
  // #then
  expect(percent).toBe(100);
});
