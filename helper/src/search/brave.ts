/**
 * Brave Search: looks things up on the web (news, pages, videos).
 * It talks to Brave and nothing else.
 *
 * Where it fits: the search ability (abilities/search.ts) calls search(), and puts each result into
 * the ResultMemory (abilities/results.ts) where the AI can point at it with Show(number). photos.ts
 * downloads the pictures.
 *
 *   question ──▶ search() ──▶ SearchResult[] (clean text, no HTML) ──▶ ResultMemory ──▶ card
 *
 * Everything Brave sends back is treated as untrusted: every field may be missing or odd, so we
 * check each one and skip a bad result instead of failing the whole search.
 */
import { ServiceError, problemForStatus } from "../errors.ts";

export interface SearchRequest {
  query: string;
  kind: "news" | "web" | "video";
  freshness: "day" | "week" | "month" | "any";
}

export interface SearchResult {
  title: string;
  /** Who published it: "Example Times", or the site name for a page. */
  source: string;
  /** "2 hours ago" (news and videos). */
  age?: string;
  /** The short text shown on a card (at most 240 characters). */
  text: string;
  /** The longer text only the AI sees (news 600, web 1,500 characters). */
  forAI?: string;
  url: string;
  /** A picture on https://imgs.search.brave.com; photos.ts downloads it. */
  photoUrl?: string;
  /** Length of a video in seconds. */
  seconds?: number;
}

export interface WebSearch {
  search(request: SearchRequest, signal: AbortSignal): Promise<SearchResult[]>;
}

const API = "https://api.search.brave.com/res/v1";
const PHOTO_HOST = "imgs.search.brave.com";
const SEARCH_LIMIT_MS = 4000;

const TITLE_MAX = 160;
const CARD_TEXT_MAX = 240;
const NEWS_AI_TEXT_MAX = 600;
const WEB_AI_TEXT_MAX = 1500;

/** Country codes Brave accepts. Anything else is left out of the request. */
const COUNTRIES = new Set(
  "AR AU AT BE BR CA CL DK FI FR DE GR HK IN ID IT JP KR MY MX NL NZ NO CN PL PT PH RU SA ZA ES SE CH TW TR GB US".split(" "),
);
const FRESHNESS = { day: "pd", week: "pw", month: "pm" } as const;

// ---------- small helpers for reading untrusted JSON ----------

type Json = Record<string, unknown>;
const isObject = (v: unknown): v is Json => typeof v === "object" && v !== null && !Array.isArray(v);
const text = (v: unknown): string | undefined => (typeof v === "string" ? v : undefined);
const list = (v: unknown): unknown[] => (Array.isArray(v) ? v : []);
const field = (v: unknown, key: string): unknown => (isObject(v) ? v[key] : undefined);

const NAMED_ENTITIES: Record<string, string> = { amp: "&", lt: "<", gt: ">", quot: '"', apos: "'", nbsp: " " };

/** Plain text from a snippet: no HTML tags, entities decoded, line breaks and runs of spaces joined. */
function clean(raw: string): string {
  return raw
    .replace(/<[^>]*>/g, "") // tags first, so an escaped "&lt;b&gt;" survives as plain characters
    .replace(/&(#x[0-9a-f]+|#\d+|[a-z]+);/gi, (whole, name: string) => {
      if (name[0] === "#") {
        const code = name[1] === "x" || name[1] === "X" ? parseInt(name.slice(2), 16) : parseInt(name.slice(1), 10);
        return code > 0 && code <= 0x10ffff ? String.fromCodePoint(code) : "";
      }
      return NAMED_ENTITIES[name.toLowerCase()] ?? whole;
    })
    .replace(/\s+/g, " ")
    .trim();
}

/** Cut to at most `max` characters, ending with "…" when something was cut. */
function shorten(s: string, max: number): string {
  if (s.length <= max) return s;
  return s.slice(0, max - 1).trimEnd() + "…";
}

/** The link if it is a normal web link, otherwise undefined. */
function webLink(v: unknown): URL | undefined {
  const s = text(v);
  if (s === undefined) return undefined;
  try {
    const url = new URL(s);
    return url.protocol === "http:" || url.protocol === "https:" ? url : undefined;
  } catch {
    return undefined;
  }
}

const withoutWww = (host: string) => host.replace(/^www\./i, "");

/** A picture address is only kept if Brave's own image host serves it over https. */
function braveImage(v: unknown): string | undefined {
  const s = text(v);
  if (s === undefined) return undefined;
  try {
    const url = new URL(s);
    return url.protocol === "https:" && url.hostname === PHOTO_HOST && url.username === "" ? url.href : undefined;
  } catch {
    return undefined;
  }
}

/** "04:05" → 245, "1:02:09" → 3729. Anything else → undefined. */
function seconds(v: unknown): number | undefined {
  const s = text(v)?.trim();
  if (s === undefined || !/^\d{1,2}(:\d{1,2}){1,2}$/.test(s)) return undefined;
  return s.split(":").reduce((total, part) => total * 60 + Number(part), 0);
}

// ---------- one reader per kind of search ----------

function readNews(body: unknown): SearchResult[] {
  const out: SearchResult[] = [];
  for (const item of list(field(body, "results"))) {
    const url = webLink(field(item, "url"));
    const title = clean(text(field(item, "title")) ?? "");
    if (!url || title === "") continue;
    const description = clean(text(field(item, "description")) ?? "");
    // Up to 2 extra snippets, for the AI only.
    const extras = list(field(item, "extra_snippets")).flatMap((s) => (typeof s === "string" ? [clean(s)] : [])).filter((s) => s !== "").slice(0, 2);
    const source =
      clean(text(field(field(item, "profile"), "name")) ?? "") ||
      withoutWww(text(field(field(item, "meta_url"), "hostname")) ?? "") ||
      withoutWww(url.hostname);
    const age = clean(text(field(item, "age")) ?? "");
    out.push({
      title: shorten(title, TITLE_MAX),
      source,
      ...(age !== "" ? { age } : {}),
      text: shorten(description, CARD_TEXT_MAX),
      forAI: shorten([description, ...extras].filter((s) => s !== "").join(" "), NEWS_AI_TEXT_MAX),
      url: url.href,
      photoUrl: braveImage(field(field(item, "thumbnail"), "src")),
    });
  }
  return out;
}

