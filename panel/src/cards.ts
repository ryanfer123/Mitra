// cards.ts: the cards the AI can put on the panel: News, Video, Place, Map and Weather.
// Fits in: src/library.ts adds these components to the renderer's picture language, so an answer can
// say `n1 = News(1, "Title", "Source", "2 hours ago", "Short text")`. The helper writes those lines
// itself (the AI only picks a number), then sends photos with `window.mitra.photo(number, dataUrl)`.
// A click on a card posts `{ open: number }` to the Mac app, which opens the page, map or video.
//
// Three rules keep the page safe:
//   1. Words from the internet are only ever set with `textContent`, never as HTML.
//   2. A photo is accepted only if it is a jpeg, png or webp `data:` URL (the page has no internet).
//   3. A card must stay clickable while the answer is still arriving. The renderer turns anything
//      with its `oui3-interactive` class click-through during that time, so cards do not use it.
//
// Also in this file: the photo store (a photo may arrive before or after its card) and
// watchNewestCard(), which scrolls the newest card into view.

import { forecastHours, forecastKeys, hourChart } from "./weatherChart.ts";
import { forecastArt } from "./landscape.ts";
import { z } from "zod/v4";
import { defineComponent, type Component } from "../vendor/threejs-lang.mjs";
import { carIcon, dropIcon, pinIcon, playIcon, walkIcon, weatherIcon } from "./icons.ts";

// ---------- small helpers ----------

/** Text from a value that may be missing or null. The AI's values are never trusted to be strings. */
export const text = (v: unknown): string => (v == null ? "" : String(v));

/** A finite number, or null when the value is missing, null or not a number. */
export const num = (v: unknown): number | null => (typeof v === "number" && Number.isFinite(v) ? v : null);

/** Create an element with a class, optional text, and put it inside `parent`. */
export function el<K extends keyof HTMLElementTagNameMap>(tag: K, cls: string, parent?: Element, content?: string): HTMLElementTagNameMap[K] {
  const e = document.createElement(tag);
  e.className = cls;
  if (content !== undefined) e.textContent = content;
  parent?.append(e);
  return e;
}

/** A temperature as the card shows it: rounded, with a real minus sign. "—" when unknown. */
const degrees = (v: unknown): string => {
  const n = num(v);
  return n === null ? "—" : `${Math.round(n) < 0 ? "−" : ""}${Math.abs(Math.round(n))}°`;
};

/** Minutes as a short phrase: "5 min", "1 h 15 min". Empty when unknown. */
function minutes(v: unknown): string {
  const n = num(v);
  if (n === null || n < 0) return "";
  const m = Math.max(1, Math.round(n));
  return m < 60 ? `${m} min` : `${Math.floor(m / 60)} h${m % 60 ? ` ${m % 60} min` : ""}`;
}

// ---------- clicking: tell the Mac app which card was clicked ----------

/** Posts `{ open: number }` to the app. In a normal browser there is no app, so nothing happens. */
function postOpen(number: number): void {
  try {
    const w = window as unknown as { webkit?: { messageHandlers?: { mitra?: { postMessage(m: unknown): void } } } };
    w.webkit?.messageHandlers?.mitra?.postMessage({ open: number });
  } catch {
    // The app is not listening: nothing to do.
  }
}

// ---------- photos: remembered by number, shown on every card with that number ----------

/** The only pictures we accept: a data URL made of jpeg, png or webp bytes in base64. */
const PHOTO = /^data:image\/(?:jpeg|png|webp);base64,[A-Za-z0-9+/]+={0,2}$/;
const MAX_PHOTO_CHARS = 2_000_000; // the helper already limits photos to 300 KB (about 400,000 characters)
const MAX_PHOTOS = 40; // remembered at once; the oldest go first

/** One card's reference to its photo spot, so the photo can be put in later. */
export interface Slot {
  root: HTMLElement;
  img: HTMLImageElement;
  number: number | null;
  url: string | null;
}

