// paint.ts: draws one picture of the clip on a flat canvas: background, 3D model, labels, guide cursor,
// title, caption and Mitra's mark.
// Fits in: src/clip/page.ts calls paint() for every frame. In the panel the browser puts the 3D canvas
// and the HTML labels on top of each other. A video needs them in one picture, so the labels are drawn
// again here, each exactly where the page put it and in the colours the page gave it.
//
//   ┌──────────────────────────────┐
//   │ Rocket engine       ● Mitra │   title and mark
//   │                              │
//   │          the model           │   the same renderer, labels and cursor as in the panel
//   │                              │
//   │   Hot gas squeezes through   │   what the voice says now. Most people watch without sound
//   └──────────────────────────────┘

/** The page is laid out in a small square and drawn 2.4 times as big, so labels stay readable on a phone. */
export const LAYOUT = 450;
export const DENSITY = 2.4;
/** The clip is a square, because X, WhatsApp and LinkedIn all show a square whole. */
export const SIZE = LAYOUT * DENSITY;
/** The part of the layout that holds the model (style in clip.css). */
export const STAGE = { top: 56, height: 314 };

export interface Frame {
  x: number;
  y: number;
  width: number;
  height: number;
}

/** The smallest view of the shape `aspect` (width / height) that shows all of `box` with some air around it. */
export function closeUp(box: Frame, aspect: number, air = 0.09): Frame {
  const height = Math.max(box.height, box.width / aspect) * (1 + 2 * air);
  const width = height * aspect;
  return { x: box.x + (box.width - width) / 2, y: box.y + (box.height - height) / 2, width, height };
}

const FONT = `-apple-system, "SF Pro Display", "SF Pro Text", Inter, system-ui, sans-serif`;

export interface Look {
  back: [string, string];
  glow: string;
  ink: string;
  soft: string;
}

export const DARK: Look = { back: ["#23252d", "#0b0c10"], glow: "rgba(255, 255, 255, 0.05)", ink: "#f5f5f7", soft: "rgba(245, 245, 247, 0.72)" };
export const LIGHT: Look = { back: ["#ffffff", "#ebe6dc"], glow: "rgba(255, 255, 255, 0.9)", ink: "#1d1d1f", soft: "rgba(29, 29, 31, 0.62)" };

type Pen = CanvasRenderingContext2D;

export function paintBackground(pen: Pen, look: Look, width = SIZE, height = SIZE): void {
  const back = pen.createRadialGradient(width / 2, height * 0.42, 0, width / 2, height * 0.42, Math.max(width, height) * 0.78);
  back.addColorStop(0, look.back[0]);
  back.addColorStop(1, look.back[1]);
  pen.fillStyle = back;
  pen.fillRect(0, 0, width, height);
}

let soft: HTMLCanvasElement | undefined;
/** The last stretch above the stage's lower edge, where the picture fades out. */
const FADE = 16 * DENSITY;

/**
 * The renderer's own canvas covers the whole page, so it goes on one to one. The soft shadow under a model
 * can reach past the stage, where it would be cut off in a straight line, so the lower edge fades out.
 */
export function paintModel(pen: Pen, stage: HTMLElement): void {
  const canvas = [...document.body.children].find((el): el is HTMLCanvasElement => el instanceof HTMLCanvasElement);
  if (!canvas || !stage.querySelector(".oui3-figure")) return;
  soft ??= Object.assign(document.createElement("canvas"), { width: SIZE, height: SIZE });
  const p = soft.getContext("2d")!;
  p.globalCompositeOperation = "copy";
  p.drawImage(canvas, 0, 0, SIZE, SIZE);
  const edge = (STAGE.top + STAGE.height) * DENSITY;
  const fade = p.createLinearGradient(0, edge - FADE, 0, edge);
  fade.addColorStop(0, "rgba(0, 0, 0, 0)");
  fade.addColorStop(0.5, "rgba(0, 0, 0, 0.3)");
  fade.addColorStop(1, "rgba(0, 0, 0, 1)");
  p.globalCompositeOperation = "destination-out";
  p.fillStyle = fade;
  p.fillRect(0, edge - FADE, SIZE, FADE);
  pen.drawImage(soft, 0, 0);
}

