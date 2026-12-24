// Tests for ReplySplitter: it must pull spoken sentences and drawing lines apart, however the
// model's text is cut into pieces, and it must number each drawing line by the sentence it follows.
import { readdirSync, readFileSync } from "node:fs";
import { describe, expect, it } from "vitest";
import { ReplySplitter } from "../src/reply.ts";
import type { ReplyPart } from "../src/reply.ts";

/** Push `text` in pieces of `size` characters and collect every part, including the final flush. */
function run(text: string, size = 1000): ReplyPart[] {
  const splitter = new ReplySplitter();
  const out: ReplyPart[] = [];
  for (let i = 0; i < text.length; i += size) out.push(...splitter.push(text.slice(i, i + size)));
  out.push(...splitter.flush());
  return out;
}

const says = (parts: ReplyPart[]) => parts.flatMap((p) => ("say" in p ? [p.say] : []));
const draws = (parts: ReplyPart[]) => parts.flatMap((p) => ("draw" in p ? [p] : []));

// The four real AI replies saved in protocol/replies/.
const repliesDir = new URL("../../protocol/replies/", import.meta.url);
const replies = readdirSync(repliesDir)
  .filter((name) => name.endsWith(".txt"))
  .map((name) => ({ name, text: readFileSync(new URL(name, repliesDir), "utf8") }));