const photos = new Map<number, { url: string; answer: number }>();
const live = new Map<number, Set<Slot>>(); // cards on the page now, by number
let answer = 0; // counts the answers; tells photos of the old drawing from photos of the new one

/** Show the remembered photo (or none) on one card. Only touches the page when something changed. */
function applyPhoto(slot: Slot): void {
  const url = (slot.number === null ? undefined : photos.get(slot.number)?.url) ?? null;
  if (url === slot.url) return;
  slot.url = url;
  if (url) slot.img.src = url;
  else slot.img.removeAttribute("src");
  slot.root.classList.toggle("has-photo", url !== null);
}

/** Tell the store which number a card has now (it can change when the card is edited). */
export function track(slot: Slot, number: number | null): void {
  if (slot.number !== number) {
    if (slot.number !== null) live.get(slot.number)?.delete(slot);
    slot.number = number;
    if (number !== null) {
      if (!live.has(number)) live.set(number, new Set());
      live.get(number)!.add(slot);
    }
  }
  applyPhoto(slot);
}

export function untrack(slot: Slot): void {
  if (slot.number !== null) live.get(slot.number)?.delete(slot);
  slot.number = null;
}

/**
 * Remember a photo for card `number` and show it on every card with that number. It may come before
 * its card exists. Returns false (and does nothing) unless it is a jpeg, png or webp data URL.
 */
export function setPhoto(number: number, dataUrl: string): boolean {
  if (!Number.isInteger(number) || typeof dataUrl !== "string") return false;
  if (dataUrl.length > MAX_PHOTO_CHARS || !PHOTO.test(dataUrl)) return false;
  photos.delete(number); // so the newest is last in the map
  photos.set(number, { url: dataUrl, answer });
  while (photos.size > MAX_PHOTOS) photos.delete(photos.keys().next().value!);
  live.get(number)?.forEach(applyPhoto);
  return true;
}

/** A new answer begins. Photos that arrive from now on belong to it. */
export function startAnswer(): void {
  answer += 1;
}

/** The pacer is about to replace the old drawing: photos of earlier answers must not stay behind. */
export function forgetOldPhotos(): void {
  for (const [number, p] of photos) if (p.answer < answer) photos.delete(number);
  live.forEach((slots) => slots.forEach(applyPhoto));
}

/** Forget everything (used by tests). */
export function resetPhotos(): void {
  photos.clear();
  live.clear();
  answer = 0;
}

// ---------- the shared frame of every card ----------

/** What one card on the page holds. The parts differ per card; `slot` is common to all. */
interface Instance extends Record<string, unknown> {
  slot: Slot;
}

/**
 * Make the outer element of a card: a link that works with the mouse and the keyboard.
 * `current()` gives the card's number at click time, because an edit may have changed it.
 */
function frame(kind: string, slot: Slot): HTMLElement {
  const root = el("article", `fv-card fv-${kind}`);
  makeClickable(root, slot);
  slot.root = root;
  return root;
}

/** Clicking `root`, or pressing Enter on it, opens whatever number its slot has at that moment. */
export function makeClickable(root: HTMLElement, slot: Slot): void {
  root.setAttribute("role", "link");
  root.tabIndex = 0;
  const open = () => slot.number !== null && postOpen(slot.number);
  root.addEventListener("click", open);
  root.addEventListener("keydown", (event) => {
    if (event.key === "Enter" || event.key === " ") {
      event.preventDefault(); // Space must not scroll the page
      open();
    }
  });
}

export function newSlot(): Slot {
  const img = document.createElement("img");
  img.alt = "";
  img.draggable = false;
  return { root: document.createElement("div"), img, number: null, url: null };
}

