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
    const y = 22.7 + (i === 1 ? 1.6 : 0);
    return ["line", { class: "fv-i-rain", x1: x, y1: y, x2: x - len * 0.4, y2: y + len }];
  });
}

const WEATHER: Record<string, Part[]> = {
  clear: [sun(16, 16, 6.7), ...rays(16, 16, 10.3, 13.5)],
  night: [
    ["path", { class: "fv-i-moon", d: "M13.1 4.8a12.1 12.1 0 1 0 14.1 15.3A10.4 10.4 0 0 1 13.1 4.8Z" }],
    ["path", { class: "fv-i-moon", d: "M22 3.5v6M19 6.5h6M27 12v2.5M25.75 13.25h2.5" }],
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
    ["path", { class: "fv-i-bolt", d: "M16 17h5l-4.4 6h4.1L12 30l2.8-5.9H11Z" }],
  ],
};

/** A weather picture by name: clear, night, partly, cloud, fog, drizzle, rain, snow or storm. Unknown names show a cloud. */
export function weatherIcon(name: string, size = 32): SVGSVGElement {
  const key = Object.hasOwn(WEATHER, name) ? name : "cloud";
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
    ["circle", { cx: 9.3, cy: 2.3, r: 1.4, fill: "currentColor", stroke: "none" }],
    ["path", { d: "m3.5 8 1.1-2.1L8.4 5l2.2 2.8 2.1.7M8.4 5 7.1 9.3l3.1 2 .8 3.2M6.8 10l-1.6 3-2.1 1.1" }],
  ]);
}

/** City hatchback in profile. The body leaves room for both wheel wells. */
export function carIcon(size = 17): SVGSVGElement {
  return icon(16, size, "fv-i-small fv-i-line", [
    ["path", { d: "M2.2 11.1H1V7.7l1.2-.6 1.5-2.7q.3-.6 1.1-.6h4q.6 0 1.1.6l2.2 2.7 1.7.5Q15 8 15 9.2v1.9h-1.2M5.5 11.1h5M2.2 7.1h9.9M7 4v3" }],
    ["circle", { cx: 4, cy: 11.4, r: 1.55 }],
    ["circle", { cx: 12, cy: 11.4, r: 1.55 }],
  ]);
}

/** The play mark of a video thumbnail: a rounded triangle. The circle behind it is drawn by CSS. */
export function playIcon(size = 14): SVGSVGElement {
  return icon(16, size, "fv-i-play", [["path", { d: "M5.6 3.6v8.8c0 .5.5.8.9.5l6.9-4.4a.6.6 0 0 0 0-1L6.5 3.1a.6.6 0 0 0-.9.5z" }]]);
}

/** A map pin, shown on the grey map until its picture arrives and beside "Open in Google Maps". */
export function pinIcon(size = 14): SVGSVGElement {
  return icon(16, size, "fv-i-small fv-i-line", [
    ["path", { d: "M8 14.5S2.7 10.7 2.7 6.7a5.3 5.3 0 1 1 10.6 0C13.3 10.7 8 14.5 8 14.5Z" }],
    ["circle", { cx: 8, cy: 6.6, r: 1.8 }],
  ]);
}

// ---------- times of day (drawn on a 24 x 24 grid) ----------

/** Use distinct silhouettes for a sunrise, midday, sunset and a starry night.
 * Keep the small badges simpler than the larger itinerary illustrations. */
export function timeIcon(when: string, size: number, cls = ""): SVGSVGElement {
  const w = when.toLowerCase();
  const parts: Part[] = [];
  const draw = (d: string) => parts.push(["path", { d }]);
  const dawn = /morning|early|dawn|sunrise|breakfast|\bam\b|\dam\b|सुबह|सवेरा|नाश्ता/.test(w);
  if (dawn || /sunset|dusk|evening|शाम|संध्या/.test(w)) {
    draw("M2 16h20M6 16a6 6 0 0 1 12 0M6 20h12");
    if (dawn) draw("M12 3v3M3.7 7.5l2 2M20.3 7.5l-2 2");
    else draw("m9 4 3 3 3-3");
    if (size >= 30) draw("M10 22.5h4");
  } else if (/noon|midday|lunch|\bday\b|दोपहर/.test(w)) {
    parts.push(["circle", { cx: 12, cy: 12, r: 4.8 }]);
    draw("M12 1.5v2.4M12 20.1v2.4M1.5 12h2.4M20.1 12h2.4M4.6 4.6l1.7 1.7M17.7 17.7l1.7 1.7M4.6 19.4l1.7-1.7M17.7 6.3l1.7-1.7");
  } else if (/night|dinner|late|pm\b|रात|रात्रि/.test(w)) {
    draw("M10 3a9.2 9.2 0 1 0 11 11.9A8 8 0 0 1 10 3Z");
    draw("M17 2.5v5M14.5 5h5");
    if (size >= 30) draw("M21 9v2M20 10h2");
  } else {
    draw("M12 2.5 15 9l7 .8-5.2 4.9 1.4 6.8-6.2-3.4-6.2 3.4 1.4-6.8L2 9.8 9 9Z");
  }
  return icon(24, size, `fv-i-time ${cls}`.trim(), parts);
}

/** Toggle callouts. Match the figure's round anchor and leader line. */
export function labelIcon(): SVGSVGElement {
  return icon(24, 17, "fv-i-label", [
    ["circle", { cx: 5, cy: 18, r: 2.5 }],
    ["path", { d: "m6.8 16.2 5.2-5.2M10 4h10a1.5 1.5 0 0 1 1.5 1.5v4A1.5 1.5 0 0 1 20 11H10a1.5 1.5 0 0 1-1.5-1.5v-4A1.5 1.5 0 0 1 10 4Z" }],
    ["path", { d: "m3 3 18 18", class: "label-off" }],
  ]);
}

// Study tools share a compact 16 point grid, including the connecting arrows.
const STUDY = {
  translation: [
    "M1 3.5h8M5 1.5v2M7.5 3.5c-.5 3-2.6 5.6-6 7M2.8 6.2c1 1.6 2.3 2.8 4.2 3.6",
    "m8 14.5 3.5-8 3.5 8M9.2 12h4.6",
  ],
  steps: [
    "M1 14h4v-4h4V6h4V2h2",
    "M1.5 7 6 2.5M2.5 2.5H6V6",
  ],
  quiz: [
    "M5.5 12.5 2 15v-3.8a3.5 3.5 0 0 1-1-2.5V5a3.5 3.5 0 0 1 3.5-3.5h7A3.5 3.5 0 0 1 15 5v4a3.5 3.5 0 0 1-3.5 3.5Z",
    "M6.4 5.3a1.7 1.7 0 1 1 2.5 1.5c-.6.3-.9.6-.9 1.2M8 10v.1",
  ],
  arrow: ["M2 8h11.5M8.5 3l5 5-5 5"],
  check: ["m2.3 8.1 3.9 4 7.5-8.2"],
} as const;

export function studyIcon(name: keyof typeof STUDY, size = 16): SVGSVGElement {
  return icon(16, size, "fv-i-study", STUDY[name].map((d): Part => ["path", { d }]));
}
