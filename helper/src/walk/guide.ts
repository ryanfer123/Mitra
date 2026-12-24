/**
 * Guided walkthroughs: for a how-to on the screen, Mitra circles one step at a time and follows
 * the user until the goal is reached. It never clicks; the user does.
 *
 *   "how do I make a PR?" ──▶ model: walkthrough_step(goal, first circle) ──▶ walk.step ──▶ app circles it
 *        app watches: a click, typing, a menu, a new window, a page change ──▶ walk.next (a new turn)
 *              └─ walk.look ──▶ turn.screen ──▶ model: next circle, or walkthrough_end
 *        the next button isn't on the screen ──▶ a scroll step: an arrow, then a new look where it lands
 *        goal reached ──▶ walk.end done, and the steps are kept in walkthroughs.json (book.ts)
 *
 * Every step looks at the screen first. A remembered walkthrough only tells the model what came next
 * last time, never where: another page of the same site has its button somewhere else.
 *
 * Where it fits: the walkthrough abilities (abilities/walkthrough.ts) call step() and end(). turn.ts
 * asks for the notes, and tells this file which turn heard which line.
 *
 * Only one walkthrough is on at a time. A new one replaces the old.
 */
import { plain } from "../note.ts";
import type { HelperMessage, WalkHappening, WalkWait } from "../protocol.ts";
import type { Front, Remembered, WalkBook, WalkMark, WalkStep } from "./book.ts";
import { MAX_STEPS } from "./book.ts";

/** What the app reported in walk.next. */
export interface WalkReport {
  walkId: string;
  step: number;
  happened: WalkHappening[];
  at?: { x: number; y: number } | undefined;
  front?: Front | undefined;
}

interface Active {
  id: string;
  goal: string;
  app: string;
  steps: WalkStep[];
  /** The turn that showed each step, by step index, so the spoken line can be added to it. */
  shownIn: string[];
  /** The remembered walkthrough being followed, if any. */
  recipe?: Remembered;
  /** Which step of the recipe the current step is, while the user stays on its path. */
  onRecipe?: number;
  /** The newest walk.next, so the next step knows the window it is shown in. */
  lastReport?: WalkReport;
  /** Turns that called a walkthrough ability. A turn that didn't ends the walkthrough. */
  touched: Set<string>;
}

export class WalkGuide {
  private active: Active | undefined;
  private readonly book: WalkBook;
  private readonly send: (message: HelperMessage) => void;
  private readonly makeId: () => string;

  constructor(deps: { book: WalkBook; send(message: HelperMessage): void; makeId?(): string }) {
    this.book = deps.book;
    this.send = deps.send;
    this.makeId = deps.makeId ?? (() => `walk-${Date.now().toString(36)}-${Math.random().toString(36).slice(2, 6)}`);
  }

  get isOn(): boolean {
    return this.active !== undefined;
  }

  get walkId(): string | undefined {
    return this.active?.id;
  }

  /**
   * Circle the next step. Starts a walkthrough when none is on, or when a spoken question gives a new
   * goal. `app` is the app in front for this turn. Returns the text the model gets back.
   */
  step(
    turnId: string,
    input: { goal: string; target: string; words?: string; marks: WalkMark[]; waitFor: WalkWait; remembered: string },
    app: string | undefined,
    spoken: boolean,
  ): string {
    let walk = this.active;
    const goal = input.goal.trim() || walk?.goal || input.target;
    // Only a spoken question can start a new walkthrough over an old one. In a step turn the model
    // may reword the goal a little, and that must not start the count again.
    if (!walk || (spoken && input.goal.trim() && !sameGoal(walk.goal, input.goal))) {
      const recipe = input.remembered.trim() ? this.book.get(input.remembered.trim()) : undefined;
      walk = {
        id: this.makeId(),
        goal: goal.slice(0, 80),
        app: app ?? "",
        steps: [],
        shownIn: [],
        touched: new Set(),
        ...(recipe ? { recipe, onRecipe: 0 } : {}),
      };
      this.active = walk;
    } else if (walk.recipe && walk.onRecipe !== undefined && walk.lastReport) {
      // A step the model chose itself: still on the remembered path only if it circles the same thing.
      const expected = walk.recipe.steps[walk.onRecipe + 1];
      walk.onRecipe = expected && sameTarget(expected.target, input.target) ? walk.onRecipe + 1 : undefined;
    }
    if (!walk.app && app) walk.app = app;
    walk.touched.add(turnId);
    if (walk.steps.length >= MAX_STEPS * 2) {
      this.end(turnId, false);
      return "That walkthrough was too long, so it ended. Tell the user plainly and briefly.";
    }
    const shown: WalkStep = {
      target: input.target.trim().slice(0, 40) || "this",
      marks: input.marks,
      waitFor: input.waitFor,
      say: "",
      ...(walk.lastReport?.front ? { front: walk.lastReport.front } : {}),
    };
    this.show(turnId, walk, shown, input.waitFor === "click" ? input.words?.trim() : undefined);
    if (scrolls(shown.waitFor)) {
      return `Step ${walk.steps.length} shows an arrow for scrolling. Mitra asks you again when the user has scrolled. Say one short sentence about scrolling and nothing more.`;
    }
    return `Step ${walk.steps.length} is circled. Mitra now watches what the user does and asks you again. Say one short sentence about this step and nothing more.`;
  }

