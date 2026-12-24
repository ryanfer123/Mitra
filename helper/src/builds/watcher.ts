/**
 * Watches GitHub Actions builds and keeps a live widget for each repository up to date.
 *
 * Where it fits: the watch_builds ability (abilities/builds.ts) starts a watch. From then on this file
 * asks GitHub (builds/github.ts) again and again, and sends widget.update to the Mac app, which shows a
 * small card under the menu bar. It stops when the user closes the card, says stop, or quits.
 *
 *   watch("owner/app") ─▶ check ─▶ widget.update ─▶ wait 10 s (running) or 60 s (finished) ─▶ check …
 *                                └▶ GitHub didn't answer ─▶ wait longer each time, at most 2 minutes
 *
 * Each check reads the newest build, so a new push replaces the finished one in the same card.
 */
import type { HelperMessage } from "../protocol.ts";
import { GitHubProblem, type GitHub } from "./github.ts";

export type BuildState = "waiting" | "running" | "passed" | "failed" | "stopped";
export type BuildWidget = Extract<HelperMessage, { type: "widget.update" }>;
type Row = BuildWidget["rows"][number];

export const RUNNING_EVERY_MS = 10_000;
export const FINISHED_EVERY_MS = 60_000;
const FIRST_RETRY_MS = 20_000;
const LONGEST_WAIT_MS = 120_000;
const MOST_WATCHES = 3;
const MOST_ROWS = 6;
/** owner/name as GitHub allows it. Anything else, such as `a/b; echo hi` or `--help`, is refused. */
/** `.` and `..` are refused too, so "../.." can't reach other GitHub addresses. */
export const REPOSITORY = /^(?!\.\.?\/)[A-Za-z0-9_.][A-Za-z0-9_.-]*\/(?!\.\.?$)[A-Za-z0-9_.][A-Za-z0-9_.-]*$/;

type Json = Record<string, unknown>;
const str = (v: unknown): string => (typeof v === "string" ? v : "");
const obj = (v: unknown): Json => (v && typeof v === "object" ? (v as Json) : {});

/** GitHub's status and conclusion, as one of our five states. */
export function stateOf(status: unknown, conclusion: unknown): BuildState {
  if (status !== "completed") return status === "in_progress" ? "running" : "waiting";
  if (conclusion === "success") return "passed";
  if (conclusion === "failure" || conclusion === "timed_out" || conclusion === "startup_failure") return "failed";
  return "stopped";
}

/** "18s", "1m 02s", "1h 05m". */
export function duration(ms: number): string {
  const s = Math.max(0, Math.round(ms / 1000));
  if (s < 60) return `${s}s`;
  if (s < 3600) return `${Math.floor(s / 60)}m ${String(s % 60).padStart(2, "0")}s`;
  return `${Math.floor(s / 3600)}h ${String(Math.floor((s % 3600) / 60)).padStart(2, "0")}m`;
}

/** The card for one build: its jobs, running and failed ones first, at most six. */
export function widgetFor(repo: string, run: unknown, jobs: unknown, now: Date): BuildWidget {
  const r = obj(run);
  const state = stateOf(r.status, r.conclusion);
  const rows: Row[] = (Array.isArray(obj(jobs).jobs) ? (obj(jobs).jobs as unknown[]) : []).map((raw) => {
    const job = obj(raw);
    const jobState = stateOf(job.status, job.conclusion);
    const started = Date.parse(str(job.started_at));
    const ended = Date.parse(str(job.completed_at));
    const detail =
      jobState === "running" ? "running" : jobState === "waiting" ? "waiting" : Number.isFinite(started) && Number.isFinite(ended) ? duration(ended - started) : undefined;
    return { label: str(job.name).slice(0, 80) || "Job", state: jobState, ...(detail ? { detail } : {}) };
  });
  const first = (s: BuildState) => (s === "running" || s === "failed" ? 0 : 1);
  rows.sort((a, b) => first(a.state) - first(b.state));
  const url = str(r.html_url);
  const startedAt = str(r.run_started_at) || str(r.created_at);
  return {
    type: "widget.update",
    id: `build:${repo}`,
    title: repo.split("/")[1] ?? repo,
    ...(str(r.display_title) ? { subtitle: str(r.display_title).slice(0, 120) } : {}),
    state,
    rows: rows.slice(0, MOST_ROWS),
    ...(url.startsWith("https://github.com/") ? { url } : {}),
    ...(startedAt ? { startedAt } : {}),
    ...(state !== "running" && state !== "waiting" && str(r.updated_at) ? { finishedAt: str(r.updated_at) } : {}),
    updatedAt: now.toISOString(),
  };
}