/** Everything the five cards have in common: build with `build`, fill with `fill`, clean up on dispose. */
function card<I extends Instance>(config: {
  name: string;
  props: z.ZodObject;
  description: string;
  build(slot: Slot): { root: HTMLElement } & Omit<I, "slot">;
  fill(inst: I, props: Record<string, unknown>): void;
}): Component {
  return defineComponent<I>({
    name: config.name,
    props: config.props,
    description: config.description,
    component: {
      kind: "html",
      create: () => {
        const slot = newSlot();
        return { slot, ...config.build(slot) } as unknown as I;
      },
      update(inst, props) {
        track(inst.slot, num(props.number) !== null && Number.isInteger(props.number) ? (props.number as number) : null);
        config.fill(inst, props);
      },
      dispose: (inst) => untrack(inst.slot),
      node: (inst) => (inst as unknown as { root: HTMLElement }).root,
    },
  });
}

/** Show or hide a line depending on whether it has any words. */
export function setLine(line: HTMLElement, value: string): void {
  if (line.textContent !== value) line.textContent = value;
  line.hidden = value === "";
}

/** Keep metadata separate visually and give screen readers a natural space. */
function setParts(line: HTMLElement, parts: (string | false)[]) {
  const words=parts.filter((item): item is string=>!!item);
  line.replaceChildren();
  words.forEach((item,index)=>{
    if (index) line.append(" ");
    el("span",index?"fv-secondary-part":"",line,item);
  });
  line.hidden=!words.length;
}

// ---------- News ----------

interface NewsParts extends Instance {
  title: HTMLElement;
  text: HTMLElement;
  meta: HTMLElement;
}

export const News = card<NewsParts>({
  name: "News",
  props: z.object({
    number: z.number(),
    title: z.string(),
    source: z.string(),
    age: z.string().nullish(),
    text: z.string().nullish(),
  }),
  description:
    "One news or web result as a card: a headline with its source and how old it is, and a short text. " +
    "`number` is the result's number from the search; the app adds the photo and opens the page when clicked.",
  build(slot) {
    const root = frame("news", slot);
    slot.img.className = "fv-photo";
    const body = el("div", "fv-body", root);
    const line = el("div", "fv-meta", body);
    const parts = { root, title: el("h3", "fv-title", body), text: el("p", "fv-text", body), meta: line };
    root.append(slot.img);
    return parts;
  },
  fill(inst, p) {
    setLine(inst.title, text(p.title));
    setLine(inst.text, text(p.text));
    setParts(inst.meta, [text(p.source),text(p.age)]);
    inst.title.title = text(p.title);
    const initial = Array.from(text(p.source).trim())[0] ?? "";
    // Do not lop the vowel signs off Indic names to make a monogram.
    inst.meta.dataset.initial = /^[a-z]$/i.test(initial) ? initial.toUpperCase() : "";
    inst.slot.root.title = "Read article " + text(p.title);
  },
});

// ---------- Video ----------

interface VideoParts extends Instance {
  title: HTMLElement;
  meta: HTMLElement;
  length: HTMLElement;
}

export const Video = card<VideoParts>({
  name: "Video",
  props: z.object({
    number: z.number(),
    title: z.string(),
    source: z.string(),
    length: z.string().nullish(),
  }),
  description:
    "One video result as a card with a play mark and its length on the thumbnail. " +
    "`length` is ready text such as \"4:05\". `number` is the result's number from the search; clicking plays it.",
  build(slot) {
    const root = frame("video", slot);
    const thumb = el("div", "fv-thumb", root);
    slot.img.className = "fv-photo";
    thumb.append(slot.img);
    const play = el("span", "fv-play", thumb);
    play.append(playIcon());
    const length = el("span", "fv-length", thumb);
    const body = el("div", "fv-body", root);
    return { root, title: el("h3", "fv-title", body), meta: el("div", "fv-meta", body), length };
  },
  fill(inst, p) {
    setLine(inst.title, text(p.title));
    setLine(inst.meta, text(p.source));
    setLine(inst.length, text(p.length));
    inst.slot.root.title = "Watch " + text(p.title);
  },
});

