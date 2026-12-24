// Tests for when cards appear: spread over the sentences if they were written in one go, and left
// alone if the AI already placed them, or if the panel shows a 3D drawing.
import { expect, it } from "vitest";
import { CardTiming } from "../src/drawing/timing.ts";

/** Place [line, code] pairs and give back "line code" texts. */
function run(firstLine: number, ...parts: [number, string][]): string[] {
  const timing = new CardTiming();
  timing.startRound(firstLine);
  const placed = [...parts.flatMap(([line, code]) => timing.place(code, line)), ...timing.flush()];
  return placed.map(({ line, code }) => `${line} ${code}`);
}

it("spreads cards that were all written after the last sentence", () => {
  // Line 0 was "Let me check." before the lookup. Lines 1 to 3 are the answer.
  expect(run(1, [3, "root = Stack([a, b, c, d])"], [3, "a = Show(1)"], [3, "b = Show(5)"], [3, "c = Show(6)"], [3, "d = Show(7)"])).toEqual([
    "1 root = Stack([a, b, c, d])", "1 a = Show(1)", "2 b = Show(5)", "3 c = Show(6)", "3 d = Show(7)",
  ]);
});

it("leaves cards alone that follow their sentences", () => {
  const parts: [number, string][] = [[0, "root = Stack([a, b])"], [0, "a = Show(1)"], [1, "b = Show(2)"]];
  expect(run(0, ...parts)).toEqual(parts.map(([line, code]) => `${line} ${code}`));
});

it("keeps the text of a card together with its card", () => {
  expect(run(0, [2, "root = Stack([day])"], [2, 'day = Card("Day 1", [t])'], [2, 't = Text("Old town")'])).toEqual([
    "0 root = Stack([day])", '0 day = Card("Day 1", [t])', '0 t = Text("Old town")',
  ]);
});

it("shows cards inside root with the first sentence", () => {
  expect(run(1, [2, "root = Stack([Show(1), Show(2)])"])).toEqual(["1 root = Stack([Show(1), Show(2)])"]);
});

it("never moves a 3D drawing", () => {
  const parts: [number, string][] = [
    [1, "root = Stack([fig])"], [1, 'fig = Figure("Motor", [rotor])'], [2, "rotor = Cyl(1, 2)"],
  ];
  expect(run(0, ...parts)).toEqual(parts.map(([line, code]) => `${line} ${code}`));
});

it("hands out a root that nothing follows, and cards written without any sentence", () => {
  expect(run(0, [0, "root = Stack([a])"])).toEqual(["0 root = Stack([a])"]);
  expect(run(2, [1, "a = Show(1)"])).toEqual(["1 a = Show(1)"]); // Line 2 was never spoken.
});
