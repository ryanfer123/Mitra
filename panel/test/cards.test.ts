// @vitest-environment jsdom
// cards.test.ts: checks the cards (src/cards.ts) by drawing them with the REAL renderer from vendor/.
// What it proves: each card shows its words as plain text, a `null` in an optional place never makes
// the renderer drop the card, photos arrive before or after their card and survive changes, a click
// (or Enter) posts the card's number, and the newest card scrolls into view.
// The 3D part of the renderer needs WebGL, which a test has not got, so three's WebGLRenderer is
// swapped for a stand-in that does nothing. Cards are plain HTML, so they still draw for real.
import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";

vi.mock("three", async (importOriginal) => {
  const real = await importOriginal<typeof import("three")>();
  // Any method you call on it does nothing; any property you read is a harmless function.
  class FakeWebGLRenderer {
    domElement = document.createElement("canvas");
    constructor() {
      return new Proxy(this, {
        get: (target, key) => (key in target ? (target as Record<PropertyKey, unknown>)[key] : () => {}),
        set: (target, key, value) => {
          (target as Record<PropertyKey, unknown>)[key] = value;
          return true;
        },
      });
    }
  }
  return { ...real, WebGLRenderer: FakeWebGLRenderer };
});

import { createRenderer, type Renderer } from "../vendor/threejs-lang.mjs";
import { forgetOldPhotos, resetPhotos, setPhoto, startAnswer, watchNewestCard } from "../src/cards.ts";
import { library } from "../src/library.ts";

/** A one-pixel PNG, which is all a photo needs to be here. */
const PNG = "data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR4nGP4z8DwHwAFAAH/q842iQAAAABJRU5ErkJggg==";

let stage: HTMLElement;
let renderer: Renderer;
let errors: unknown[][];
const posted: unknown[] = [];

beforeEach(() => {
  resetPhotos();
  posted.length = 0;
  errors = [];
  document.body.innerHTML = '<div id="stage"></div>';
  stage = document.getElementById("stage")!;
  renderer = createRenderer(stage, { library, fontUrl: null, onError: (e) => errors.push(e) });
  (window as unknown as { webkit: unknown }).webkit = { messageHandlers: { mitra: { postMessage: (m: unknown) => posted.push(m) } } };
});

afterEach(() => {
  renderer.dispose();
  delete (window as unknown as { webkit?: unknown }).webkit;
});

/** Draw a finished program and return the cards on the page. */
function draw(program: string, streaming = false): HTMLElement[] {
  renderer.update(program, streaming);
  return [...stage.querySelectorAll<HTMLElement>(".fv-card")];
}

const NEWS = (n: number, extra = "") => `n = News(${n}, "Title ${n}", "The Source", "2 hours ago", "Some text.")${extra}`;

describe("News", () => {
  it("shows title, text, source and age as plain text", () => {
    const [card] = draw(`root = Stack([n])\n${NEWS(1)}`);
    expect(card!.querySelector(".fv-title")!.textContent).toBe("Title 1");
    expect(card!.querySelector(".fv-text")!.textContent).toBe("Some text.");
    expect(card!.querySelector(".fv-meta")!.textContent).toBe("The Source 2 hours ago");
  });

  it("shows HTML in a headline as text and never makes elements from it", () => {
    const evil = '<img src=x onerror=alert(1)><script>alert(2)</script>';
    const [card] = draw(`root = Stack([n])\nn = News(1, ${JSON.stringify(evil)}, ${JSON.stringify(evil)}, ${JSON.stringify(evil)}, ${JSON.stringify(evil)})`);
    expect(card!.querySelector(".fv-title")!.textContent).toBe(evil);
    expect(card!.querySelector(".fv-text")!.textContent).toBe(evil);
    expect(card!.querySelector(".fv-meta")!.textContent).toContain(evil);
    expect(stage.querySelector("script")).toBeNull();
    // The only <img> is our own photo slot, and it has no source.
    expect([...stage.querySelectorAll("img")].every((i) => !i.getAttribute("src"))).toBe(true);
  });

  it("keeps the card when optional values are null", () => {
    const cards = draw('root = Stack([a, b])\na = News(1, "A", "Src", null, null)\nb = News(2, "B", "Src")');
    expect(cards).toHaveLength(2);
    expect(cards[0]!.querySelector(".fv-meta")!.textContent).toBe("Src");
    expect(cards[0]!.querySelector(".fv-text")!.textContent).toBe("");
    expect(errors.flat()).toEqual([]);
  });

  it("is a link for the keyboard and for screen readers", () => {
    const [card] = draw(`root = Stack([n])\n${NEWS(1)}`);
    expect(card!.getAttribute("role")).toBe("link");
    expect(card!.tabIndex).toBe(0);
  });
});