  /** The goal is reached (reached) or the user wants to stop. Returns the text for the model. */
  end(turnId: string, reached: boolean): string {
    const walk = this.active;
    if (!walk) return "No walkthrough is on.";
    walk.touched.add(turnId);
    this.active = undefined;
    this.send({ type: "walk.end", walkId: walk.id, reason: reached ? "done" : "stopped" });
    if (reached && walk.steps.length >= 2 && walk.app) {
      try {
        this.book.save({ app: walk.app, goal: walk.goal, steps: walk.steps, ...(walk.recipe ? { replaces: walk.recipe.id } : {}) });
      } catch {
        // A full disk only means it isn't remembered. The walkthrough itself still ended well.
      }
    }
    return reached
      ? "The walkthrough is done and the circles are gone. Say in a few words that it's done."
      : "The walkthrough has stopped. Say so in a few words, or answer what the user asked.";
  }

  /** The user stopped it on the Mac (Esc, the Stop pill, or a minute with nothing done). */
  stoppedByUser(walkId: string): void {
    if (this.active?.id === walkId) this.active = undefined;
  }

  /** A walk.next arrived: keep it, for the next step's window. False if it isn't this walkthrough's. */
  heard(report: WalkReport): boolean {
    const walk = this.active;
    if (!walk || walk.id !== report.walkId || report.step !== walk.steps.length) return false;
    walk.lastReport = report;
    return true;
  }

  /** The words spoken in a turn that showed a step become that step's line, kept with it. */
  spoke(turnId: string, lines: string[]): void {
    const walk = this.active;
    if (!walk || lines.length === 0) return;
    const index = walk.shownIn.lastIndexOf(turnId);
    const step = walk.steps[index];
    if (step && !step.say) step.say = lines.join(" ").slice(0, 200);
  }

  /** A turn that ran with a walkthrough on but never touched it means the user moved on. */
  endIfUntouched(turnId: string): void {
    const walk = this.active;
    if (walk && !walk.touched.has(turnId)) {
      this.active = undefined;
      this.send({ type: "walk.end", walkId: walk.id, reason: "stopped" });
    }
  }

  // ── Notes for the model ──────────────────────────────────────────────────────────────────────

  /** For a spoken question: the walkthrough that is on, and the ones remembered for the app in front. */
  noteForQuestion(app: string | undefined): string {
    const parts: string[] = [];
    const walk = this.active;
    if (walk) {
      parts.push(
        `[A walkthrough is on. ${this.progress(walk)} If the user's words are about it (a question, "skip that", "go back"), keep it going with walkthrough_step. If they say stop, call walkthrough_end with reached false. If they ask about something else, just answer: the walkthrough then ends.]`,
      );
    }
    const remembered = this.book.forApp(app);
    if (remembered.length > 0) {
      const list = remembered
        .map((each) => `${each.id}: «${plain(each.goal)}» (${each.steps.map((step) => plain(step.target)).join(", ")})`)
        .join("; ");
      parts.push(
        `[Walkthroughs you guided before in this app, with their steps: ${list}. If the user wants one of these again, pass its id as remembered when you start.]`,
      );
    }
    return parts.length ? `${parts.join("\n")}\n\n` : "";
  }

