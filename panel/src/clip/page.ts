// page.ts: turns one saved answer into the pictures of a clip. The clip page's entry point.
// Fits in: the Mac app (ClipStudio.swift) loads clip.html out of sight and calls `window.clip`:
//
//   load(take)  ──▶ how long the clip is, and where each sentence goes in the sound
//   still()     ──▶ one small picture of the finished model, for the list in the notch
//   encode()    ──▶ the next piece of finished video, again and again until `done`
//
// It uses the panel's own renderer, pacer, labels and guide cursor, but with a pretend clock (clock.ts),
// so the drawing happens as fast as the Mac can and never drops a frame. Nothing here looks at the
// screen: the clip is drawn from the answer itself, so nothing private can be in it.

import { createRenderer, type Renderer } from "../../vendor/threejs-lang.mjs";
import { approach, createGuide } from "../guide.ts";
import { keepLabelsInside } from "../labelFit.ts";
import { library } from "../library.ts";
import { Pacer } from "../pacer.ts";
import { cleanStatement } from "../sanitize.ts";
import { ClipClock, installClock } from "./clock.ts";
import { closeUp, DARK, DENSITY, LIGHT, paintBackground, paintCaption, paintGuide, paintLabels, paintModel, paintTitle, SIZE, STAGE, type Frame } from "./paint.ts";
import { INTRO, onlyFigures, OUTRO, plan, titleOf, type Take, type Timeline } from "./timeline.ts";

export const FPS = 30;
const FRAME_MS = 1000 / FPS;
/** How many pictures may wait to be turned into video. */
const MOST_WAITING = 6;
/** How long the finished model takes to give way to the building up. */
const FADE = 0.35;

/** One coded video picture, on its way to the app. */
interface Piece {
  /** Which frame it is. */
  frame: number;
  /** A key picture can be shown without the ones before it. */
  key: boolean;
  /** The H.264 bytes, as base64. */
  data: string;
}

export interface ClipApi {
  load(take: Take): Timeline & { title: string; frames: number; fps: number; size: number };
  still(width: number, height: number): Promise<string>;
  /** Draw frame `index`. Frames must be asked for in order. Gives the canvas (used by dev/clip.mjs). */
  frame(index: number): Promise<HTMLCanvasElement>;
  /** Draw and code pictures for about `budget` milliseconds. `config` comes once, with the first piece. */
  encode(budget: number): Promise<{ pieces: Piece[]; config: string | null; progress: number; done: boolean }>;
}

declare global {
  interface Window {
    clip?: ClipApi;
  }
}

const realNow = performance.now.bind(performance);
const clock = new ClipClock();
installClock(clock, DENSITY);

const stage = document.getElementById("stage")!;
const arrow = document.getElementById("guide")!;
const guide = createGuide(stage, arrow);
keepLabelsInside(stage);

const canvas = document.createElement("canvas");
canvas.width = canvas.height = SIZE;
const pen = canvas.getContext("2d", { alpha: false })!;
/** The last picture of the opening, which fades out over the first pictures of the building up. */
const opening = document.createElement("canvas");
opening.width = opening.height = SIZE;

let renderer: Renderer | null = null;
let take: Take = { before: [], draws: [], lines: [] };
let time: Timeline = plan(take);
let title = "";
let pacer = new Pacer(show, clock, clear);
let next = 0; // the frame that comes next
let spoken = 0; // how many sentences have started
let built = false; // has the building up begun?
let finished = false; // has the answer ended?
let arrowShown = 0;
let turned = 0; // how far the pretend hand has dragged the model
/** How much lower the model stands while no caption shows, and where it is now. */
const LOWER = 64;
let lowered = LOWER;

function show(program: string, isStreaming: boolean): void {
  try {
    renderer ??= createRenderer(stage, { library, fontUrl: null, onError: () => {} });
    renderer.update(program, isStreaming);
  } catch {
    console.error("[mitra] could not draw this part of the clip");
  }
}

function clear(): void {
  try {
    renderer?.dispose();
  } catch {
    // Nothing more to clean up.
  }
  renderer = null;
  stage.replaceChildren();
}

/** The whole answer at once: every statement, the newest one of each name. */
function finishedProgram(without?: RegExp): string {
  const all = new Map<string, string>();
  for (const code of [...take.before, ...take.draws.map((d) => d.code)]) {
    all.set(/^\s*(\$?\w+)\s*=/.exec(code)?.[1] ?? code, code);
  }
  return [...all.values()].filter((code) => !without?.test(code)).join("\n");
}

/** Show the finished model and let it grow, glide and come to rest. */
async function settleFinished(without?: RegExp): Promise<void> {
  clear();
  show(finishedProgram(without), false);
  for (let i = 0; i < 40; i++) await clock.advance(50);
}

/**
 * Turn the model a little, the way a hand on the trackpad does. The renderer has no other way in, and
 * using this one means the labels follow exactly as they do in the panel.
 */
