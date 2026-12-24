// guide.test.ts: checks the pure pieces of the guide cursor, the gliding and leaning maths.
// (Its DOM and animation need a real browser: those are checked by eye with dev/replay.html.)
import { describe, expect, it } from "vitest";
import { approach, lean } from "../src/guide.ts";

describe("approach", () => {
  it("closes about 95% of the gap in 0.3 seconds", () => {
    let x = 0;
    for (let i = 0; i < 30; i++) x = approach(x, 100, 0.01); // 30 frames of 10 ms
    expect(x).toBeGreaterThan(94);
    expect(x).toBeLessThan(96);
  });

  it("gives the same result whatever the frame rate", () => {
    let a = 0;
    let b = 0;
    for (let i = 0; i < 30; i++) a = approach(a, 100, 0.01);
    for (let i = 0; i < 15; i++) b = approach(b, 100, 0.02);
    expect(Math.abs(a - b)).toBeLessThan(0.001);
  });

  it("never overshoots and stays put when already there", () => {
    expect(approach(100, 100, 0.016)).toBe(100);
    expect(approach(0, 100, 10)).toBeLessThanOrEqual(100);
  });
});

it("leans into the movement, but never falls over", () => {
  expect(lean(0)).toBe(0);
  expect(lean(350)).toBe(10);
  expect(lean(-350)).toBe(-10);
  expect(lean(99_999)).toBe(22);
  expect(lean(-99_999)).toBe(-22);
});
