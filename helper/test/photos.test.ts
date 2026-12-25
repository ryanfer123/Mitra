// Tests for downloading the pictures on cards. A fake `fetch` answers, so nothing real is called.
import { describe, expect, it, vi } from "vitest";
import { createPhotoDownload, createSightPhotos } from "../src/photos.ts";

const never = () => new AbortController().signal;
const asFetch = (fn: unknown) => fn as typeof fetch;
const THUMB = "https://imgs.search.brave.com/abc/def.jpg";

describe("photo", () => {
  const JPEG = [0xff, 0xd8, 0xff, 0xe0, 1, 2, 3];
  const PNG = [0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a, 9];
  const WEBP = [...Buffer.from("RIFF"), 1, 2, 3, 4, ...Buffer.from("WEBP"), 5];
  const image = (bytes: number[] | Uint8Array, type: string, extra: Record<string, string> = {}) =>
    new Response(new Uint8Array(bytes), { status: 200, headers: { "content-type": type, ...extra } });
  const make = (fn: unknown) => ({ photo: createPhotoDownload({ fetch: asFetch(fn) }) });

  it("returns type and base64 for jpeg, png and webp", async () => {
    for (const [bytes, type] of [[JPEG, "image/jpeg"], [PNG, "image/png"], [WEBP, "image/webp"]] as const) {
      const f = vi.fn(async () => image(bytes, type));
      const got = await make(f).photo(THUMB, never());
      expect(got).toEqual({ mime: type, data: Buffer.from(bytes).toString("base64") });
    }
  });

  it("refuses other hosts, schemes and lookalikes without fetching", async () => {
    const f = vi.fn(async () => image(JPEG, "image/jpeg"));
    const photos = make(f);
    for (const bad of ["https://imgs.search.brave.com:8000/a.jpg", "https://:pass@imgs.search.brave.com/a.jpg", "http://imgs.search.brave.com/a.jpg", "https://evil.example/a.jpg", "https://imgs.search.brave.com.evil.example/a.jpg", "https://user@evil.example/a", "not a url", "file:///etc/passwd"]) {
      expect(await photos.photo(bad, never())).toBeUndefined();
    }
    expect(f).not.toHaveBeenCalled();
    await photos.photo(THUMB, never());
    expect(f).toHaveBeenCalledTimes(1);
  });

  it("refuses a wrong header type, wrong first bytes, or a mismatch between them", async () => {
    expect(await make(vi.fn(async () => image(JPEG, "image/gif"))).photo(THUMB, never())).toBeUndefined();
    expect(await make(vi.fn(async () => image(JPEG, "text/html"))).photo(THUMB, never())).toBeUndefined();
    expect(await make(vi.fn(async () => image([1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12], "image/jpeg"))).photo(THUMB, never())).toBeUndefined();
    expect(await make(vi.fn(async () => image(PNG, "image/jpeg"))).photo(THUMB, never())).toBeUndefined();
  });

  it("accepts a header with parameters", async () => {
    const got = await make(vi.fn(async () => image(JPEG, "Image/JPEG; charset=binary"))).photo(THUMB, never());
    expect(got?.mime).toBe("image/jpeg");
  });

  it("refuses anything over 300 KB and stops reading once it is over", async () => {
    const big = new Uint8Array(300 * 1024 + 1);
    big.set(JPEG);
    expect(await make(vi.fn(async () => image(big, "image/jpeg"))).photo(THUMB, never())).toBeUndefined();
    expect(await make(vi.fn(async () => image(JPEG, "image/jpeg", { "content-length": String(500 * 1024) }))).photo(THUMB, never())).toBeUndefined();

    // A stream that never ends must be cut off, not read to the end.
    let pulled = 0;
    let cancelled = false;
    const endless = new ReadableStream<Uint8Array>({
      pull(controller) {
        pulled += 1;
        const chunk = new Uint8Array(64 * 1024);
        if (pulled === 1) chunk.set(JPEG);
        controller.enqueue(chunk);
      },
      cancel() { cancelled = true; },
    });
    const f = vi.fn(async () => new Response(endless, { headers: { "content-type": "image/jpeg" } }));
    expect(await make(f).photo(THUMB, never())).toBeUndefined();
    expect(cancelled).toBe(true);
    expect(pulled).toBeLessThan(10);
  });

  it("follows a redirect on the same host only", async () => {
    const same = vi.fn(async (url: string | URL | Request) =>
      String(url).endsWith("/first.jpg")
        ? new Response(null, { status: 302, headers: { location: "/second.jpg" } })
        : image(JPEG, "image/jpeg"),
    );
    expect((await make(same).photo("https://imgs.search.brave.com/first.jpg", never()))?.mime).toBe("image/jpeg");
    expect((same.mock.calls[0] as unknown as [string, RequestInit])[1]?.redirect).toBe("manual");

    const away = vi.fn(async () => new Response(null, { status: 302, headers: { location: "https://evil.example/x.jpg" } }));
    expect(await make(away).photo(THUMB, never())).toBeUndefined();
    expect(away).toHaveBeenCalledTimes(1);

    const loop = vi.fn(async () => new Response(null, { status: 302, headers: { location: "/again.jpg" } }));
    expect(await make(loop).photo(THUMB, never())).toBeUndefined();
    expect(loop.mock.calls.length).toBeLessThanOrEqual(4);
  });

  it("never throws: errors, bad statuses and aborts give undefined", async () => {
    expect(await make(vi.fn(async () => { throw new TypeError("boom"); })).photo(THUMB, never())).toBeUndefined();
    expect(await make(vi.fn(async () => new Response("", { status: 404 }))).photo(THUMB, never())).toBeUndefined();
    const ctl = new AbortController();
    ctl.abort(new Error("stop"));
    expect(await make(vi.fn(async () => image(JPEG, "image/jpeg"))).photo(THUMB, ctl.signal)).toBeUndefined();
  });

  it("retries after a failed fetch but serves later cards from memory", async () => {
    const f = vi.fn(async () => image(JPEG, "image/jpeg")).mockRejectedValueOnce(new TypeError("offline"));
    const { photo } = make(f);
    expect(await photo(THUMB, never())).toBeUndefined();
    expect((await photo(THUMB, never()))?.mime).toBe("image/jpeg");
    expect((await photo(THUMB, never()))?.mime).toBe("image/jpeg");
    expect(f).toHaveBeenCalledTimes(2);
  });

  it("keeps the cache bounded and evicts the least recently used photo", async () => {
    const f = vi.fn(async () => image(JPEG, "image/jpeg"));
    const { photo } = make(f);
    for (let i = 0; i < 48; i++) await photo(THUMB + i, never());
    await photo(THUMB + 0, never());
    await photo(THUMB + 48, never());
    await photo(THUMB + 0, never());
    expect(f).toHaveBeenCalledTimes(49);
    await photo(THUMB + 1, never());
    expect(f).toHaveBeenCalledTimes(50);
  });

  it("aborts the network only after the last waiting card closes", async () => {
    const f = vi.fn((_url: string, { signal }: RequestInit) => new Promise<Response>((_res, reject) => {
      signal!.addEventListener("abort", () => reject(signal!.reason));
    }));
    const { photo } = make(f);
    const a = new AbortController(), b = new AbortController();
    const first = photo(THUMB, a.signal), second = photo(THUMB, b.signal);
    a.abort();
    expect(await first).toBeUndefined();
    expect(f.mock.calls[0]![1].signal!.aborted).toBe(false);
    b.abort();
    expect(await second).toBeUndefined();
    expect(f.mock.calls[0]![1].signal!.aborted).toBe(true);
    expect(f).toHaveBeenCalledTimes(1);
  });

  it("gives up after 3 seconds", async () => {
    const hang = vi.fn((_u: unknown, init?: RequestInit) => new Promise<Response>((_res, rej) => {
      init?.signal?.addEventListener("abort", () => rej(init.signal!.reason));
    }));
    vi.useFakeTimers();
    try {
      const p = make(hang).photo(THUMB, never());
      await vi.advanceTimersByTimeAsync(3100);
      expect(await p).toBeUndefined();
    } finally {
      vi.useRealTimers();
    }
  });
});

