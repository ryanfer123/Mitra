// Tests for watching GitHub builds, with saved, made-up GitHub answers and fake timers.
import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";
import { buildAbilities } from "../src/abilities/builds.ts";
import { ResultMemory } from "../src/abilities/results.ts";
import { createGitHub, GitHubProblem, type GitHub } from "../src/builds/github.ts";
import { BuildWatcher, chooseRepository, duration, FINISHED_EVERY_MS, REPOSITORY, RUNNING_EVERY_MS, stateOf, widgetFor } from "../src/builds/watcher.ts";
import type { HelperMessage } from "../src/protocol.ts";

const run = (status: string, conclusion: string | null = null, id = 7) => ({
  id, status, conclusion, display_title: "Fix login on Safari", html_url: `https://github.com/me/app/actions/runs/${id}`,
  run_started_at: "2026-12-19T12:00:00Z", created_at: "2026-12-19T12:00:00Z", updated_at: "2026-12-19T12:03:00Z",
});
const jobs = (...list: [string, string, string | null][]) => ({
  jobs: list.map(([name, status, conclusion]) => ({
    name, status, conclusion, started_at: "2026-12-19T12:00:00Z", completed_at: status === "completed" ? "2026-12-19T12:01:02Z" : null,
  })),
});

/** A GitHub whose answers the test sets: path start → answer, or an error to throw. */
function fakeGitHub(answers: Record<string, unknown>) {
  const asked: string[] = [];
  const github: GitHub = {
    async get(path) {
      asked.push(path);
      const key = Object.keys(answers).find((start) => path.startsWith(start));
      const answer = key === undefined ? undefined : answers[key];
      if (answer instanceof Error) throw answer;
      if (answer === undefined) throw new GitHubProblem("not_found");
      return typeof answer === "function" ? (answer as () => unknown)() : answer;
    },
  };
  return { github, asked, answers };
}

describe("reading a build", () => {
  it("turns GitHub's status into our five states", () => {
    expect(stateOf("queued", null)).toBe("waiting");
    expect(stateOf("in_progress", null)).toBe("running");
    expect(stateOf("completed", "success")).toBe("passed");
    expect(stateOf("completed", "failure")).toBe("failed");
    expect(stateOf("completed", "cancelled")).toBe("stopped");
  });

  it("shows running and failed jobs first, with how long the rest took", () => {
    const widget = widgetFor("me/app", run("in_progress"), jobs(["Lint", "completed", "success"], ["Deploy", "in_progress", null], ["Tests", "completed", "failure"]), new Date("2026-12-19T12:02:00Z"));
    expect(widget.rows.map((r) => r.label)).toEqual(["Deploy", "Tests", "Lint"]);
    expect(widget.rows[2]).toEqual({ label: "Lint", state: "passed", detail: "1m 02s" });
    expect(widget).toMatchObject({ id: "build:me/app", title: "app", subtitle: "Fix login on Safari", state: "running" });
    expect(widget.finishedAt).toBeUndefined();
  });

  it("writes durations people can read", () => {
    expect(duration(18_000)).toBe("18s");
    expect(duration(62_000)).toBe("1m 02s");
    expect(duration(3_900_000)).toBe("1h 05m");
  });

  it("only accepts owner/name", () => {
    expect(REPOSITORY.test("me/app")).toBe(true);
    expect(REPOSITORY.test("a/b; echo hi")).toBe(false);
    expect(REPOSITORY.test("--help")).toBe(false);
    expect(REPOSITORY.test("-x/app")).toBe(false);
    expect(REPOSITORY.test("../..")).toBe(false);
    expect(REPOSITORY.test("me/..")).toBe(false);
    expect(REPOSITORY.test("./app")).toBe(false);
    expect(REPOSITORY.test("me/.github")).toBe(true);
  });
});