function turn(view: HTMLElement, type: string, x: number): void {
  view.setPointerCapture = () => {}; // there is no real finger, so there is nothing to capture
  view.releasePointerCapture = () => {};
  const touch = { pointerId: 1, pointerType: "mouse", button: 0, buttons: 1, clientX: x, clientY: 200, bubbles: true };
  view.dispatchEvent(new PointerEvent(type, touch));
}

/** One frame of slow turning. `speed` is in radians per second. */
function keepTurning(speed: number): void {
  const views = stage.querySelectorAll<HTMLElement>(".oui3-figure-viewport");
  for (const view of views) {
    if (turned === 0) turn(view, "pointerdown", 0);
    // The renderer turns one full round for a drag as long as the view is high.
    turn(view, "pointermove", turned - (speed / FPS / (2 * Math.PI)) * view.clientHeight);
  }
  turned -= (speed / FPS / (2 * Math.PI)) * (views[0]?.clientHeight ?? 0);
}

/** Where there is something to see on this canvas. Looked for on a small copy, which is quick and close enough. */
function boundsOf(picture: HTMLCanvasElement): Frame {
  const n = 120;
  const copy = document.createElement("canvas");
  copy.width = copy.height = n;
  const c = copy.getContext("2d")!;
  c.drawImage(picture, 0, 0, n, n);
  const { data } = c.getImageData(0, 0, n, n);
  let [left, top, right, bottom] = [n, n, -1, -1];
  for (let i = 0; i < n * n; i++) {
    if (data[i * 4 + 3]! < 110) continue; // nothing, or only the soft shadow under the model
    left = Math.min(left, i % n);
    right = Math.max(right, i % n);
    top = Math.min(top, Math.floor(i / n));
    bottom = Math.max(bottom, Math.floor(i / n));
  }
  const unit = SIZE / n;
  if (right < 0) return { x: 0, y: STAGE.top * DENSITY, width: SIZE, height: STAGE.height * DENSITY };
  return { x: left * unit, y: top * unit, width: (right - left + 1) * unit, height: (bottom - top + 1) * unit };
}

const look = () => (window.matchMedia("(prefers-color-scheme: dark)").matches ? DARK : LIGHT);

function compose(at: number): void {
  const colors = look();
  paintBackground(pen, colors);
  // Without a caption under it, the model stands a little lower, so the picture is never empty below.
  const quiet = at < INTRO - 0.2 || at >= time.voiceEnds + 0.2;
  lowered = approach(lowered, quiet ? LOWER : 0, 1 / FPS, 0.25);
  pen.save();
  pen.translate(0, lowered);
  paintModel(pen, stage);
  paintLabels(pen, stage);
  arrowShown = approach(arrowShown, built && arrow.style.opacity === "1" ? 1 : 0, 1 / FPS);
  paintGuide(pen, arrow, arrowShown);
  pen.restore();
  const gone = (at - time.introEnds) / FADE;
  if (gone >= 0 && gone < 1) {
    pen.globalAlpha = 1 - gone;
    pen.drawImage(opening, 0, 0);
    pen.globalAlpha = 1;
  }
  paintTitle(pen, colors, title);
  // The newest caption, which stays through the short breath after its sentence.
  const caption = time.captions.filter((c) => at >= c.from && at < c.to + 0.2).at(-1);
  if (caption) paintCaption(pen, colors, caption.text, Math.min(1, (at - caption.from) / 0.12 + 0.2));
}

/** Go back to an empty stage and play the answer as it was: this is where the voice begins. */
async function beginBuilding(): Promise<void> {
  opening.getContext("2d")!.drawImage(canvas, 0, 0);
  built = true;
  turned = 0;
  clear();
  pacer = new Pacer(show, clock, clear);
  if (take.before.length > 0) {
    // This answer changed a drawing, so that drawing is there from the start.
    pacer.start();
    take.before.forEach((code) => pacer.draw(0, code));
    pacer.lineStarted(0, 0);
    pacer.finish();
    for (let i = 0; i < 40; i++) await clock.advance(50);
  }
  pacer.start();
  guide.reset();
  take.draws.forEach((d) => pacer.draw(d.line, d.code));
}

async function drawFrame(index: number): Promise<void> {
  const at = index / FPS;
  if (index === 0) await settleFinished();
  if (!built && at >= time.introEnds) await beginBuilding();
  // Slowly, and never further than the front of the model.
  if (!built) keepTurning(Math.min(0.14, 0.26 / time.introEnds));
  if (built) {
    // Sentences that began during the opening are simply counted: they drew nothing.
    while (spoken < time.voice.length && at >= time.voice[spoken]!.at) {
      const { line, seconds } = time.voice[spoken++]!;
      pacer.lineStarted(line, seconds);
    }
    if (!finished && at >= time.voiceEnds) {
      finished = true;
      pacer.finish();
      guide.fadeOut();
    }
    // Once everything is said, the model turns slowly, faster at first and then coming to rest.
    const since = at - time.voiceEnds - 0.3;
    if (since > 0) keepTurning(0.17 * Math.sin(Math.PI * Math.min(1, since / (OUTRO - 0.3))));
  }
  await clock.advance(FRAME_MS);
  // The cursor's sparkles are the panel's own. Here they would only pile up, unseen.
  for (const spark of document.querySelectorAll(".guide-spark")) spark.remove();
  compose(at);
}

