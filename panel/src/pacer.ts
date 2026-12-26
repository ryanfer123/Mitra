// pacer.ts: decides WHEN each drawn part may appear, so the picture grows in time with the voice.
// Fits in: the app sends `draw(line, code)` as the AI writes, and `lineStarted(line, seconds)` when
// the voice begins that sentence. The Pacer holds each part back until its sentence starts, then
// calls `show(program, isStreaming)` with a slightly longer program. src/main.ts passes the
// renderer's update() as `show`. Plain TypeScript with no browser needed, so tests use a fake clock.
//
// The idea in short:
//   - A "program" is the statements shown so far, joined by line breaks. The renderer draws
//     whatever statements it is given, so showing a part = calling show() with one more statement.
//   - An answer can draw something new, or change the drawing that is already there. A new drawing
//     starts with `root = ...`. Anything else is a change: statements with a known name replace the
//     old ones, other statements are added, and everything else stays.
//   - The old drawing stays on screen until the first new part appears, so it never goes blank.
//   - Parts of a sentence are spread evenly over the sentence's length, the first one at once.

/** The two clock functions we need. Tests give us a fake one they can move by hand. */
export interface Clock {
  setTimeout(fn: () => void, ms: number): unknown;
  clearTimeout(id: unknown): void;
}

const realClock: Clock = {
  setTimeout: (fn, ms) => globalThis.setTimeout(fn, ms),
  clearTimeout: (id) => globalThis.clearTimeout(id as ReturnType<typeof globalThis.setTimeout>),
};

interface Statement {
  name: string;
  code: string;
}

/** One statement the AI wrote in this answer, and where it stands. */
interface Part extends Statement {
  line: number;
  shown: boolean;
  timer?: unknown;
}

