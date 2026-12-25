/**
 * Downloads the pictures on cards, because the panel's page has no internet access.
 *
 * Where it fits: turn.ts asks for a picture when its card is shown, and sends it to the app later.
 *
 *   news, web, videos   the search gave a picture address                ──▶ downloadPhoto(address)
 *   sights              findSightPhoto("Kinkaku-ji Kyoto") asks Wikipedia ──▶ downloadPhoto(address)
 *
 * Only a few picture hosts are allowed, and only real JPEG, PNG or WebP files of at most 300 KB.
 * Nothing here ever throws: a card without its picture is still a good card.
 */

/** The picture types the panel can show. */
export type PhotoType = "image/jpeg" | "image/png" | "image/webp";
export type Photo = { mime: PhotoType; data: string };
export type DownloadPhoto = (url: string, signal: AbortSignal) => Promise<Photo | undefined>;
export type FindSightPhoto = (sight: string, signal: AbortSignal) => Promise<Photo | undefined>;

/** Brave's copies of news photos, and Wikipedia's pictures. */
const PHOTO_HOSTS = new Set(["imgs.search.brave.com", "upload.wikimedia.org", "thumb.wikimedia.org"]);
/** Wikipedia refuses requests that don't say which program they come from. */
const USER_AGENT = "Mitra/0.4 (https://github.com/ryanfer123/Mitra)";
const PHOTO_LIMIT_MS = 3000;
const SIGHT_LIMIT_MS = 5000; // includes the article lookup and a possible second size
const PHOTO_MAX_BYTES = 300 * 1024;

/** The address, if it is https and on one of the allowed hosts. */
function allowed(address: string): string | undefined {
  try {
    const url = new URL(address);
    return url.protocol === "https:" && PHOTO_HOSTS.has(url.hostname) && url.username === "" && !url.password && !url.port ? url.href : undefined;
  } catch {
    return undefined;
  }
}

/** The picture type from a file's first bytes, or undefined when it is none of the three we allow. */
function sniff(bytes: Uint8Array): PhotoType | undefined {
  const starts = (...head: number[]) => head.every((b, i) => bytes[i] === b);
  if (starts(0xff, 0xd8, 0xff)) return "image/jpeg";
  if (starts(0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a)) return "image/png";
  // WebP is "RIFF", 4 size bytes, then "WEBP".
  if (starts(0x52, 0x49, 0x46, 0x46) && bytes[8] === 0x57 && bytes[9] === 0x45 && bytes[10] === 0x42 && bytes[11] === 0x50) return "image/webp";
  return undefined;
}

/** How many downloads are remembered, so a photo the search checked reaches its card at once. */
const REMEMBERED = 48;

/** Share in-flight work, retain only successful photos and abort when the last card goes away. */
function cached(load: DownloadPhoto, limit: number): DownloadPhoto {
  type Entry = { result: ReturnType<DownloadPhoto>; controller: AbortController; users: number; done: boolean };
  const memory = new Map<string, Entry>();
  return async (key, signal) => {
    if (!key || signal.aborted) return undefined;
    let entry = memory.get(key);
    if (!entry) {
      const controller = new AbortController();
      const timer = setTimeout(() => controller.abort(), limit);
      const result = load(key, controller.signal).catch(() => undefined).finally(() => clearTimeout(timer));
      const fresh = { result, controller, users: 0, done: false };
      void result.then(photo => {
        fresh.done = true;
        if (!photo && memory.get(key) === fresh) memory.delete(key);
      });
      entry = fresh;
    }
    // Repeatedly shown photos outlive one-off searches.
    memory.delete(key);
    memory.set(key, entry);
    if (memory.size > REMEMBERED) memory.delete(memory.keys().next().value!);
    entry.users++;
    const { promise: stopped, resolve } = Promise.withResolvers<undefined>();
    const stop = () => resolve(undefined);
    signal.addEventListener("abort", stop, { once: true });
    try {
      return await Promise.race([entry.result, stopped]);
    } finally {
      signal.removeEventListener("abort", stop);
      if (--entry.users === 0 && !entry.done) {
        if (memory.get(key) === entry) memory.delete(key);
        entry.controller.abort();
      }
    }
  };
}

export function createPhotoDownload(options: { fetch?: typeof fetch } = {}): DownloadPhoto {
  return cached(downloadOnce(options), PHOTO_LIMIT_MS);
}

