// Tests for effortFor (src/effort.ts): plain talk thinks less, drawings, marks and lookups more.
import { describe, expect, it } from "vitest";
import { effortFor } from "../src/effort.ts";

const plain = { round: 0, marked: false, drawingOnPanel: false };

describe("effortFor", () => {
  it("gives low effort to plain talk", () => {
    for (const question of ["Hi Mitra, how are you?", "What's the capital of Japan?", "Thanks!", "Tell me a joke.", "What's new in AI?"]) {
      expect(effortFor({ question, ...plain })).toBe("low");
    }
  });

  it("gives medium effort to questions that want a drawing or a look at the screen", () => {
    for (const question of [
      "How does a rocket engine work?",
      "Explain how a washing machine spins.",
      "Draw me a gearbox.",
      "What is this?",
      "Plan a three day trip to Kyoto.",
      "Compare Mercury, Venus and Mars.",
    ]) {
      expect(effortFor({ question, ...plain })).toBe("medium");
    }
  });

  it("gives medium effort after a lookup, with red marks, or while a drawing is on the panel", () => {
    expect(effortFor({ question: "Hi", ...plain, round: 1 })).toBe("medium");
    expect(effortFor({ question: "Hi", ...plain, marked: true })).toBe("medium");
    expect(effortFor({ question: "Make it red", ...plain, drawingOnPanel: true })).toBe("medium");
  });
});
