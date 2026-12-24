// Tests for walk/book.ts: the walkthroughs kept for next time.
import { mkdtempSync, readFileSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { describe, expect, it } from "vitest";
import { MAX_WALKS, WalkBook } from "../src/walk/book.ts";
import type { WalkStep } from "../src/walk/book.ts";

const folder = () => mkdtempSync(join(tmpdir(), "mitra-walkbook-"));
const step = (target: string, title?: string): WalkStep => ({
  target,
  marks: [{ x: 1, y: 2, width: 3, height: 4, style: "ring" }],
  waitFor: "click",
  say: `Click ${target}.`,
  ...(title ? { front: { app: "Safari", title, frame: { x: 0, y: 0, width: 10, height: 10 } } } : {}),
});

describe("the walkthrough book", () => {
  it("is empty at first, and keeps a saved walkthrough in a file the user can open", () => {
    const where = folder();
    const book = new WalkBook(where);
    expect(book.all()).toEqual([]);
    const id = book.save({ app: "Safari", goal: "Open a pull request", steps: [step("Pull requests"), step("New", "Pulls")] });
    expect(id).toBe("w1");
    expect(JSON.parse(readFileSync(join(where, "walkthroughs.json"), "utf8")).walkthroughs).toHaveLength(1);
    expect(new WalkBook(where).get("w1")).toMatchObject({ app: "Safari", times: 1 });
  });

  it("the same walkthrough done again replaces the old one and counts the times", () => {
    const book = new WalkBook(folder());
    book.save({ app: "Safari", goal: "A", steps: [step("one"), step("two")] }, new Date("2026-12-20T10:00:00Z"));
    book.save({ app: "Safari", goal: "A", steps: [step("one"), step("three")], replaces: "w1" }, new Date("2026-12-20T11:00:00Z"));
    expect(book.all()).toHaveLength(1);
    expect(book.get("w1")).toMatchObject({ times: 2, steps: [{ target: "one" }, { target: "three" }] });
  });

  it("lists the ones for the app in front, newest first, whatever the letter case", () => {
    const book = new WalkBook(folder());
    book.save({ app: "Safari", goal: "Old", steps: [step("a")] }, new Date("2026-12-01T00:00:00Z"));
    book.save({ app: "Notes", goal: "Other", steps: [step("a")] }, new Date("2026-12-02T00:00:00Z"));
    book.save({ app: "Safari", goal: "New", steps: [step("a")] }, new Date("2026-12-03T00:00:00Z"));
    expect(book.forApp("safari").map((w) => w.goal)).toEqual(["New", "Old"]);
    expect(book.forApp(undefined)).toEqual([]);
  });

  it(`keeps at most ${MAX_WALKS}, dropping the oldest`, () => {
    const book = new WalkBook(folder());
    for (let i = 0; i < MAX_WALKS + 2; i++) {
      book.save({ app: "Safari", goal: `Goal ${i}`, steps: [step("a")] }, new Date(Date.UTC(2026, 11, 1, 0, i)));
    }
    const goals = book.all().map((w) => w.goal);
    expect(goals).toHaveLength(MAX_WALKS);
    expect(goals).not.toContain("Goal 0");
    expect(goals).not.toContain("Goal 1");
  });

  it("never keeps a window title that looks like a secret", () => {
    const book = new WalkBook(folder());
    book.save({ app: "Safari", goal: "A", steps: [step("a"), step("b", "sk-proj-abcdefghijklmnopqrstuvwxyz0123456789")] });
    expect(book.get("w1")!.steps[1]!.front).toEqual({ app: "Safari", frame: { x: 0, y: 0, width: 10, height: 10 } });
  });

  it("a file broken by hand reads as empty and is replaced on the next save", () => {
    const where = folder();
    writeFileSync(join(where, "walkthroughs.json"), "{ not json");
    const book = new WalkBook(where);
    expect(book.all()).toEqual([]);
    book.save({ app: "Safari", goal: "A", steps: [step("a")] });
    expect(book.all()).toHaveLength(1);
  });
});