describe("the saved AI replies", () => {
  it("are all found", () => {
    expect(replies.length).toBe(4);
  });

  it.each(replies)("$name gives the same parts at any piece size", ({ text }) => {
    const whole = run(text, 100_000);
    expect(run(text, 1)).toEqual(whole);
    expect(run(text, 7)).toEqual(whole);
    expect(run(text, 1000)).toEqual(whole);
  });

  it.each(replies)("$name never speaks a drawing line, and loses none", ({ text }) => {
    const parts = run(text, 7);
    for (const sentence of says(parts)) expect(sentence).not.toMatch(/\w+\s*=\s*[A-Z]\w*\(/);
    const drawingLines = text.split("\n").filter((l) => /^\w+\s*=\s*[A-Z]\w*\(/.test(l));
    expect(draws(parts).map((p) => p.draw)).toEqual(drawingLines);
    expect(drawingLines.length).toBeGreaterThan(10);
  });

  it("numbers rocket.txt's drawings by the sentence before them", () => {
    const parts = run(replies.find((r) => r.name === "rocket.txt")!.text);
    expect(says(parts)).toHaveLength(4);
    const lines = draws(parts).map((p) => p.line);
    // root, the Figure and its shell and label come after sentence 0. The rest follow 1, 2 and 3.
    expect(lines).toEqual([0, 0, 0, 0, 1, 1, 1, 1, 2, 2, 3, 3]);
    expect(parts[0]).toEqual({ say: "A rocket engine burns propellants inside a chamber connected to a widening nozzle." });
  });
});

describe("speech", () => {
  it("hands out the first sentence as soon as it is complete, even mid-line", () => {
    const splitter = new ReplySplitter();
    expect(splitter.push("Engines burn fuel")).toEqual([]);
    expect(splitter.push(". Then they move")).toEqual([{ say: "Engines burn fuel." }]);
    expect(splitter.push(" the car.\n")).toEqual([{ say: "Then they move the car." }]);
    expect(splitter.flush()).toEqual([]);
  });

  it("speaks a line that only looks a little like code", () => {
    expect(run("E = mc squared is famous.\n")).toEqual([{ say: "E = mc squared is famous." }]);
    expect(run("x = 5 means five.\n")).toEqual([{ say: "x = 5 means five." }]);
  });

  it("speaks a single short line at the end of the reply, without a full stop", () => {
    expect(run("Yes")).toEqual([{ say: "Yes" }]);
    expect(run("Okay\n")).toEqual([{ say: "Okay" }]);
  });

  it("speaks a sentence from the start of a reply that has no drawing at all", () => {
    expect(run("It is Delhi. Anything else?")).toEqual([{ say: "It is Delhi." }, { say: "Anything else?" }]);
  });
});

describe("drawing lines", () => {
  it("draws a statement, and gives it the number of the sentence before it", () => {
    expect(run("First one.\na = Box([1, 1, 1])\nSecond one.\nb = Sphere(1)\n")).toEqual([
      { say: "First one." },
      { draw: "a = Box([1, 1, 1])", line: 0 },
      { say: "Second one." },
      { draw: "b = Sphere(1)", line: 1 },
    ]);
  });

  it("gives line 0 to a drawing line before any sentence", () => {
    expect(run("a = Box([1, 1, 1])\nHello there.\n")).toEqual([
      { draw: "a = Box([1, 1, 1])", line: 0 },
      { say: "Hello there." },
    ]);
  });

  it("hands out a sentence without a full stop before the drawing line that follows it", () => {
    for (const size of [1, 5, 1000]) {
      expect(run("One without a stop\na = Box([1])\nTwo\nb = Box([2])\n", size)).toEqual([
        { say: "One without a stop" },
        { draw: "a = Box([1])", line: 0 },
        { say: "Two" },
        { draw: "b = Box([2])", line: 1 },
      ]);
    }
  });

  it("flushes a sentence cut off by the end of the reply before a last drawing line", () => {
    expect(run("Hello there\na = Box([1])")).toEqual([
      { say: "Hello there" },
      { draw: "a = Box([1])", line: 0 },
    ]);
  });

  it("accepts $names, indentation and Windows line breaks", () => {
    expect(run("Hi.\r\n  $a = Box([1])\r\n")).toEqual([
      { say: "Hi." },
      { draw: "$a = Box([1])", line: 0 },
    ]);
  });

  it("sends a drawing line when the model has written it, before the next one starts", () => {
    const splitter = new ReplySplitter();
    expect(splitter.push("Hi.\na = Box([1")).toEqual([{ say: "Hi." }]);
    expect(splitter.push("])")).toEqual([]);
    expect(splitter.push("\nb = ")).toEqual([{ draw: "a = Box([1])", line: 0 }]);
  });

  it("speaks code-like text in the middle of a line", () => {
    expect(run("Say a = Box([1]) out loud.\n")).toEqual([{ say: "Say a = Box([1]) out loud." }]);
  });

  it("drops lines with no name, bare assignments and lines of only backticks", () => {
    const text = [
      "Hi.",
      "Flow([[0, 0, 0]])",
      "x = 5",
      "```",
      "```openui",
      "a = Box([1, 1, 1])",
      "```",
      "Bye.",
      "",
    ].join("\n");
    expect(run(text)).toEqual([
      { say: "Hi." },
      { draw: "a = Box([1, 1, 1])", line: 0 },
      { say: "Bye." },
    ]);
    // Dropped at the very end of a reply too.
    expect(run("Hi.\nx = 5")).toEqual([{ say: "Hi." }]);
    expect(run("Hi.\n```")).toEqual([{ say: "Hi." }]);
  });

  it("drops a drawing line over 4000 characters and keeps one of exactly 4000", () => {
    const long = (n: number) => "a = Box([" + "1,".repeat((n - 12) / 2) + "1])";
    expect(long(4000)).toHaveLength(4000);
    const kept = run(`Hi.\n${long(4000)}\n`);
    expect(draws(kept)).toHaveLength(1);
    expect(run(`Hi.\n${long(4002)}\nBye.\n`)).toEqual([{ say: "Hi." }, { say: "Bye." }]);
  });
});

describe("a statement broken over several lines", () => {
  const parts = (text: string) => {
    const splitter = new ReplySplitter();
    return [...splitter.push(text), ...splitter.flush()];
  };

  it("joins continuation lines until brackets close, without reading them aloud", () => {
    expect(parts("It spins.\nfan = Group([\n  [0, 1, 0],\n  {spin: 2}\n])\nhub = Cyl(0.1)\nDone.\n")).toEqual([
      { say: "It spins." },
      { draw: "fan = Group([ [0, 1, 0], {spin: 2} ])", line: 0 },
      { draw: "hub = Cyl(0.1)", line: 0 },
      { say: "Done." },
    ]);
  });

  it("drops a statement that stays unclosed at the end of the reply", () => {
    expect(parts("It spins.\nfan = Group([\n  [0, 1, 0]")).toEqual([{ say: "It spins." }]);
  });

  it("is not confused by brackets inside a label's text", () => {
    const label = 'l = Label(fan, "blades (5 :[ \\" of them")';
    expect(parts(`It spins.\n${label}\n`)).toEqual([{ say: "It spins." }, { draw: label, line: 0 }]);
  });

  it("keeps talking after a drawing line that never closes", () => {
    expect(parts("Here is the box.\nbox = Box({size: [1, 2, 3]}\nIt is red. It sits on the table.\nThat is all.\n")).toEqual([
      { say: "Here is the box." },
      { say: "It is red." },
      { say: "It sits on the table." },
      { say: "That is all." },
    ]);
  });

  it("keeps talking after a broken drawing line, with ordinary apostrophes and commas", () => {
    expect(parts("Here.\nbox = Box({size: [1, 2]}\nIt's red, and it sits on the table.\n")).toEqual([
      { say: "Here." },
      { say: "It's red, and it sits on the table." },
    ]);
    // A real continuation line is still joined to its statement.
    const paper = 'p = Paper([\n  Note("a"),\n  Note("b")\n])';
    expect(parts(`Look.\n${paper}\n`)).toEqual([{ say: "Look." }, { draw: 'p = Paper([ Note("a"), Note("b") ])', line: 0 }]);
  });

  it("doesn't wait forever on a drawing line with a stray closing bracket", () => {
    const note = "note = Text('Smile :)')";
    expect(parts(`Look.\n${note}\nThat is all.\n`)).toEqual([{ say: "Look." }, { draw: note, line: 0 }, { say: "That is all." }]);
    expect(parts("Look.\nb = Box(1))\nThat is all.\n")).toEqual([{ say: "Look." }, { say: "That is all." }]);
  });

  it("drops a statement whose quote never closes, and keeps the next statement", () => {
    expect(parts('Look.\nb = Text("beta)\nc = Text("gamma")\nDone.\n')).toEqual([
      { say: "Look." },
      { draw: 'c = Text("gamma")', line: 0 },
      { say: "Done." },
    ]);
  });

  it("drops a statement missing its closing bracket, and keeps the drawing lines after it", () => {
    expect(parts("Look.\nbody = Box([1, 2, 3], [0, 0, 0]\nnozzle = Lathe([[0, 0], [1, 1]])\nfan = Cyl(0.2, 0.5)\n")).toEqual([
      { say: "Look." },
      { draw: "nozzle = Lathe([[0, 0], [1, 1]])", line: 0 },
      { draw: "fan = Cyl(0.2, 0.5)", line: 0 },
    ]);
    // The new statement can itself run over several lines.
    expect(parts("Look.\na = Group([\n  b,\nc = Group([\n  d\n])\n")).toEqual([
      { say: "Look." },
      { draw: "c = Group([ d ])", line: 0 },
    ]);
  });

  it("still joins a continuation line that holds an apostrophe inside quotes", () => {
    expect(parts('Look.\np = Paper([\n  Note("it\'s hot"),\n  Note("b")\n])\n')).toEqual([
      { say: "Look." },
      { draw: 'p = Paper([ Note("it\'s hot"), Note("b") ])', line: 0 },
    ]);
  });
});

describe("pen lines", () => {
  it("keeps a pen verb written without a name, which the model often does", () => {
    const parts = run(`The lithium spike stalled the fall.\nspot = Spot([462, 672, 28, 22])\nCircle(spot)\nCallout(spot, "Lithium spike")\n`, 3);
    expect(draws(parts).map((p) => "draw" in p && p.draw)).toEqual([
      "spot = Spot([462, 672, 28, 22])", "Circle(spot)", 'Callout(spot, "Lithium spike")',
    ]);
    expect(says(parts)).toEqual(["The lithium spike stalled the fall."]);
  });
});
