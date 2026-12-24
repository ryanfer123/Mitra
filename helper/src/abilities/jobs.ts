/**
 * The main agent's tools for background robots: start one, check on them, stop one.
 *
 * Where it fits: three of the abilities in index.ts. jobs/manager.ts does the work. This file also
 * turns a job into its row in the notch's dock (rowFor), and finds the project a coding job means.
 *
 *   "check readflow on my desktop and fix the login bug" ──▶ start_job({kind: "coding", project: "readflow", …})
 *   "make a landing page on my desktop"                  ──▶ start_job({kind: "coding", folder: "Desktop/…"})
 *   "how are my robots doing?"                           ──▶ check_jobs()
 */
import { existsSync, readdirSync, statSync } from "node:fs";
import { homedir } from "node:os";
import { basename, isAbsolute, join, resolve } from "node:path";
import { z } from "zod";
import type { JobManager } from "../jobs/manager.ts";
import type { Job } from "../jobs/types.ts";
import { plain } from "../note.ts";
import type { HelperMessage, JobButton } from "../protocol.ts";
import type { Ability } from "./types.ts";
import { readAnswer, soundsLikeYes } from "../robots/files.ts";
import { checkPlace, tidyPlaces } from "../robots/moves.ts";
import { newFolder } from "../robots/newPlace.ts";

type Row = Extract<HelperMessage, { type: "jobs" }>["jobs"][number];

/** Where people keep their code. A project named by voice is looked for here, two levels deep. */
export const PROJECT_PLACES = ["Desktop", "Documents", "Developer", "Projects", "code", "Code", "dev", "src", "GitHub"].map((d) => join(homedir(), d));

const plainName = (name: string) => name.toLowerCase().replace(/[^a-z0-9]/g, "");

/** Find a Git project by a path or a spoken name. Gives one folder, several to choose from, or none. */
export function findProject(spoken: string, places = PROJECT_PLACES): { path: string } | { choose: string[] } | { none: true } {
  const said = spoken.trim().replace(/^~(?=\/|$)/, homedir());
  if (isAbsolute(said)) return existsSync(join(said, ".git")) ? { path: resolve(said) } : { none: true };
  const wanted = plainName(said.split("/").at(-1) ?? said);
  const found: string[] = [];
  const look = (folder: string, depth: number) => {
    let names: string[] = [];
    try {
      names = readdirSync(folder);
    } catch {
      return;
    }
    for (const name of names) {
      if (name.startsWith(".") || name === "node_modules") continue;
      const path = join(folder, name);
      try {
        if (!statSync(path).isDirectory()) continue;
      } catch {
        continue;
      }
      const name2 = plainName(name);
      if (existsSync(join(path, ".git")) && (name2 === wanted || (wanted.length >= 4 && name2.includes(wanted)))) found.push(path);
      else if (depth < 2) look(path, depth + 1);
    }
  };
  for (const place of places) look(place, 1);
  const exact = found.filter((path) => plainName(path.split("/").at(-1)!) === wanted);
  const best = exact.length ? exact : found;
  if (best.length === 1) return { path: best[0]! };
  return best.length ? { choose: best.slice(0, 4) } : { none: true };
}

/** "~/Desktop/Toothbrush" for people: "Desktop › Toothbrush". */
function shownPlace(path: string): string {
  const home = homedir();
  return (path.startsWith(`${home}/`) ? path.slice(home.length + 1) : path).split("/").filter(Boolean).slice(-2).join(" › ").slice(0, 80);
}

/** The buttons a row offers right now. A press of any other is ignored. */
export function buttonsFor(job: Job): JobButton[] {
  switch (job.state) {
    case "queued":
    case "running":
    case "question":
      return ["stop"];
    case "done":
      if (job.kind === "files") return (job.result?.moved ?? 0) > 0 && !job.undone ? ["undo", "dismiss"] : ["dismiss"];
      // Something new was made: open it, look at its code, or find it in Finder.
      if (job.fresh) return [...(job.result?.file ? (["view"] as const) : []), "open", "reveal", "dismiss"];
      if (job.result?.file) return ["view", "reveal", "dismiss"];
      return job.kind === "coding" && job.copy && !job.merged && (job.result?.changes?.files ?? 0) > 0
        ? ["merge", "open", "dismiss"]
        : ["dismiss"];
    case "failed":
    case "stopped":
      return ["retry", "dismiss"];
  }
}