describe("Video, Place and Map", () => {
  it("draws a video with its length on the thumbnail", () => {
    const [card] = draw('root = Stack([v])\nv = Video(2, "How a CPU works", "Some Channel", "4:05")');
    expect(card!.querySelector(".fv-title")!.textContent).toBe("How a CPU works");
    expect(card!.querySelector(".fv-length")!.textContent).toBe("4:05");
    expect(card!.querySelector(".fv-play")).not.toBeNull();
  });

  it("keeps a video without a length", () => {
    const [card] = draw('root = Stack([v])\nv = Video(2, "T", "S", null)');
    expect(card).toBeDefined();
    expect(card!.querySelector(".fv-length")!.hasAttribute("hidden")).toBe(true);
  });

  it("draws a place with walking and driving minutes", () => {
    const [card] = draw('root = Stack([p])\np = Place(3, "Blue Tokai", "12 Main Road", "350 m", 5, 2)');
    expect(card!.querySelector(".fv-title")!.textContent).toBe("Blue Tokai");
    expect(card!.querySelector(".fv-address")!.textContent).toBe("12 Main Road");
    const trips = [...card!.querySelectorAll(".fv-trip")].map((t) => t.textContent);
    expect(trips).toEqual(["350 m", "5 min", "2 min"]);
    expect(card!.querySelectorAll(".fv-trip svg")).toHaveLength(2); // walking and car
    expect(card!.textContent).toContain("Open in Google Maps");
    expect(card!.querySelector(".fv-pin")!.hasAttribute("hidden")).toBe(true); // not on a map
  });

  it("shows the number of its pin on the map", () => {
    const [card] = draw('root = Stack([p])\np = Place(17, "Blue Tokai", "12 Main Road", null, null, null, 2)');
    expect(card!.querySelector(".fv-pin")!.textContent).toBe("2");
    expect(card!.querySelector(".fv-title")!.textContent).toBe("Blue Tokai");
  });

  it("scales travel estimates against one another only when both are available", () => {
    const [a, b] = draw('root = Stack([a, b])\na = Place(1, "Gate", "Pier", "1 km", 12, 3)\nb = Place(2, "Park", "Road", null, 12, null)');
    const bars = a!.querySelectorAll<HTMLElement>(".fv-trip-meter");
    expect([...bars].map(bar => bar.style.getPropertyValue("--fraction"))).toEqual(["1", "0.25"]);
    expect(b!.querySelector(".fv-trip-meter")).toBeNull();
  });

  it("keeps the map locator in sync with keyboard pan and recentre", () => {
    const [map] = draw('root = Stack([m])\nm = Map(1, "Waterfront")');
    setPhoto(1, PNG);
    const zoom = map!.querySelector<HTMLButtonElement>(".fv-route-zoom")!;
    const locator = map!.querySelector<HTMLElement>(".fv-route-viewport")!;
    zoom.click();
    expect(zoom.getAttribute("aria-pressed")).toBe("true");
    zoom.dispatchEvent(new KeyboardEvent("keydown", { key: "ArrowRight", bubbles: true }));
    expect(locator.style.transform).toBe("translate(70%, 50%)");
    zoom.dispatchEvent(new KeyboardEvent("keydown", { key: "Home", bubbles: true }));
    expect(locator.style.transform).toBe("translate(50%, 50%)");
    expect(posted).toEqual([]);
  });

  it("keeps a place when distance and minutes are null", () => {
    const cards = draw('root = Stack([p, q])\np = Place(3, "A", "Addr", null, null, null)\nq = Place(4, "B", "Addr")');
    expect(cards).toHaveLength(2);
    expect(cards[0]!.querySelectorAll(".fv-trip")).toHaveLength(0);
    expect(errors.flat()).toEqual([]);
  });

  it("keeps the route name accessible before and after the map arrives", () => {
    const cards = draw('root = Stack([a, b])\na = Map(5, "Near you")\nb = Map(6, null)');
    expect(cards).toHaveLength(2);
    expect(cards[0]!.querySelector(".fv-map-title")!.textContent).toBe("Near you");
    expect(cards[1]!.querySelector(".fv-map-title")!.hasAttribute("hidden")).toBe(true);
    expect(cards[0]!.classList.contains("has-photo")).toBe(false);
    expect(cards[0]!.getAttribute("aria-label")).toBe("Map of Near you");
    setPhoto(5, PNG);
    expect(cards[0]!.getAttribute("aria-label")).toBe("Map of Near you");
    expect(cards[0]!.classList.contains("has-photo")).toBe(true);
    expect(cards[0]!.querySelector("img")!.getAttribute("src")).toBe(PNG);
    expect(cards[1]!.classList.contains("has-photo")).toBe(false);
  });
});

