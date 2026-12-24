/**
 * Tests for drawing/canvas.ts: the pen lines (Spot, Connect, Callout, Spotlight, Circle, Keep).
 * Every item read here must be one the app accepts, so each is checked against the protocol too.
 */
import { describe, expect, test } from "vitest";
import { isCanvas, readCanvas } from "../src/drawing/canvas.ts";
import { HelperMessage } from "../src/protocol.ts";

/** The item, after checking that the app would accept it in a canvas.draw message. */
// Loosely typed, so a test can look at any field: toEqual checks the rest.
function read(code: string): any {
  const item = readCanvas(code);
  if (item) expect(() => HelperMessage.parse({ type: "canvas.draw", turnId: "t", line: 0, item })).not.toThrow();
  return item;
}

describe("Spot", () => {
  test("a box on the screen", () => {
    expect(read(`btn = Spot([580, 640, 70, 34])`)).toEqual({
      kind: "spot", id: "btn", box: { x: 580, y: 640, width: 70, height: 34 },
    });
  });
  test("a box past the edge is cut to the screen, like a Place box", () => {
    expect(read(`s = Spot([900, -5, 400, 2000])`)?.box).toEqual({ x: 900, y: 0, width: 100, height: 1000 });
  });
  test("four bare numbers work too", () => {
    expect(read(`s = Spot(10, 20, 30, 40)`)?.box).toEqual({ x: 10, y: 20, width: 30, height: 40 });
  });
  test.each([`s = Spot([1, 2, 3])`, `s = Spot([a, b, c, d])`, `s = Spot()`, `s = Spot("here")`])("%s gives nothing", (code) => {
    expect(isCanvas(code)).toBe(true);
    expect(read(code)).toBeUndefined();
  });
});

describe("Connect", () => {
  test("a pen line by default", () => {
    expect(read(`c1 = Connect(day1, map)`)).toEqual({ kind: "connect", id: "c1", from: "day1", to: "map", style: "pen" });
  });
  test("a style and a note", () => {
    expect(read(`c2 = Connect(day1, map, "dotted", "start here")`)).toEqual({
      kind: "connect", id: "c2", from: "day1", to: "map", style: "dotted", note: "start here",
    });
  });
  test("a note without a style is a note on a pen line", () => {
    expect(read(`c3 = Connect(day1.2, btn, "book this")`)).toEqual({
      kind: "connect", id: "c3", from: "day1.2", to: "btn", style: "pen", note: "book this",
    });
  });
  test("an unquoted style is understood", () => {
    expect(read(`c4 = Connect(a, b, subtle)`)?.style).toBe("subtle");
  });
  test("an empty note is left out", () => {
    expect(read(`c5 = Connect(a, b, "pen", "  ")`)).not.toHaveProperty("note");
  });
  test.each([`c = Connect(a)`, `c = Connect("a", b)`, `c = Connect(a b)`, `c = Connect(a, b.123)`])("%s gives nothing", (code) => {
    expect(read(code)).toBeUndefined();
  });
});

describe("Callout and Spotlight", () => {
  test("handwritten words beside an anchor", () => {
    expect(read(`n1 = Callout(btn, "Add credits")`)).toEqual({ kind: "callout", id: "n1", at: "btn", text: "Add credits" });
  });
  test("long words are cut to 60 characters, and commas inside quotes don't split", () => {
    const item = read(`n = Callout(day1.2, "${"word, ".repeat(20)}")`);
    expect(item).toMatchObject({ kind: "callout", at: "day1.2" });
    expect((item as { text: string }).text.length).toBeLessThanOrEqual(60);
    expect((item as { text: string }).text.startsWith("word, word,")).toBe(true);
  });
  test("a callout without words gives nothing", () => {
    expect(read(`n = Callout(btn)`)).toBeUndefined();
    expect(read(`n = Callout(btn, "")`)).toBeUndefined();
  });
  test("a spotlight on one block", () => {
    expect(read(`f1 = Spotlight(day2)`)).toEqual({ kind: "spotlight", id: "f1", at: "day2" });
    expect(read(`f1 = Spotlight("day2")`)).toBeUndefined();
  });
});