// ---------- Place ----------

interface PlaceParts extends Instance {
  pin: HTMLElement; // the red number, the same as on the map
  title: HTMLElement;
  address: HTMLElement;
  trips: HTMLElement;
}

/** One "icon + words" bit of the trips line, such as the walking person and "5 min". */
function trip(parent: HTMLElement, icon: SVGSVGElement | null, words: string, mode: string): void {
  if (!words) return;
  const t = el("span", "fv-trip", parent);
  t.title = mode + " " + words;
  t.setAttribute("aria-label", t.title);
  if (icon) t.append(icon);
  t.append(document.createTextNode(words));
}

export const Place = card<PlaceParts>({
  name: "Place",
  props: z.object({
    number: z.number(),
    title: z.string(),
    address: z.string(),
    distance: z.string().nullish(),
    walkMinutes: z.number().nullish(),
    carMinutes: z.number().nullish(),
    pin: z.number().nullish(),
  }),
  description:
    "One place as a card: its name and address, how far it is, and the minutes on foot and by car. " +
    "Clicking it opens Google Maps. `number` is the result's number from the lookup. `pin` is its number on the map above.",
  build(slot) {
    const root = frame("place", slot);
    slot.img.className = "fv-photo"; // sights have one, cafés usually don't
    root.append(slot.img);
    const body = el("div", "fv-body", root);
    const head = el("div", "fv-place-head", body);
    const pin = el("span", "fv-pin", head);
    const title = el("h3", "fv-title", head);
    const address = el("p", "fv-address", body);
    const trips = el("div", "fv-trips", body);
    const open = el("div", "fv-open", body);
    open.append(pinIcon(13), document.createTextNode("Open in Google Maps"));
    return { root, pin, title, address, trips };
  },
  fill(inst, p) {
    setLine(inst.title, text(p.title));
    const pin = num(p.pin);
    setLine(inst.pin, pin === null ? "" : String(pin));
    setLine(inst.address, text(p.address));
    inst.trips.replaceChildren(); // small: rebuilt on every change
    trip(inst.trips, null, text(p.distance), "Distance");
    const walk = num(p.walkMinutes), drive = num(p.carMinutes);
    trip(inst.trips, walkIcon(), minutes(walk), "Walking");
    trip(inst.trips, carIcon(), minutes(drive), "Driving");
    // Give both modes the same scale. A missing estimate is not a zero-minute ride.
    if (walk !== null && drive !== null && walk >= 0 && drive >= 0) {
      const times = [walk, drive].map(n => Math.max(1, Math.round(n)));
      const longest = Math.max(...times);
      inst.trips.querySelectorAll<HTMLElement>(".fv-trip:has(svg)").forEach((mode, i) => {
        const rail = el("span", "fv-trip-meter", mode);
        rail.setAttribute("aria-hidden", "true");
        rail.style.setProperty("--fraction", String(times[i]! / longest));
      });
    }
    inst.trips.hidden = inst.trips.childElementCount === 0;
  },
});

// ---------- Map ----------

interface MapParts extends Instance {
  routeNumber: number | null;
  reset: () => void;
  title: HTMLElement;
}

