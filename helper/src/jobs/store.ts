/**
 * Saves jobs on the Mac, so a robot's result and its question survive a crash or a restart.
 *
 * Where it fits: the JobManager saves every change here before it tells anyone. One file per job in
 * ~/Library/Application Support/Mitra/jobs/, readable only by the user:
 *
 *   <id>.json   the job, written to <id>.json.tmp first and then renamed, so it is never half written
 *   <id>.log    the robot's own log, 5 MB at most
 *   <id>/       a coding job's copy of the project
 *
 * A damaged file is renamed to <id>.broken, and every other job still loads.
 */
import { appendFileSync, chmodSync, mkdirSync, readdirSync, readFileSync, renameSync, statSync, writeFileSync } from "node:fs";
import { join } from "node:path";
import type { Job } from "./types.ts";

const MOST_LOG_BYTES = 5_000_000;
const ID = /^[a-z0-9-]{6,40}$/;

export class JobStore {
  readonly folder: string;

  constructor(folder: string) {
    this.folder = folder;
    mkdirSync(folder, { recursive: true, mode: 0o700 });
    chmodSync(folder, 0o700);
  }

  save(job: Job): void {
    if (!ID.test(job.id)) throw new Error("bad job id");
    const file = join(this.folder, `${job.id}.json`);
    writeFileSync(`${file}.tmp`, JSON.stringify(job, null, 1), { mode: 0o600 });
    renameSync(`${file}.tmp`, file);
  }

  /**
   * The user dismissed the job, or it is too old to list: move its file into archive/, so it
   * doesn't come back on the next start. Its log and folder stay where they are.
   */
  archive(id: string): void {
    if (!ID.test(id)) return;
    const archive = join(this.folder, "archive");
    try {
      mkdirSync(archive, { recursive: true, mode: 0o700 });
      renameSync(join(this.folder, `${id}.json`), join(archive, `${id}.json`));
    } catch {
      // Never saved, or already archived.
    }
  }

  /** Every saved job, oldest first. */
  loadAll(): Job[] {
    const jobs: Job[] = [];
    for (const name of readdirSync(this.folder)) {
      if (!name.endsWith(".json")) continue;
      const file = join(this.folder, name);
      try {
        const job = JSON.parse(readFileSync(file, "utf8")) as Job;
        if (!ID.test(job.id) || typeof job.state !== "string") throw new Error("not a job");
        jobs.push(job);
      } catch {
        renameSync(file, file.replace(/\.json$/, ".broken"));
      }
    }
    return jobs.sort((a, b) => a.createdAt.localeCompare(b.createdAt));
  }

  /** A job's own folder, for its copy of a project. */
  folderFor(id: string): string {
    if (!ID.test(id)) throw new Error("bad job id");
    return join(this.folder, id);
  }

  log(id: string, line: string): void {
    if (!ID.test(id)) return;
    const file = join(this.folder, `${id}.log`);
    try {
      if ((statSync(file, { throwIfNoEntry: false })?.size ?? 0) > MOST_LOG_BYTES) return;
      appendFileSync(file, `${new Date().toISOString()} ${line.slice(0, 2000)}\n`, { mode: 0o600 });
    } catch {
      // A log line is never worth stopping a robot for.
    }
  }
}