describe("Weather", () => {
  const days = (n: number) =>
    "[" +
    Array.from({ length: n }, (_, i) => `{day: "${i === 0 ? "Today" : "D" + i}", icon: "rain", high: ${10 + i}, low: ${3 + i}, rain: ${i === 1 ? 5 : 40}}`).join(", ") +
    "]";
  const W = (extra: string) => `root = Stack([w])\nw = Weather(7, "Pune", 7, 5, "Light rain", "rain", 12, 4, 60, "C", ${extra})`;

  it("shows place, big temperature, words, feels-like, credit and the days", () => {
    const [card] = draw(W(days(3)));
    expect(card!.querySelector(".fv-w-place")!.textContent).toBe("Pune");
    expect(card!.querySelector(".fv-w-now")!.textContent).toBe("7°C");
    expect(card!.querySelector(".fv-w-words")!.textContent).toBe("Light rain");
    expect(card!.querySelector(".fv-w-feels")!.textContent).toBe("Feels like 5°");
    expect(card!.querySelector(".fv-credit")!.textContent).toBe("Weather data by Open-Meteo.com");
    const rows = [...card!.querySelectorAll(".fv-day")];
    expect(rows).toHaveLength(3);
    expect(rows[0]!.querySelector(".fv-day-name")!.textContent).toBe("Today");
    expect(rows[0]!.querySelector(".fv-day-high")!.textContent).toBe("10°");
    expect(rows[0]!.querySelector(".fv-day-low")!.textContent).toBe("3°");
    expect(rows[0]!.querySelector("svg")).not.toBeNull();
  });

  it("previews one day in place, restores current weather and keeps the source separate", () => {
    const [card] = draw(W(days(3)));
    const day = card!.querySelectorAll<HTMLButtonElement>(".fv-day")[2]!;
    expect(day.getAttribute("aria-label")).toContain("High 12°C");
    day.click();
    expect(day.getAttribute("aria-pressed")).toBe("true");
    expect(card!.querySelector(".fv-w-now")!.textContent).toBe("12°C");
    expect(card!.querySelector(".fv-w-place")!.textContent).toBe("Pune D2");
    expect(card!.querySelector(".fv-w-feels")!.hasAttribute("hidden")).toBe(true);
    expect(card!.querySelectorAll(".fv-sky svg")).toHaveLength(1);
    day.click();
    expect(card!.querySelector(".fv-w-now")!.textContent).toBe("7°C");
    expect(posted).toEqual([]);
    card!.querySelector<HTMLElement>(".fv-w-head")!.click();
    expect(posted).toEqual([{open:7}]);
  });

  it("shows the rain chance only when it is 10 or more", () => {
    const [card] = draw(W(days(3)));
    const rain = [...card!.querySelectorAll(".fv-day")].map((d) => d.querySelector(".fv-day-rain")!.textContent);
    expect(rain).toEqual(["40%", "", "40%"]);
  });

  it("shows at most seven days", () => {
    const [card] = draw(W(days(9)));
    expect(card!.querySelectorAll(".fv-day")).toHaveLength(7);
  });

  it("uses the unit it is given and rounds the numbers", () => {
    const [card] = draw('root = Stack([w])\nw = Weather(7, "Austin", 71.6, 70.2, "Clear", "clear", 80.4, 60, 0, "F", [])');
    expect(card!.querySelector(".fv-w-now")!.textContent).toBe("72°F");
    expect(card!.querySelector(".fv-w-feels")!.textContent).toBe("Feels like 70°");
    expect(card!.querySelectorAll(".fv-day")).toHaveLength(0);
  });

  it("keeps the card when later values are null or the icon is unknown", () => {
    const cards = draw('root = Stack([w, x])\nw = Weather(7, "Pune", 7, null, null, null, null, null, null, null, null)\nx = Weather(8, "Goa", 30, 33, "Odd", "tornado", 31, 25, 10, "C", [])');
    expect(cards).toHaveLength(2);
    expect(cards[0]!.querySelector(".fv-w-feels")!.hasAttribute("hidden")).toBe(true);
    expect(cards[1]!.querySelector("svg.fv-w-cloud")).not.toBeNull(); // unknown icon: a cloud
    expect(errors.flat()).toEqual([]);
  });

  it("posts its number when clicked", () => {
    const [card] = draw(W("[]"));
    card!.click();
    expect(posted).toEqual([{ open: 7 }]);
  });
});

describe("clicks", () => {
  it("posts the card's own number on click and on Enter or Space", () => {
    const cards = draw(`root = Stack([a, b])\n${NEWS(1).replace("n =", "a =")}\n${NEWS(4).replace("n =", "b =")}`);
    cards[1]!.click();
    cards[0]!.dispatchEvent(new KeyboardEvent("keydown", { key: "Enter", bubbles: true }));
    cards[0]!.dispatchEvent(new KeyboardEvent("keydown", { key: " ", bubbles: true }));
    cards[0]!.dispatchEvent(new KeyboardEvent("keydown", { key: "a", bubbles: true }));
    expect(posted).toEqual([{ open: 4 }, { open: 1 }, { open: 1 }]);
  });

  it("works while the answer is still arriving", () => {
    const [card] = draw(`root = Stack([n])\n${NEWS(2)}`, true);
    expect(stage.querySelector(".openui-three-root")!.classList.contains("oui3-streaming")).toBe(true);
    // The renderer makes `.oui3-interactive` parts click-through while streaming. Cards must not use it.
    expect(card!.closest(".oui3-interactive")).toBeNull();
    expect(card!.classList.contains("oui3-interactive")).toBe(false);
    card!.click();
    expect(posted).toEqual([{ open: 2 }]);
  });

  it("does nothing when the Mac app is not listening", () => {
    delete (window as unknown as { webkit?: unknown }).webkit;
    const [card] = draw(`root = Stack([n])\n${NEWS(2)}`);
    expect(() => card!.click()).not.toThrow();
  });
});

