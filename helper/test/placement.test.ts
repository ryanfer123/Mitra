import { describe, expect, test } from "vitest";
import { isPlacement, readPlacement } from "../src/drawing/placement.ts";

describe("Place lines", () => {
  test("a box and a size", () => {
    expect(readPlacement(`place = Place([620, 180, 240, 300], "large")`)).toEqual({
      anchor: { x: 620, y: 180, width: 240, height: 300 },
      size: "large",
    });
  });
  test("a size alone", () => {
    expect(readPlacement(`p = Place("small")`)).toEqual({ size: "small" });
  });
  test("beside the video", () => {
    expect(readPlacement(`p = Place("video", "small")`)).toEqual({ besideVideo: true, size: "small" });
  });
  test("a box alone is medium", () => {
    expect(readPlacement(`p = Place([10, 20, 30, 40])`)).toEqual({
      anchor: { x: 10, y: 20, width: 30, height: 40 },
      size: "medium",
    });
  });
  test("a box past the edge is cut to the screen", () => {
    expect(readPlacement(`p = Place([900, -5, 400, 2000], "medium")`)?.anchor).toEqual({
      x: 900, y: 0, width: 100, height: 1000,
    });
  });
  test("nonsense is recognised but gives nothing", () => {
    expect(isPlacement(`p = Place(huge)`)).toBe(true);
    expect(readPlacement(`p = Place(huge)`)).toBeUndefined();
  });
  test("other lines are not placements", () => {
    expect(isPlacement(`root = Stack([a, b])`)).toBe(false);
    expect(isPlacement(`a = Card("Place", [])`)).toBe(false);
  });
});

describe("Place next to a Spot", () => {
  const spots = new Map([["btn", { x: 580, y: 640, width: 70, height: 34 }]]);
  const lookup = (name: string) => spots.get(name);
  test("a Spot's name stands for its box", () => {
    expect(readPlacement(`place = Place(btn, "large")`, lookup)).toEqual({
      anchor: { x: 580, y: 640, width: 70, height: 34 }, size: "large",
    });
    expect(readPlacement(`place = Place(btn)`, lookup)).toEqual({
      anchor: { x: 580, y: 640, width: 70, height: 34 }, size: "medium",
    });
  });
  test("an unknown name is read like before", () => {
    expect(readPlacement(`p = Place(huge)`, lookup)).toBeUndefined();
    expect(readPlacement(`p = Place(other, "small")`, lookup)).toEqual({ size: "small" });
  });
  test("the other forms still work with a lookup", () => {
    expect(readPlacement(`p = Place("video", "small")`, lookup)).toEqual({ besideVideo: true, size: "small" });
    expect(readPlacement(`p = Place([10, 20, 30, 40], "large")`, lookup)?.anchor).toEqual({ x: 10, y: 20, width: 30, height: 40 });
  });
});
