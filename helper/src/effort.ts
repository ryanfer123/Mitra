/**
 * How hard the model thinks before it answers.
 *
 * Where it fits: turn.ts asks this before each call to the model. Thinking is the longest wait before
 * the first spoken word, and most questions are plain talk, so those get low effort. A question that
 * wants a drawing, has the user's red marks, or may change the drawing on the panel gets medium, and
 * so does every round after a lookup, because that is when cards and widgets are written.
 */
export type Effort = "low" | "medium";

/** Words that ask for an explanation, a drawing or a look at the screen. */
const WANTS_A_DRAWING =
  /\b(how (?:does|do|did|would|could|can|to)|how (?:is|are) \w+(?: \w+)? (?:made|built|formed)|why (?:does|do|is|are)|explain|draw|sketch|diagram|picture|visuali[sz]e|show me|3d|model|build|works?|working|inside|parts?|what(?:'s| is| are) (?:this|that|these|those|here)|this|here|plan|trip|itinerary|compare|route)\b/i;

export function effortFor(turn: { question: string; round: number; marked: boolean; drawingOnPanel: boolean }): Effort {
  if (turn.round > 0 || turn.marked || turn.drawingOnPanel) return "medium";
  return WANTS_A_DRAWING.test(turn.question) ? "medium" : "low";
}