describe("photos", () => {
  const photoOf = (card: HTMLElement) => card.querySelector("img")!.getAttribute("src");

  it("fills a card that already exists", () => {
    const [card] = draw(`root = Stack([n])\n${NEWS(1)}`);
    expect(card!.classList.contains("has-photo")).toBe(false);
    setPhoto(1, PNG);
    expect(photoOf(card!)).toBe(PNG);
    expect(card!.classList.contains("has-photo")).toBe(true);
  });

  it("is remembered when it arrives before its card", () => {
    setPhoto(1, PNG);
    const [card] = draw(`root = Stack([n])\n${NEWS(1)}`);
    expect(photoOf(card!)).toBe(PNG);
  });

  it("only goes to the card with that number", () => {
    const cards = draw(`root = Stack([a, b])\n${NEWS(1).replace("n =", "a =")}\n${NEWS(2).replace("n =", "b =")}`);
    setPhoto(2, PNG);
    expect(cards[0]!.classList.contains("has-photo")).toBe(false);
    expect(cards[1]!.classList.contains("has-photo")).toBe(true);
  });

  it("stays when the card is changed", () => {
    setPhoto(1, PNG);
    draw(`root = Stack([n])\n${NEWS(1)}`);
    const [after] = draw(`root = Stack([n])\nn = News(1, "A new headline", "Src", null, "New text")`);
    expect(after!.querySelector(".fv-title")!.textContent).toBe("A new headline");
    expect(photoOf(after!)).toBe(PNG);
  });

  it("is replaced by a newer photo", () => {
    const other = "data:image/png;base64,AAAA";
    const [card] = draw(`root = Stack([n])\n${NEWS(1)}`);
    setPhoto(1, PNG);
    setPhoto(1, other);
    expect(photoOf(card!)).toBe(other);
  });

  it("accepts only jpeg, png and webp data URLs", () => {
    expect(setPhoto(1, "data:image/jpeg;base64,/9j/4AAQ")).toBe(true);
    expect(setPhoto(1, "data:image/webp;base64,UklGRg==")).toBe(true);
    expect(setPhoto(1, PNG)).toBe(true);
    for (const bad of [
      "data:image/svg+xml;base64,PHN2Zz4=",
      "data:image/gif;base64,R0lGOD",
      "data:text/html;base64,PHNjcmlwdD4=",
      "https://example.com/a.png",
      "javascript:alert(1)",
      "data:image/png,not-base64",
      'data:image/png;base64,AAAA" onerror="alert(1)',
      "",
    ]) {
      expect(setPhoto(1, bad)).toBe(false);
    }
    expect(setPhoto(Number.NaN, PNG)).toBe(false);
    expect(setPhoto(1.5, PNG)).toBe(false);
    expect(setPhoto(1, 7 as unknown as string)).toBe(false);
  });

  it("is forgotten when a new drawing replaces the old one, but a photo from the new answer stays", () => {
    startAnswer();
    setPhoto(1, PNG); // for the old drawing
    startAnswer(); // a new answer begins
    setPhoto(2, PNG); // arrives before the old drawing is cleared
    forgetOldPhotos(); // the pacer is about to replace the drawing
    const cards = draw(`root = Stack([a, b])\n${NEWS(1).replace("n =", "a =")}\n${NEWS(2).replace("n =", "b =")}`);
    expect(cards[0]!.classList.contains("has-photo")).toBe(false);
    expect(cards[1]!.classList.contains("has-photo")).toBe(true);
  });

  it("is kept when the answer only changes the drawing", () => {
    startAnswer();
    setPhoto(1, PNG);
    startAnswer(); // no forgetOldPhotos(): the pacer did not replace anything
    const [card] = draw(`root = Stack([n])\n${NEWS(1)}`);
    expect(card!.classList.contains("has-photo")).toBe(true);
  });
});

describe("Stack, Table and Metric", () => {
  it("puts number boxes side by side in a row stack", () => {
    draw('root = Stack([r])\nr = Stack([a, b, c], "row")\na = Metric("A", 1)\nb = Metric("B", 2)\nc = Metric("C", 3)');
    const row = stage.querySelector(".oui3-stack--row")!;
    expect([...row.children].map((c) => c.className)).toEqual(["oui3-metric", "oui3-metric", "oui3-metric"]);
  });
});

describe("newest card", () => {
  let scrolled: { el: Element; options: ScrollIntoViewOptions }[];
  beforeEach(() => {
    scrolled = [];
    Element.prototype.scrollIntoView = function (this: Element, options?: boolean | ScrollIntoViewOptions) {
      scrolled.push({ el: this, options: options as ScrollIntoViewOptions });
    };
    watchNewestCard(stage);
  });
  afterEach(() => {
    vi.useRealTimers();
    delete (Element.prototype as { scrollIntoView?: unknown }).scrollIntoView;
  });
  const settle = () => new Promise((r) => setTimeout(r, 0)); // lets the observer run

  it("scrolls the newest card into view and outlines it briefly", async () => {
    draw(`root = Stack([a, b])\n${NEWS(1).replace("n =", "a =")}`);
    await settle();
    const first = stage.querySelector<HTMLElement>(".fv-card")!;
    expect(scrolled.at(-1)!.el).toBe(first);
    expect(first.classList.contains("fv-new")).toBe(true);

    draw(`root = Stack([a, b])\n${NEWS(1).replace("n =", "a =")}\n${NEWS(2).replace("n =", "b =")}`);
    await settle();
    const cards = [...stage.querySelectorAll<HTMLElement>(".fv-card")];
    expect(scrolled.at(-1)!.el).toBe(cards[1]);
    expect(scrolled.at(-1)!.options.block).toBe("nearest");
  });

  it("removes the outline after a moment", async () => {
    draw(`root = Stack([a])\n${NEWS(1).replace("n =", "a =")}`);
    await settle();
    const card = stage.querySelector<HTMLElement>(".fv-card")!;
    expect(card.classList.contains("fv-new")).toBe(true);
    await new Promise((r) => setTimeout(r, 1700));
    expect(card.classList.contains("fv-new")).toBe(false);
  });

  it("does not smooth-scroll for people who asked for less motion", async () => {
    window.matchMedia = ((q: string) => ({ matches: q.includes("reduce") })) as typeof window.matchMedia;
    draw(`root = Stack([a])\n${NEWS(1).replace("n =", "a =")}`);
    await settle();
    expect(scrolled.at(-1)!.options.behavior).toBe("auto");
    delete (window as { matchMedia?: unknown }).matchMedia;
  });

  it("leaves pages with a 3D figure alone", async () => {
    // A real Figure needs more of WebGL than our stand-in has, so put its box on the page by hand.
    const figure = document.createElement("figure");
    figure.className = "oui3-figure";
    stage.append(figure);
    draw('root = Stack([n])\nn = News(1, "T", "S")');
    await settle();
    expect(scrolled).toEqual([]);
    expect(stage.querySelector(".fv-new")).toBeNull();
  });
});

