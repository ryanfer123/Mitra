// @vitest-environment jsdom
// clip.test.ts: the rules behind a clip of a 3D answer (src/clip/): when things happen, how a sentence is
// cut into captions, what goes into the picture, and the pretend clock. The look itself is judged from
// pictures (dev/clip.mjs), because it needs a real browser.
import { describe, expect, it } from "vitest";
import { ClipClock } from "../src/clip/clock.ts";
import { closeUp, spread } from "../src/clip/paint.ts";
import { captionsOf, hasFigure, INTRO, LONGEST, onlyFigures, OUTRO, plan, titleOf, type Take } from "../src/clip/timeline.ts";

const line = (n: number, text: string, seconds: number) => ({ line: n, text, seconds });
const take = (lines: Take["lines"], draws: string[] = [], before: string[] = []): Take => ({
  before, lines, draws: draws.map((code) => ({ line: 0, code })),
});

describe("the plan of a clip", () => {
  it("opens on the finished model, then speaks the sentences one after another", () => {
    const p = plan(take([line(0, "One.", 2), line(1, "Two.", 3)]));
    expect(p.voice[0]).toEqual({ line: 0, at: INTRO, seconds: 2 });
    expect(p.voice[1]!.at).toBeGreaterThan(INTRO + 2);
    expect(p.voice[1]!.at).toBeLessThan(INTRO + 2.3);
    expect(p.seconds).toBeCloseTo(p.voiceEnds + OUTRO);
  });

  it("keeps the finished model through a first sentence that draws nothing", () => {
    const talksFirst: Take = { before: [], lines: [line(0, "Good one.", 2), line(1, "Look.", 2)], draws: [{ line: 1, code: "root = Stack([a])" }] };
    const p = plan(talksFirst);
    expect(p.introEnds).toBe(p.voice[1]!.at);
    expect(p.voice[0]!.at).toBe(INTRO);
  });

  it("stops after a whole sentence when the answer is longer than a post may be", () => {
    const p = plan(take(Array.from({ length: 40 }, (_, i) => line(i, `Sentence ${i}.`, 5))));
    expect(p.seconds).toBeLessThanOrEqual(LONGEST);
    expect(p.voice.length).toBeGreaterThan(20);
    expect(p.voice.at(-1)!.seconds).toBe(5);
  });

  it("survives a line without sound or words", () => {
    const p = plan(take([line(0, "", 1), line(1, "Hello.", Number.NaN)]));
    expect(p.captions).toEqual([]);
    expect(Number.isFinite(p.seconds)).toBe(true);
  });
});

describe("captions", () => {
  it("keeps a short sentence whole, for as long as it is spoken", () => {
    expect(captionsOf("Hot gas squeezes through.", 2, 3)).toEqual([{ from: 2, to: 5, text: "Hot gas squeezes through." }]);
  });

  it("cuts a long one at the comma, and loses no word", () => {
    const text = "Propellant lines feed fuel and oxidizer into the chamber, where ignition starts combustion.";
    const parts = captionsOf(text, 0, 6);
    expect(parts.map((p) => p.text)).toEqual([
      "Propellant lines feed fuel and oxidizer into the chamber,", "where ignition starts combustion.",
    ]);
    expect(parts[0]!.to).toBe(parts[1]!.from);
    expect(parts[1]!.to).toBeCloseTo(6);
  });

  it("does not leave a caption hanging on a small word", () => {
    for (const { text } of captionsOf("The fan compresses incoming air and the hot gases drive the turbine at the back of the long engine.", 0, 6)) {
      expect(text).not.toMatch(/ (the|of|and|at)$/);
    }
  });

  it("reads Hindi too", () => {
    const text = "रॉकेट इंजन ईंधन जलाता है और गर्म गैस नीचे की ओर बहुत तेज़ी से निकलती है जिससे रॉकेट ऊपर जाता है।";
    expect(captionsOf(text, 0, 5).map((p) => p.text).join(" ")).toBe(text);
  });
});

describe("what goes into the picture", () => {
  const figure = 'engine = Figure("Rocket \\"engine\\"", [shell])';

  it("knows a 3D answer from one with only cards", () => {
    expect(hasFigure(["root = Stack([engine])", figure])).toBe(true);
    expect(hasFigure(['root = Stack([a])', 'a = News(1, "Figure(", "Src")'])).toBe(false);
  });

  it("leaves out the cards beside the model", () => {
    const only = onlyFigures(take([], ["root = Stack([engine, facts])", figure, 'facts = Card("Facts", [])']));
    expect(only.draws[0]!.code).toBe("root = Stack([engine])");
  });

  it("puts two models side by side", () => {
    const only = onlyFigures(take([], ["root = Stack([a, b])", 'a = Figure("A", [])', 'b = Figure("B", [])']));
    expect(only.draws[0]!.code).toBe('root = Stack([a, b], "row")');
  });

  it("takes the title from the newest figure, also when the answer only changed a part", () => {
    expect(titleOf(take([], ["root = Stack([engine])", figure]))).toBe('Rocket "engine"');
    expect(titleOf(take([], ['shell = Box([1,1,1], [0,0,0], "paint:#f00")'], [figure]))).toBe('Rocket "engine"');
    expect(titleOf(take([], []))).toBe("");
  });
});

describe("labels", () => {
  it("move apart until none covers another, and stay put when there is room", () => {
    expect(spread([{ top: 0, height: 20 }, { top: 60, height: 20 }])).toEqual([0, 0]);
    const [up, down] = spread([{ top: 0, height: 40 }, { top: 25, height: 20 }], 5);
    expect(up).toBeCloseTo(-10, 0);
    expect(down).toBeCloseTo(10, 0);
  });
});

describe("the little picture", () => {
  it("shows a tall model and a long one whole, in the middle", () => {
    const tall = closeUp({ x: 400, y: 100, width: 100, height: 600 }, 4 / 3, 0);
    expect(tall).toEqual({ x: 50, y: 100, width: 800, height: 600 });
    const long = closeUp({ x: 0, y: 300, width: 800, height: 100 }, 4 / 3, 0);
    expect(long).toEqual({ x: 0, y: 50, width: 800, height: 600 });
  });
});

describe("the pretend clock", () => {
  it("runs timers in order and one round of frames, only when told", async () => {
    const clock = new ClipClock();
    const seen: string[] = [];
    clock.setTimeout(() => seen.push("late"), 40);
    clock.setTimeout(() => seen.push("early"), 10);
    const again = (time: number) => {
      seen.push(`frame ${time}`);
      if (seen.length < 3) clock.requestFrame(again);
    };
    clock.requestFrame(again);
    expect(seen).toEqual([]);
    await clock.advance(20);
    expect(seen).toEqual(["early", "frame 20", "frame 20"]);
    await clock.advance(20);
    expect(seen.at(-1)).toBe("late");
    clock.setTimeout(() => seen.push("never"), 5);
    clock.forgetTimers();
    await clock.advance(20);
    expect(seen).not.toContain("never");
  });
});