describe("watching", () => {
  beforeEach(() => vi.useFakeTimers());
  afterEach(() => vi.useRealTimers());

  it("goes waiting → running → passed, checking every 10 s while running and every 60 s after", async () => {
    let step = 0;
    const states = [run("queued"), run("in_progress"), run("completed", "success")];
    const { github, asked } = fakeGitHub({
      "repos/me/app/actions/runs?": () => ({ workflow_runs: [states[Math.min(step++, 2)]] }),
      "repos/me/app/actions/runs/7/jobs": jobs(["Lint", "completed", "success"]),
    });
    const sent: HelperMessage[] = [];
    const watcher = new BuildWatcher({ github: () => github, send: (m) => sent.push(m) });
    const first = await watcher.watch("me/app", new AbortController().signal);
    expect(first?.state).toBe("waiting");
    await vi.advanceTimersByTimeAsync(RUNNING_EVERY_MS);
    await vi.advanceTimersByTimeAsync(RUNNING_EVERY_MS);
    expect(sent.map((m) => (m.type === "widget.update" ? m.state : m.type))).toEqual(["waiting", "running", "passed"]);
    const checks = asked.filter((p) => p.includes("runs?")).length;
    await vi.advanceTimersByTimeAsync(RUNNING_EVERY_MS);
    expect(asked.filter((p) => p.includes("runs?")).length).toBe(checks); // finished: no check after 10 s
    await vi.advanceTimersByTimeAsync(FINISHED_EVERY_MS);
    expect(asked.filter((p) => p.includes("runs?")).length).toBe(checks + 1);
    watcher.stop();
  });

  it("a newer build replaces the old one in the same card", async () => {
    let current = run("completed", "failure", 7);
    const { github } = fakeGitHub({
      "repos/me/app/actions/runs?": () => ({ workflow_runs: [current] }),
      "repos/me/app/actions/runs/": jobs(["Lint", "completed", "failure"]),
    });
    const sent: HelperMessage[] = [];
    const watcher = new BuildWatcher({ github: () => github, send: (m) => sent.push(m) });
    await watcher.watch("me/app", new AbortController().signal);
    current = run("in_progress", null, 8);
    await vi.advanceTimersByTimeAsync(FINISHED_EVERY_MS);
    const updates = sent.filter((m) => m.type === "widget.update");
    expect(updates.map((m) => [m.id, m.state, m.url])).toEqual([
      ["build:me/app", "failed", "https://github.com/me/app/actions/runs/7"],
      ["build:me/app", "running", "https://github.com/me/app/actions/runs/8"],
    ]);
    watcher.stop();
  });

  it("waits longer after each failed check, and carries on when GitHub is back", async () => {
    let down = false;
    const { github, asked } = fakeGitHub({
      "repos/me/app/actions/runs?": () => {
        if (down) throw new GitHubProblem("unavailable");
        return { workflow_runs: [run("in_progress")] };
      },
      "repos/me/app/actions/runs/7/jobs": jobs(),
    });
    const watcher = new BuildWatcher({ github: () => github, send: () => {} });
    await watcher.watch("me/app", new AbortController().signal);
    down = true;
    await vi.advanceTimersByTimeAsync(RUNNING_EVERY_MS); // fails, next in 20 s
    const afterFirstFailure = asked.length;
    await vi.advanceTimersByTimeAsync(19_000);
    expect(asked.length).toBe(afterFirstFailure);
    down = false;
    await vi.advanceTimersByTimeAsync(1_000);
    expect(asked.length).toBeGreaterThan(afterFirstFailure);
    watcher.stop();
  });

  it("stops when the card is closed", async () => {
    const { github, asked } = fakeGitHub({
      "repos/me/app/actions/runs?": { workflow_runs: [run("in_progress")] },
      "repos/me/app/actions/runs/7/jobs": jobs(),
    });
    const watcher = new BuildWatcher({ github: () => github, send: () => {} });
    await watcher.watch("me/app", new AbortController().signal);
    watcher.closed("build:me/app");
    const before = asked.length;
    await vi.advanceTimersByTimeAsync(FINISHED_EVERY_MS * 3);
    expect(asked.length).toBe(before);
  });
});