describe("style.css", () => {
  it("restyles the renderer's own parts only outside lone 3D figure pages", async () => {
    // Vitest hands back an empty string for CSS imports, so read the file itself (the name is not a
    // literal on purpose: the page's TypeScript settings do not include Node's types).
    const fs = (await import(/* @vite-ignore */ ["node", "fs"].join(":"))) as { readFileSync(path: string, encoding: string): string };
    const css = fs.readFileSync("style.css", "utf8") // the tests run from the panel folder;
    // Only the card/widget section is new; lone figure pages keep their full-viewport layout.
    const added = css.slice(css.indexOf("*/", css.indexOf("Cards and plain pages")) + 2); // after that comment
    const selectors = [...added.matchAll(/([^{}]+)\{/g)].map((m) => m[1]!.replace(/\/\*[\s\S]*?\*\//g, "").trim());
    const renderer = selectors.flatMap((s) => s.split(",").map((part: string) => part.trim())).filter((s) => /\.oui3-/.test(s));
    expect(renderer.length).toBeGreaterThan(10);
    for (const selector of renderer) {
      expect(selector, selector).toContain(":not(:has(> .oui3-stack > .oui3-figure:only-child))");
    }
  });
});

describe("the cards the AI fills in itself: Day and Fact", () => {
  it("tracks and undoes visits without opening Maps or carrying them to a new itinerary", () => {
    const plan = 'root = Stack([d])\nd = Day(1, "East", null, [{place: 4, title: "Gate", pin: 1}, {title: "Dinner"}])';
    draw(plan);
    const next = stage.querySelector<HTMLButtonElement>(".fv-day-next")!;
    const undo = stage.querySelector<HTMLButtonElement>(".fv-day-undo")!;
    next.click();
    expect(next.title).toBe("Mark Dinner visited");
    expect(stage.querySelector(".fv-stop.is-visited .fv-stop-pin")!.textContent).toBe("1");
    next.click();
    expect(next.hidden).toBe(true);
    undo.click();
    expect(stage.querySelector(".fv-day-count")!.textContent).toBe("1 of 2 visited");
    draw(plan.replace("Gate", "Beach"));
    expect(stage.querySelector(".fv-day-count")!.textContent).toBe("0 of 2 visited");
    expect(posted).toEqual([]);
  });

  it("shows a day with a photo, a pin and a tip for every stop", () => {
    draw('root = Stack([d])\nd = Day(2, "East", "Old lanes", [{place: 4, title: "Gate", pin: 1, when: "Morning", tip: "Go early"}, {title: "Dinner", when: "Evening"}, {place: null}])');
    expect(errors.flat()).toEqual([]);
    expect(stage.querySelector(".fv-day-badge")!.textContent).toBe("2");
    expect(stage.querySelector(".fv-day-title")!.textContent).toBe("East");
    const stops = stage.querySelectorAll<HTMLElement>(".fv-stop");
    expect(stops).toHaveLength(3);
    expect([...stops].map((s) => s.querySelector(".fv-stop-name")!.textContent)).toEqual(["Gate", "Dinner", ""]);
    expect(stops[0]!.querySelector(".fv-stop-pin")!.textContent).toBe("1");
    setPhoto(4, PNG);
    expect([...stops].map((s) => s.classList.contains("has-photo"))).toEqual([true, false, false]);
    stops[0]!.click();
    stops[1]!.click(); // Dinner isn't a place we found, so it leads nowhere.
    expect(posted).toEqual([{ open: 4 }]);
  });

  it("treats words from the AI as text, never as HTML", () => {
    draw('root = Stack([f, d])\nf = Fact("<b>x</b>", "<img src=x>")\nd = Day(1, "<i>a</i>", null, [{title: "<script>1</script>", when: "<u>"}])');
    expect(stage.querySelectorAll(".fv-fact b, .fv-fact img, .fv-trip-day i, .fv-trip-day script, .fv-trip-day u")).toHaveLength(0);
    expect(stage.querySelector(".fv-fact-value")!.textContent).toBe("<img src=x>");
  });

  it("shows a fact as text or as a number, with smaller letters when it is long", () => {
    draw('root = Stack([a, b])\na = Fact("Input", "$2.50", "per million tokens")\nb = Fact("Population", 1234567890)');
    expect(errors.flat()).toEqual([]);
    const values = [...stage.querySelectorAll(".fv-fact-value")];
    expect(values.map((v) => [v.textContent, v.classList.contains("fv-long")])).toEqual([["$2.50", false], ["1234567890", true]]);
  });
});

describe("Study views",()=>{
  it("checks recall, allows a retry and keeps English and Hindi distinct",()=>{
    draw('root = Stack([a])\na = RainCycle("hi")');
    expect(errors.flat()).toEqual([]);
    const buttons=stage.querySelectorAll<HTMLButtonElement>(".study-choices button");
    expect(buttons).toHaveLength(4);
    stage.querySelector<HTMLButtonElement>(".study-quiz")!.click();
    buttons[0]!.click();
    expect(stage.textContent).toContain("फिर कोशिश");
    buttons[1]!.click();
    expect(stage.textContent).toContain("सही जवाब");
    expect(buttons[1]!.getAttribute("aria-pressed")).toBe("true");
    draw('root = Stack([a])\na = RainCycle("en")');
    expect(stage.textContent).toContain("Test yourself");
  });
  it("renders the language sample as text and lets users practise recognition",()=>{
    draw('root = Stack([a])\na = LanguageSample("<b>नमस्ते</b>", "Hindi", "Devanagari", "hi-IN")');
    const toggle=stage.querySelector<HTMLButtonElement>(".script-toggle")!;
    const result=stage.querySelector<HTMLElement>(".script-result")!;
    expect(stage.querySelector(".script-sample")?.getAttribute("lang")).toBe("hi-IN");
    expect(stage.querySelector(".script-sample b")).toBeNull();
    expect(result.textContent).toContain("Devanagari script");
    toggle.click();
    expect(result.style.visibility).toBe("hidden");
    toggle.click();
    expect(toggle.getAttribute("aria-expanded")).toBe("true");
  });
  it("keeps translations as selectable text and sets pronunciation language",()=>{
    draw('root = Stack([a])\na = Phrase("<img src=x>", "नमस्ते", "Hindi", "hi-IN")');
    expect(stage.querySelector(".study img")).toBeNull();
    expect(stage.querySelector(".study-title")?.getAttribute("lang")).toBe("hi-IN");
    expect(stage.textContent).toContain("<img src=x>");
  });
  it("lets the water diagram control the quiz directly",()=>{
    draw('root = Stack([a])\na = RainCycle("en")');
    const markers=stage.querySelectorAll<HTMLButtonElement>(".study-marker");
    markers[3]!.click();
    expect(stage.querySelector(".study-note")!.textContent).toContain("Water gathers");
    stage.querySelector<HTMLButtonElement>(".study-quiz")!.click();
    markers[1]!.click();
    expect(stage.querySelector(".study-note")!.textContent).toContain("Correct");
    expect(stage.querySelectorAll('.study-choices button')[1]!.getAttribute("aria-pressed")).toBe("true");
  });
  it("renders local stage symbols and lets each step collapse independently",()=>{
    draw('root = Stack([a])\na = Pathway("Rainbow", [{name:"Refraction",detail:"Enter",icon:"water"}, {name:"Leave",detail:"Exit",icon:"<script>"}])');
    expect(stage.querySelectorAll(".study-rays svg")).toHaveLength(1);
    expect(stage.querySelectorAll(".study-symbol svg")).toHaveLength(1);
    expect(stage.querySelector(".study script")).toBeNull();
    const step=stage.querySelector<HTMLButtonElement>(".study-step")!;
    step.click();
    expect(step.getAttribute("aria-expanded")).toBe("false");
    expect(stage.querySelectorAll(".study-detail[hidden]")).toHaveLength(1);
    step.click();
    expect(stage.querySelectorAll(".study-detail[hidden]")).toHaveLength(0);
  });
  it("recognises optical illustrations from meaning even when stage titles omit technical terms",()=>{
    draw('root = Stack([flow])\nflow = Pathway("Rainbow Formation", [{"name":"Sunlight enters","detail":"Water droplets bend and split light into colors.","icon":"water"}])');
    expect(stage.querySelector(".study-rays svg")).not.toBeNull();
    draw('root = Stack([flow])\nflow = Pathway("Rainbow cake", [{"name":"Mix","detail":"Add the flour."}])');
    expect(stage.querySelector(".study-rays svg")).toBeNull();
  });
  it("renders each process stage in order",()=>{
    draw('root = Stack([a])\na = Pathway("Light", [{name:"In",detail:"Enter"}, {name:"Out",detail:"Leave"}])');
    expect([...stage.querySelectorAll(".study-path strong")].map(el=>el.textContent)).toEqual(["In","Out"]);
  });
});

it("renders the data-only syntax emitted by the process adapter, including plain prose",()=>{
  draw('root = Stack([flow])\nflow = Pathway("Rainbow", [{"name":"Refraction","detail":"Light bends in water.","icon":"water"},{"name":"","detail":"Light exits the drop.","icon":""}])');
  expect(stage.querySelector(".study-step")?.textContent).toContain("Refraction");
  expect(stage.querySelector(".study-sentence")?.textContent).toContain("Light exits the drop.");
});

describe("Guided study",()=>{
  it("reveals the same translation and preserves its language",()=>{
    draw('root = Stack([a])\na = Phrase("Water", "నీరు", "Telugu", "te-IN")');
    const action=stage.querySelector<HTMLButtonElement>(".study-action")!;
    const answer=stage.querySelector<HTMLElement>(".study-title")!;
    action.click();
    expect(answer.style.visibility).toBe("hidden");
    expect(action.getAttribute("aria-expanded")).toBe("false");
    action.click();
    expect(answer.style.visibility).toBe("visible");
    expect(answer.lang).toBe("te-IN");
    expect(answer.textContent).toBe("నీరు");
  });
  it("steps through a pathway and restores the complete list",()=>{
    draw('root = Stack([a])\na = Pathway("Flow", [{name:"Read",detail:"Input"},{name:"Write",detail:"Output"}])');
    const [guide,next]=stage.querySelectorAll<HTMLButtonElement>(".study-action");
    guide!.click();
    expect(stage.querySelector(".study-detail:not([hidden])")?.textContent).toBe("Input");
    next!.click();
    expect(stage.querySelector(".study-detail:not([hidden])")?.textContent).toBe("Output");
    next!.click();
    expect(stage.querySelectorAll(".study-detail:not([hidden])")).toHaveLength(2);
  });
  it("gates each quiz question on a correct answer and restores the selected lesson",()=>{
    draw('root = Stack([a])\na = RainCycle("hi-IN")');
    const choices=stage.querySelectorAll<HTMLButtonElement>(".study-choices button");
    choices[2]!.click();
    stage.querySelector<HTMLButtonElement>(".study-quiz")!.click();
    const advance=stage.querySelector<HTMLButtonElement>(".study-action")!;
    for(const answer of [1,0,3,2]){
      choices[(answer+1)%4]!.click();
      expect(advance.hidden).toBe(true);
      choices[answer]!.click();
      expect(advance.hidden).toBe(false);
      expect(stage.querySelector(".study-note")?.textContent).toContain("सही जवाब");
      advance.click();
    }
    expect(choices[2]!.getAttribute("aria-pressed")).toBe("true");
    expect(stage.querySelector<HTMLElement>(".study-question")?.hidden).toBe(true);
  });
});

it("navigates forecast days without following a link or toggling the selected day on repeated End", () => {
  const [card] = draw('root = Stack([w])\nw = Weather(1, "Pune", 19, 20, "Clear", "clear", 23, 10, 0, "C", [{day:"Today",high:23},{day:"Sat",high:25},{day:"Sun",high:28}])');
  const days = card!.querySelectorAll<HTMLButtonElement>(".fv-day");
  function press(index: number, key: string) {
    days[index]!.dispatchEvent(new KeyboardEvent("keydown", {key, bubbles:true}));
  }
  press(0,"ArrowRight");
  expect(document.activeElement).toBe(days[1]);
  expect(days[1]!.getAttribute("aria-pressed")).toBe("true");
  press(1,"End");
  press(2,"End");
  expect(card!.querySelector(".fv-w-place")!.textContent).toBe("Pune Sun");
  press(2,"Home");
  expect(document.activeElement).toBe(days[0]);
  expect(posted).toEqual([]);
});

describe("editable unit conversions", () => {
  const program = 'root = Stack([converter])\nconverter = Conversion("32", "f", "c")';
  function fields() {
    draw(program);
    const [source, target] = stage.querySelectorAll<HTMLInputElement>(".conversion input");
    const [from, to] = stage.querySelectorAll<HTMLSelectElement>(".conversion select");
    const swap = stage.querySelector<HTMLButtonElement>(".conversion button")!;
    return { source: source!, target: target!, from: from!, to: to!, swap };
  }
  function type(input: HTMLInputElement, value: string) {
    input.value = value;
    input.dispatchEvent(new Event("input"));
  }
  it("mounts accessible controls with only compatible units", () => {
    const { source, target, from, to, swap } = fields();
    expect(source.value).toBe("32");
    expect(target.value).toBe("0");
    expect([...from.options].map(o => o.value)).toEqual(["c", "f", "k"]);
    for (const element of [source, target, from, to, swap]) expect(element.getAttribute("aria-label")).toBeTruthy();
  });
  it.each([["-40", "-40"], ["212", "100"], ["-459.67", "-273.15"], ["98.6","37"], ["−4", "-20"]])(
    "updates the paired result when typing %s", (input, result) => {
      const {source, target} = fields();
      type(source, input);
      expect(target.value).toBe(result);
    });
  it("can edit in reverse, and does not overwrite edits after the speech ends", () => {
    const {source, target} = fields();
    type(target, "22.5");
    expect(source.value).toBe("72.5");
    draw(program);
    expect(target.value).toBe("22.5");
  });
  it("swaps units while keeping the edited amount", () => {
    const {source, target, from, to, swap} = fields();
    swap.click();
    expect([source.value, from.value, target.value, to.value]).toEqual(["32", "c", "89.6", "f"]);
    to.value = "c";
    to.dispatchEvent(new Event("change"));
    expect([from.value, to.value]).toEqual(["f", "c"]);
  });
  it.each(["", "3/4", "1e400", "-500", "0x10"])("clears the result and accepts a correction after %s", input => {
    const {source, target} = fields();
    type(source, input);
    expect(target.value).toBe("");
    expect(source.getAttribute("aria-invalid")).toBe(String(input !== ""));
    type(source, "212");
    expect(target.value).toBe("100");
    expect(source.getAttribute("aria-invalid")).toBe("false");
  });
  it.each(["-", "+", ".", "1e", "2e-"])("waits for a complete number while editing %s", input => {
    const {source, target} = fields();
    source.focus();
    type(source, input);
    expect(source.getAttribute("aria-invalid")).toBe("false");
    expect(target.value).toBe("");
    expect(stage.querySelector(".conversion-status")!.textContent).toBe("");
    source.blur();
    expect(source.getAttribute("aria-invalid")).toBe("true");
    expect(document.getElementById(source.getAttribute("aria-describedby")!)?.textContent).toMatch(/Enter a number/);
  });
  it("validates and selects on Return, then clears a unit-specific error when corrected", () => {
    const {source, target} = fields();
    type(source, "-460");
    source.dispatchEvent(new KeyboardEvent("keydown", {key:"Enter", bubbles:true}));
    expect(source.selectionStart).toBe(0);
    expect(source.selectionEnd).toBe(source.value.length);
    expect(stage.querySelector(".conversion-status")?.textContent).toContain("−459.67 °F");
    type(target, "-274");
    expect(source.hasAttribute("aria-describedby")).toBe(false);
    expect(stage.querySelector(".conversion-status")?.textContent).toContain("−273.15 °C");
    type(target, "10");
    expect(target.hasAttribute("aria-describedby")).toBe(false);
    expect(source.value).toBe("50");
  });
  it("rejects invalid units coming from a model", () => {
    draw(program.replace('"f"', '"constructor"'));
    expect(stage.querySelector(".conversion")?.textContent).toContain("compatible units");
    expect(stage.querySelector(".conversion input")).toBeNull();
  });
});

describe("World clock",()=>{
  it.each([
    ["-48", "−12:00", "12 hours earlier"],
    ["-5", "−1:15", "1 hour 15 minutes earlier"],
    ["-1", "−0:15", "15 minutes earlier"],
    ["0", "0:00", "Now"],
    ["1", "+0:15", "15 minutes later"],
    ["4", "+1:00", "1 hour later"],
    ["47", "+11:45", "11 hours 45 minutes later"],
    ["48", "+12:00", "12 hours later"],
  ])("shows a signed time offset at step %s", (step, short, spoken) => {
    draw('root = Stack([a])\na = WorldClock([{city:"Mumbai",zone:"Asia/Kolkata"}])');
    const slider = stage.querySelector<HTMLInputElement>(".clock-offset")!;
    slider.value = step;
    slider.dispatchEvent(new Event("input"));
    expect(stage.querySelector(".clock-delta")?.textContent).toBe(short);
    expect(slider.getAttribute("aria-valuetext")).toContain(spoken + ", Mumbai");
  });
  it("uses Hindi labels when Hindi is the preferred language", () => {
    const locale = vi.spyOn(navigator, "language", "get").mockReturnValue("hi-IN");
    try {
      draw('root = Stack([a])\na = WorldClock([{city:"Mumbai",zone:"Asia/Kolkata"}])');
      const slider = stage.querySelector<HTMLInputElement>(".clock-offset")!;
      slider.value = "5";
      slider.dispatchEvent(new Event("input"));
      expect(slider.getAttribute("aria-valuetext")).toContain("1 घंटा 15 मिनट बाद");
      expect(stage.querySelector(".clock-now")?.textContent).toBe("अभी");
    } finally { locale.mockRestore(); }
  });
  it("compares dates across midnight, resets to now and stops timers after disposal",()=>{
    vi.useFakeTimers();
    try{
      vi.setSystemTime(new Date("2026-01-01T18:30:00Z"));
      draw('root = Stack([a])\na = WorldClock([{city:"Mumbai",zone:"Asia/Kolkata"}, {city:"London",zone:"Europe/London"}])');
      const slider=stage.querySelector<HTMLInputElement>(".clock-offset")!;
      const reset=stage.querySelector<HTMLButtonElement>(".clock-now")!;
      const times=()=>[...stage.querySelectorAll("time")].map(n=>n.textContent);
      expect(times()).toEqual(["00:00","18:30"]);
      slider.value="-1"; slider.dispatchEvent(new Event("input"));
      expect(times()).toEqual(["23:45","18:15"]);
      expect(reset.disabled).toBe(false);
      vi.advanceTimersByTime(60100);
      expect(times()).toEqual(["23:45","18:15"]);
      reset.click();
      expect(document.activeElement).toBe(slider);
      expect(stage.querySelector(".clock-delta")?.textContent).toBe("0:00");
      expect(stage.querySelector("time")?.dateTime).toBe(new Date().toISOString());
      expect(times()).toEqual(["00:01","18:31"]);
      expect(reset.disabled).toBe(true);
      vi.advanceTimersByTime(60000);
      expect(times()).toEqual(["00:02","18:32"]);
      const before=vi.getTimerCount();
      draw('root = Stack([b])\nb = Phrase("Water", "నీరు", "Telugu", "te-IN")');
      // The renderer can keep an exiting node alive for its transition.
      vi.advanceTimersByTime(60020);
      expect(stage.querySelector(".world-clock")).toBeNull();
      expect(vi.getTimerCount()).toBeLessThan(before);
    } finally {vi.useRealTimers()}
  });
  it("rejects unknown time zones without disrupting other locations",()=>{
    draw('root = Stack([a])\na = WorldClock([{city:"Missing",zone:"No/SuchCity"}, {city:"London",zone:"Europe/London"}])');
    expect(stage.querySelectorAll("time")).toHaveLength(1);
    expect(stage.textContent).not.toContain("Missing");
  });
});
