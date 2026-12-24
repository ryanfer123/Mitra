// icons.ts: the small pictures on the cards (weather, walking person, car, play mark, map pin).
// Fits in: src/cards.ts calls these to put an icon in a card. Every icon is drawn here, in code,
// as an inline SVG built with createElementNS (no image files, no emoji, nothing to download).
// Style: round line ends and joins and slightly wobbly curves, so they look friendly and hand-drawn.
// Colours come from CSS classes in style.css (fv-i-sun, fv-i-cloud, ...), so they follow light/dark mode.

const NS = "http://www.w3.org/2000/svg";

/** One drawn piece of an icon: a tag name and its attributes, e.g. ["circle", {cx: 16, cy: 16, r: 5}]. */
type Part = [tag: "path" | "circle" | "line", attrs: Record<string, string | number>];

/** Build an <svg> element from a list of parts. `size` is the width and height in CSS pixels. */
function icon(box: number, size: number, cls: string, parts: Part[]): SVGSVGElement {
  const svg = document.createElementNS(NS, "svg");
  svg.setAttribute("viewBox", `0 0 ${box} ${box}`);
  svg.setAttribute("width", String(size));
  svg.setAttribute("height", String(size));
  svg.setAttribute("class", `fv-icon ${cls}`);
  svg.setAttribute("aria-hidden", "true"); // decorative: the words next to it say the same thing
  svg.setAttribute("focusable", "false");
  for (const [tag, attrs] of parts) {
    const el = document.createElementNS(NS, tag);
    for (const [name, value] of Object.entries(attrs)) el.setAttribute(name, String(value));
    svg.append(el);
  }
  return svg;
}

// ---------- weather (drawn on a 32 x 32 grid) ----------

/** A puffy cloud. It is shifted and shrunk with a transform, so partly-cloudy can tuck it in a corner. */
function cloud(x = 0, y = 0, scale = 1): Part {
  return [
    "path",
    {
      class: "fv-i-cloud",
      transform: `translate(${x} ${y}) scale(${scale})`,
      d: "M9.2 25.2c-3.2 0-5.7-2.3-5.7-5.1 0-2.6 2.2-4.8 5-5C9.3 11.2 12.6 8.4 16.6 8.4c4.1 0 7.4 2.9 7.9 6.7 2.6.3 4.5 2.3 4.5 4.8 0 2.8-2.4 5.3-5.4 5.3z",
    },
  ];
}

/** The sun's eight rays around (cx, cy), from radius r1 to r2. */
function rays(cx: number, cy: number, r1: number, r2: number): Part[] {
  return Array.from({ length: 8 }, (_, i): Part => {
    const a = (i * Math.PI) / 4;
    const at = (r: number) => [(cx + Math.cos(a) * r).toFixed(1), (cy + Math.sin(a) * r).toFixed(1)] as const;
    const [x1, y1] = at(r1);
    const [x2, y2] = at(r2);
    return ["line", { class: "fv-i-sun", x1, y1, x2, y2 }];
  });
}

const sun = (cx: number, cy: number, r: number): Part => ["circle", { class: "fv-i-sun fv-i-fill", cx, cy, r }];

/** Three slanted rain strokes under a cloud; `len` is longer for rain than for drizzle. */
function drops(len: number): Part[] {
  return [11, 16.5, 22].map((x, i): Part => {
    const y = 26.2 + (i === 1 ? 1.6 : 0);
    return ["line", { class: "fv-i-rain", x1: x, y1: y, x2: x - len * 0.4, y2: y + len }];
  });
}

const WEATHER: Record<string, Part[]> = {
  clear: [sun(16, 16, 5.6), ...rays(16, 16, 9.4, 12.6)],
  night: [
    ["path", { class: "fv-i-moon", d: "M24.6 21.4A10.2 10.2 0 0 1 11.6 6.7a.4.4 0 0 0-.5-.5 10.4 10.4 0 1 0 14 14.8.4.4 0 0 0-.5.4z" }],
    ["path", { class: "fv-i-moon", d: "M23 5.8v4.2M20.9 7.9h4.2" }],
  ],
  partly: [sun(11.5, 11.5, 4.4), ...rays(11.5, 11.5, 7.4, 9.9), cloud(5.2, 3.2, 0.82)],
  cloud: [cloud(0, 0, 1)],
  fog: [
    cloud(2.4, -2.6, 0.84),
    ["path", { class: "fv-i-fog", d: "M5.5 23.5h12M21 23.5h5.5M8.5 27.6h15" }],
  ],
  drizzle: [cloud(1.6, -3.4, 0.9), ...drops(3.2)],
  rain: [cloud(1.6, -3.4, 0.9), ...drops(5.6)],
  snow: [
    cloud(1.6, -3.4, 0.9),
    ...[10.5, 16, 21.5].map((x, i): Part => ["circle", { class: "fv-i-snow fv-i-fill", cx: x, cy: 25.2 + (i === 1 ? 2.8 : 0), r: 1.35 }]),
  ],
  storm: [
    cloud(1.6, -3.8, 0.9),
    ["path", { class: "fv-i-bolt", d: "M17.6 20.6l-4.2 5.6h3.8l-2 5 6.2-7.2h-4l1.8-3.4z" }],
  ],
};

