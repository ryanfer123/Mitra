/**
 * Walkthroughs Mitra has guided to the end, so the next time is faster.
 *
 *   ~/Library/Application Support/Mitra/memory/walkthroughs.json
 *
 * Where it fits: beside the memory files in memory/book.ts, in the same folder the user opens from
 * Settings > Memory. guide.ts saves a walkthrough here when its goal is reached, lists the ones for
 * the app in front with every question, and reminds the model what came next last time.
 *
 * One file, written whole each time through a temporary file, so a crash never leaves half of it.
 * A file the user broke by hand is read as empty and replaced on the next save.
 */
import { existsSync, mkdirSync, readFileSync, renameSync, writeFileSync } from "node:fs";
import { join } from "node:path";
import { looksSecret } from "../memory/secrets.ts";
import type { WalkWait } from "../protocol.ts";

export interface WalkMark {
  x: number;
  y: number;
  width: number;
  height: number;
  style: "ring" | "circle" | "arrow";
  label?: string;
}

export interface Front {
  app?: string;
  title?: string;
  frame?: { x: number; y: number; width: number; height: number };
}

/** One step as it was shown: what was circled, where, what Mitra said, and the window it was in. */
export interface WalkStep {
  target: string;
  marks: WalkMark[];
  waitFor: WalkWait;
  say: string;
  /** The window in front when the step was shown. The first step has none: it came from the question. */
  front?: Front;
}

export interface Remembered {
  id: string;
  app: string;
  goal: string;
  steps: WalkStep[];
  /** How many times it was guided to the end. */
  times: number;
  lastDone: string;
}

/** The most walkthroughs kept. The oldest one goes first. */
export const MAX_WALKS = 30;
/** Steps kept per walkthrough. */
export const MAX_STEPS = 12;

export class WalkBook {
  private readonly path: string;

  constructor(folder: string) {
    this.path = join(folder, "walkthroughs.json");
  }

  all(): Remembered[] {
    if (!existsSync(this.path)) return [];
    try {
      const data: unknown = JSON.parse(readFileSync(this.path, "utf8"));
      const list = (data as { walkthroughs?: unknown }).walkthroughs;
      return Array.isArray(list) ? list.filter(isRemembered) : [];
    } catch {
      return [];
    }
  }

  get(id: string): Remembered | undefined {
    return this.all().find((walk) => walk.id === id);
  }

  /** The ones for this app, the most recently used first. */
  forApp(app: string | undefined, limit = 5): Remembered[] {
    if (!app) return [];
    const name = app.trim().toLowerCase();
    return this.all()
      .filter((walk) => walk.app.trim().toLowerCase() === name)
      .sort((a, b) => b.lastDone.localeCompare(a.lastDone))
      .slice(0, limit);
  }

  /**
   * Keep a walkthrough that reached its goal. With `replaces`, it takes that one's place (the same
   * walkthrough, done again, maybe by a new path). Returns its id.
   */
  save(walk: { app: string; goal: string; steps: WalkStep[]; replaces?: string }, now = new Date()): string {
    const list = this.all();
    const old = walk.replaces ? list.find((each) => each.id === walk.replaces) : undefined;
    const id = old?.id ?? nextId(list);
    const kept: Remembered = {
      id,
      app: walk.app.slice(0, 100),
      goal: walk.goal.slice(0, 80),
      steps: walk.steps.slice(0, MAX_STEPS).map(cleanStep),
      times: (old?.times ?? 0) + 1,
      lastDone: now.toISOString(),
    };
    const rest = list.filter((each) => each.id !== id);
    const next = [kept, ...rest].sort((a, b) => b.lastDone.localeCompare(a.lastDone)).slice(0, MAX_WALKS);
    mkdirSync(join(this.path, ".."), { recursive: true });
    const temporary = `${this.path}.tmp`;
    writeFileSync(temporary, JSON.stringify({ walkthroughs: next }, null, 2) + "\n");
    renameSync(temporary, this.path);
    return id;
  }
}

function nextId(list: Remembered[]): string {
  const highest = list.reduce((top, walk) => Math.max(top, Number(/^w(\d+)$/.exec(walk.id)?.[1] ?? 0)), 0);
  return `w${highest + 1}`;
}

/** A window title can hold anything, a code from a mail say. One that looks secret isn't kept. */
function cleanStep(step: WalkStep): WalkStep {
  const front = step.front && { ...step.front };
  if (front?.title !== undefined && looksSecret(front.title)) delete front.title;
  return { ...step, ...(front ? { front } : {}) };
}

function isRemembered(value: unknown): value is Remembered {
  const walk = value as Remembered;
  return (
    typeof walk?.id === "string" &&
    typeof walk.app === "string" &&
    typeof walk.goal === "string" &&
    typeof walk.lastDone === "string" &&
    Array.isArray(walk.steps) &&
    walk.steps.every((step) => typeof step?.target === "string" && Array.isArray(step.marks))
  );
}
