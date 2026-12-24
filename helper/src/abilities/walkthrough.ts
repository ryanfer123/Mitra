/**
 * Guided walkthroughs: circle one step of a how-to, and Mitra follows the user to the next.
 *
 * Where it fits: one of the abilities in index.ts. The real work is in walk/guide.ts. Every field is
 * one the model must fill in ("" when it isn't needed), because GPT-6 Luna gets stuck in optional
 * fields it doesn't need (see abilities/jobs.ts).
 */
import { z } from "zod";
import { WALK_WAITS } from "../protocol.ts";
import type { WalkGuide } from "../walk/guide.ts";
import type { Ability } from "./types.ts";

const mark = z.object({
  x: z.number().min(0).max(1000).describe("Left edge on the snapshot, 0 to 1000"),
  y: z.number().min(0).max(1000).describe("Top edge on the snapshot, 0 to 1000"),
  width: z.number().min(0).max(1000).describe("Box width on the snapshot, 0 to 1000"),
  height: z.number().min(0).max(1000).describe("Box height on the snapshot, 0 to 1000"),
  style: z.enum(["ring", "circle", "arrow"]).describe('"ring" for a button or box, "circle" for text or an area, "arrow" for a small spot'),
});

const stepInput = z.object({
  goal: z.string().trim().min(1).max(80).describe('What the whole walkthrough gets done, in 2 to 8 words, such as "Open a pull request". The same on every step'),
  target: z.string().trim().min(1).max(40).describe('What this step circles, in 1 to 4 words, such as "New pull request button". On a scroll step, what the user is scrolling to'),
  words: z.string().trim().max(80).describe('The words written on the thing to click, copied exactly from the snapshot, such as "New pull request". They place the circle. Only words you can read in the snapshot. Empty for an icon with no words, a box to type in, or a scroll step'),
  marks: z.array(mark).min(1).max(3).describe("Usually one mark: the thing to click or type into now. On a scroll step, one box around the page or list to scroll"),
  waitFor: z
    .enum(WALK_WAITS)
    .describe('"type" when this step is typing into the circled box (a click into it is not the step yet). "scroll_down" or "scroll_up" when the next thing is not in the snapshot but further down or up the page: an arrow is drawn instead of a circle. Otherwise "click"'),
  remembered: z.string().trim().max(10).default("").describe("The id of a walkthrough you guided before, such as w2, when this is that one again. Otherwise empty"),
});

const endInput = z.object({
  reached: z.boolean().describe("true when the snapshot shows the goal is reached, false when the user wants to stop"),
});

export function walkthroughAbilities(guide: WalkGuide, appInFront: (turnId: string) => { app?: string; spoken: boolean }): Ability<any>[] {
  const step: Ability<z.infer<typeof stepInput>> = {
    name: "walkthrough_step",
    description:
      "Circle the next step of a multi-step how-to on the user's live screen. Mitra then watches what they do (a click, typing, a menu, a new window or page) and asks you for the step after, with a fresh snapshot, until you call walkthrough_end. Coordinates are 0 to 1000 on the snapshot (0,0 top-left).",
    input: stepInput,
    rules:
      "walkthrough_step: when the user asks how to do something on their screen that takes more than one click or field, guide them through it instead of describing every step: first say one short sentence about the first thing to do, then call walkthrough_step with the goal and only that first thing. Every step circles one thing that is visible in the snapshot right now, such as a button, menu, tab or box, never a keyboard shortcut or something not on screen yet. When the next thing is further down or up the page, not in the snapshot, use waitFor scroll_down or scroll_up and say to scroll: never circle something else in its place. When the window or page itself has a way, such as its own button or tools menu, use it rather than the app's menu bar. Mitra watches what they do and asks you for each next step with a fresh snapshot. For a single thing to point at, just circle it. You never click: the user does.",
    final: true,
    async run(input, { signal, turnId }) {
      signal.throwIfAborted();
      const { app, spoken } = appInFront(turnId);
      // A scroll step has one area to scroll, so one arrow.
      const asked = input.waitFor.startsWith("scroll") ? input.marks.slice(0, 1) : input.marks;
      const marks = asked.map(({ x, y, width, height, style }) => ({ x, y, width, height, style }));
      return guide.step(turnId, { ...input, marks }, app, spoken);
    },
  };
  const end: Ability<z.infer<typeof endInput>> = {
    name: "walkthrough_end",
    description: "End the walkthrough that is on: its goal is reached, or the user wants to stop.",
    input: endInput,
    rules: "walkthrough_end: call it when a walkthrough's goal is reached on the snapshot, or the user says stop.",
    final: true,
    async run({ reached }, { signal, turnId }) {
      signal.throwIfAborted();
      return guide.end(turnId, reached);
    },
  };
  return [step, end];
}