/** The words for the AI: what the card shows, in one or two lines. */
export function describe(widget: BuildWidget): string {
  const jobs = widget.rows.map((row) => `${row.label} ${row.state}${row.detail && row.detail !== row.state ? ` (${row.detail})` : ""}`);
  const about = widget.subtitle ? ` "${widget.subtitle}"` : "";
  return `The newest build of ${widget.id.slice("build:".length)}${about} is ${widget.state}.${jobs.length ? ` Jobs: ${jobs.join(", ")}.` : ""}`;
}

interface Watch {
  repo: string;
  stop: AbortController;
  timer?: ReturnType<typeof setTimeout>;
  latest?: BuildWidget;
  failures: number;
}

export class BuildWatcher {
  private readonly watches = new Map<string, Watch>();
  private readonly deps: { github: () => GitHub; send(message: HelperMessage): void; now?: () => Date };

  constructor(deps: { github: () => GitHub; send(message: HelperMessage): void; now?: () => Date }) {
    this.deps = deps;
  }

  /** Start watching, or check again now if it is watched already. Gives the first card. */
  async watch(repo: string, signal: AbortSignal): Promise<BuildWidget | undefined> {
    if (!REPOSITORY.test(repo)) throw new GitHubProblem("not_found");
    const id = `build:${repo}`;
    let watch = this.watches.get(id);
    if (!watch) {
      watch = { repo, stop: new AbortController(), failures: 0 };
      this.watches.set(id, watch);
      // The oldest goes when there are too many cards.
      while (this.watches.size > MOST_WATCHES) this.stop([...this.watches.keys()][0]);
    }
    clearTimeout(watch.timer);
    return this.check(watch, signal);
  }

  /** Stop one watch, or every one. The cards stay until the user closes them. Gives how many stopped. */
  stop(id?: string): number {
    const ids = id ? [id] : [...this.watches.keys()];
    let stopped = 0;
    for (const key of ids) {
      const watch = this.watches.get(key);
      if (!watch) continue;
      watch.stop.abort();
      clearTimeout(watch.timer);
      this.watches.delete(key);
      stopped++;
    }
    return stopped;
  }

  /** Stop every watch whose id the test accepts, also those that have no card yet. Gives how many. */
  stopMatching(test: (id: string) => boolean): number {
    return [...this.watches.keys()].filter(test).reduce((stopped, id) => stopped + this.stop(id), 0);
  }

  /** The user closed the card. */
  closed(id: string): void {
    this.stop(id);
  }

  /** What every watched card shows now, newest first. */
  latest(): BuildWidget[] {
    return [...this.watches.values()].flatMap((w) => (w.latest ? [w.latest] : [])).reverse();
  }