function readWeb(body: unknown): SearchResult[] {
  const sources = field(body, "sources");
  const out: SearchResult[] = [];
  for (const item of list(field(field(body, "grounding"), "generic"))) {
    const url = webLink(field(item, "url"));
    const title = clean(text(field(item, "title")) ?? "");
    if (!url || title === "") continue;
    const snippets = list(field(item, "snippets")).flatMap((s) => (typeof s === "string" ? [clean(s)] : [])).filter((s) => s !== "");
    const joined = snippets.join(" ");
    const meta = field(sources, text(field(item, "url"))!);
    const source =
      clean(text(field(meta, "site_name")) ?? "") ||
      withoutWww(text(field(meta, "hostname")) ?? "") ||
      withoutWww(url.hostname);
    out.push({
      title: shorten(title, TITLE_MAX),
      source,
      // Pages often arrive as lists, "- a - b - c", which looks untidy on a card.
      text: shorten(joined.replace(/(^|\s)(?:[-•*]\s+)+/g, (_, before: string) => (before ? " · " : "")), CARD_TEXT_MAX),
      forAI: shorten(joined, WEB_AI_TEXT_MAX),
      url: url.href,
      photoUrl: braveImage(field(field(meta, "thumbnail"), "src")),
    });
  }
  return out;
}

/** True for https://www.youtube.com/watch?v=<11 characters>, the only videos we can play. */
function isYouTubeWatch(url: URL): boolean {
  return (
    ["youtube.com", "www.youtube.com", "m.youtube.com"].includes(url.hostname) &&
    url.pathname === "/watch" &&
    /^[A-Za-z0-9_-]{11}$/.test(url.searchParams.get("v") ?? "")
  );
}

function readVideos(body: unknown): SearchResult[] {
  const out: SearchResult[] = [];
  for (const item of list(field(body, "results"))) {
    const url = webLink(field(item, "url"));
    const title = clean(text(field(item, "title")) ?? "").replace(/ - YouTube$/, "");
    if (!url || title === "" || !isYouTubeWatch(url)) continue;
    const video = field(item, "video");
    const source =
      clean(text(field(video, "creator")) ?? "") ||
      withoutWww(text(field(field(item, "meta_url"), "hostname")) ?? "") ||
      withoutWww(url.hostname);
    const age = clean(text(field(item, "age")) ?? "");
    const length = seconds(field(video, "duration"));
    out.push({
      title: shorten(title, TITLE_MAX),
      source,
      ...(age !== "" ? { age } : {}),
      text: shorten(clean(text(field(item, "description")) ?? ""), CARD_TEXT_MAX),
      url: url.href,
      photoUrl: braveImage(field(field(item, "thumbnail"), "src")),
      ...(length !== undefined ? { seconds: length } : {}),
    });
  }
  return out;
}

export function createBrave(options: { key?: string; region?: string; fetch?: typeof fetch }): WebSearch {
  const key = (options.key ?? "").trim();
  const doFetch = options.fetch ?? fetch;
  const country = (options.region ?? "").trim().toUpperCase();

  return {
    async search(request, signal) {
      if (key === "") throw new ServiceError("Brave", "missing_key");
      if (signal.aborted) throw signal.reason;

      // Build the address for this kind of search.
      const params = new URLSearchParams({ q: request.query });
      let path: string;
      if (request.kind === "news") {
        path = "/news/search";
        params.set("count", "8");
        params.set("extra_snippets", "true");
      } else if (request.kind === "video") {
        path = "/videos/search";
        params.set("count", "8");
      } else {
        path = "/llm/context";
        params.set("maximum_number_of_urls", "5");
        params.set("maximum_number_of_tokens", "2048");
        params.set("enable_source_metadata", "true");
      }
      if (request.freshness !== "any") params.set("freshness", FRESHNESS[request.freshness]);
      if (COUNTRIES.has(country)) params.set("country", country);

      const timeout = new AbortController();
      const timer = setTimeout(() => timeout.abort(), SEARCH_LIMIT_MS);
      try {
        let body: unknown;
        try {
          const response = await doFetch(`${API}${path}?${params}`, {
            // The key travels in a header, never in the address.
            headers: { accept: "application/json", "x-subscription-token": key },
            signal: AbortSignal.any([signal, timeout.signal]),
          });
          if (!response.ok) {
            let problem = problemForStatus(response.status);
            // Brave answers 422 for a bad token too: the body says which kind of 422 it is.
            if (response.status === 422 && (await response.text().catch(() => "")).includes("SUBSCRIPTION_TOKEN_INVALID")) problem = "bad_key";
            await response.body?.cancel().catch(() => {});
            throw new ServiceError("Brave", problem);
          }
          body = await response.json();
        } catch (error) {
          if (signal.aborted) throw signal.reason; // the user interrupted: not a service problem
          if (error instanceof ServiceError) throw error;
          throw new ServiceError("Brave", "unavailable"); // offline, too slow, or not JSON
        }
        return request.kind === "news" ? readNews(body) : request.kind === "video" ? readVideos(body) : readWeb(body);
      } finally {
        clearTimeout(timer);
      }
    },
  };
}
