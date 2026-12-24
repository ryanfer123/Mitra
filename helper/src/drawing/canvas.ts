/**
 * Reads the AI's canvas lines: the red pen that draws across the whole screen, between and on top
 * of the widgets and the user's own windows. docs/canvas.md is the contract.
 *
 * Where it fits: turn.ts checks every drawing line here first. A canvas line never reaches the
 * panel, because the renderer has no such components. It becomes a canvas.draw message instead.
 *
 *   btn = Spot([580, 640, 70, 34])           ──▶ { kind: "spot", id: "btn", box: {x: 580, y: 640, width: 70, height: 34} }
 *   c1 = Connect(day1, map, "dotted", "go")  ──▶ { kind: "connect", id: "c1", from: "day1", to: "map", style: "dotted", note: "go" }
 *   n1 = Callout(btn, "Add credits")         ──▶ { kind: "callout", id: "n1", at: "btn", text: "Add credits" }
 *   f1 = Spotlight(day2)                     ──▶ { kind: "spotlight", id: "f1", at: "day2" }
 *   g1 = Circle([a, b])                      ──▶ { kind: "circle", id: "g1", around: ["a", "b"] }
 *   k1 = Keep(code)                          ──▶ { kind: "keep", id: "k1", around: ["code"] }
 *   o1 = Order([step1, step2, step3])        ──▶ { kind: "order", id: "o1", around: ["step1", "step2", "step3"] }
 *
 * The reading is forgiving where the meaning is still plain (bare names or a [list], a note without
 * a style), and gives undefined where it isn't, so a broken line is dropped instead of drawn wrong.
 */
import { ANCHOR_NAME, PEN_STYLES } from "../protocol.ts";
import type { CanvasItem } from "../protocol.ts";

export type { CanvasItem };
export type Box = Extract<CanvasItem, { kind: "spot" }>["box"];

// The name is optional for every verb but Spot, which is nothing but a name: Circle(btn) is fine.
const CANVAS_LINE = /^\s*(?:\$?(\w+)\s*=\s*)?(Spot|Connect|Callout|Spotlight|Circle|Keep|Order)\(([\s\S]*)\)\s*$/;
/** The longest note or callout the app draws. */
const MAX_WORDS = 60;
const MAX_AROUND = 6;
/** An Order numbers up to this many things. */
const MAX_ORDER = 9;

/** True for any canvas line, also a broken one, so it is never sent to the renderer. */
export function isCanvas(code: string): boolean {
  return CANVAS_LINE.test(code);
}

/**
 * The item in a canvas line, or undefined if the line says nothing usable. A line without a name
 * is called `unnamed`; the caller gives each such line of a turn its own.
 */
export function readCanvas(code: string, unnamed = "_pen"): CanvasItem | undefined {
  const match = CANVAS_LINE.exec(code);
  if (!match) return undefined;
  const [, written, verb, inside] = match as unknown as [string, string | undefined, string, string];
  if (written === undefined && verb === "Spot") return undefined;
  const id = written ?? unnamed;
  if (!ANCHOR_NAME.test(id)) return undefined;
  const args = splitArgs(inside);
  if (!args) return undefined;
  switch (verb) {
    case "Spot": {
      const box = readBox(args);
      return box && { kind: "spot", id, box };
    }
    case "Connect": {
      const [from, to, third, fourth] = args;
      if (!isName(from) || !isName(to)) return undefined;
      // Connect(a, b, "start here") is a note on a plain pen line: "start here" is no style.
      const styleWord = typeof third === "string" ? third : stringOf(third);
      const style = PEN_STYLES.find((s) => s === styleWord);
      const note = words(style ? fourth : (third ?? fourth));
      const item: CanvasItem = { kind: "connect", id, from, to, style: style ?? "pen" };
      return note ? { ...item, note } : item;
    }
    case "Callout": {
      const [at, text] = args;
      const said = words(text);
      return isName(at) && said ? { kind: "callout", id, at, text: said } : undefined;
    }
    case "Spotlight": {
      const [at] = args;
      return isName(at) ? { kind: "spotlight", id, at } : undefined;
    }
    case "Order": {
      const around = namesIn(args, MAX_ORDER);
      return around && around.length >= 2 ? { kind: "order", id, around } : undefined;
    }
    case "Circle":
    case "Keep": {
      const around = namesIn(args);
      if (!around) return undefined;
      return verb === "Circle" ? { kind: "circle", id, around } : { kind: "keep", id, around };
    }
  }
  return undefined;
}

