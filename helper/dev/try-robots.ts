/**
 * A real test of background robots, through the same path a spoken question takes: Luna hears the
 * words, starts robots with start_job, and the real JobManager runs the real coding robot, which
 * starts Claude Code in a new folder for each job. Prints what Mitra says, every change of each
 * robot's row in the notch (as the app gets it), and the files each robot left.
 *
 *   HOME=/tmp/fake/home node --experimental-strip-types dev/try-robots.ts "question" [seconds]
 *
 * Run it with HOME pointing at a made-up home folder, so new folders go on a made-up Desktop.
 * Coding robots use the `claude` command found in that home's .local/bin. Reads OPENAI_API_KEY from
 * ../.env. Nothing is pushed or published: the robots are told never to.
 */
import { readdirSync, readFileSync, statSync } from "node:fs";
import { homedir } from "node:os";
import { join } from "node:path";
import { parseEnv } from "node:util";
import { createAbilities } from "../src/abilities/index.ts";
import { rowFor } from "../src/abilities/jobs.ts";
import { JobManager } from "../src/jobs/manager.ts";
import { JobStore } from "../src/jobs/store.ts";
import { createModel } from "../src/models/catalog.ts";
import { claudeReadiness, codingRobot } from "../src/robots/coding.ts";
import { TurnRunner } from "../src/turn.ts";

const env = parseEnv(readFileSync(new URL("../../.env", import.meta.url), "utf8"));
const question = process.argv[2] ?? "Start two small coding robots: a Python Celsius to Fahrenheit tool with a test, and a one page lemonade stand website.";
const seconds = Number(process.argv[3] ?? 300);
const t0 = performance.now();
const at = () => `${((performance.now() - t0) / 1000).toFixed(1).padStart(6)}s`;

const store = new JobStore(join(homedir(), ".mitra-test-jobs"));
const robot = codingRobot({ jobFolder: (id) => store.folderFor(id), path: () => process.env.PATH ?? "/usr/bin:/bin" });
const codingReady = claudeReadiness({ path: () => process.env.PATH ?? "/usr/bin:/bin" });
const unused = { async run() { return { kind: "failed", problem: "not in this test" } as never; } };
const jobs = new JobManager({ store, robots: { coding: robot, research: unused, files: unused } });

// What the notch shows: every change of each row, as the app would get it.
const seen = new Map<string, string>();
jobs.onChange(() => {
  for (const row of jobs.list().map(rowFor)) {
    const key = JSON.stringify([row.state, row.line]);
    if (seen.get(row.id) === key) continue;
    seen.set(row.id, key);
    console.log(`${at()}  notch  ${row.robot.padEnd(6)} ${row.state.padEnd(8)} ${row.name}  ·  ${row.line ?? ""}${row.summary ? `  ·  ${row.summary}` : ""}`);
  }
});

let firstWord = 0;
const runner = new TurnRunner({
  stt: () => ({ open: () => ({ write() {}, finish: async () => question }) }) as never,
  tts: () => ({ async *speak() { yield new Uint8Array([0]); } }) as never,
  model: () => createModel("gpt-6-luna", { openai: env.OPENAI_API_KEY }),
  modelService: () => "OpenAI",
  abilities: createAbilities({
    search: () => ({ search: async () => ({ results: [] }) }) as never,
    weather: () => ({ forecast: async () => undefined }) as never,
    city: () => "Pune",
    places: { find: async () => ({ places: [] }), cancel() {} } as never,
    send: () => {},
    jobs,
    // MITRA_TEST_SKIP_SIGNIN=1 lets robots start even where Claude Code reports no sign-in.
    ...(process.env.MITRA_TEST_SKIP_SIGNIN ? {} : { codingReady }),
  }),
  notes: () => jobs.notes(),
  notesHeard: () => jobs.notesHeard(),
  photo: async () => undefined,
  sightPhoto: async () => undefined,
  noteAboutNow: () => "[Today is Sunday 20 December 2026, 4 PM. The user is in Pune, India.]",
  send: (m) => {
    if (!firstWord && m.type === "turn.speech") firstWord = performance.now() - t0;
  },
  log: () => {},
});

console.log(`${at()}  you    ${question}`);
runner.start("t");
runner.screen("t", { status: "off" });
await runner.end("t");
const said = (runner as unknown as { history: { lines: string[] }[] }).history.at(-1)?.lines ?? [];
console.log(`${at()}  mitra ${said.join(" ")}   (first word after ${(firstWord / 1000).toFixed(1)} s)`);

// Wait for every robot to finish, or the time to run out.
while (performance.now() - t0 < seconds * 1000 && jobs.list().some((j) => j.state === "running" || j.state === "queued")) {
  await new Promise((resolve) => setTimeout(resolve, 1000));
}
for (const job of jobs.list()) {
  console.log(`\n${job.robot} (${job.name}): ${job.state}${job.problem ? ` · ${job.problem}` : ""}`);
  if (!job.place) continue;
  const files = readdirSync(job.place).filter((f) => !f.startsWith("."));
  console.log(`  ${job.place}: ${files.map((f) => `${f} (${statSync(join(job.place!, f)).size} bytes)`).join(", ") || "empty"}`);
}
process.exit(0);
