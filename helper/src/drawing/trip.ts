import type { Item } from "../abilities/results.ts";

const counts = ["", "one", "two", "three", "four"];
export function tripCity(question: string): string | undefined {
  const city = /\b(?:in|to|around|of|for)\s+([\p{L}\p{M} '-]+?)(?=\s+(?:with|including|for|and|on|in|using|please|from|show|by|during|next)\b|[.,!?]|$)/iu.exec(question)?.[1]?.trim();
  if (!city || city.length > 70 || /\b(?:me|us|days?|it|this|that|my|a|an|the|trip|itinerary|map|here|there)\b/i.test(city)) return;
  return city;
}
export function tripDays(question: string): number {
  const match = /\b(one|two|three|four|[1-4])[ -]+days?\b/i.exec(question);
  if (!match || !/\b(itinerary|trip|visit|tour|sightseeing|plan(?= .*\b(?:in|around|to|map|photos)\b))\b/i.test(question) ||
      !/\b(in|around|to|for|of)\s+\p{L}/iu.test(question) ||
      /\b(coding|work|workout|exercise|meeting|study|meal|diet|budget|book|price|weather|email|calendar|remind|send|my|file|today|tomorrow|here|nearby|project|schedule)\b/i.test(question)) return 0;
  return Number(match[1]) || counts.indexOf(match[1]!.toLowerCase());
}

export function tripPrompt(days: number, question: string): string {
  const language = /\bin hindi\b/i.test(question) ? "Hindi in Devanagari" :
    /\bin (?:tamil|bengali|marathi|kannada|telugu|punjabi|malayalam|gujarati|odia)\b/i.test(question)
      ? "the requested language" : "English only in Latin script";
  return `Plan exactly ${days} days in the requested city. Respond ONLY in plain text rows, one per day, no headings, no bullets. Use exactly seven fields per line separated by |. Start every row with the city itself, never "Day 1" or a row number. No field contains a vertical bar. Each day picks two nearby distinct real landmarks. Use the same English city name in each row and English map names. Use ${language} for every title, tip and spoken sentence regardless of the destination. Never repeat a landmark. No opening hours or prices.
City | Short neighborhood title | Morning landmark | Specific tip under 9 words | Afternoon landmark | Specific tip under 9 words | One natural spoken sentence under 16 words describing this day including day number and attractions.`;
}

export function parseDay(row: string, destination?: string) {
  const values = row.split("|").map(x => x.trim()).filter((x,i,a) => x || (i > 0 && i < a.length - 1));
  if (values.length === 8 && /^day\s*\d+$/i.test(values[0]!)) values.shift();
  if (/^city$/i.test(values[0] ?? "")) return;
  if (destination) values[0] = destination;
  if (values.length !== 7 || values.some(s=>!s || /[<>\u0000-\u001f]/.test(s))) return;
  const [city,title,first,tip1,second,tip2,spoken] = values as [string,string,string,string,string,string,string];
  if ([city,first,second].some(s=>s.length>100) || /^(city|me|here|day\s*\d+|\d+)$/i.test(city) || spoken.length>300) return;
  return {city,title:title.slice(0,80),spoken,stops:[{name:first,tip:tip1.slice(0,110),when:"Morning"},{name:second,tip:tip2.slice(0,110),when:"Afternoon"}]};
}
type Day = NonNullable<ReturnType<typeof parseDay>>;

function matchesLandmark(name: string, result: string) {
  const normalize = (s: string) => s.normalize("NFKD").toLowerCase().replace(/\p{M}/gu,"").replace(/[^\p{L}\d]+/gu, " ").trim();
  const requested = normalize(name), actual = normalize(result);
  if (!requested || !actual) return false;
  const compact = requested.replace(/\s+(?:temple|shrine|museum|castle)$/, "").replaceAll(" ", "");
  if (actual === requested) return true;
  if (/\b(?:lounge|restaurant|hotel|parking|hostel|cafe|souvenirs)\b/.test(actual)) return false;
  if (compact.length >= 5 && actual.replaceAll(" ", "").includes(compact)) return true;
  const words = actual.split(" ");
  const distinct = requested.split(" ").filter(w => w.length >= 4 &&
    !/^(temple|crossing|shrine|park|station|palace|garden|gardens|tower|museum|national|center|centre|bridge|square|market|street|castle|city|metropolitan|gate|beach)$/.test(w));
  return distinct.length > 0 && distinct.every(w => words.includes(w));
}

// Preserve the query index when one of the landmarks could not be geocoded.
// Neither a name nor a model-supplied number can fabricate a pin or link.
export function itinerary(days: Day[], found: [number,Item][]) {
  const pins = new Map<number,number>();
  const stops = days.flatMap(day => day.stops);
  const used = new Set<string>();
  for (const [number,item] of found) {
    if (item.kind !== "place" || item.queryIndex === undefined || used.has(item.placeId)) continue;
    const stop = stops[item.queryIndex];
    if (!stop || !matchesLandmark(stop.name,item.title)) continue;
    pins.set(item.queryIndex,number);
    used.add(item.placeId);
  }
  const names = days.map((_,i)=>"day"+(i+1));
  const numbers = [...pins].sort(([a],[b])=>a-b).map(([,id])=>id);
  const lines = ["root = Stack([" + (numbers.length ? ["route", ...names] : names).join(", ") + "])"];
  if (numbers.length) lines.push("route = Map([" + numbers.join(", ") + "])");
  days.forEach((day,i)=>{
    const stops = day.stops.map(({name,when,tip},j)=>{
      const id = pins.get(2*i+j);
      const where = id ? "place: "+id : "title: "+JSON.stringify(name);
      return "{"+where+", when: "+JSON.stringify(when)+", tip: "+JSON.stringify(tip)+"}";
    });
    lines.push(names[i]+" = Day("+(i+1)+", "+JSON.stringify(day.title)+", "+JSON.stringify(day.city)+", ["+stops.join(", ")+"])");
  });
  return lines;
}