// ---- turning pictures into video ----

let encoder: VideoEncoder | null = null;
let pieces: Piece[] = [];
let config: string | null = null;
let failure: Error | null = null;

function base64(bytes: Uint8Array): string {
  let text = "";
  for (let i = 0; i < bytes.length; i += 0x8000) text += String.fromCharCode(...bytes.subarray(i, i + 0x8000));
  return btoa(text);
}

function startEncoder(): VideoEncoder {
  const made = new VideoEncoder({
    output(chunk, info) {
      const about = info?.decoderConfig?.description;
      if (about) {
        config = base64(ArrayBuffer.isView(about) ? new Uint8Array(about.buffer, about.byteOffset, about.byteLength) : new Uint8Array(about));
      }
      const bytes = new Uint8Array(chunk.byteLength);
      chunk.copyTo(bytes);
      pieces.push({ frame: Math.round((chunk.timestamp / 1e6) * FPS), key: chunk.type === "key", data: base64(bytes) });
    },
    error: (problem) => (failure = problem),
  });
  made.configure({
    codec: "avc1.640028", // H.264 High, which every phone and every site plays
    width: SIZE,
    height: SIZE,
    framerate: FPS,
    bitrate: 6_000_000,
    latencyMode: "realtime", // pictures come out in the order they went in, so the file is simple to write
    avc: { format: "avc" },
  });
  return made;
}

window.clip = {
  load(raw) {
    clock.forgetTimers();
    clear();
    const cleaned = onlyFigures({
      before: raw.before.map(cleanStatement),
      draws: raw.draws.map((d) => ({ line: d.line, code: cleanStatement(d.code) })),
      lines: raw.lines,
    });
    time = plan(cleaned);
    // What belongs to a sentence that is not in the clip is not drawn either.
    const last = time.voice.at(-1)?.line ?? -1;
    take = { ...cleaned, draws: cleaned.draws.filter((d) => d.line <= last) };
    title = titleOf(take);
    next = spoken = turned = arrowShown = 0;
    lowered = LOWER;
    built = finished = false;
    pieces = [];
    config = failure = null;
    if (encoder && encoder.state !== "closed") encoder.close();
    encoder = null;
    return { ...time, title, frames: Math.ceil(time.seconds * FPS), fps: FPS, size: SIZE };
  },

  async still(width, height) {
    // Labels would be specks at this size, so the model has the picture to itself.
    await settleFinished(/=\s*Label\(/);
    turned = 0;
    const small = document.createElement("canvas");
    small.width = width;
    small.height = height;
    const p = small.getContext("2d", { alpha: false })!;
    paintBackground(p, look(), width, height);
    const model = document.createElement("canvas");
    model.width = model.height = SIZE;
    paintModel(model.getContext("2d")!, stage);
    // As big as it goes: a tall rocket and a long lock both fill the little picture.
    const view = closeUp(boundsOf(model), width / height);
    p.imageSmoothingQuality = "high";
    p.drawImage(model, view.x, view.y, view.width, view.height, 0, 0, width, height);
    clear();
    return small.toDataURL("image/jpeg", 0.9);
  },

  async frame(index) {
    if (index !== next) throw new Error("frames must be asked for in order");
    next++;
    await drawFrame(index);
    return canvas;
  },

  async encode(budget) {
    encoder ??= startEncoder();
    const frames = Math.ceil(time.seconds * FPS);
    const began = realNow();
    // Never far ahead of the coder: each picture that waits for it takes 5 MB, and a slow Mac that
    // piled up hundreds of them would grind to a halt.
    while (next < frames && encoder.encodeQueueSize < MOST_WAITING && realNow() - began < budget && !failure) {
      await drawFrame(next);
      const picture = new VideoFrame(canvas, { timestamp: Math.round((next / FPS) * 1e6), duration: Math.round(1e6 / FPS) });
      encoder.encode(picture, { keyFrame: next % (FPS * 2) === 0 });
      picture.close();
      next++;
    }
    const done = next >= frames;
    if (done && !failure) await encoder.flush();
    if (failure) throw failure;
    const out = { pieces, config, progress: next / frames, done };
    pieces = [];
    config = null;
    if (done) {
      encoder.close();
      encoder = null;
      clear();
    }
    return out;
  },
};