/** Every label: its line, then its dot, then the tag with the words. Lines go first, under all tags. */
export function paintLabels(pen: Pen, stage: HTMLElement): void {
  pen.save();
  pen.scale(DENSITY, DENSITY);
  const labels = [...stage.querySelectorAll<HTMLElement>(".oui3-label:not([hidden])")].map((el) => {
    const dot = el.querySelector<HTMLElement>(".oui3-label-dot")!;
    const line = el.querySelector("line")!;
    const tag = el.querySelector<HTMLElement>(".oui3-label-tag")!;
    const d = dot.getBoundingClientRect();
    return { dot, line, tag, box: tag.getBoundingClientRect(), x: d.left + d.width / 2, y: d.top + d.height / 2, shown: Number(tag.style.opacity || 1), move: 0 };
  });
  for (const column of columns(labels)) {
    spread(column.map((l) => l.box)).forEach((move, i) => (column[i]!.move = move));
  }
  for (const { line, tag, x, y, shown, move } of labels) {
    // The tag may have been nudged back inside the picture, so the line ends where the tag really is.
    const nudge = { x: parseFloat(tag.style.marginLeft) || 0, y: parseFloat(tag.style.marginTop) || 0 };
    const end = { x: x + Number(line.getAttribute("x2")) + nudge.x * shown, y: y + Number(line.getAttribute("y2")) + (nudge.y + move) * shown };
    const style = getComputedStyle(line);
    pen.lineCap = "round";
    for (const [color, width] of [[getComputedStyle(tag).backgroundColor, 3.6], [style.stroke, 1.4]] as const) {
      pen.strokeStyle = color;
      pen.lineWidth = width;
      pen.beginPath();
      pen.moveTo(x, y);
      pen.lineTo(end.x, end.y);
      pen.stroke();
    }
  }
  for (const { dot, x, y } of labels) {
    const style = getComputedStyle(dot);
    circle(pen, x, y, 5.6, style.backgroundColor);
    circle(pen, x, y, 4.3, style.borderTopColor);
    circle(pen, x, y, 2.4, style.backgroundColor);
  }
  for (const { tag, shown, move } of labels) {
    pen.save();
    pen.translate(0, move);
    if (tag.textContent) paintTag(pen, tag, shown);
    pen.restore();
  }
  pen.restore();
}

interface Tag {
  top: number;
  height: number;
}

/** Labels that stand above each other: those left of the middle, and those right of it. */
function columns<T extends { box: DOMRect }>(labels: T[]): T[][] {
  const byTop = [...labels].sort((a, b) => a.box.top - b.box.top);
  const middle = LAYOUT / 2;
  return [byTop.filter((l) => l.box.right < middle), byTop.filter((l) => l.box.left > middle)];
}

/**
 * How far each tag of one column (sorted from the top) must move so that none covers another. The renderer
 * leaves room for one line per label, and with the bigger words of a clip a tag can have two or three.
 * Two that touch each move half of the way, so both stay close to their part.
 */
export function spread(tags: Tag[], gap = 5): number[] {
  const tops = tags.map((t) => t.top);
  for (let round = 0; round < 24; round++) {
    let touched = false;
    for (let i = 1; i < tags.length; i++) {
      const over = tops[i - 1]! + tags[i - 1]!.height + gap - tops[i]!;
      if (over <= 0.05) continue;
      tops[i - 1]! -= over / 2;
      tops[i]! += over / 2;
      touched = true;
    }
    if (!touched) break;
  }
  return tops.map((top, i) => top - tags[i]!.top);
}

function circle(pen: Pen, x: number, y: number, r: number, color: string): void {
  pen.fillStyle = color;
  pen.beginPath();
  pen.arc(x, y, r, 0, Math.PI * 2);
  pen.fill();
}

function paintTag(pen: Pen, tag: HTMLElement, shown: number): void {
  const box = tag.getBoundingClientRect();
  if (box.width < 1) return;
  const style = getComputedStyle(tag);
  const radius = parseFloat(style.borderTopLeftRadius) || 6;
  pen.save();
  pen.globalAlpha = shown;
  // The tag's body, with its soft shadow.
  pen.shadowColor = "rgba(0, 0, 0, 0.28)";
  pen.shadowBlur = 6 * DENSITY;
  pen.shadowOffsetY = 1.5 * DENSITY;
  pen.fillStyle = style.borderTopColor;
  rounded(pen, box.left, box.top, box.width, box.height, radius);
  pen.fill();
  pen.shadowColor = "transparent";
  // The border is the darker shape showing round a slightly smaller one.
  rounded(pen, box.left + 1, box.top + 1, box.width - 2, box.height - 2, radius - 1);
  pen.clip();
  pen.fillStyle = style.backgroundColor;
  pen.fillRect(box.left, box.top, box.width, box.height);
  const stripe = parseFloat(style.borderLeftWidth) || 0;
  if (stripe > 1.5) {
    pen.fillStyle = style.borderLeftColor;
    pen.fillRect(box.left, box.top, stripe, box.height);
  }
  // Each word where the page put it, so the lines break in the same places.
  pen.fillStyle = style.color;
  pen.font = `${style.fontWeight} ${style.fontSize} ${style.fontFamily}`;
  pen.textBaseline = "middle";
  const text = tag.firstChild;
  if (text instanceof Text) {
    const range = document.createRange();
    for (const word of text.data.matchAll(/\S+/g)) {
      range.setStart(text, word.index);
      range.setEnd(text, word.index + word[0].length);
      const spot = range.getClientRects()[0];
      if (spot) pen.fillText(word[0], spot.left, spot.top + spot.height / 2 + 0.5);
    }
  }
  pen.restore();
}

function rounded(pen: Pen, x: number, y: number, w: number, h: number, r: number): void {
  pen.beginPath();
  pen.roundRect(x, y, w, h, Math.max(0, r));
}

