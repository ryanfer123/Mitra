/**
 * Turns the AI's short `Show(3)` into the real card for thing number 3.
 *
 * Where it fits: turn.ts passes every drawing line through here before it goes to the panel.
 *
 *   a = Show(3)               ──▶ a = News(3, "The real headline", "Its source", ...)
 *   root = Stack([a, Show(4)]) ──▶ the same, with card 4 written out inside the list
 *
 * Places can also go together on one map. The map gets a number of its own:
 *
 *   m = Map([4, 6])            ──▶ m = Map(9)
 *
 * In a Day card, each sight gets its real name and its pin number on the map:
 *
 *   {place: 4, when: "Morning"} ──▶ {place: 4, title: "Kinkaku-ji", pin: 1, when: "Morning"}
 *
 * A ready-made card that the AI typed itself, such as News(1, "..."), is refused: its facts could be
 * made up. Only this file may write those.
 */
import { directionsUrl } from "./places.ts";
import type { ResultMemory } from "./results.ts";

const SHOW = /\bShow\(\s*(\d+)\s*\)/g;
/** A map of numbered places: Map([4, 6]), or Map(4) for one. */
const MAP = /\bMap\(\s*(?:\[([\d\s,]*)\]|(\d+))\s*\)/g;
/** A map call whose optional title string sits in the next split chunk: Map([4, 6], "...") */
const MAP_WITH_TITLE_HEAD = /\bMap\(\s*\[([\d\s,]*)\]\s*,\s*$/;
/** A stop in a Day card that is a place we found. */
const STOP = /\{\s*place:\s*(\d+)/g;
/** Enough for a trip. More pins would only hide the map. */
const MOST_STOPS = 8;
/** The cards that hold facts. The AI may only reach them through Show(number). */
const READY_CARD = /\b(News|Video|Place|Weather|Map)\(/;

/**
 * Returns the line for the panel and the numbers of the cards in it, or undefined if the line must
 * not be shown.
 */
export function fillInCards(
  code: string,
  results: ResultMemory,
): { code: string; numbers: number[] } | undefined {
  // Look only at the code, not at words inside "quotes", which may well say Show(3).
  const numbers: number[] = [];
  let refused = false;
  const parts = code.split(/("(?:[^"\\]|\\.)*")/); // every second part is a quoted text
  const filled: string[] = [];
  for (let i = 0; i < parts.length; i++) {
    let part = parts[i]!;
    if (i % 2 === 1) {
      filled.push(part);
      continue;
    }
    // Accept an optional trailing title on a list map (e.g. Map([1, 2], "Nearest McDonald's"))
    // while still refusing Map(1, "Made up") or fabricated News/Place/Video/Weather calls.
    if (i + 2 < parts.length && /^\s*\)/.test(parts[i + 2]!)) {
      const titled = MAP_WITH_TITLE_HEAD.exec(part);
      if (titled) {
        const number = addMap((titled[1] ?? "").split(",").map(Number), results);
        if (number === undefined) refused = true;
        part = part.slice(0, titled.index) + `Show(${number})`;
        parts[i + 2] = parts[i + 2]!.replace(/^\s*\)/, "");
        i += 1; // Skip the consumed title string in parts[i + 1].
      }
    }
    const withoutMaps = part.replace(MAP, (_, list?: string, one?: string) => {
      const number = addMap((list ?? one ?? "").split(",").map(Number), results);
      if (number === undefined) refused = true; // A map without places would stay an empty grey box.
      return `Show(${number})`;
    });
    if (READY_CARD.test(withoutMaps)) refused = true;
    const withStops = withoutMaps.replace(STOP, (_, digits: string) => {
      const number = Number(digits);
      const place = results.get(number);
      if (place?.kind !== "place") return "{place: null";
      numbers.push(number); // Its photo and link are sent like those of any other card.
      return `{place: ${number}, title: ${JSON.stringify(place.title)}, pin: ${place.pin ?? "null"}`;
    });
    filled.push(
      withStops.replace(SHOW, (show, digits: string) => {
        const card = results.card(`x = Show(${digits})`);
        if (!card) return show; // Unknown number: see below.
        numbers.push(card.number);
        return card.code.slice(card.code.indexOf("=") + 1).trim();
      }),
    );
  }
  if (refused) return undefined;
  // `a = Show(99)` or `a = Show("headline")` would be an empty card, so the whole line is dropped.
  // Inside a longer line, the renderer leaves out just the part it doesn't know.
  if (/^\s*\$?\w+\s*=\s*Show\(/.test(code) && numbers.length === 0) return undefined;
  return { code: filled.join(""), numbers };
}

/** Remember a map of these places. Returns its number, or undefined if none of them is a place. */
function addMap(numbers: number[], results: ResultMemory): number | undefined {
  const places = [...new Set(numbers)]
    .map((number) => results.get(number))
    .filter((item) => item?.kind === "place")
    .slice(0, MOST_STOPS);
  return places.length === 0 ? undefined : results.addMap(places, directionsUrl(places));
}
