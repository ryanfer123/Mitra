/**
 * Tests for the Fish Audio speaking service (helper/src/speech/fish.ts).
 * A fake `fetch` stands in for the network, so nothing real is called.
 */
import { describe, expect, it, vi } from "vitest";
import { createFish } from "../src/speech/fish.ts";
import { ServiceError } from "../src/errors.ts";

/** Build a streaming Response whose body arrives in the given pieces. */
function streamOf(pieces: number[][], opts: { failAfter?: boolean; status?: number } = {}): Response {
  const body = new ReadableStream<Uint8Array>({
    start(controller) {
      for (const p of pieces) controller.enqueue(new Uint8Array(p));
      if (opts.failAfter) controller.error(new Error("connection reset"));
      else controller.close();
    },
  });
  return new Response(body, { status: opts.status ?? 200 });
}

async function collect(it: AsyncIterable<Uint8Array>): Promise<Uint8Array[]> {
  const out: Uint8Array[] = [];
  for await (const piece of it) out.push(piece);
  return out;
}

const never = () => new AbortController().signal;
const twelve = Array.from({ length: 12 }, (_, i) => i + 1);

describe("createFish", () => {
  it("sends the model header, bearer key and the agreed body", async () => {
    const fetchFn = vi.fn(async (_url: string | URL | Request, _init?: RequestInit) => streamOf([[1, 2]]));
    const fish = createFish({ key: "fk", voiceId: "voice-9", fetch: fetchFn as unknown as typeof fetch });
    await collect(fish.speak("Hello there.", never()));
    expect(fetchFn).toHaveBeenCalledTimes(1);
    const [url, init] = fetchFn.mock.calls[0]!;
    expect(String(url)).toBe("https://api.fish.audio/v1/tts");
    expect(init?.method).toBe("POST");
    const headers = new Headers(init?.headers);
    expect(headers.get("model")).toBe("s3-pro-free");
    expect(headers.get("authorization")).toBe("Bearer fk");
    expect(headers.get("content-type")).toBe("application/json");
    expect(JSON.parse(init?.body as string)).toEqual({
      text: "Hello there.",
      reference_id: "voice-9",
      format: "pcm",
      sample_rate: 24000,
      latency: "low",
    });
  });

  it("pieces of 3, 4 and 5 bytes come out with even lengths and the same 12 bytes", async () => {
    const pieces = [twelve.slice(0, 3), twelve.slice(3, 7), twelve.slice(7, 12)];
    const fish = createFish({ key: "k", voiceId: "v", fetch: (async () => streamOf(pieces)) as typeof fetch });
    const out = await collect(fish.speak("x", never()));
    expect(out.every((p) => p.length % 2 === 0 && p.length > 0)).toBe(true);
    expect(Array.from(Buffer.concat(out))).toEqual(twelve);
  });

  it("drops a single leftover byte at the end", async () => {
    const fish = createFish({ key: "k", voiceId: "v", fetch: (async () => streamOf([[1, 2, 3]])) as typeof fetch });
    const out = await collect(fish.speak("x", never()));
    expect(Array.from(Buffer.concat(out))).toEqual([1, 2]);
  });

  it.each([
    [401, "bad_key"],
    [403, "bad_key"],
    [402, "limit"],
    [429, "limit"],
    [503, "unavailable"],
  ])("HTTP %i gives %s", async (status, problem) => {
    const fish = createFish({
      key: "k",
      voiceId: "v",
      fetch: (async () => new Response("nope", { status })) as typeof fetch,
    });
    await expect(collect(fish.speak("x", never()))).rejects.toMatchObject({ service: "Fish Audio", problem });
  });

  it("a stream that breaks midway throws unavailable", async () => {
    const fish = createFish({
      key: "k",
      voiceId: "v",
      fetch: (async () => streamOf([[1, 2, 3, 4]], { failAfter: true })) as typeof fetch,
    });
    const err = await collect(fish.speak("x", never())).catch((e: unknown) => e);
    expect(err).toBeInstanceOf(ServiceError);
    expect(err).toMatchObject({ service: "Fish Audio", problem: "unavailable" });
  });

  it("a network failure before any response throws unavailable", async () => {
    const fish = createFish({
      key: "k",
      voiceId: "v",
      fetch: (async () => {
        throw new TypeError("fetch failed");
      }) as typeof fetch,
    });
    await expect(collect(fish.speak("x", never()))).rejects.toMatchObject({ problem: "unavailable" });
  });

  it.each([undefined, "", "  \t "])("a missing key (%j) throws missing_key without calling fetch", async (key) => {
    const fetchFn = vi.fn();
    const fish = createFish({ key, voiceId: "v", fetch: fetchFn as unknown as typeof fetch });
    await expect(collect(fish.speak("x", never()))).rejects.toMatchObject({
      service: "Fish Audio",
      problem: "missing_key",
    });
    expect(fetchFn).not.toHaveBeenCalled();
  });

  it("aborting mid-stream ends the iteration quietly", async () => {
    const ctl = new AbortController();
    // A body that gives one piece, then waits until the request is aborted and errors, like real fetch.
    const fetchFn = (async (_u: unknown, init?: RequestInit) => {
      const body = new ReadableStream<Uint8Array>({
        start(c) {
          c.enqueue(new Uint8Array([1, 2]));
          init?.signal?.addEventListener("abort", () => c.error(new DOMException("aborted", "AbortError")));
        },
      });
      return new Response(body);
    }) as typeof fetch;
    const fish = createFish({ key: "k", voiceId: "v", fetch: fetchFn });
    const got: number[] = [];
    for await (const piece of fish.speak("x", ctl.signal)) {
      got.push(piece.length);
      ctl.abort();
    }
    expect(got).toEqual([2]);
  });

  it("aborting before the response arrives ends quietly", async () => {
    const ctl = new AbortController();
    const fetchFn = ((_u: unknown, init?: RequestInit) =>
      new Promise<Response>((_res, rej) => {
        init?.signal?.addEventListener("abort", () => rej(new DOMException("aborted", "AbortError")));
      })) as typeof fetch;
    const fish = createFish({ key: "k", voiceId: "v", fetch: fetchFn });
    const run = collect(fish.speak("x", ctl.signal));
    ctl.abort();
    expect(await run).toEqual([]);
  });
});
