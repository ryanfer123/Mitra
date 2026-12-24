/**
 * Reads the AI's `choices = Choices([...])` line: ready answers to the question it just asked.
 *
 * Where it fits: like Place in placement.ts, turn.ts catches this line, and it never reaches the
 * panel. When an answer ends with a question, the question stays in the notch until the user
 * replies, with these answers as buttons under it.
 *
 *   Which one do you want?
 *   choices = Choices(["27 inch", "32 inch"])   ──▶ [27 inch] [32 inch]
 */
const CHOICES_LINE = /^\s*\$?\w+\s*=\s*Choices\(([\s\S]*)\)\s*$/;

/** True for any Choices line, also a broken one, so it is never sent to the renderer. */
export function isChoices(code: string): boolean {
  return CHOICES_LINE.test(code);
}

/** At most three answers of at most 40 characters, the most a row of buttons can show. */
export function readChoices(code: string): string[] {
  const inside = CHOICES_LINE.exec(code)?.[1] ?? "";
  const answers = [...inside.matchAll(/"((?:[^"\\]|\\.)*)"/g)].map((m) => m[1]!.replace(/\\(.)/g, "$1").trim());
  return [...new Set(answers)].filter((a) => a && a.length <= 40).slice(0, 3);
}

/** The question an answer ends with, or undefined when it doesn't end with one. */
export function closingQuestion(lines: string[]): string | undefined {
  const last = lines.at(-1)?.trim();
  return last && /\?["'”’)]*$/.test(last) ? last.slice(0, 300) : undefined;
}
