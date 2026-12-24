import { describe, expect, it } from "vitest";
import { searchAbility, withoutSource } from "../src/abilities/search.ts";
import { ResultMemory } from "../src/abilities/results.ts";
import { createPhotoDownload } from "../src/photos.ts";
import type { SearchResult } from "../src/search/brave.ts";

const JPEG = Buffer.from([0xff, 0xd8, 0xff, 0xe0, 0, 0x10, 0x4a, 0x46, 0x49, 0x46]);

describe("headlines without the source at the end", () => {
  it("drops a source the card already shows", () => {
    expect(withoutSource("FAA wants AI in air traffic control | Reuters", "Reuters")).toBe("FAA wants AI in air traffic control");
    expect(withoutSource("Chips ship early - BBC News", "BBC")).toBe("Chips ship early");
    expect(withoutSource("Apple – Microsoft deal", "The Verge")).toBe("Apple – Microsoft deal");
    expect(withoutSource("Plain title", "Reuters")).toBe("Plain title");
  });
});

describe("checking photos before the AI picks stories", () => {
  const story = (title: string, photo: string): SearchResult => ({
    title: `${title} | Reuters`, source: "Reuters", text: "A line.", url: `https://example.com/${title}`,
    photoUrl: `https://imgs.search.brave.com/${photo}.jpg`,
  });

  it("tells the AI which stories have a photo, and downloads each photo once", async () => {
    const asked: string[] = [];
    const fetch = (async (url: string) => {
      asked.push(url);
      return url.includes("broken")
        ? new Response("Source is unavailable", { status: 400, headers: { "content-type": "text/plain" } })
        : new Response(JPEG, { headers: { "content-type": "image/jpeg" } });
    }) as typeof globalThis.fetch;
    const photo = createPhotoDownload({ fetch });
    const ability = searchAbility(() => ({ search: async () => [story("Good", "fine"), story("Bad", "broken")] }), photo);
    const results = new ResultMemory();
    const text = await ability.run(
      { query: "news", kind: "news", freshness: "day" },
      { signal: new AbortController().signal, turnId: "t", results },
    );
    expect(text).toMatch(/Good\nReuters, has a photo/);
    expect(text).toMatch(/Bad\nReuters\n/);
    expect(text).not.toContain("| Reuters");
    // The card asks again for the good photo: it comes from memory.
    expect(await photo("https://imgs.search.brave.com/fine.jpg", new AbortController().signal)).toMatchObject({ mime: "image/jpeg" });
    expect(asked.filter((url) => url.includes("fine"))).toHaveLength(1);
  });
});