// ── Reading the arguments ──────────────────────────────────────────────────────────────────────

/** One argument as written: a bare word, a "string", or a [list] of arguments. */
type Arg = string | { text: string } | Arg[];

const isName = (arg: Arg | undefined): arg is string => typeof arg === "string" && ANCHOR_NAME.test(arg);
const stringOf = (arg: Arg | undefined) => (arg && typeof arg === "object" && !Array.isArray(arg) ? arg.text : undefined);

/** A note or callout: plain words of 1 to 60 characters, on one line. */
function words(arg: Arg | undefined): string | undefined {
  const text = stringOf(arg)?.replace(/\s+/g, " ").trim();
  if (!text) return undefined;
  return text.length > MAX_WORDS ? text.slice(0, MAX_WORDS).trimEnd() : text;
}

/** Circle(a), Circle([a, b]) or Circle(a, b): the names, each once, 1 to 6 of them. */
function namesIn(args: Arg[], most = MAX_AROUND): string[] | undefined {
  const list = args.length === 1 && Array.isArray(args[0]) ? args[0] : args;
  if (list.length === 0 || !list.every(isName)) return undefined;
  const names = [...new Set(list as string[])];
  return names.slice(0, most);
}

/** Spot([x, y, w, h]) or Spot(x, y, w, h), cut to the screen like a Place box. */
function readBox(args: Arg[]): Box | undefined {
  const list = args.length === 1 && Array.isArray(args[0]) ? args[0] : args;
  if (list.length !== 4 || !list.every((a) => typeof a === "string")) return undefined;
  const [x0, y0, w0, h0] = (list as string[]).map(Number) as [number, number, number, number];
  if (![x0, y0, w0, h0].every(Number.isFinite)) return undefined;
  const clamp = (n: number) => Math.min(1000, Math.max(0, n));
  const x = clamp(x0);
  const y = clamp(y0);
  return { x, y, width: Math.min(clamp(w0), 1000 - x), height: Math.min(clamp(h0), 1000 - y) };
}

/**
 * Cuts `a, "b, c", [d, e]` into its arguments. Commas inside quotes or brackets don't count.
 * Undefined when the brackets or quotes don't match, or something else is in the way.
 */
function splitArgs(text: string): Arg[] | undefined {
  let i = 0;
  const space = () => {
    while (i < text.length && /\s/.test(text[i]!)) i++;
  };
  const one = (): Arg | undefined => {
    space();
    const ch = text[i];
    if (ch === '"' || ch === "'") {
      let out = "";
      for (i++; i < text.length && text[i] !== ch; i++) {
        if (text[i] === "\\" && i + 1 < text.length) i++;
        out += text[i];
      }
      if (text[i] !== ch) return undefined;
      i++;
      return { text: out };
    }
    if (ch === "[") {
      i++;
      const list = many("]");
      if (!list || text[i] !== "]") return undefined;
      i++;
      return list;
    }
    const word = /^[A-Za-z0-9_.+-]+/.exec(text.slice(i))?.[0];
    if (!word) return undefined;
    i += word.length;
    return word;
  };
  const many = (end: string | undefined): Arg[] | undefined => {
    const out: Arg[] = [];
    space();
    if (i >= text.length || text[i] === end) return out;
    while (true) {
      const arg = one();
      if (arg === undefined) return undefined;
      out.push(arg);
      space();
      if (text[i] === ",") {
        i++;
        space();
        // A trailing comma before the end is fine: [a, b,]
        if (text[i] === end || i >= text.length) return out;
        continue;
      }
      return out;
    }
  };
  const args = many(undefined);
  space();
  return args && i >= text.length ? args : undefined;
}