describe("sight photos", () => {
  const JPEG = new Uint8Array([0xff, 0xd8, 0xff, 1]);
  const picture = "https://thumb.wikimedia.org/a/castle.jpg";
  /** Wikipedia's answer, then the picture. */
  const wikipedia = (source: unknown) =>
    vi.fn(async (url: string, _init?: RequestInit) =>
      url.startsWith("https://en.wikipedia.org/")
        ? Response.json({ query: { pages: [{ title: "Castle", thumbnail: { source } }] } })
        : new Response(JPEG, { headers: { "content-type": "image/jpeg" } }),
    );

  it("finds the main picture of the best article and downloads it", async () => {
    const f = wikipedia(picture);
    expect(await createSightPhotos({ fetch: asFetch(f) })("Nijo Castle Kyoto", never())).toEqual({
      mime: "image/jpeg", data: Buffer.from(JPEG).toString("base64"),
    });
    const asked = new URL(f.mock.calls[0]![0]);
    expect(asked.searchParams.get("gsrsearch")).toBe("Nijo Castle Kyoto");
    expect(asked.searchParams.get("pilicense")).toBe("free");
    expect(asked.searchParams.get("pithumbsize")).toBe("960");
    expect(f.mock.calls[0]![1]?.redirect).toBe("error");
    expect(new Headers(f.mock.calls[0]![1]?.headers).get("user-agent")).toContain("Mitra");
    expect(f.mock.calls[1]![0]).toBe(picture);
  });

  it("shares lookups and normalized place names, including the completed download", async () => {
    const f = wikipedia(picture);
    const sight = createSightPhotos({ fetch: asFetch(f) });
    const cancelled = new AbortController();
    const first = sight("  Nijo  Castle  ", cancelled.signal);
    const second = sight("Nijo Castle", never());
    cancelled.abort();
    expect(await first).toBeUndefined();
    expect((await second)?.mime).toBe("image/jpeg");
    expect((await sight("Nijo Castle", never()))?.mime).toBe("image/jpeg");
    expect(f).toHaveBeenCalledTimes(2);
  });

  it("falls back to the same file at 500px if the Retina photo is too large", async () => {
    const source = "https://upload.wikimedia.org/wikipedia/commons/thumb/a/aa/Gate.jpg/960px-Gate.jpg";
    const f = vi.fn(async (url: string) => {
      if (url.startsWith("https://en.wikipedia.org/")) return Response.json({ query: { pages: [{ thumbnail: { source } }] } });
      return new Response(JPEG, { headers: { "content-type": "image/jpeg", "content-length": url === source ? "800000" : "4" } });
    });
    const lookup = createSightPhotos({ fetch: asFetch(f) });
    expect((await lookup("Gateway of India", never()))?.mime).toBe("image/jpeg");
    expect(f.mock.calls[2]![0]).toBe(source.replace("960px-", "500px-"));
    expect((await lookup("Gateway of India", never()))?.mime).toBe("image/jpeg");
    expect(f).toHaveBeenCalledTimes(3);
  });

  it("does not try alternate sizes when rate limited or when already cancelled", async () => {
    const source = "https://upload.wikimedia.org/wikipedia/commons/thumb/a/aa/Gate.jpg/960px-Gate.jpg";
    const f = vi.fn(async (url: string) => url === source
      ? new Response(null, { status: 429 }) : Response.json({ query: { pages: [{ thumbnail: { source } }] } }));
    const lookup = createSightPhotos({ fetch: asFetch(f) });
    expect(await lookup("Gateway of India", AbortSignal.abort())).toBeUndefined();
    expect(f).not.toHaveBeenCalled();
    expect(await lookup("Gateway of India", never())).toBeUndefined();
    expect(f).toHaveBeenCalledTimes(2);
  });

  it("gives nothing for another host, an article without a picture, or any error", async () => {
    const other = wikipedia("https://evil.example/a.jpg");
    expect(await createSightPhotos({ fetch: asFetch(other) })("x", never())).toBeUndefined();
    expect(other).toHaveBeenCalledTimes(1);
    for (const answer of [{}, { query: {} }, { query: { pages: [{}] } }, null]) {
      expect(await createSightPhotos({ fetch: asFetch(async () => Response.json(answer)) })("x", never())).toBeUndefined();
    }
    expect(await createSightPhotos({ fetch: asFetch(async () => { throw new TypeError("offline"); }) })("x", never())).toBeUndefined();
  });
});