export const MapCard = card<MapParts>({
  name: "Map",
  props: z.object({
    number: z.number(),
    title: z.string().nullish(),
  }),
  description:
    "Room for a wide map picture, grey until the app fills it in with the numbered places. " +
    "Put it before the Place cards it shows. `number` is the map's own number; clicking it opens Google Maps.",
  build(slot) {
    const root = slot.root = el("article", "fv-card fv-map");
    const route = el("div", "fv-route", root);
    makeClickable(route, slot);
    route.title = "Open route in Google Maps";
    const surface = el("div", "fv-route-view", route);
    el("span", "fv-map-pin", surface).append(pinIcon(26));
    slot.img.className = "fv-photo";
    surface.append(slot.img);
    const caption = el("div", "fv-route-caption", route);
    const title = el("span", "fv-map-title", caption);
    el("span", "fv-route-open", caption, "Open in Google Maps");
    const zoom = el("button", "fv-route-zoom", root);
    zoom.type = "button";
    const locator = el("div", "fv-route-locator", root);
    locator.setAttribute("aria-hidden", "true");
    const viewport = el("div", "fv-route-viewport", locator);
    let x = 50, y = 50;
    const pan = (left: number, top: number) => {
      x = Math.max(0, Math.min(100, left));
      y = Math.max(0, Math.min(100, top));
      slot.img.style.transformOrigin = x + "% " + y + "%";
      viewport.style.transform = "translate(" + x + "%," + y + "%)";
    };
    const reset = () => {
      pan(50, 50);
      root.classList.remove("is-zoomed");
      zoom.setAttribute("aria-pressed", "false");
      zoom.setAttribute("aria-label", zoom.title = "Zoom in");
      zoom.textContent = "+";
    };
    reset();
    zoom.onclick = () => {
      if (root.classList.contains("is-zoomed")) return reset();
      root.classList.add("is-zoomed");
      zoom.setAttribute("aria-pressed", "true");
      zoom.setAttribute("aria-label", zoom.title = "Zoom out. Use arrow keys to pan and Home to centre.");
      zoom.textContent = "−";
    };
    surface.onpointermove = event => {
      if (!root.classList.contains("is-zoomed")) return;
      const rect = surface.getBoundingClientRect();
      pan((event.clientX - rect.left) * 100 / rect.width, (event.clientY - rect.top) * 100 / rect.height);
    };
    root.onkeydown = event => {
      if (!root.classList.contains("is-zoomed")) return;
      if (event.key === "Home") {
        event.preventDefault();
        return pan(50, 50);
      }
      if (!/^Arrow(Left|Right|Up|Down)$/.test(event.key)) return;
      event.preventDefault();
      pan(x + (event.key === "ArrowLeft" ? -20 : event.key === "ArrowRight" ? 20 : 0),
          y + (event.key === "ArrowUp" ? -20 : event.key === "ArrowDown" ? 20 : 0));
    };
    return { root, title, routeNumber: null, reset };
  },
  fill(inst, p) {
    if (inst.routeNumber !== inst.slot.number) inst.reset();
    inst.routeNumber = inst.slot.number;
    setLine(inst.title, text(p.title));
    inst.slot.root.setAttribute("aria-label", p.title ? "Map of " + text(p.title) : "Map");
  },
});

// ---------- Weather ----------

interface WeatherParts extends Instance {
  showHours: ReturnType<typeof hourChart>;
  place: HTMLElement;
  iconHost: HTMLElement;
  art: HTMLElement;
  signature: string;
  now: HTMLElement;
  words: HTMLElement;
  feels: HTMLElement;
  range: HTMLElement;
  rain: HTMLElement;
  days: HTMLElement;
}

const MAX_DAYS = 7;