/** `root = Stack(...)` and `fig = Figure(...)` are scaffolding: they take no time in the pacing. */
const FREE = /^\$?\w+\s*=\s*(?:Stack|Figure)\(/;
const NAME = /^(\$?\w+)\s*=/;

/** Put `changes` into `base`: the same name replaces the old statement, a new name goes at the end. */
function merge(base: Statement[], changes: Statement[]): Statement[] {
  const merged = new Map(base.map((s) => [s.name, s.code]));
  for (const { name, code } of changes) merged.set(name, code);
  return [...merged].map(([name, code]) => ({ name, code }));
}

export class Pacer {
  private base: Statement[] = []; // what is already on screen, underneath this answer's parts
  private first = true; // has this answer not drawn anything yet?
  private replaces = false; // does this answer's drawing replace the old one, instead of changing it?
  private parts: Part[] = []; // in the order they arrived: this is also the program order
  private startedUpTo = -1; // the highest sentence the voice has started
  private active = true; // false after finish(), until start() is called again
  private last = ""; // what we last handed to show(), so a repeat is skipped
  private show: (program: string, isStreaming: boolean) => void;
  private clock: Clock;
  private clear: () => void;

  /** `clear` is called just before a new drawing replaces the old one. */
  constructor(
    show: (program: string, isStreaming: boolean) => void,
    clock: Clock = realClock,
    clear: () => void = () => {},
  ) {
    this.show = show;
    this.clock = clock;
    this.clear = clear;
  }

  /** A new answer begins. The old drawing stays until we know whether this answer replaces it. */
  start(): void {
    this.clearTimers();
    this.base = merge(this.base, this.parts.filter((p) => p.shown));
    this.first = true;
    this.replaces = false;
    this.parts = [];
    this.startedUpTo = -1;
    this.active = true;
    this.last = "";
  }

  /** The AI wrote one more statement for sentence `line`. */
  draw(line: number, code: string): void {
    if (!this.active) return;
    const name = NAME.exec(code)?.[1] ?? code;
    if (this.first) this.replaces = name === "root";
    this.first = false;
    // The same name defined twice: the newest replaces the old one. If the old one is on screen, it
    // stays there until the new one appears, so the part never blinks out.
    const old = this.parts.findIndex((p) => p.name === name);
    if (old >= 0) {
      const part = this.parts[old]!;
      this.clearTimer(part);
      if (part.shown) this.base = merge(this.base, [part]);
      this.parts.splice(old, 1);
    }
    this.parts.push({ name, code, line, shown: false });

    // Its sentence is already being spoken (or is over): show it at once. Everything that arrived
    // before it comes out first, so parts always appear in the order the AI wrote them.
    if (line <= this.startedUpTo) this.revealThrough(this.parts.length - 1);
  }

  // Show the first usable card or solid once. Leave the speech clock untouched,
  // so later geometry and labels still land with their narration.
  preview(): boolean {
    if (!this.active || this.startedUpTo >= 0) return false;
    const last = this.parts.at(-1);
    if (!last || last.line > 1) return false;
    if (!this.replaces) {
      // The same geometry in a new colour can update in place, before speech.
      const plain = (code: string) => code.replace(/"paint:#[a-f0-9]{6}"/i, '"paint"');
      const original = this.base.find(p => p.name === last.name);
      if (last.line !== 0 || !original || !/=\s*(?:Box|Cyl|Sphere|Torus|Tube|Lathe|Extrude|Gear|Helix|Plane)\(/.test(last.code) ||
          plain(last.code) === last.code || plain(original.code) !== plain(last.code) ||
          this.parts.slice(0,-1).some(p=>!p.shown)) return false;
      this.revealThrough(this.parts.length - 1);
      return true;
    }
    const immediate = last.line === 0 && /^\$?\w+\s*=\s*(?:Table|RainCycle|LanguageSample|Phrase|Pathway|Weather|News|Video|Place|Map|Day|Conversion|WorldClock)\(/.test(last.code);
    const solid = this.parts.some(p => /=\s*Figure\(/.test(p.code)) &&
      /=\s*(?:Box|Cyl|Sphere|Torus|Tube|Lathe|Extrude|Gear|Helix)\(/.test(last.code);
    if ((!immediate && !solid) || !this.parts.slice(0,-1).every(p => FREE.test(p.code))) return false;
    this.revealThrough(this.parts.length - 1);
    return true;
  }

  /** The voice just began sentence `line`, and it lasts about `seconds`. */
  lineStarted(line: number, seconds: number): void {
    if (!this.active || line <= this.startedUpTo) return;
    this.startedUpTo = line;

    // 1. The voice moved on: anything still waiting from earlier sentences appears now.
    let last = -1;
    this.parts.forEach((p, i) => {
      if (p.line < line && !p.shown) last = i;
    });
    this.revealThrough(last, false);

    // 2. This sentence's parts. Scaffolding appears at once. The real parts are spread over the
    //    sentence: part k of m appears k/m of the way through. The first one is at 0 (right now).
    const waiting = this.parts.filter((p) => p.line === line && !p.shown);
    const timed = waiting.filter((p) => !FREE.test(p.code));
    const ms = Number.isFinite(seconds) && seconds > 0 ? (seconds * 1000) / Math.max(1, timed.length) : 0;
    waiting.filter((p) => FREE.test(p.code)).forEach((p) => (p.shown = true));
    timed.forEach((p, k) => {
      if (k === 0 || ms === 0) {
        p.shown = true;
      } else {
        p.timer = this.clock.setTimeout(() => {
          p.timer = undefined;
          p.shown = true;
          this.emit(true);
        }, k * ms);
      }
    });
    this.emit(true);
  }

  /** The answer ended or was interrupted: show what belongs to started sentences, then settle. */
  finish(): void {
    if (!this.active) return;
    this.active = false;
    this.clearTimers();
    // Parts of sentences that never started are dropped: the voice never said anything about them.
    // Finish line zero if the first solid was already displayed. This keeps a
    // rapid interruption from leaving a partial model that cannot be edited.
    const previewed = this.parts.some(p => p.line === 0 && p.shown && !FREE.test(p.code));
    this.parts = this.parts.filter((p) => p.line <= this.startedUpTo || p.shown || (previewed && p.line === 0));
    for (const p of this.parts) p.shown = true;
    if (this.parts.length > 0) this.emit(false);
  }

  /** Show every part up to and including index `last` (cancelling their timers). */
  private revealThrough(last: number, emit = true): void {
    for (let i = 0; i <= last; i++) {
      const p = this.parts[i]!;
      this.clearTimer(p);
      p.shown = true;
    }
    if (emit && last >= 0) this.emit(true);
  }

  private emit(isStreaming: boolean): void {
    const shown = this.parts.filter((p) => p.shown);
    if (shown.length === 0) return; // nothing of this answer is visible yet: leave the screen alone
    if (this.replaces) {
      this.replaces = false;
      if (this.base.length > 0) this.clear();
      this.base = [];
    }
    const program = merge(this.base, shown).map((s) => s.code).join("\n");
    const key = `${isStreaming ? "s" : "f"}${program}`;
    if (key === this.last) return; // nothing new to draw
    this.last = key;
    this.show(program, isStreaming);
  }

  private clearTimer(p: Part): void {
    if (p.timer !== undefined) this.clock.clearTimeout(p.timer);
    p.timer = undefined;
  }

  private clearTimers(): void {
    this.parts.forEach((p) => this.clearTimer(p));
  }
}