/** A weather picture by name: clear, night, partly, cloud, fog, drizzle, rain, snow or storm. Unknown names show a cloud. */
export function weatherIcon(name: string, size = 32): SVGSVGElement {
  const key = name in WEATHER ? name : "cloud";
  return icon(32, size, `fv-i-weather fv-w-${key}`, WEATHER[key]!);
}

/** A small rain drop, used beside a "40%" chance of rain. */
export function dropIcon(size = 12): SVGSVGElement {
  return icon(16, size, "fv-i-small", [["path", { class: "fv-i-rain fv-i-fill", d: "M8 2.2c2.6 3.1 4.2 5.1 4.2 7.2a4.2 4.2 0 0 1-8.4 0c0-2.1 1.6-4.1 4.2-7.2z" }]]);
}

// ---------- places and videos (drawn on a 16 x 16 grid) ----------

/** A person walking. */
export function walkIcon(size = 16): SVGSVGElement {
  return icon(16, size, "fv-i-small fv-i-line", [
    ["circle", { cx: 9.4, cy: 2.8, r: 1.35 }],
    ["path", { d: "M8.9 5.4 7.6 9.6M8.7 6.3l2.6 1.7M8.6 6.4 6 7.8M7.6 9.6l2.5 2.5.2 3M7.6 9.6 5.6 14.2" }],
  ]);
}

/** A car seen from the side. */
export function carIcon(size = 17): SVGSVGElement {
  return icon(16, size, "fv-i-small fv-i-line", [
    ["path", { d: "M2.2 11.4v-2.3l1.4-3.2a1 1 0 0 1 .9-.6h6.9a1 1 0 0 1 .9.6l1.4 3.2v2.3a.6.6 0 0 1-.6.6H2.8a.6.6 0 0 1-.6-.6z" }],
    ["path", { d: "M3.4 8.9h9.2" }],
    ["circle", { cx: 5, cy: 12.2, r: 1.25, class: "fv-i-wheel" }],
    ["circle", { cx: 11, cy: 12.2, r: 1.25, class: "fv-i-wheel" }],
  ]);
}

/** The play mark of a video thumbnail: a rounded triangle. The circle behind it is drawn by CSS. */
export function playIcon(size = 14): SVGSVGElement {
  return icon(16, size, "fv-i-play", [["path", { d: "M5.6 3.6v8.8c0 .5.5.8.9.5l6.9-4.4a.6.6 0 0 0 0-1L6.5 3.1a.6.6 0 0 0-.9.5z" }]]);
}

/** A map pin, shown on the grey map until its picture arrives and beside "Open in Google Maps". */
export function pinIcon(size = 14): SVGSVGElement {
  return icon(16, size, "fv-i-small fv-i-line", [
    ["path", { d: "M8 14.4c-2.6-2.8-4.6-5-4.6-7.4a4.6 4.6 0 0 1 9.2 0c0 2.4-2 4.6-4.6 7.4z" }],
    ["circle", { cx: 8, cy: 6.9, r: 1.6 }],
  ]);
}

// ---------- times of day (drawn on a 24 x 24 grid) ----------

/** A sunrise for the morning, a full sun for midday, a moon for the evening, and a star for anything else. */
export function timeIcon(when: string, size: number, cls = ""): SVGSVGElement {
  const w = when.toLowerCase();
  const line = (x1: number, y1: number, x2: number, y2: number): Part => ["line", { x1, y1, x2, y2 }];
  const parts: Part[] = /morning|early|dawn|sunrise|breakfast|am\b/.test(w)
    ? [["path", { d: "M6.5 16a5.5 5.5 0 0 1 11 0" }], line(2.5, 16, 21.5, 16), line(6, 20, 18, 20), line(12, 4, 12, 7), line(4.5, 8.5, 6.3, 10.2), line(19.5, 8.5, 17.7, 10.2)]
    : /noon|midday|lunch|day/.test(w)
      ? [["circle", { cx: 12, cy: 12, r: 4.2 }], ...[0, 1, 2, 3, 4, 5, 6, 7].map((i) => {
          const [x, y] = [Math.cos((i * Math.PI) / 4), Math.sin((i * Math.PI) / 4)];
          return line(12 + x * 7, 12 + y * 7, 12 + x * 9.5, 12 + y * 9.5);
        })]
      : /evening|night|sunset|dusk|dinner|late|pm\b/.test(w)
        ? [["path", { d: "M19.5 14.2A8 8 0 1 1 9.8 4.5a6.4 6.4 0 0 0 9.7 9.7z" }]]
        : [["path", { d: "M12 3.5l2.5 5.4 5.9.7-4.4 4 1.2 5.8L12 16.5l-5.2 2.9 1.2-5.8-4.4-4 5.9-.7z" }]];
  return icon(24, size, `fv-i-line ${cls}`.trim(), parts);
}
