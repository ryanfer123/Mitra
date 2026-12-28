/**
 * The ability to search the web and the news.
 *
 * Where it fits: one of the abilities in index.ts. The configured service does the searching. This file
 * decides when the AI should use it, and turns the answer into numbered things it can show.
 */
import { z } from "zod";
import type { DownloadPhoto } from "../photos.ts";
import type { SearchResult, WebSearch } from "../search/brave.ts";
import type { Ability } from "./types.ts";

const input = z.object({
  query: z.string().trim().min(1).max(200).describe("Short search words, usually in English"),
  kind: z.enum(["news", "web"]).describe("news for recent events, web for everything else"),
  freshness: z.enum(["day", "week", "month", "any"]).describe("How recent the results must be"),
});

/** Enough to choose from, and few enough to stay cheap: the AI pays for every word it reads. */
const MOST = { news: 8, web: 5 };

/** How long the search waits to learn which photos really load. Slower ones are kept and may still come. */
export const PHOTO_CHECK_MS = 1500;

/** "Big story | Reuters" or "Big story - BBC News" becomes "Big story": the card shows the source already. */
export function withoutSource(title: string, source: string): string {
  const name = source.trim().toLowerCase();
  if (!name) return title;
  const match = /^(.*\S)\s+[|\-–—]\s+([^|\-–—]+)$/.exec(title);
  if (!match) return title;
  const tail = match[2]!.trim().toLowerCase();
  return tail === name || tail.startsWith(name) || name.startsWith(tail) ? match[1]! : title;
}

/**
 * Learn which photos load before the AI picks stories, so it can prefer those with a picture and
 * no card waits for one that never comes. The download is remembered, so the card gets it at once.
 */
async function checkPhotos(found: SearchResult[], photo: DownloadPhoto, signal: AbortSignal): Promise<SearchResult[]> {
  const slow = Symbol("slow");
  return Promise.all(
    found.map(async (result) => {
      if (!result.photoUrl) return result;
      const timer = new Promise<typeof slow>((resolve) => setTimeout(resolve, PHOTO_CHECK_MS, slow));
      const got = await Promise.race([photo(result.photoUrl, signal), timer]);
      if (got === slow || got !== undefined) return result;
      const { photoUrl: _, ...rest } = result;
      return rest;
    }),
  );
}

/**
 * `search` is a function, so a key changed in Settings counts from the next search on. `photo`, the
 * same remembering download the cards use, lets the search check pictures first.
 */
export function searchAbility(search: () => WebSearch, photo?: DownloadPhoto): Ability<z.infer<typeof input>> {
  return {
    name: "search_web",
    description: "Search the web or the news.",
    input,
    rules: `search_web: use it for news and for anything recent or likely to have changed, such as prices, scores, versions, opening hours or who holds an office. Also use it to plan a trip: search for two or three different things together. Don't search for things you know well, or for what is on the user's screen.`,
    async run(request, { signal, results }) {
      const { kind } = request;
      let found = (await search().search(request, signal)).slice(0, MOST[kind]);
      if (found.length === 0) return "Nothing was found.";
      found = found.map((result) => ({ ...result, title: withoutSource(result.title, result.source) }));
      if (photo) found = await checkPhotos(found, photo, signal);
      const numbers = results.add(found.map((result) => ({ kind, ...result })));
      return results.forModel(numbers);
    },
  };
}