  /** For a walk.next turn: what the user just did, and what to do now. */
  noteForStep(report: WalkReport): string {
    const walk = this.active;
    if (!walk) return "";
    const current = walk.steps.at(-1);
    const remembered =
      walk.recipe && walk.onRecipe !== undefined ? walk.recipe.steps[walk.onRecipe + 1] : undefined;
    const hint = remembered ? ` Last time, the next step was «${plain(remembered.target)}».` : "";
    const app = report.front?.app ? ` ${plain(report.front.app)} is in front now.` : "";
    return `[Walkthrough. ${this.progress(walk)} The user just ${describe(report, current)}.${app}${hint} The snapshot shows the screen now, with the menu bar at the top and a faint blue grid numbered 100 to 900 on the same 0 to 1000 scale as your marks, to place the circle exactly (the grid isn't on the user's screen). First say one short sentence (under 12 words), such as "Now click Create pull request." or "That's it, you're done." Then, if the goal is reached, call walkthrough_end with reached true; otherwise call walkthrough_step with the goal unchanged and the next thing to circle, visible in the snapshot. If that thing is not in the snapshot but further down or up the page, make it a scroll step (waitFor scroll_down or scroll_up) and never circle something else instead. If the user went off the path, circle what gets them back on it.]`;
  }

  private progress(walk: Active): string {
    const steps = walk.steps.map((step, i) => `${i + 1}. ${plain(step.target)}${step.waitFor === "type" ? " (type)" : scrolls(step.waitFor) ? " (scroll)" : ""}`).join(", ");
    return `Goal: «${plain(walk.goal)}». Steps so far: ${steps || "none"}. Step ${walk.steps.length} is circled now.`;
  }

  private show(turnId: string, walk: Active, step: WalkStep, words?: string): void {
    // The same turn circling again (the model asked twice, or moved its circle) moves that step's
    // circle. It is still one step, so the count doesn't jump.
    if (walk.shownIn.at(-1) === turnId) {
      const old = walk.steps.pop();
      walk.shownIn.pop();
      if (old?.say && !step.say) step.say = old.say;
      if (old?.front && !step.front) step.front = old.front;
    }
    walk.steps.push(step);
    walk.shownIn.push(turnId);
    this.send({
      type: "walk.step",
      turnId,
      walkId: walk.id,
      step: walk.steps.length,
      goal: walk.goal,
      marks: step.marks,
      waitFor: step.waitFor,
      ...(words ? { words: words.slice(0, 80) } : {}),
    });
  }
}

/** A step that asks the user to scroll, not to click or type. */
function scrolls(waitFor: WalkWait | undefined): boolean {
  return waitFor === "scroll_down" || waitFor === "scroll_up";
}

function describe(report: WalkReport, current: WalkStep | undefined): string {
  const target = current ? `«${plain(current.target)}»` : "the circle";
  const said: string[] = [];
  for (const what of report.happened) {
    switch (what) {
      case "clicked_target":
        said.push(`clicked the circled ${target}`);
        break;
      case "clicked_elsewhere":
        said.push(
          report.at
            ? `clicked somewhere else, at about ${Math.round(report.at.x)},${Math.round(report.at.y)} of 1000, not on ${target}`
            : `clicked somewhere else, not on ${target}`,
        );
        break;
      case "typed":
        said.push("typed something");
        break;
      case "scrolled":
        said.push("scrolled");
        break;
      case "menu":
        said.push("opened a menu");
        break;
      case "window":
        said.push("a new window or sheet appeared");
        break;
      case "page":
        said.push("the page or window title changed");
        break;
      case "app":
        said.push("switched to another app");
        break;
    }
  }
  return said.join(", and ") || "did something";
}

const words = (text: string) => text.toLowerCase().replace(/[^\p{L}\p{N}]+/gu, " ").trim();
function sameGoal(a: string, b: string): boolean {
  return words(a) === words(b);
}
function sameTarget(a: string, b: string): boolean {
  return words(a) === words(b);
}
