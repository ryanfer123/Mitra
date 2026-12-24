// clock.ts: a pretend clock for the clip page, so a 30-second clip can be drawn in a few seconds.
// Fits in: src/clip/page.ts installs it before anything is drawn. The renderer, the pacer and the guide
// cursor all ask the browser "what time is it?" and "call me for the next frame". Here WE answer, so
// time only moves when a frame of the clip is wanted: advance(33) is one frame later, however long the
// Mac really took. The same answer therefore always gives the same clip, with no dropped frames.

import type { Clock } from "../pacer.ts";

type Frame = (time: number) => void;

export class ClipClock implements Clock {
  now = 0;
  private frames = new Map<number, Frame>();
  private timers = new Map<number, { at: number; run: () => void }>();
  private nextId = 1;

  setTimeout(run: () => void, ms: number): number {
    this.timers.set(this.nextId, { at: this.now + Math.max(0, ms), run });
    return this.nextId++;
  }

  clearTimeout(id: unknown): void {
    this.timers.delete(id as number);
  }

  /** Drop every timer, so nothing of a clip that was left half done reaches into the next one. */
  forgetTimers(): void {
    this.timers.clear();
  }

  requestFrame(run: Frame): number {
    this.frames.set(this.nextId, run);
    return this.nextId++;
  }

  cancelFrame(id: number): void {
    this.frames.delete(id);
  }

  /**
   * Move time on by `ms`: first the timers that are due, then one animation frame.
   * It waits a moment after each, because the page finishes some work (measuring the model, moving a
   * label back inside) right after a step, and that must be on this frame, not the next one.
   */
  async advance(ms: number): Promise<void> {
    this.now += ms;
    const due = [...this.timers].filter(([, t]) => t.at <= this.now).sort((a, b) => a[1].at - b[1].at);
    for (const [id, timer] of due) {
      this.timers.delete(id);
      timer.run();
    }
    await settle();
    // The 3D canvas only keeps its picture for a moment, and the renderer skips drawing when nothing
    // moved. So every step asks for a fresh drawing, with the event the renderer listens to for that.
    window.dispatchEvent(new Event("scroll"));
    // Drawing is asked for from inside a frame (the scene moves, then it must be painted), so a second
    // round belongs to the same moment. Its time is the same, so nothing moves twice.
    for (let round = 0; round < 2; round++) {
      const frames = [...this.frames.values()];
      this.frames.clear();
      for (const run of frames) run(this.now);
      await settle();
    }
  }
}

/** Let work that was put off "until just after this" happen (promises and DOM watchers). */
async function settle(): Promise<void> {
  for (let i = 0; i < 4; i++) await Promise.resolve();
}

/**
 * Make the page use this clock, and answer a few other questions the same way every time. The page is
 * never on a screen, and macOS doesn't tell a hidden page about sizes or visibility, so the two
 * observers say it themselves, once: "this is its size" and "yes, it can be seen".
 */
export function installClock(clock: ClipClock, density: number): void {
  window.requestAnimationFrame = (run) => clock.requestFrame(run);
  window.cancelAnimationFrame = (id) => clock.cancelFrame(id);
  performance.now = () => clock.now;
  Object.defineProperty(window, "devicePixelRatio", { configurable: true, get: () => density });
  // The clip is for other people, so it moves even if this Mac has Reduce Motion switched on.
  const ask = window.matchMedia.bind(window);
  window.matchMedia = (query) => ask(query.includes("prefers-reduced-motion") ? "not all" : query);

  class SaysSizeOnce {
    private tell: (entries: unknown[]) => void;
    constructor(tell: (entries: unknown[]) => void) {
      this.tell = tell;
    }
    observe(target: Element): void {
      queueMicrotask(() => this.tell([{ target, isIntersecting: true, contentRect: target.getBoundingClientRect() }]));
    }
    unobserve(): void {}
    disconnect(): void {}
  }
  Object.assign(window, { ResizeObserver: SaysSizeOnce, IntersectionObserver: SaysSizeOnce });
}