export const Weather = card<WeatherParts>({
  name: "Weather",
  props: z.object({
    number: z.number(),
    place: z.string(),
    now: z.number(),
    feels: z.number().nullish(),
    words: z.string().nullish(),
    icon: z.string().nullish(),
    high: z.number().nullish(),
    low: z.number().nullish(),
    rain: z.number().nullish(),
    unit: z.string().nullish(),
    days: z
      .array(
        z.object({
          day: z.string().nullish(),
          hours: forecastHours.nullish(),
          icon: z.string().nullish(),
          high: z.number().nullish(),
          low: z.number().nullish(),
          rain: z.number().nullish(),
        }),
      )
      .nullish(),
  }),
  description:
    "The weather in one place: the temperature now with an icon (clear, night, partly, cloud, fog, drizzle, rain, snow or storm), " +
    "what it feels like, today's high and low, the chance of rain in percent, the unit (\"C\" or \"F\") and up to 7 days " +
    "like {day: \"Today\", icon: \"rain\", high: 12, low: 4, rain: 60}. The helper fills it from Open-Meteo.",
  build(slot) {
    const root = slot.root = el("article","fv-card fv-weather");
    const head = el("div", "fv-w-head", root);
    makeClickable(head, slot);
    head.title = "Open weather details";
    const art = el("div","fv-sky",head);
    root.addEventListener("click", event => {
      if (event.target === root && slot.number !== null) postOpen(slot.number);
    });
    const left = el("div", "fv-w-left", head);
    left.setAttribute("aria-live","polite");
    left.setAttribute("aria-atomic","true");
    const place = el("div", "fv-w-place", left);
    const nowRow = el("div", "fv-w-nowrow", left);
    const iconHost = el("span", "fv-w-icon", nowRow);
    const now = el("span", "fv-w-now", nowRow);
    const words = el("div", "fv-w-words", left);
    const right = el("div", "fv-w-right", head);
    const feels = el("div", "fv-w-feels", right);
    const range = el("div", "fv-w-range", right);
    const rain = el("div", "fv-w-rain", right);
    const showHours = hourChart(el("div", "wx-chart", root));
    const days = el("div", "fv-days", root);
    days.setAttribute("role", "group");
    days.setAttribute("aria-label", "Forecast days");
    forecastKeys(days);
    el("div", "fv-credit", root, "Weather data by Open-Meteo.com");
    return { root, showHours, place, art, iconHost, signature:"", now, words, feels, range, rain, days };
  },
  fill(inst, p) {
    // Streaming changes to other cards must preserve the chosen day and keyboard focus.
    const signature = JSON.stringify(p);
    if (inst.signature === signature) return;
    inst.signature = signature;
    const unit = text(p.unit).toUpperCase() === "F" ? "F" : "C";
    const conditions:Record<string,string> = {
      clear:"Clear", night:"Clear night", partly:"Partly cloudy", cloud:"Cloudy",
      fog:"Fog", drizzle:"Drizzle", rain:"Rain", storm:"Storms", snow:"Snow",
    };
    let selected: HTMLButtonElement | null = null;
    function display(data:Record<string,unknown>, button:HTMLButtonElement|null, reset = false) {
      selected?.setAttribute("aria-pressed","false");
      selected = button;
      selected?.setAttribute("aria-pressed","true");
      const icon = text(data.icon) || "cloud";
      const forecast = Boolean(button);
      const condition = Object.hasOwn(conditions, icon) ? conditions[icon]! : "";
      setParts(inst.place,[text(p.place), forecast && text(data.day)]);
      const high = num(data.high);
      const temp = forecast ? high : num(p.now);
      inst.now.replaceChildren(document.createTextNode(temp===null ? "—" : degrees(temp).slice(0,-1)));
      if(temp!==null) el("span","fv-w-unit",inst.now,"°"+unit);
      setParts(inst.words,forecast ? [high!==null?"High":"",condition] : [text(p.words)]);
      inst.iconHost.replaceChildren(weatherIcon(icon, 42));
      inst.art.replaceChildren(forecastArt(icon));
      setLine(inst.feels, forecast || num(p.feels) === null ? "" : "Feels like "+degrees(p.feels));
      const temperatures = [!forecast && high!==null && "High "+degrees(high), num(data.low)!==null && "Low "+degrees(data.low)];
      setParts(inst.range, temperatures);
      const source = forecast ? data : days[0];
      inst.showHours(source?.hours,unit,text(source?.day), reset);
      const rain = num(data.rain);
      setLine(inst.rain, rain!==null ? "Precip. "+Math.round(rain)+"%" : "");
    }
    inst.days.replaceChildren();
    const days = Array.isArray(p.days) ? p.days.slice(0, MAX_DAYS) : [];
    display(p,null,true);
    const range = days.flatMap(d => [num(d?.low),num(d?.high)]).filter((t): t is number => t !== null);
    const min = Math.min(...range), max = Math.max(...range);
    for (const d of days) {
      if (!d || typeof d !== "object") continue;
      const day = d as Record<string, unknown>;
      const col = el("button", "fv-day", inst.days);
      col.type = "button";
      col.setAttribute("aria-pressed","false");
      col.title = "Use ← and → to compare days. Select again for current conditions.";
      col.onclick = () => selected === col ? display(p,null) : display(day,col);
      el("span", "fv-day-name", col, text(day.day));
      col.append(weatherIcon(text(day.icon) || "cloud", 30));
      el("span", "fv-day-high", col, degrees(day.high));
      el("span", "fv-day-low", col, degrees(day.low));
      const low = num(day.low), high = num(day.high);
      const scale = el("span","fv-temp-scale",col);
      scale.setAttribute("aria-hidden","true");
      if (low !== null && high !== null && high >= low) {
        const bar = el("span","fv-temp-bar",scale);
        if (max > min) {
          bar.style.left = ((low-min)/(max-min)*100)+"%";
          bar.style.right = ((max-high)/(max-min)*100)+"%";
        }
      }
      const chance = num(day.rain);
      const rainCell = el("span", "fv-day-rain", col, chance !== null && chance >= 10 ? `${Math.round(chance)}%` : "");
      if (chance !== null && chance >= 10) rainCell.prepend(dropIcon(9));
      col.setAttribute("aria-label",[
        text(day.day), Object.hasOwn(conditions,text(day.icon)) && conditions[text(day.icon)],
        low !== null && "Low "+degrees(low)+unit, high !== null && "High "+degrees(high)+unit,
        chance !== null && "Precipitation "+Math.round(chance)+"%",
      ].filter(Boolean).join(", "));
    }
    inst.days.hidden = inst.days.childElementCount === 0;
  },
});

