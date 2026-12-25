/**
 * The numbered memory of everything the abilities found (news, pages, videos, places, weather).
 *
 * Where it fits: an ability (search, weather, places…) calls add() and tells the AI only the
 * numbers and a short text. When the AI wants to show something, it writes `a = Show(3)`. The turn
 * runner passes that line to card(), which looks up thing number 3 and writes the real card line
 * (`a = News(3, "headline", …)`) from the stored data. So the AI never types a headline, address,
 * link or temperature itself, and can't make one up: a number that doesn't exist gives no card.
 *
 *   ability ──add(items)──▶ numbers 1, 2, 3 …        the AI reads forModel(numbers)
 *   AI writes  a = Show(3)  ──card()──▶  a = News(3, "Real headline", "Source", "2 hours ago", "…")
 *
 * Links are never given to the AI; they stay here (the panel opens them after a click).
 */
import type { SearchResult } from "../search/brave.ts";
import type { Weather, WeatherIcon } from "../weather/openMeteo.ts";

/** One thing found by any ability. The AI only ever sees its number and text. Every kind has a url. */
export type Item =
  | ({ kind: "news" | "web" | "video" } & SearchResult)
  | {
      kind: "place"; queryIndex?: number | undefined; placeId: string; title: string; address: string; url: string;
      metres?: number; walkMinutes?: number; carMinutes?: number;
      /** What to look for in Wikipedia to get its photo. Only for sights found by name. */
      photoOf?: string;
      /** Its number on the newest map, also shown on its card. Set by addMap(). */
      pin?: number;
    }
  /** One picture with several places on it. Made by show.ts when the AI writes Map([4, 6]). */
  | { kind: "map"; title: string; placeIds: string[]; url: string }
  | ({ kind: "weather"; url: string } & Weather);

/** How many items are remembered. Older ones are forgotten, but their numbers are never reused. */
// A trip plan can add 4 searches of 8 results in one round, so 30 dropped results before the model
// could show them.
const REMEMBERED = 120;
/**
 * How many of them go with each question, newest first. All 120 can still be shown by number, but
 * each listed title is paid for on every turn and can't be cached, so older ones stay out of it.
 */
export const LISTED = 20;
/** A card statement must stay under this many characters. */
const MAX_STATEMENT = 4000;

/** The words the AI reads for each weather icon (a day's icon is all we have for later days). */
const ICON_WORDS: Record<WeatherIcon, string> = {
  clear: "clear", night: "clear", partly: "partly cloudy", cloud: "cloudy", fog: "fog",
  drizzle: "drizzle", rain: "rain", snow: "snow", storm: "thunderstorm",
};

// ---------- formatting helpers ----------

/** 245 → "4:05", 3729 → "1:02:09". */
function clock(totalSeconds: number): string {
  const s = Math.max(0, Math.round(totalSeconds));
  const h = Math.floor(s / 3600);
  const m = Math.floor((s % 3600) / 60);
  const sec = String(s % 60).padStart(2, "0");
  return h > 0 ? `${h}:${String(m).padStart(2, "0")}:${sec}` : `${m}:${sec}`;
}

/** 130 → "130 m", 1630 → "1.6 km". */
function distance(metres: number): string {
  const m = Math.round(metres);
  return m < 1000 ? `${m} m` : `${(m / 1000).toFixed(1)} km`;
}

/** "Example Times, 2 hours ago": the parts that exist, joined. */
const join = (...parts: (string | undefined)[]) => parts.filter((p) => p !== undefined && p !== "").join(", ");

/** The statement's name, a number, and nothing else: `$name = Show(3)`. */
const SHOW_LINE = /^\s*(\$?[A-Za-z_][A-Za-z0-9_]*)\s*=\s*Show\(\s*(\d+)\s*\)\s*$/;
/** Anything that looks like `name = Show(...)`, good or bad. */
const ANY_SHOW_LINE = /^\s*\$?[A-Za-z_][A-Za-z0-9_]*\s*=\s*Show\(.*\)\s*$/;

/** True when the statement is `name = Show(...)` with anything inside, so a bad one can be told from other lines. */
export function isShow(code: string): boolean {
  return code.length <= MAX_STATEMENT * 2 && ANY_SHOW_LINE.test(code);
}

/** A text as a double-quoted string. Line breaks and control characters become spaces so the card stays on one line. */
function str(value: string): string {
  return JSON.stringify(value.replace(/[\u0000-\u001f\u007f\u2028\u2029]/g, " "));
}
/** A number, or null when it isn't known. */
function num(value: number | undefined): string {
  return value === undefined || !Number.isFinite(value) ? "null" : String(Math.round(value));
}
/** A text, or null when it isn't known. */
const optStr = (value: string | undefined) => (value === undefined || value === "" ? "null" : str(value));

export class ResultMemory {
  private items = new Map<number, Item>();
  private last = 0;

  /** Remember items and give each a number. Numbers go on counting, so 1 is never reused. */
  add(items: Item[]): number[] {
    return items.map((item) => {
      this.last += 1;
      this.items.set(this.last, item);
      // A Map keeps insertion order, so the first key is the oldest.
      if (this.items.size > REMEMBERED) this.items.delete(this.items.keys().next().value!);
      return this.last;
    });
  }