function downloadOnce(options: { fetch?: typeof fetch }) {
  const doFetch = options.fetch ?? fetch;
  return async (url: string, signal: AbortSignal, onOversize?: () => void): Promise<Photo | undefined> => {
    if (signal.aborted) return undefined;
    try {
      let current = allowed(url);
      if (current === undefined) return undefined; // only the hosts above

      // Follow a few redirects by hand, so none can lead to another host.
      let response: Response | undefined;
      for (let hops = 0; hops <= 3; hops++) {
        response = await doFetch(current, { headers: { "user-agent": USER_AGENT }, redirect: "manual", signal });
        if (response.status < 300 || response.status >= 400) break;
        const next = allowed(new URL(response.headers.get("location") ?? "", current).href);
        await response.body?.cancel().catch(() => {});
        if (next === undefined || hops === 3) return undefined;
        current = next;
      }
      if (!response?.ok || !response.body) {
        await response?.body?.cancel().catch(() => {});
        return undefined;
      }

      const mime = (response.headers.get("content-type") ?? "").split(";")[0]!.trim().toLowerCase();
      if (!["image/jpeg", "image/png", "image/webp"].includes(mime)) {
        await response.body.cancel().catch(() => {});
        return undefined;
      }
      const declared = Number(response.headers.get("content-length"));
      if (Number.isFinite(declared) && declared > PHOTO_MAX_BYTES) {
        await response.body.cancel().catch(() => {});
        onOversize?.();
        return undefined;
      }

      // Read piece by piece and stop as soon as it is too big, whatever the header said.
      const reader = response.body.getReader();
      const pieces: Uint8Array[] = [];
      let total = 0;
      while (true) {
        const { done, value } = await reader.read();
        if (done) break;
        total += value.length;
        if (total > PHOTO_MAX_BYTES) {
          await reader.cancel().catch(() => {});
          onOversize?.();
          return undefined;
        }
        pieces.push(value);
      }
      const data = Buffer.concat(pieces);
      // The first bytes must agree with the header, so a page can't pose as a picture.
      const type = sniff(data);
      if (type === undefined || type !== mime) return undefined;
      return { mime: type, data: data.toString("base64") };
    } catch {
      return undefined; // any problem, including an interruption
    }
  };
}

/**
 * Finds a free picture of a sight in the Wikipedia article that fits best, such as "Nijo Castle Kyoto".
 * It needs no key and costs nothing. Only the sight's name is sent.
 */
export function createSightPhotos(options: { fetch?: typeof fetch } = {}): FindSightPhoto {
  const doFetch = options.fetch ?? fetch;
  const download = downloadOnce(options);
  const lookup = cached(async (sight, signal) => {
    const query = new URLSearchParams({
      action: "query", format: "json", formatversion: "2",
      generator: "search", gsrsearch: sight, gsrlimit: "1", // the best article
      prop: "pageimages", piprop: "thumbnail", pithumbsize: "960", pilicense: "free", // its main picture
    });
    try {
      const response = await doFetch(`https://en.wikipedia.org/w/api.php?${query}`, {
        headers: { "user-agent": USER_AGENT },
        redirect: "error", signal,
      });
      if (!response.ok) {
        await response.body?.cancel().catch(() => {});
        return undefined;
      }
      const answer = (await response.json()) as { query?: { pages?: { thumbnail?: { source?: unknown } }[] } };
      const address = answer.query?.pages?.[0]?.thumbnail?.source;
      if (typeof address !== "string" || !allowed(address)) return undefined;
      const url = new URL(address);
      if (!url.hostname.endsWith(".wikimedia.org")) return undefined;

      // Use Wikimedia's standard Retina width. If e.g. a detailed photo exceeds
      // the 300 KiB limit, try the smaller rendition of the same file, never
      // a different tourist attraction. Both attempts share one time budget.
      let oversized = false;
      const photo = await download(address, signal, () => { oversized = true; });
      if (!oversized || signal.aborted || !url.pathname.includes("/thumb/")) return photo;
      const smaller = url.pathname.replace(/\/960px-([^/]+)$/, "/500px-$1");
      if (smaller === url.pathname) return undefined;
      url.pathname = smaller;
      return download(url.href, signal);
    } catch {
      return undefined; // offline, too slow, interrupted, or an answer in another shape
    }
  }, SIGHT_LIMIT_MS);
  return (sight, signal) => lookup(sight.trim().replace(/\s+/g, " "), signal);
}
