/**
 * Tests for opening.ts: which questions get an opening line, what counts as one, and that an opening
 * on its way ends exactly once. How it fits into an answer is tested in turn.test.ts.
 */
import { afterEach, describe, expect, it, vi } from "vitest";
import type { ChatModel } from "../src/models/types.ts";
import { cleanOpening, mayNeedOpening, Opening, OPENING_PROMPT, writeOpening } from "../src/opening.ts";

const live = () => new AbortController().signal;

describe("mayNeedOpening", () => {
  it.each([
    "How does a jet engine work?",
    "Explain how a washing machine spins.",
    "How is a violin made?",
    "What's inside an AirPod?",
    "Show me a V8 engine in 3D.",
    "Why does a gyroscope stay up?",
  ])("asks for one: %s", (question) => expect(mayNeedOpening(question)).toBe(true));

  it.each([
    "Hi Mitra, how are you?",
    "What's the capital of Japan?",
    "What's the latest news in AI?",
    "How do I merge this pull request?",
    "Plan a three day trip to Kyoto and show me the route.",
    "Compare the MacBook Air and the Dell XPS 13 for me.",
    "How's the build going on mitra?",
    "Show me my emails.",
  ])("doesn't: %s", (question) => expect(mayNeedOpening(question)).toBe(false));
});

describe("cleanOpening", () => {
  it.each([
    ["Picture a jet engine sliced open from front to back.", "Picture a jet engine sliced open from front to back."],
    ['  "Follow one drop of blood into the heart" \n', "Follow one drop of blood into the heart."],
    ["Lift the lid off a piano. Now look at the hammers.", "Lift the lid off a piano."],
  ])("takes %j", (text, line) => expect(cleanOpening(text)).toBe(line));

  it.each([
    "SKIP", "skip.", "", "Sure.",
    "What would you like to see?",
    "root = Stack([fig])",
    "**Jet engines** are great to look at.",
    "This is a very long line that goes on and on about the engine and all of its many parts without ever coming to an end.",
  ])("drops %j", (text) => expect(cleanOpening(text)).toBeUndefined());
});

describe("writeOpening", () => {
  const ask = { question: "How does a jet engine work?", past: [], used: ["Picture a piano."] };

  it("sends a small request at low effort, with the lines not to repeat", async () => {
    const stream = vi.fn(async function* () {
      yield "Picture a jet engine ";
      yield "sliced open.";
    });
    expect(await writeOpening({ stream } as unknown as ChatModel, ask, live())).toBe("Picture a jet engine sliced open.");
    const request = (stream.mock.calls as unknown[][])[0]![0] as { system: string; effort: string; tools?: unknown; messages: { content: string }[] };
    expect(request.system).toBe(OPENING_PROMPT);
    expect(request.effort).toBe("low");
    expect(request.tools).toBeUndefined();
    expect(request.messages.at(-1)!.content).toContain("Picture a piano.");
    expect(request.messages.at(-1)!.content).toContain("The user said: How does a jet engine work?");
  });

  it("gives nothing when the model fails", async () => {
    const model: ChatModel = { async *stream() { throw new Error("offline"); } };
    expect(await writeOpening(model, ask, live())).toBeUndefined();
  });
});

describe("Opening", () => {
  afterEach(() => void vi.useRealTimers());

  it("is one line long once its sentence is ready, and stays that way", async () => {
    const opening = new Opening(async () => "Picture a piano.", live());
    expect(await opening.line).toBe("Picture a piano.");
    expect(opening.close()).toBe(1);
  });

  it("is dropped, and its request stopped, when the answer begins first", async () => {
    let request!: AbortSignal;
    const opening = new Opening((signal) => ((request = signal), new Promise(() => {})), live());
    expect(opening.close()).toBe(0);
    expect(await opening.line).toBeUndefined();
    expect(request.aborted).toBe(true);
  });

  it("is dropped when the turn is over, or already was", async () => {
    const turn = new AbortController();
    const opening = new Opening(() => new Promise(() => {}), turn.signal);
    turn.abort();
    expect(await opening.line).toBeUndefined();
    const write = vi.fn();
    expect(await new Opening(write, turn.signal).line).toBeUndefined();
    expect(write).not.toHaveBeenCalled();
  });

  it("gives up after 8 seconds", async () => {
    vi.useFakeTimers();
    const opening = new Opening(() => new Promise(() => {}), live());
    await vi.advanceTimersByTimeAsync(8_000);
    expect(await opening.line).toBeUndefined();
    expect(vi.getTimerCount()).toBe(0);
  });
});
