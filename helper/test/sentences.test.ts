// Tests for SentenceSplitter: it must cut streamed text into sentences the voice can start reading
// early, without ever cutting inside "3.5", "Dr. Rao" and similar.
import { describe, expect, it } from "vitest";
import { SentenceSplitter } from "../src/sentences.ts";

/** Push every piece in order and collect everything that came out, including the final flush. */
function run(pieces: string[], flush = true): string[] {
  const splitter = new SentenceSplitter();
  const out: string[] = [];
  for (const piece of pieces) out.push(...splitter.push(piece));
  if (flush) out.push(...splitter.flush());
  return out;
}

describe("SentenceSplitter", () => {
  it("joins pieces and emits a sentence once whitespace follows its end", () => {
    const splitter = new SentenceSplitter();
    expect(splitter.push("Hello the")).toEqual([]);
    expect(splitter.push("re. How are you? ")).toEqual(["Hello there.", "How are you?"]);
    expect(splitter.flush()).toEqual([]);
  });

  it("waits for whitespace after the full stop", () => {
    const splitter = new SentenceSplitter();
    expect(splitter.push("Done.")).toEqual([]);
    expect(splitter.push(" Next")).toEqual(["Done."]);
    expect(splitter.flush()).toEqual(["Next"]);
  });

  it("does not split decimals", () => {
    expect(run(["It costs 3.5 dollars. "])).toEqual(["It costs 3.5 dollars."]);
  });

  it("does not split after initials such as U.S. or a.m.", () => {
    expect(run(["Fortune reports growing U.S. skepticism. It opens at 9 a.m. daily. "])).toEqual([
      "Fortune reports growing U.S. skepticism.",
      "It opens at 9 a.m. daily.",
    ]);
  });
  it("does not split after common abbreviations", () => {
    expect(run(["Ask Dr. Rao, e.g. tomorrow. "])).toEqual(["Ask Dr. Rao, e.g. tomorrow."]);
    expect(run(["Mr. Sen and Mrs. Das met St. Mary vs. Ravi, i.e. a draw. "])).toEqual([
      "Mr. Sen and Mrs. Das met St. Mary vs. Ravi, i.e. a draw.",
    ]);
  });

  it("emits a trailing etc. only through flush", () => {
    const splitter = new SentenceSplitter();
    expect(splitter.push("Bring pens, paper, etc. ")).toEqual([]);
    expect(splitter.flush()).toEqual(["Bring pens, paper, etc."]);
  });

  it("splits Hindi sentences ending in a danda", () => {
    expect(run(["यह एक इंजन है। यह गर्म है। "])).toEqual(["यह एक इंजन है।", "यह गर्म है।"]);
  });

  it("splits on exclamation marks and newlines", () => {
    expect(run(["Wow! Nice\nBye"])).toEqual(["Wow!", "Nice", "Bye"]);
  });

  it("flush returns leftover text, and nothing when there is none", () => {
    const splitter = new SentenceSplitter();
    splitter.push("No full stop");
    expect(splitter.flush()).toEqual(["No full stop"]);
    expect(splitter.flush()).toEqual([]);
  });

  it("never emits empty sentences", () => {
    expect(run(["  \n\n  ", "Hi. \n \n", " "])).toEqual(["Hi."]);
  });

  it("splits a long run with no full stop at the last comma before 200 characters", () => {
    const text = "word, ".repeat(43).trimEnd().replace(/,$/, ""); // about 260 characters, many commas
    expect(text.length).toBeGreaterThan(250);
    const splitter = new SentenceSplitter();
    const first = splitter.push(text);
    const cut = text.lastIndexOf(",", 199);
    expect(first).toEqual([text.slice(0, cut + 1).trim()]);
    expect(first[0]!.length).toBeLessThanOrEqual(200);
    expect(splitter.flush()).toEqual([text.slice(cut + 1).trim()]);
  });
});