/** The arrow of index.html, drawn where src/guide.ts moved it. */
const ARROW = "M5.2 4.2 L34 15.2 C36.6 16.2 36.5 19.6 33.9 20.5 L22.6 24.2 C21.8 24.5 21.2 25.1 20.9 25.9 L17 37.2 C16.1 39.8 12.6 39.8 11.6 37.2 L4 6.2 C3.6 4.8 4.1 3.8 5.2 4.2 Z";

export function paintGuide(pen: Pen, arrow: HTMLElement, shown: number): void {
  const spot = /translate\(([-\d.e]+)px, ([-\d.e]+)px\)/.exec(arrow.style.transform);
  if (!spot || shown < 0.01) return;
  const lean = parseFloat(arrow.style.getPropertyValue("--lean")) || 0;
  pen.save();
  pen.globalAlpha = shown;
  pen.scale(DENSITY, DENSITY);
  pen.translate(Number(spot[1]), Number(spot[2]));
  pen.rotate((lean * Math.PI) / 180);
  pen.scale(0.72, 0.72);
  pen.translate(-4, -4);
  const color = pen.createLinearGradient(4, 4, 30, 40);
  color.addColorStop(0, "#3ee0ff");
  color.addColorStop(0.45, "#4c7dff");
  color.addColorStop(1, "#b04dff");
  const shape = new Path2D(ARROW);
  pen.shadowColor = "rgba(86, 110, 255, 0.7)";
  pen.shadowBlur = 9 * DENSITY;
  pen.lineJoin = "round";
  pen.lineWidth = 2.6;
  pen.strokeStyle = "#ffffff";
  pen.fillStyle = color;
  pen.fill(shape);
  pen.shadowColor = "transparent";
  pen.stroke(shape);
  pen.restore();
}

/** Title on the left, "● Mitra" on the right. A long title takes two smaller lines. */
export function paintTitle(pen: Pen, look: Look, title: string): void {
  pen.save();
  pen.textBaseline = "alphabetic";
  const edge = 56;
  // The mark: small and quiet, it says where the clip was made.
  pen.font = `600 28px ${FONT}`;
  const name = pen.measureText("Mitra").width;
  const right = SIZE - edge;
  pen.fillStyle = look.soft;
  pen.fillText("Mitra", right - name, 92);
  ball(pen, right - name - 24, 82, 11);

  const room = right - name - 80 - edge;
  let size = 46;
  let lines = [title];
  for (; size >= 34; size -= 2) {
    pen.font = `700 ${size}px ${FONT}`;
    lines = wrap(pen, title, room);
    if (lines.length === 1 || (size <= 38 && lines.length === 2)) break;
  }
  pen.fillStyle = look.ink;
  lines.slice(0, 2).forEach((line, i) => pen.fillText(line, edge, 97 + i * size * 1.16));
  pen.restore();
}

/** The glossy orange ball that stands for Mitra in the notch (MitraMark in the app). */
function ball(pen: Pen, x: number, y: number, r: number): void {
  const color = pen.createRadialGradient(x - r * 0.36, y - r * 0.44, 0, x, y, r);
  color.addColorStop(0, "#fff1e4");
  color.addColorStop(0.55, "#ffa35c");
  color.addColorStop(1, "#ff8a3d");
  pen.shadowColor = "rgba(255, 138, 61, 0.6)";
  pen.shadowBlur = r * 0.9;
  pen.fillStyle = color;
  pen.beginPath();
  pen.arc(x, y, r, 0, Math.PI * 2);
  pen.fill();
  pen.shadowColor = "transparent";
}

/** What the voice is saying, centred under the model. `shown` fades it in. */
export function paintCaption(pen: Pen, look: Look, text: string, shown: number): void {
  if (!text) return;
  pen.save();
  pen.globalAlpha = shown;
  pen.font = `600 43px ${FONT}`;
  pen.textAlign = "center";
  pen.textBaseline = "middle";
  pen.fillStyle = look.ink;
  const lines = balance(pen, text, SIZE - 150);
  const step = 56;
  const middle = 952;
  lines.forEach((line, i) => pen.fillText(line, SIZE / 2, middle + (i - (lines.length - 1) / 2) * step));
  pen.restore();
}

/** Two lines of about the same length read more easily than a long one and a short one. */
function balance(pen: Pen, text: string, room: number): string[] {
  const lines = wrap(pen, text, room);
  if (lines.length !== 2) return lines;
  for (let width = room / 2; width < room; width += 24) {
    const even = wrap(pen, text, width);
    if (even.length === 2) return even;
  }
  return lines;
}

function wrap(pen: Pen, text: string, room: number): string[] {
  const lines: string[] = [];
  let line = "";
  for (const word of text.split(/\s+/)) {
    const longer = line ? `${line} ${word}` : word;
    if (line && pen.measureText(longer).width > room) {
      lines.push(line);
      line = word;
    } else {
      line = longer;
    }
  }
  if (line) lines.push(line);
  return lines;
}
