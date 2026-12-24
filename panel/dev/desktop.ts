export {};
// desktop.ts: shows one saved answer the way it lands on a 13-inch MacBook Air: the menu bar, the
// notch, a window behind, and each widget window where the app would put it. Development only.
//   /desktop.html?reply=case-trip-0
// The windows follow the app's own rules (app/Sources/MitraCore/WidgetLayout.swift): a root
// `Stack([a, b, ...])` of 2 to 12 standalone parts splits into windows, one per corner for up to
// four, columns of three from the right for more; a lone Figure gets the figure size. Each window
// is the real page (replay.html) playing only its own parts. The pen is drawn simply in red.
// Read `window.__desktop.finished` from the browser tools.

const SCREEN = { width: 1470, height: 956 };
const MENU = 33;
const MARGIN = 20;
const GAP = 16;
/** The visible frame, top-left coordinates. */
const room = { x: MARGIN, y: MENU + MARGIN, width: SCREEN.width - MARGIN * 2, height: SCREEN.height - MENU - MARGIN * 2 };
const STANDALONE = new Set(["Card", "Paper", "Figure", "Weather", "Tabs", "Day", "Map"]);
const clamp = (v: number, lo: number, hi: number) => Math.min(Math.max(v, lo), hi);

const params = new URLSearchParams(location.search);
const name = params.get("reply") ?? "case-trip-0";
const status = { finished: false, windows: 0, errors: [] as string[] };
(window as unknown as { __desktop: typeof status }).__desktop = status;

function widgetWidth(compact: boolean): number {
  const base = clamp((SCREEN.width) * 0.32, 540, 720);
  return compact ? base * 0.82 : base;
}
function figureSize() {
  return { width: clamp(SCREEN.width * 0.38, 660, 900), height: clamp((SCREEN.height - MENU) * 0.56, 520, 760) };
}
function slotGroups(ids: string[]): string[][] {
  if (ids.length <= 4) return ids.map((id) => [id]);
  const columns = Math.min(4, Math.ceil(ids.length / 3));
  const groups: string[][] = [];
  let start = 0;
  for (let c = 0; c < columns; c++) {
    const size = Math.ceil((ids.length - start) / (columns - c));
    groups.push(ids.slice(start, start + size));
    start += size;
  }
  return groups;
}

const el = (tag: string, style: Partial<CSSStyleDeclaration>, text?: string) => {
  const node = document.createElement(tag);
  Object.assign(node.style, style);
  if (text) node.textContent = text;
  document.getElementById("screen")!.appendChild(node);
  return node;
};