/** One row of the dock. */
export function rowFor(job: Job): Row {
  const r = job.result;
  const done = (): string => {
    if (job.merged) return `Merged into ${job.merged}`;
    if (job.undone) return job.undone.left.length ? `Put ${job.undone.back} back · ${job.undone.left.length} couldn't go back` : "Put everything back";
    if (r?.notSaved) return "Finished · couldn't save the document";
    if (job.fresh) return `Built in ${basename(job.place ?? "")}`;
    if (r?.file) return `Saved ${basename(r.file)}`;
    if (job.kind === "files") return r?.moved ? `Finished · ${r.moved} file${r.moved === 1 ? "" : "s"} sorted` : "Finished";
    if (job.kind !== "coding" || !r?.changes) return "Finished";
    const files = `${r.changes.files} file${r.changes.files === 1 ? "" : "s"} changed`;
    return `Finished · ${files} · ${r.test ? (r.test.passed ? "tests passed" : "tests failed") : "not tested"}`;
  };
  const line =
    job.state === "queued" ? "Waiting its turn"
    : job.state === "running" ? (job.progress ?? "Working")
    : job.state === "question" ? "Needs you"
    : job.state === "done" ? done()
    : job.state === "failed" ? (job.problem ?? "Something went wrong")
    : "Stopped";
  return {
    id: job.id,
    robot: job.robot,
    name: job.name,
    kind: job.kind,
    state: job.state,
    color: job.color,
    line: line.slice(0, 120),
    ...(job.question ? { question: job.question } : {}),
    ...(r?.summary && job.state === "done" ? { summary: r.summary.slice(0, 1200) } : {}),
    ...(job.place || job.saveTo ? { place: shownPlace(job.place ?? job.saveTo!) } : {}),
    buttons: buttonsFor(job),
  };
}

/**
 * Every field is one the model must fill in ("" when it isn't needed). Don't make any optional: GPT-6 Luna
 * then often opened one it didn't need after the brief, couldn't get out of it, and wrote nonsense
 * until it ran out of room or OpenAI's safety check stopped it. On 20 December 2026:
 *
 *   project and folder optional     ──▶ 8 of 16 tries failed
 *   project and folder always there ──▶ 0 of 48 tries failed
 *
 * default("") does both halves: the model is told the field is required, and an answer without it still works.
 */
const startInput = z.object({
  kind: z
    .enum(["coding", "research", "files"])
    .describe('"coding" to build something new (a website, landing page, app, game or script) or change code in a project. "research" to look something up and report back, also as a document. "files" only to sort files that already exist into folders, never to create anything'),
  name: z.string().trim().min(1).max(40).describe('What it does in 2 to 5 words, such as "Fix the login bug"'),
  project: z.string().trim().max(300).default("").describe('Only for changing code in a project that already exists: its path or its name, such as "readflow". Empty for something new, and for the other kinds'),
  folder: z
    .string()
    .trim()
    .max(300)
    .default("")
    .describe('Coding something new: the new folder to make for it, such as "Desktop/Toothbrush Landing Page". Research: where to save a document, such as "Desktop", only if the user wants a file. Files: the folder to sort, such as "Downloads". Otherwise empty'),
  brief: z.string().trim().min(1).max(1500).describe("Everything it needs: the goal, what not to touch, and what done means"),
  runner: z.enum(["auto", "api"]).default("auto").describe('Coding jobs only: "auto" tries Claude Code / Codex (most recently used first) and falls back to Mitra\'s API. "api" skips Claude Code and Codex and uses Mitra\'s API directly'),
});
const stopInput = z.object({ robot: z.string().trim().min(1).max(40).describe("The robot's name, or the job's name") });
const answerInput = z.object({
  robot: z.string().trim().min(1).max(40).describe("The robot's name, or the job's name"),
  answer: z.string().trim().min(1).max(1000).describe("The user's answer, in their words"),
});

