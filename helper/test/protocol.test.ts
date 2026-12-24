// Checks the message format against the shared examples. The Swift tests read the same file, so
// if the two sides ever disagree about a message, one of them fails.
import { readFileSync } from "node:fs";
import { describe, expect, test } from "vitest";
import { encode, HelperMessage, parseAppMessage } from "../src/protocol.ts";

const examples = JSON.parse(
  readFileSync(new URL("../../protocol/examples.json", import.meta.url), "utf8"),
) as { app: object[]; helper: object[] };

describe("messages", () => {
  test.each(examples.app)("app message $type is understood and unchanged", (example) => {
    expect(parseAppMessage(JSON.stringify(example))).toEqual(example);
  });

  test.each(examples.helper)("helper message $type is written unchanged on one line", (example) => {
    const line = encode(HelperMessage.parse(example));
    expect(JSON.parse(line)).toEqual(example);
    expect(line.endsWith("\n")).toBe(true);
    expect(line.trimEnd()).not.toContain("\n");
  });

  test.each(['{"type":"turn.dance","turnId":"t1"}', '{"type":"turn.start"}', "not json"])(
    "%s is rejected",
    (line) => {
      expect(() => parseAppMessage(line)).toThrow();
    },
  );

  const screen = { type: "turn.screen", turnId: "t1", status: "shown", images: [{ jpeg: "/9j/4A==" }] };
  test.each([
    ["six images", { images: Array(6).fill({ jpeg: "/9j/4A==" }) }],
    ["an unknown status", { status: "maybe" }],
    ["an image that is not base64", { images: [{ jpeg: "not base64!" }] }],
  ])("a screen message with %s is rejected", (_, change) => {
    expect(() => parseAppMessage(JSON.stringify(screen))).not.toThrow();
    expect(() => parseAppMessage(JSON.stringify({ ...screen, ...change }))).toThrow();
  });

  const win = { app: "Safari", box: { x: 0, y: 0, width: 500, height: 500 } };
  test.each([
    ["13 windows", { windows: Array(13).fill(win) }],
    ["a window past the screen", { windows: [{ ...win, box: { ...win.box, x: 1001 } }] }],
    ["a long app name", { windows: [{ ...win, app: "x".repeat(61) }] }],
    ["front set to false", { windows: [{ ...win, front: false }] }],
  ])("a screen message with %s is rejected", (_, change) => {
    expect(() => parseAppMessage(JSON.stringify({ ...screen, windows: [win] }))).not.toThrow();
    expect(() => parseAppMessage(JSON.stringify({ ...screen, ...change }))).toThrow();
  });

  const draw = { type: "canvas.draw", turnId: "t1", line: 0 };
  test.each([
    ["a name with a space", { kind: "spotlight", id: "f1", at: "day 2" }],
    ["a long note", { kind: "connect", id: "c", from: "a", to: "b", style: "pen", note: "x".repeat(61) }],
    ["an unknown style", { kind: "connect", id: "c", from: "a", to: "b", style: "wavy" }],
    ["seven names", { kind: "circle", id: "g", around: ["a", "b", "c", "d", "e", "f", "g"] }],
    ["no names", { kind: "keep", id: "k", around: [] }],
    ["an unknown kind", { kind: "scribble", id: "s" }],
  ])("a canvas.draw with %s is rejected", (_, item) => {
    expect(() => HelperMessage.parse({ ...draw, item })).toThrow();
  });

  test("screen.highlight is gone", () => {
    expect(() => HelperMessage.parse({ type: "screen.highlight", turnId: "t1", marks: [] })).toThrow();
  });
});