  /**
   * Put these places on one map, with pins 1, 2, 3 …, and give the map a number of its own. Cards
   * written after it carry the same pin numbers, so you can tell three branches of a café apart.
   */
  addMap(places: (Item & { kind: "place" })[], url: string): number {
    for (const item of this.items.values()) if (item.kind === "place") delete item.pin; // from the last map
    places.forEach((place, i) => (place.pin = i + 1));
    const title = places.map((place) => place.title).join(", ").slice(0, 300);
    return this.add([{ kind: "map", title, placeIds: places.map((place) => place.placeId), url }])[0]!;
  }

  /** Forget everything found, for a fresh start. Numbers go on counting, so an old one never comes back. */
  forget(): void {
    this.items.clear();
  }

  get(number: number): Item | undefined {
    return this.items.get(number);
  }

  /** Everything remembered, by number. */
  entries(): [number, Item][] {
    return [...this.items];
  }

  /** Go on counting after `number`, so numbers from an earlier run of a robot keep their meaning. */
  skipTo(number: number): void {
    this.last = Math.max(this.last, number);
  }

  /** The things with these numbers, in full, as the tool result the AI reads. No links. */
  forModel(numbers: number[]): string {
    const blocks: string[] = [];
    for (const n of numbers) {
      const item = this.items.get(n);
      if (item) blocks.push(`${n}. ${describe(item)}`);
    }
    return blocks.join("\n\n");
  }

  /** Numbers, titles and sources of the newest things found, for the next question. Short on purpose. */
  shortList(): string {
    const lines: string[] = [];
    for (const [n, item] of [...this.items].slice(-LISTED)) {
      if (item.kind === "weather") lines.push(`${n}. Weather in ${item.place}`);
      else if (item.kind === "map") lines.push(`${n}. Map of ${item.title}`);
      else if (item.kind === "place") lines.push(`${n}. ${item.title} (${item.address})`);
      else lines.push(`${n}. ${item.title} (${item.source})`);
    }
    return lines.join("\n");
  }

  /**
   * `a = Show(3)` → the real card line for thing 3, or undefined when the line isn't exactly that
   * shape, the number is unknown, or the card would be too long.
   */
  card(code: string): { code: string; number: number } | undefined {
    if (code.length > MAX_STATEMENT) return undefined;
    const match = SHOW_LINE.exec(code);
    if (!match) return undefined;
    const name = match[1]!;
    const number = Number(match[2]);
    const item = this.items.get(number);
    if (!item) return undefined;

    const made = `${name} = ${cardCall(number, item)}`;
    return made.length < MAX_STATEMENT ? { code: made, number } : undefined;
  }
}

/** The text block for one item. The link is deliberately left out. */
function describe(item: Item): string {
  switch (item.kind) {
    case "news":
    case "web":
      return [item.title, join(item.source, item.age, item.photoUrl ? "has a photo" : undefined), item.forAI ?? item.text]
        .filter((l) => l !== "")
        .join("\n");
    case "video":
      return [item.title, join(item.source, item.seconds === undefined ? undefined : clock(item.seconds), item.age), item.text]
        .filter((l) => l !== "")
        .join("\n");
    case "place": {
      const how = join(
        item.metres === undefined ? undefined : distance(item.metres),
        item.walkMinutes === undefined ? undefined : `${item.walkMinutes} min walk`,
        item.carMinutes === undefined ? undefined : `${item.carMinutes} min drive`,
      );
      return [item.title, item.address, how].filter((l) => l !== "").join("\n");
    }
    case "map":
      return `Map of ${item.title}`;
    case "weather": {
      const u = `°${item.unit}`;
      const lines = [
        `Weather in ${item.place}`,
        `Now ${item.now}${u}, feels like ${item.feels}${u}, ${item.words.toLowerCase()}.`,
        ...item.days.map(
          (d) => `${d.day}: ${ICON_WORDS[d.icon] ?? "cloudy"}, high ${d.high}${u}, low ${d.low}${u}${d.rain === null ? "" : `, ${d.rain}% chance of rain`}`,
        ),
      ];
      return lines.join("\n");
    }
  }
}

/** The card component call for one item, such as `News(3, "title", …)`. */
function cardCall(n: number, item: Item): string {
  switch (item.kind) {
    case "news":
    case "web":
      return `News(${n}, ${str(item.title)}, ${str(item.source)}, ${optStr(item.age)}, ${str(item.text)})`;
    case "video":
      return `Video(${n}, ${str(item.title)}, ${str(item.source)}, ${item.seconds === undefined ? "null" : str(clock(item.seconds))})`;
    case "place":
      return `Place(${n}, ${str(item.title)}, ${str(item.address)}, ${item.metres === undefined ? "null" : str(distance(item.metres))}, ${num(item.walkMinutes)}, ${num(item.carMinutes)}, ${num(item.pin)})`;
    case "map":
      return `Map(${n}, ${str(item.title)})`; // Keep verified stop names visible if the snapshot is delayed.
    case "weather": {
      // Days are objects with bare keys, the way the drawing language writes objects.
      const days = item.days
        .map((d) => `{day: ${str(d.day)}, icon: ${str(d.icon)}, high: ${num(d.high)}, low: ${num(d.low)}, rain: ${num(d.rain ?? undefined)}${d.hours ? ", hours:" + JSON.stringify(d.hours) : ""}}`)
        .join(", ");
      return (
        `Weather(${n}, ${str(item.place)}, ${num(item.now)}, ${num(item.feels)}, ${str(item.words)}, ${str(item.icon)}, ` +
        `${num(item.high)}, ${num(item.low)}, ${num(item.rain ?? undefined)}, ${str(item.unit)}, [${days}])`
      );
    }
  }
}