/** The robot a spoken name means: its own name first, then a word of its job's name. */
function findRobot(manager: JobManager, spoken: string, waitingOnly = false): Job | undefined {
  const wanted = plainName(spoken);
  const jobs = manager.list().filter((j) => !waitingOnly || j.state === "question");
  return jobs.find((j) => plainName(j.robot) === wanted) ?? jobs.find((j) => wanted.length >= 3 && plainName(j.name).includes(wanted));
}

/** The folder a tidying job means: a spoken name such as "downloads", or a path. */
export function tidyFolder(spoken: string | undefined, home = homedir()): string {
  const said = (spoken ?? "").trim().replace(/^~(?=\/|$)/, home);
  if (!said) return join(home, "Desktop");
  if (isAbsolute(said)) return said;
  // "desktop/Screens" and "my Desktop/Screens" mean the same folder as "Desktop/Screens".
  const [first = "", ...rest] = said.split("/");
  const top = { desktop: "Desktop", downloads: "Downloads", download: "Downloads", documents: "Documents", docs: "Documents" }[first.trim().toLowerCase().replace(/^my\s+/, "").replace(/\s+folder$/, "")];
  return join(home, top ?? first, ...rest);
}

/** Where something new goes. A name without a place, such as "Toothbrush", goes on the Desktop. */
export function newPlaceFor(spoken: string, home = homedir()): string {
  const path = tidyFolder(spoken, home);
  return resolve(path, "..") === home && !["Desktop", "Downloads", "Documents"].includes(basename(path)) ? join(home, "Desktop", basename(path)) : path;
}

/** Where a document goes: the folder that was asked for if it exists, or else the Desktop. */
export function documentPlace(spoken: string, home = homedir()): string {
  const path = tidyFolder(spoken, home);
  const folder = /\.(docx?|pdf|md|txt|rtf|pages)$/i.test(path) ? resolve(path, "..") : path;
  return "path" in checkPlace(folder, tidyPlaces(home)) ? folder : join(home, "Desktop");
}

/** `places` is where projects are looked for, and `newPlaces` where new ones may go. Tests pass their own. */
/**
 * `codingReady` says whether a coding robot can work at all (Claude Code installed and signed in):
 * undefined for yes, or the reason to tell the user.
 */
