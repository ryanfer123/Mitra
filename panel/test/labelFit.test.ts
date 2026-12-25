// labelFit.test.ts: checks the maths that nudges a label back inside the figure's box.
import { describe, expect, it } from "vitest";
import { placeTag, shiftInside } from "../src/labelFit.ts";

const box = { left: 6, top: 40, right: 714, bottom: 550 };
const tag = (left: number, top: number, w = 100, h = 36) => ({ left, top, right: left + w, bottom: top + h });

describe("shiftInside", () => {
  it("does nothing for a label that already fits", () => {
    expect(shiftInside(tag(100, 100), box)).toEqual({ dx: 0, dy: 0 });
  });

  it("pushes a label that sticks out on the left back in", () => {
    expect(shiftInside(tag(-22, 100), box)).toEqual({ dx: 28, dy: 0 });
  });

  it("pulls a label that sticks out on the right back in", () => {
    expect(shiftInside(tag(650, 100), box)).toEqual({ dx: -36, dy: 0 });
  });

  it("fixes the top and the bottom", () => {
    expect(shiftInside(tag(100, 30), box)).toEqual({ dx: 0, dy: 10 });
    expect(shiftInside(tag(100, 530), box)).toEqual({ dx: 0, dy: -16 });
  });

  it("leaves a label bigger than the box where its left and top edges fit", () => {
    expect(shiftInside(tag(0, 0, 2000, 2000), box)).toEqual({ dx: 6, dy: 40 });
  });
});

describe("placeTag", () => {
  it("stacks wrapped labels instead of overlapping them", () => {
    const first = tag(200, 90);
    const next = placeTag(tag(200, 118), box, [first]);
    expect(next.top).toBe(first.bottom + 5);
    expect(next.left).toBe(first.left);
  });

  it("does not interfere with neighbouring columns", () => {
    const original = tag(200, 118);
    expect(placeTag(original, box, [tag(340, 90)])).toEqual(original);
  });

  it("keeps the zoom controls clear on a narrow figure", () => {
    const buttons = tag(590, 520, 120, 30);
    const placed = placeTag(tag(640, 522), box, [buttons]);
    expect(placed.bottom).toBe(515);
    expect(placed.right).toBe(box.right);
  });

  it("uses another free gap if both adjacent slots are occupied", () => {
    const labels = [tag(15, 50), tag(15, 91), tag(15, 132)];
    expect(placeTag(tag(15, 85), box, labels).top).toBe(173);
  });
});
