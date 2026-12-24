/**
 * Background agents ("robots"): longer tasks that run while the user does other things.
 *
 * Where it fits: the main agent starts one with start_job (abilities/jobs.ts). The JobManager
 * (jobs/manager.ts) runs it with a Robot of the right kind, saves every change (jobs/store.ts) and
 * sends the list to the Mac app, which shows each robot in the notch's dock. Robots never speak to the
 * user: only the main agent does, and it hears about them through short notes.
 *
 *   queued ──▶ running ──▶ done
 *                │  ▲ └──▶ failed ──(try again)──▶ queued
 *       question │  │ the user's answer
 *                ▼  │
 *             question             stop, from any of these ──▶ stopped
 */
export type JobState = "queued" | "running" | "question" | "done" | "failed" | "stopped";

/**
 * coding: Claude Code works on a copy of a project. research: Mitra's own agent looks things up.
 * files: Mitra's own agent tidies a folder, such as the Desktop, after the user says yes to its plan.
 */
export type JobKind = "coding" | "research" | "files";

export interface Question {
  /** At most 200 characters. */
  text: string;
  /** 0 to 3 ready answers, each at most 40 characters. */
  options: string[];
}

export interface Result {
  /** At most 150 words, cut at the end of a sentence. */
  summary: string;
  /** A test command that really ran, and whether its last run passed. */
  test?: { command: string; passed: boolean };
  changes?: { files: number; added: number; removed: number };
  /** How many files a tidying job moved. Its journal can put them back. */
  moved?: number;
  sources?: { title: string; url: string }[];
  /** What the robot made and the user can open: a document, or a new project's index.html. */
  file?: string;
  /** The document the user asked for couldn't be saved. The findings are still in the summary. */
  notSaved?: boolean;
}

export interface Job {
  id: string;
  kind: JobKind;
  /** What it does, in a few words, such as "Fix the login bug". At most 40 characters. */
  name: string;
  /** The robot's own name and colour, so the user can tell them apart at a glance. */
  robot: string;
  color: number;
  /** What the main agent asked for: the goal, what not to touch, and what "done" means. */
  brief: string;
  /** The folder a coding or tidying job works on. */
  place?: string;
  /** A coding job that builds a new project: `place` began empty, so there is no copy and no merge. */
  fresh?: boolean;
  /** "auto": try Claude Code / Codex (most recently used first), then API fallback. "api": skip CLIs. */
  runner?: "auto" | "api";
  /** The folder a research job saves its document in, when the user asked for one. */
  saveTo?: string;
  state: JobState;
  /** One short line about what it is doing now, such as "Running the tests". */
  progress?: string;
  question?: Question;
  result?: Result;
  /** Why it failed, in one plain sentence. */
  problem?: string;
  /** The robot's copy of the project, and its branch, for a coding job. */
  copy?: { path: string; branch: string; base: string };
  /** The branch it was merged into, once the user clicked Merge. */
  merged?: string;
  /** A tidying job whose moves the user undid: how many went back, and the names that couldn't. */
  undone?: { back: number; left: string[] };
  /** The user's answers so far, in order. */
  answers: string[];
  /** What a robot needs to carry on after a question, such as a Claude Code session. */
  memory?: string;
  /** Something happened that the main agent hasn't been told yet. */
  unread: boolean;
  createdAt: string;
  updatedAt: string;
}

export type Outcome =
  | { kind: "done"; result: Result }
  | { kind: "question"; question: Question; memory: string }
  | { kind: "failed"; problem: string };

export interface RobotTools {
  signal: AbortSignal;
  /** A short line for the dock. Shown at most a few times a second. */
  progress(text: string): void;
  /** A line for the job's own log. Never shown in the notch. */
  log(line: string): void;
  /** Remember something about the job right away, such as where its copy is. */
  save(change: Partial<Pick<Job, "copy" | "memory">>): void;
}

export interface Robot {
  /** `answer` is the user's newest answer when the job carries on after a question. */
  run(job: Job, answer: string | undefined, tools: RobotTools): Promise<Outcome>;
}

/** Names with a bit of personality. Each new job takes the next free one. */
export const ROBOT_NAMES = ["Mochi", "Nova", "Pixel", "Bolt", "Juno", "Kiwi", "Orbit", "Pip"] as const;

/** Cut text to at most `words` words, ending at a full stop when there is one close enough. */
export function shorten(text: string, words: number): string {
  const all = text.trim().split(/\s+/);
  if (all.length <= words) return text.trim();
  const cut = all.slice(0, words).join(" ");
  const end = Math.max(cut.lastIndexOf(". "), cut.lastIndexOf("! "), cut.lastIndexOf("? "));
  return end > cut.length / 2 ? cut.slice(0, end + 1) : `${cut}…`;
}