export function jobAbilities(
  manager: JobManager, places?: string[], newPlaces?: string[], codingReady?: () => Promise<string | undefined>,
): Ability<any>[] {
  const start: Ability<z.infer<typeof startInput>> = {
    name: "start_job",
    description: "Hand a longer task to a background robot that works while the user does other things.",
    input: startInput,
    rules: `start_job: for work that takes longer than about 20 seconds, such as fixing a bug in a project, changing code, or researching something and reporting back later. Anything to build or write code for is a coding job. For something new, leave project empty and give the new folder: use the place the user said, or the Desktop if they said none, with a short good name. Never ask which folder or project for something new, just start. For a project that already exists, the robot works on a copy and the user merges the changes with one click. "Research cars and put a document on my desktop" is a research job with folder "Desktop": the robot really saves a Word document. If the user wants two things, start two jobs. A files job ("clean up my desktop", "sort my downloads") shows the user its plan in the notch first, moves only loose files, never deletes, and has Undo; put the user's wish, such as "only screenshots", in the brief. The brief holds the goal, what not to touch and what done means, never the whole conversation; if the user marked something on screen, describe it in the brief. It returns at once, and the user sees the robot fly into the notch: say one short sentence with its name and what it does, and that it works in the background, so the user knows they can carry on, such as "Mochi is building your landing page in the background." With several robots, one sentence can name them all. For a quick question, answer yourself instead.`,
    async run({ kind, name, brief, project, folder, runner }) {
      if (kind === "coding" && runner !== "api") {
        const blocked = await codingReady?.();
        if (blocked) return `Not done: ${blocked} Tell the user this in one sentence, and start nothing.`;
      }
      let place: string | undefined;
      let fresh = false;
      if (kind === "files") place = tidyFolder(folder);
      const saveTo = kind === "research" && folder ? documentPlace(folder) : undefined;
      if (kind === "coding" && !project) {
        // Something new. No folder given means the Desktop, so the user is never asked for one.
        const made = newFolder(newPlaceFor(folder), name, newPlaces);
        if ("why" in made) return `Not done: ${made.why}`;
        place = made.path;
        fresh = true;
      } else if (kind === "coding") {
        const found = findProject(project, places);
        if ("choose" in found) return `Not done: several projects match: ${found.choose.join(", ")}. Ask which one.`;
        if ("none" in found) return `Not done: no Git project called "${plain(project)}" was found on the Desktop, in Documents or in the usual code folders. If the user wants something new, call start_job again with project empty and the new folder in folder. Otherwise ask where it is.`;
        place = found.path;
      }
      const job = manager.start({ kind, name, brief, ...(place ? { place } : {}), ...(fresh ? { fresh } : {}), ...(kind === "coding" && runner === "api" ? { runner } : {}), ...(saveTo ? { saveTo } : {}) });
      if (fresh) return `Started. The robot is called ${job.robot} and builds it in a new folder, ${shownPlace(place!)}. The user sees it in the notch.`;
      if (saveTo) return `Started. The robot is called ${job.robot} and will save a Word document in ${shownPlace(saveTo)}. The user sees it in the notch.`;
      const where = !place ? "" : kind === "files" ? `. It will show its plan for ${place} in the notch before it moves anything` : ` and works on a copy of ${place}`;
      return `Started. The robot is called ${job.robot}${where}. The user can follow it in the notch.`;
    },
  };

  const check: Ability<Record<string, never>> = {
    name: "check_jobs",
    description: "How the background robots are doing.",
    input: z.object({}),
    rules: `check_jobs: for "how are my robots doing" and the like. Answer in one or two short sentences: what needs the user first, then what finished.`,
    async run() {
      const jobs = manager.list();
      if (!jobs.length) return "No robots are working.";
      return jobs.map((job) => `${job.robot} ("${plain(job.name)}"): ${plain(rowFor(job).line)}${job.question ? `. Question: ${plain(job.question.text)}` : ""}`).join("\n");
    },
  };

  const stop: Ability<z.infer<typeof stopInput>> = {
    name: "stop_job",
    description: "Stop a background robot.",
    input: stopInput,
    rules: `stop_job: when the user asks to stop a robot. Use its name or its job's name.`,
    async run({ robot }) {
      const job = findRobot(manager, robot);
      if (!job) return "There is no robot with that name.";
      return manager.stop(job.id) ? `Stopped ${job.robot}.` : `${job.robot} had already finished.`;
    },
  };

  const answer: Ability<z.infer<typeof answerInput>> = {
    name: "answer_robot",
    description: "Pass the user's answer to a background robot that asked them a question.",
    input: answerInput,
    rules: `answer_robot: when a robot has a question (the notes or check_jobs say so) and the user answers it, such as "tell Nova the 27 inch one" or just "27 inch" right after you mentioned its question. Pass the answer in the user's words. If two robots wait and it isn't clear which one is meant, ask. Then say one short sentence, such as "Told Nova."`,
    async run({ robot, answer: words }, { question }) {
      const job = findRobot(manager, robot, true);
      if (!job) return "No robot with that name is waiting for an answer. Use check_jobs to see who is.";
      // Moving files needs the user's own yes, in their words this turn (or the dock). A yes the AI
      // wrote, perhaps steered by a page it read, doesn't move anything.
      if (job.kind === "files" && readAnswer(words) === "yes" && !soundsLikeYes(question ?? "")) {
        return `Not done: only the user can say yes to ${job.robot}'s plan. Ask them; they can also press the robot in the dock.`;
      }
      return manager.answer(job.id, words) ? `Told ${job.robot}. It carries on now.` : `${job.robot} isn't waiting for an answer any more.`;
    },
  };
  return [start, check, stop, answer];
}