const text = await (await fetch(`/replies/${name}.txt`)).text();
const rows = text.split("\n").map((r) => r.trim()).filter(Boolean);
const drawing = /^\$?(\w+)\s*=\s*([A-Z]\w*)\(/;
const spoken = rows.filter((r) => !r.startsWith("@") && !drawing.test(r));
const pens = rows.filter((r) => r.startsWith("@pen ")).map((r) => JSON.parse(r.slice(5)));
const question = rows.find((r) => r.startsWith("@question "))?.slice(10);
const robots = rows.filter((r) => r.startsWith("@robots ")).at(-1)?.slice(8);
const did = rows.filter((r) => r.startsWith("@did ")).map((r) => JSON.parse(r.slice(5)));
const types = new Map<string, string>();
for (const r of rows) {
  const m = drawing.exec(r);
  if (m) types.set(m[1]!, m[2]!);
}
const rootLine = rows.filter((r) => /^root\s*=/.test(r)).at(-1);
const ids = /^root\s*=\s*Stack\(\[\s*([\w\s,]*)\]\s*\)$/.exec(rootLine ?? "")?.[1]?.split(",").map((s) => s.trim()).filter(Boolean) ?? [];
const split = ids.length >= 2 && ids.length <= 12 && ids.every((id) => STANDALONE.has(types.get(id) ?? ""));
const loneFigure = ids.length === 1 && types.get(ids[0]!) === "Figure";
const groups = rootLine ? (split ? slotGroups(ids) : [null]) : [];
const columns = split && ids.length > 4;
const compact = groups.length > 1;

// ---- the desktop ----
const screen = document.getElementById("screen")!;
const behind = params.get("behind") ?? (pens.length ? "chart" : "window");
if (behind === "chart") {
  screen.style.backgroundImage = "url(/screenhelp.jpg)";
  screen.style.backgroundSize = "100% 100%";
} else {
  const w = el("div", { position: "absolute", left: "40px", top: "70px", width: "700px", height: "820px", background: "#fbfbfc", borderRadius: "12px", boxShadow: "0 18px 50px rgba(0,0,0,.25)" });
  w.innerHTML = `<div style="height:40px;background:#eceef1;border-radius:12px 12px 0 0;font:600 13px -apple-system,system-ui;color:#666;padding:12px 80px">Safari</div>` +
    Array.from({ length: 18 }, (_, i) => `<div style="margin:18px 32px;height:10px;width:${480 - ((i * 37) % 140)}px;background:#dcdfe4;border-radius:5px"></div>`).join("");
}
el("div", { position: "absolute", left: "0", top: "0", width: "100%", height: `${MENU}px`, background: "rgba(255,255,255,.55)", backdropFilter: "blur(20px)", font: "500 13px -apple-system,system-ui", color: "#222", padding: "8px 18px", boxSizing: "border-box" }, "  Safari   File   Edit   View   History");
const notch = el("div", { position: "absolute", left: `${SCREEN.width / 2 - 100}px`, top: "0", width: "200px", height: "32px", background: "#000", borderRadius: "0 0 12px 12px", color: "#fff", font: "500 12px -apple-system,system-ui", textAlign: "center", overflow: "hidden" });
if (question || robots) {
  Object.assign(notch.style, { width: "420px", left: `${SCREEN.width / 2 - 210}px`, height: "auto", minHeight: "32px", padding: "36px 18px 14px", borderRadius: "0 0 22px 22px", textAlign: "left", fontSize: "13px", lineHeight: "1.35" });
  notch.textContent = [robots && `🤖 ${robots}`, question && `❓ ${question}`].filter(Boolean).join("\n");
  notch.style.whiteSpace = "pre-line";
}
// What was said, as a caption, so the picture can be judged with the voice.
el("div", { position: "absolute", left: "24px", bottom: "16px", maxWidth: "620px", background: "rgba(20,20,24,.78)", color: "#fff", font: "13px/1.4 -apple-system,system-ui", padding: "10px 14px", borderRadius: "10px", zIndex: "50" },
  `🔊 ${spoken.join("  ·  ")}${did.length ? `\n⚙ ${did.map((d) => `${d.kind}${d.title ? `: ${d.title}` : d.name ? `: ${d.name}` : ""}`).join(", ")}` : ""}`).style.whiteSpace = "pre-line";

// ---- the pen, simply: callouts and circles in red ----
const px = (b: { x: number; y: number; width: number; height: number }) => ({
  left: (b.x / 1000) * SCREEN.width, top: (b.y / 1000) * SCREEN.height, width: (b.width / 1000) * SCREEN.width, height: (b.height / 1000) * SCREEN.height,
});
const spots = new Map<string, ReturnType<typeof px>>();
for (const p of pens) if (p.kind === "spot") spots.set(p.id, px(p.box));
for (const p of pens) {
  const at = spots.get(p.at ?? p.around?.[0]);
  if (!at) continue;
  if (p.kind === "circle") el("div", { position: "absolute", left: `${at.left - 8}px`, top: `${at.top - 8}px`, width: `${at.width + 16}px`, height: `${at.height + 16}px`, border: "3px solid #e0322b", borderRadius: "50%", zIndex: "40" });
  if (p.kind === "callout") el("div", { position: "absolute", left: `${at.left + at.width + 10}px`, top: `${at.top}px`, color: "#e0322b", font: "600 18px 'Marker Felt','Comic Sans MS',cursive", zIndex: "40" }, `← ${p.text}`);
  if (p.kind === "spotlight") el("div", { position: "absolute", left: `${at.left}px`, top: `${at.top}px`, width: `${at.width}px`, height: `${at.height}px`, boxShadow: "0 0 0 4000px rgba(0,0,0,.28)", borderRadius: "10px", zIndex: "30" });
}
for (const p of pens.filter((p) => p.kind === "order")) {
  ((p.around ?? p.ids) as string[]).forEach((id, i) => {
    const at = spots.get(id);
    if (at) el("div", { position: "absolute", left: `${at.left - 14}px`, top: `${at.top - 14}px`, width: "26px", height: "26px", borderRadius: "13px", background: "#e0322b", color: "#fff", font: "700 14px/26px -apple-system,system-ui", textAlign: "center", zIndex: "40" }, String(i + 1));
  });
}

// ---- the widget windows ----
const frames: { frame: HTMLIFrameElement; index: number }[] = [];
groups.forEach((group, index) => {
  const frame = document.createElement("iframe");
  const size = loneFigure ? figureSize() : { width: widgetWidth(compact), height: 320 };
  Object.assign(frame.style, { position: "absolute", width: `${size.width}px`, height: `${size.height}px`, border: "0", borderRadius: "16px", boxShadow: "0 16px 44px rgba(0,0,0,.28)", zIndex: "20" });
  frame.src = `/?reply=${name}&speed=8${group ? `&slot=${group.join(",")}` : ""}`;
  screen.appendChild(frame);
  frames.push({ frame, index });
});
status.windows = frames.length;

function place() {
  for (const { frame, index } of frames) {
    const w = parseFloat(frame.style.width);
    const h = Math.min(parseFloat(frame.style.height), room.height);
    let left: number, top: number;
    if (columns) {
      const column = frames.length - 1 - index; // reading order: the first group stands leftmost
      left = Math.max(room.x, room.x + room.width - w - column * (w + GAP));
      top = room.y;
    } else {
      // readingCorners: the best corners (topRight, topLeft, bottomRight, bottomLeft), read like a page.
      const order = [0, 1, 2, 3].slice(0, Math.max(frames.length, 1)).sort((a, b) => (a < 2 ? 0 : 1) - (b < 2 ? 0 : 1) || (a % 2 === 0 ? 1 : 0) - (b % 2 === 0 ? 1 : 0));
      const corner = order[index]!; // 0 topRight, 1 topLeft, 2 bottomRight, 3 bottomLeft
      left = corner === 0 || corner === 2 ? room.x + room.width - w : room.x;
      top = corner < 2 ? room.y : room.y + room.height - h;
    }
    Object.assign(frame.style, { left: `${left}px`, top: `${top}px`, height: `${h}px` });
  }
}
place();

// Wait for every window's replay to finish, then grow each to its content, as the app does.
const done = () => frames.every(({ frame }) => (frame.contentWindow as unknown as { __replay?: { finished: boolean } })?.__replay?.finished);
const start = Date.now();
while (!done() && Date.now() - start < 60_000) await new Promise((r) => setTimeout(r, 200));
await new Promise((r) => setTimeout(r, 1200));
for (const { frame } of frames) {
  if (loneFigure) continue;
  // The same height the page reports to the app (src/main.ts reportSize).
  const root = frame.contentDocument!.querySelector<HTMLElement>(".openui-three-root");
  frame.style.height = `${Math.max(120, Math.ceil(root?.scrollHeight ?? 320))}px`;
  const errors = (frame.contentWindow as unknown as { __replay: { errors: string[] } }).__replay.errors;
  status.errors.push(...errors);
}
place();
await new Promise((r) => setTimeout(r, 500));
status.finished = true;