/** Every card, in the order the renderer is told about them (see src/library.ts). */
export const cardComponents: Component[] = [News, Video, Place, MapCard, Weather];

// ---------- the newest card scrolls into view ----------

/** What counts as a "card" for scrolling and the soft outline: ours, plus the renderer's own boxes. */
const CARD_SELECTOR = ".fv-card, .fv-tile, .oui3-card, .oui3-metric, .oui3-table-wrap";
const ARRIVAL_MS = 220;

/**
 * Watch `stage` and, whenever new cards appear, scroll the newest one into view and give it a short
 * entrance transition (the `fv-new` class, see style.css). Pages with a 3D figure are left alone: they
 * do not scroll. Returns a function that stops watching.
 */
export function watchNewestCard(stage: HTMLElement): () => void {
  const observer = new MutationObserver((records) => {
    if (stage.querySelector(".oui3-figure")) return;
    // Collect every card in the nodes that were just added, then take the last one on the page.
    const added: Element[] = [];
    for (const record of records) {
      record.addedNodes.forEach((node) => {
        if (!(node instanceof Element)) return;
        if (node.matches(CARD_SELECTOR)) added.push(node);
        added.push(...node.querySelectorAll(CARD_SELECTOR));
      });
    }
    const newest = added
      .filter((e) => e.isConnected)
      .sort((a, b) => (a.compareDocumentPosition(b) & Node.DOCUMENT_POSITION_FOLLOWING ? -1 : 1))
      .at(-1);
    if (!newest) return;

    const calm = typeof window.matchMedia === "function" && window.matchMedia("(prefers-reduced-motion: reduce)").matches;
    newest.scrollIntoView?.({ block: "nearest", behavior: calm ? "auto" : "smooth" });
    newest.classList.add("fv-new");
    setTimeout(() => newest.classList.remove("fv-new"), ARRIVAL_MS);
  });
  observer.observe(stage, { childList: true, subtree: true });
  return () => observer.disconnect();
}
