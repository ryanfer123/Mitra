// timeline.ts: when everything in a clip happens. Plain sums, no browser, so every rule has a test.
// Fits in: src/clip/page.ts reads it to know what to draw at each moment, and the Mac app reads
// `voice` from it to know where each spoken sentence goes in the sound.
//
//   0 s        1.4 s                                                  end
//   ├─ finished ─┼─ sentence 1 ─┼─ sentence 2 ─┼─ ... ─┼─ finished, turning ─┤
//      model        the model builds up again, part by part, as it did live
//
// The clip opens on the finished model, because that first picture is what people see before they press
// play (and what makes them press it). If the voice begins with a sentence that draws nothing ("Good one,
// let me show you"), the finished model stays through it, so the picture is never empty.

/** One answer, as the Mac app saved it (MitraCore/Take.swift). */
export interface Take {
  /** What was already drawn when this answer began, if it changed a drawing instead of making one. */
  before: string[];
  /** The answer's own drawing statements, each with the sentence it belongs to. */
  draws: { line: number; code: string }[];
  /** The sentences that were spoken, in order, and how long each one lasts. */
  lines: { line: number; text: string; seconds: number }[];
}

export interface Caption {
  from: number;
  to: number;
  text: string;
}

export interface Timeline {
  /** The whole clip, in seconds. */
  seconds: number;
  /** When the finished model gives way to the building up. */
  introEnds: number;
  /** When the last sentence is over. */
  voiceEnds: number;
  /** Where each spoken sentence starts, in seconds from the beginning of the clip. */
  voice: { line: number; at: number; seconds: number }[];
  captions: Caption[];
}

export const INTRO = 1.4;
export const OUTRO = 2.2;
/** A breath between two sentences. */
const GAP = 0.14;
/** X takes at most 2 minutes and 20 seconds from most accounts. A longer answer stops after a sentence. */
export const LONGEST = 138;
/** About two lines of caption. */
const CAPTION = 62;

export function plan(take: Take): Timeline {
  const voice: Timeline["voice"] = [];
  const captions: Caption[] = [];
  const firstDrawn = Math.min(...take.draws.map((d) => d.line));
  let introEnds: number | undefined;
  let at = INTRO;
  for (const { line, text, seconds } of take.lines) {
    const length = Number.isFinite(seconds) ? Math.max(0, seconds) : 0;
    if (at + length + OUTRO > LONGEST) break;
    if (line >= firstDrawn) introEnds ??= at;
    voice.push({ line, at, seconds: length });
    captions.push(...captionsOf(text, at, length));
    at += length + GAP;
  }
  const voiceEnds = voice.length > 0 ? at - GAP : INTRO;
  return { seconds: voiceEnds + OUTRO, introEnds: introEnds ?? INTRO, voiceEnds, voice, captions };
}

/** A caption never ends on one of these: they belong to the words that come after. */
const LEANS_ON_NEXT = /^(a|an|the|of|to|and|or|in|into|on|by|for|from|with|that|which|its|is|are|as|at|your)$/i;

/**
 * A sentence as captions of at most two lines. A long one is cut into pieces of about the same length,
 * at a comma if there is one near, and each piece shows for its share of the time.
 */
export function captionsOf(text: string, at: number, seconds: number): Caption[] {
  const words = text.trim().split(/\s+/).filter(Boolean);
  if (words.length === 0 || seconds <= 0) return [];
  const ends: number[] = []; // how many letters there are up to the end of each word
  for (const word of words) ends.push((ends.at(-1) ?? -1) + 1 + word.length);
  const total = ends.at(-1)!;
  const pieces = Math.ceil(total / CAPTION);
  const texts: string[] = [];
  let first = 0;
  for (let piece = 1; piece <= pieces && first < words.length; piece++) {
    let last = words.length - 1;
    if (piece < pieces) {
      const want = (total * piece) / pieces;
      let best = Infinity;
      for (let i = first; i < words.length - 1; i++) {
        const comma = /[,;:.!?—–]$/.test(words[i]!) ? -16 : 0;
        const dangling = LEANS_ON_NEXT.test(words[i]!) ? 12 : 0;
        const cost = Math.abs(ends[i]! - want) + comma + dangling;
        if (cost < best) [best, last] = [cost, i];
      }
    }
    texts.push(words.slice(first, last + 1).join(" "));
    first = last + 1;
  }
  const letters = texts.reduce((sum, t) => sum + t.length, 0);
  let from = at;
  return texts.map((t) => {
    const to = from + (seconds * t.length) / letters;
    const caption = { from, to, text: t };
    from = to;
    return caption;
  });
}

const NAMED = /^\s*(\$?\w+)\s*=\s*/;
const FIGURE = /^\s*(\$?\w+)\s*=\s*Figure\(/;

/** Does this answer draw a 3D model? */
export function hasFigure(codes: string[]): boolean {
  return codes.some((c) => FIGURE.test(c));
}

/**
 * Only the 3D model belongs in the clip, not the cards that may stand beside it. So `root` is rewritten to
 * hold just the figures: one, or two side by side. The other statements stay; unused ones draw nothing.
 */
export function onlyFigures(take: Take): Take {
  const all = [...take.before, ...take.draws.map((d) => d.code)];
  const names = [...new Set(all.map((c) => FIGURE.exec(c)?.[1]).filter((n): n is string => !!n))].slice(0, 2);
  if (names.length === 0) return take;
  const root = names.length === 1 ? `root = Stack([${names[0]}])` : `root = Stack([${names.join(", ")}], "row")`;
  const swap = (code: string) => (NAMED.exec(code)?.[1] === "root" ? root : code);
  return { ...take, before: take.before.map(swap), draws: take.draws.map((d) => ({ ...d, code: swap(d.code) })) };
}

/** The words over the clip: the newest figure's own title. */
export function titleOf(take: Take): string {
  const all = [...take.before, ...take.draws.map((d) => d.code)];
  for (const code of all.reverse()) {
    const quoted = /^\s*\$?\w+\s*=\s*Figure\(\s*("(?:[^"\\]|\\.)*")/.exec(code)?.[1];
    if (!quoted) continue;
    try {
      return String(JSON.parse(quoted)).trim();
    } catch {
      return quoted.slice(1, -1).trim();
    }
  }
  return "";
}