describe("which repository", () => {
  const recent = [{ full_name: "me/fiever" }, { full_name: "me/readflow" }, { full_name: "me/fever-notes" }, { full_name: "me/code-lens" }];

  it("forgives a name that speech to text spelled a little wrong", async () => {
    const { github } = fakeGitHub({ "user/repos": recent });
    expect(await chooseRepository(github, "read flow", new AbortController().signal)).toEqual({ repo: "me/readflow" });
    expect(await chooseRepository(github, "codelens", new AbortController().signal)).toEqual({ repo: "me/code-lens" });
  });

  it("asks when two names fit", async () => {
    const { github } = fakeGitHub({ "user/repos": [{ full_name: "me/fiever" }, { full_name: "me/fievar" }] });
    expect(await chooseRepository(github, "fiever", new AbortController().signal)).toEqual({ repo: "me/fiever" }); // exact wins
    expect(await chooseRepository(github, "fievr", new AbortController().signal)).toEqual({ ask: ["me/fiever", "me/fievar"] });
  });

  it("without a name, picks the newest build", async () => {
    const { github } = fakeGitHub({
      "user/repos": recent,
      "repos/me/fiever/actions/runs": { workflow_runs: [{ created_at: "2026-12-19T10:00:00Z" }] },
      "repos/me/readflow/actions/runs": { workflow_runs: [{ created_at: "2026-12-19T11:00:00Z" }] },
      "repos/me/fever-notes/actions/runs": { workflow_runs: [] },
    });
    expect(await chooseRepository(github, undefined, new AbortController().signal)).toEqual({ repo: "me/readflow" });
  });
});

describe("the abilities", () => {
  beforeEach(() => vi.useFakeTimers());
  afterEach(() => vi.useRealTimers());
  const context = () => ({ signal: new AbortController().signal, turnId: "t", results: new ResultMemory() });

  it("watch_builds tells the AI what the card shows", async () => {
    const { github } = fakeGitHub({
      "user/repos": [{ full_name: "me/fiever" }],
      "repos/me/fiever/actions/runs?": { workflow_runs: [run("in_progress")] },
      "repos/me/fiever/actions/runs/7/jobs": jobs(["Unit tests", "in_progress", null]),
    });
    const watcher = new BuildWatcher({ github: () => github, send: () => {} });
    const [watch] = buildAbilities({ github: () => github, watcher });
    const text = await watch!.run({ repository: "fever" }, context());
    expect(text).toContain("me/fiever");
    expect(text).toContain("running");
    expect(text).toContain("Unit tests");
    expect(watcher.stop()).toBe(1);
  });

  it("stops the watch it started when the first check fails, even for a short name", async () => {
    const github: GitHub = {
      async get(path) {
        if (path.startsWith("user/repos")) return [{ full_name: "me/fiever" }];
        throw new GitHubProblem("unavailable");
      },
    };
    const watcher = new BuildWatcher({ github: () => github, send: () => {} });
    const [watch] = buildAbilities({ github: () => github, watcher });
    await watch!.run({ repository: "fever" }, context());
    expect(watcher.stop()).toBe(0); // nothing left polling in the background
  });

  it("says how to give access when GitHub can't be read", async () => {
    const github: GitHub = { get: async () => Promise.reject(new GitHubProblem("no_access")) };
    const [watch] = buildAbilities({ github: () => github, watcher: new BuildWatcher({ github: () => github, send: () => {} }) });
    expect(await watch!.run({}, context())).toContain("GITHUB_TOKEN");
  });
});

describe("the gh command", () => {
  it("runs gh api with a list of arguments, never a shell line", async () => {
    const calls: [string, string[]][] = [];
    const github = createGitHub({
      ghPlaces: ["/bin/sh"], // any file that exists stands in for gh
      execFile: (file, args, _options, done) => {
        calls.push([file, args]);
        done(null, '{"ok": true}', "");
      },
    });
    expect(await github.get("user/repos?sort=pushed", new AbortController().signal)).toEqual({ ok: true });
    expect(calls).toEqual([["/bin/sh", ["api", "user/repos?sort=pushed"]]]);
  });

  it("reports no access when gh isn't installed", async () => {
    const github = createGitHub({ ghPlaces: ["/no/such/gh"] });
    await expect(github.get("user", new AbortController().signal)).rejects.toMatchObject({ problem: "no_access" });
  });

  it("uses the token with fetch when there is one", async () => {
    const seen: string[] = [];
    const github = createGitHub({
      token: "t0k",
      fetch: (async (url: string, init: RequestInit) => {
        seen.push(url, String((init.headers as Record<string, string>).authorization));
        return new Response('{"a": 1}', { status: 200 });
      }) as unknown as typeof fetch,
    });
    expect(await github.get("user", new AbortController().signal)).toEqual({ a: 1 });
    expect(seen).toEqual(["https://api.github.com/user", "Bearer t0k"]);
  });
});