  private async check(watch: Watch, outer?: AbortSignal): Promise<BuildWidget | undefined> {
    const signal = outer ? AbortSignal.any([outer, watch.stop.signal]) : watch.stop.signal;
    try {
      const github = this.deps.github();
      const runs = obj(await github.get(`repos/${watch.repo}/actions/runs?per_page=1`, signal));
      const run = Array.isArray(runs.workflow_runs) ? runs.workflow_runs[0] : undefined;
      if (!run) {
        this.schedule(watch, FINISHED_EVERY_MS);
        return undefined;
      }
      const jobs = await github.get(`repos/${watch.repo}/actions/runs/${Number(obj(run).id)}/jobs?per_page=30`, signal);
      if (watch.stop.signal.aborted) return watch.latest;
      const widget = widgetFor(watch.repo, run, jobs, this.deps.now?.() ?? new Date());
      watch.latest = widget;
      watch.failures = 0;
      this.deps.send(widget);
      this.schedule(watch, widget.state === "running" || widget.state === "waiting" ? RUNNING_EVERY_MS : FINISHED_EVERY_MS);
      return widget;
    } catch (error) {
      if (watch.stop.signal.aborted) return watch.latest;
      if (outer?.aborted) {
        // The answer was interrupted or ran out of time, not the watch: keep it checking.
        this.schedule(watch, FIRST_RETRY_MS);
        outer.throwIfAborted();
      }
      watch.failures++;
      this.schedule(watch, Math.min(FIRST_RETRY_MS * 2 ** (watch.failures - 1), LONGEST_WAIT_MS));
      // The first check is the AI's: it hears what went wrong. Later ones fail quietly and retry.
      if (outer) throw error;
      return undefined;
    }
  }

  private schedule(watch: Watch, ms: number): void {
    if (watch.stop.signal.aborted) return;
    clearTimeout(watch.timer);
    watch.timer = setTimeout(() => void this.check(watch), ms);
    watch.timer.unref?.(); // a waiting watch never keeps the helper alive by itself
  }
}

// ---------- which repository the user means ----------

/** Lower case letters and digits only, so "Fever App" and "fever-app" are the same. */
const plainName = (name: string) => name.toLowerCase().replace(/[^a-z0-9]/g, "");

/** How many letters to change to turn one word into the other. */
function distance(a: string, b: string): number {
  const row = Array.from({ length: b.length + 1 }, (_, i) => i);
  for (let i = 1; i <= a.length; i++) {
    let diagonal = row[0]!;
    row[0] = i;
    for (let j = 1; j <= b.length; j++) {
      const above = row[j]!;
      row[j] = Math.min(row[j]! + 1, row[j - 1]! + 1, diagonal + (a[i - 1] === b[j - 1] ? 0 : 1));
      diagonal = above;
    }
  }
  return row[b.length]!;
}

export type Choice = { repo: string } | { ask: string[] } | { none: string[] };

/**
 * Find the repository the user named, among the 10 they pushed to most recently. Speech to text can
 * spell a name a little wrong ("fever" for "mitra"), so close names count too. Without a name, the
 * one with the newest build wins.
 */
export async function chooseRepository(github: GitHub, spoken: string | undefined, signal: AbortSignal): Promise<Choice> {
  const named = spoken?.trim();
  if (named && REPOSITORY.test(named)) return { repo: named };
  const list = await github.get("user/repos?sort=pushed&per_page=10", signal);
  const repos = (Array.isArray(list) ? list : []).map((r) => str(obj(r).full_name)).filter((n) => REPOSITORY.test(n));
  if (named) {
    const wanted = plainName(named);
    const exact = repos.filter((repo) => plainName(repo.split("/")[1]!) === wanted);
    const close = exact.length ? exact : repos.filter((repo) => {
      const name = plainName(repo.split("/")[1]!);
      return distance(name, wanted) <= Math.max(1, Math.floor(wanted.length / 4)) || (wanted.length >= 4 && name.includes(wanted));
    });
    if (close.length === 1) return { repo: close[0]! };
    return close.length > 1 ? { ask: close } : { none: repos };
  }
  // The newest build among the five most recently pushed.
  const newest = await Promise.all(
    repos.slice(0, 5).map(async (repo) => {
      try {
        const runs = obj(await github.get(`repos/${repo}/actions/runs?per_page=1`, signal));
        const run = obj(Array.isArray(runs.workflow_runs) ? runs.workflow_runs[0] : undefined);
        return { repo, at: Date.parse(str(run.created_at)) };
      } catch {
        return { repo, at: Number.NaN };
      }
    }),
  );
  const best = newest.filter((n) => Number.isFinite(n.at)).sort((a, b) => b.at - a.at)[0];
  return best ? { repo: best.repo } : { none: repos };
}