describe("Circle and Keep", () => {
  test("one name or a list", () => {
    expect(read(`g1 = Circle(btn)`)).toEqual({ kind: "circle", id: "g1", around: ["btn"] });
    expect(read(`g2 = Circle([a, b])`)).toEqual({ kind: "circle", id: "g2", around: ["a", "b"] });
    expect(read(`k1 = Keep([code, btn])`)).toEqual({ kind: "keep", id: "k1", around: ["code", "btn"] });
  });
  test("each name once, and at most six", () => {
    expect(read(`k = Keep([a, a, b])`)?.around).toEqual(["a", "b"]);
    expect(read(`k = Keep([a, b, c, d, e, f, g, h])`)?.around).toEqual(["a", "b", "c", "d", "e", "f"]);
  });
  test.each([`g = Circle([])`, `g = Circle()`, `g = Circle(["btn"])`, `g = Circle([a, 2x])`])("%s gives nothing", (code) => {
    expect(read(code)).toBeUndefined();
  });
});

describe("which lines are canvas lines", () => {
  test("broken lines still count, so they never reach the renderer", () => {
    expect(isCanvas(`g = Circle([a,`)).toBe(false); // Not a whole statement: the splitter never sends this.
    expect(isCanvas(`g = Circle(nonsense here)`)).toBe(true);
    expect(read(`g = Circle(nonsense here)`)).toBeUndefined();
    expect(isCanvas(`$g = Keep(a)`)).toBe(true);
    expect(read(`$g = Keep(a)`)).toEqual({ kind: "keep", id: "g", around: ["a"] });
  });
  test("other lines are not canvas lines", () => {
    for (const code of [`root = Stack([a, b])`, `a = Card("Circle", [])`, `place = Place("large")`, `c = Cyl(1, 2, [0, 0, 0], "steel")`]) {
      expect(isCanvas(code)).toBe(false);
    }
  });
  test("a name the app can't use gives nothing", () => {
    expect(read(`${"x".repeat(41)} = Spotlight(a)`)).toBeUndefined();
    expect(read(`g = Spotlight(${"y".repeat(41)})`)).toBeUndefined();
  });
});

describe("pen lines without a name", () => {
  test("every verb but Spot can be written bare, and takes the name it is given", () => {
    expect(readCanvas(`Circle(spot)`, "_pen1")).toEqual({ kind: "circle", id: "_pen1", around: ["spot"] });
    expect(readCanvas(`Callout(spot, "Lithium price spike")`, "_pen2")).toEqual({
      kind: "callout", id: "_pen2", at: "spot", text: "Lithium price spike",
    });
    expect(read(`Connect(day1, map, "dotted")`)?.id).toBe("_pen");
  });
  test("a Spot is nothing but its name, so a bare one gives nothing", () => {
    expect(isCanvas(`Spot([1, 2, 3, 4])`)).toBe(true);
    expect(read(`Spot([1, 2, 3, 4])`)).toBeUndefined();
  });
});

describe("Order", () => {
  test("numbers two or more things in the order given", () => {
    expect(read(`o1 = Order([step1, step2, step3])`)).toEqual({ kind: "order", id: "o1", around: ["step1", "step2", "step3"] });
    expect(readCanvas(`Order(a, b)`, "_pen1")).toEqual({ kind: "order", id: "_pen1", around: ["a", "b"] });
  });
  test("one thing is no order, and at most nine are numbered", () => {
    expect(read(`o = Order([a])`)).toBeUndefined();
    const ten = Array.from({ length: 10 }, (_, i) => `s${i}`).join(", ");
    expect(read(`o = Order([${ten}])`)?.around).toHaveLength(9);
  });
});
