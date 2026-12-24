/**
 * What an "ability" is: one thing the agent can look up or start in the middle of an answer, such as
 * searching the web or getting the weather.
 *
 * Where it fits: each ability is one small file in this folder, and index.ts lists them all. The turn
 * runner only knows this shape. So a new ability needs a new file and one line in index.ts, and
 * nothing else in the helper changes.
 *
 *   the model asks ──▶ input (checked) ──▶ run() ──▶ text for the model
 *                                            └──▶ results.add(...)  numbered things it can show as cards
 */
import type { z } from "zod";
import type { ScreenInfo } from "../screen.ts";
import type { ResultMemory } from "./results.ts";

export interface AbilityContext {
  /** Aborted when the user interrupts. Pass it to every request. */
  signal: AbortSignal;
  turnId: string;
  /** Everything found so far. Whatever is added here can be shown with Show(number). */
  results: ResultMemory;
  /** What the user said this turn, in their own words. Empty when unknown. */
  question?: string;
  /** Mitra's own widgets that were open when they spoke. Left out when none were, or unknown. */
  widgets?: ScreenInfo["widgets"];
}

export interface Ability<Input = unknown> {
  /** What the model calls it, such as "search_web". */
  name: string;
  /** One line for the model: what it does. */
  description: string;
  /** Checks what the model sent, and also describes the input to the model. */
  input: z.ZodType<Input>;
  /** One to three lines for the prompt: when to use it and when not to. */
  rules: string;
  /**
   * The model needs nothing back: once it has spoken, the answer can end without asking it again.
   * Saves one call to the model when every call of a round is like this.
   */
  final?: boolean;
  /**
   * Do it, and return plain text for the model. Expected problems (nothing found, no key) are also
   * text, so the model can tell the user. Anything thrown becomes a general "it failed".
   */
  run(input: Input, context: AbilityContext): Promise<string>;
}
