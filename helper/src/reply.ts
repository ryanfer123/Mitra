/**
 * Separates what the model SAYS from what it DRAWS.
 *
 * Where it fits: the model writes one reply that mixes spoken sentences with drawing lines such as
 * `nozzle = Lathe(...)`. The turn runner pushes the text in here, piece by piece. Sentences go on to
 * the voice, drawing lines go to the app. Every drawing line is marked with `line`, the number of
 * the sentence it belongs to, so the app can show a part while that sentence is being spoken.
 *
 *   model text ──▶ ReplySplitter ──▶ { say: "Hot gas leaves the nozzle." }
 *                                └─▶ { draw: "gas = Flow(...)", line: 2 }
 *
 * The numbers match turn.speech: every sentence handed out here is given to the voice, in order,
 * so the first sentence is line 0, the next is line 1, and so on.
 */
import { SentenceSplitter } from "./sentences.ts";

/** One piece of the reply. `line` is the latest sentence handed out so far, or 0 if there is none. */
export type ReplyPart = { say: string } | { draw: string; line: number };

/** The protocol allows 1 to 4,000 characters in one statement. A longer line is not a statement. */
const MAX_DRAWING_CHARS = 4000;

// A drawing line starts like this: an optional $, a name, "=", then a Component( with a capital.
const DRAWING_START = /^\$?\w+\s*=\s*[A-Z]\w*\(/;
// A pen line needs no name of its own, because nothing else points at it: Circle(btn).
const PEN_WITHOUT_NAME = /^(Connect|Callout|Spotlight|Circle|Keep|Order)\(/;
// Not a drawing and not speech either, so it is dropped:
const NO_NAME = /^[A-Z]\w*\(/; //                   Flow([[0, 0, 0]])  (a statement without a name)
const BARE_ASSIGNMENT = /^\$?\w+\s*=\s*[^\s=]*$/; // x = 5             (nothing to draw)
const BACKTICKS = /^`+\w*$/; //                      ```  or  ```openui (the model fenced its code)
const LEFTOVER = /^[[\]{})]/; //                      ])  or  {spin: 2}  (from a statement cut in two)
// While a line is still short, it might yet turn into a drawing line. These are the starts that
// can still grow into `name = Word(`: "ro", "root ", "root =", "root = St".
const COULD_BE_DRAWING = /^(\$?\w*|\$?\w+\s*(=\s*([A-Z]\w*)?)?)$/;

/**
 * What a line is, judging by `start` (its text so far, without surrounding spaces):
 *   drawing / drop / speech   decided, and it stays decided for the rest of the line
 *   wait                      it could still become code, so say nothing yet
 * `finished` means no more of the line will come, so "wait" is not possible any more.
 */
function classify(start: string, finished: boolean): "drawing" | "drop" | "speech" | "wait" {
  if (DRAWING_START.test(start) || PEN_WITHOUT_NAME.test(start)) return "drawing";
  if (NO_NAME.test(start) || LEFTOVER.test(start)) return "drop";
  if (BARE_ASSIGNMENT.test(start) || BACKTICKS.test(start)) return finished ? "drop" : "wait";
  if (!finished && COULD_BE_DRAWING.test(start)) return "wait";
  return "speech";
}

/**
 * Reads a statement's brackets and quotes. Brackets inside "quotes" are ordinary text, so they are
 * skipped. `open` is how many brackets are still unclosed: a statement the model broke over two lines
 * has some, and the renderer would misread the statements after it. `quoteOpen` means a quote was
 * never closed, as in `Text("beta)`: no later line can mend that, and drawing it would show raw code.
 */
function scan(code: string): { open: number; quoteOpen: boolean } {
  let open = 0;
  let quote: string | undefined;
  for (let i = 0; i < code.length; i++) {
    const ch = code[i]!;
    if (quote) {
      if (ch === "\\") i++;
      else if (ch === quote) quote = undefined;
    } else if (ch === '"' || ch === "'") {
      // An apostrophe inside a word ("it's") is not a quote: the language only quotes with " or a
      // leading '.
      if (ch === "'" && /\p{L}/u.test(code[i - 1] ?? "")) continue;
      quote = ch;
    } else if (ch === "(" || ch === "[" || ch === "{") open++;
    else if (ch === ")" || ch === "]" || ch === "}") open--;
  }
  return { open, quoteOpen: quote !== undefined };
}

function openBrackets(code: string): number {
  return scan(code).open;
}

function bracketsClose(code: string): boolean {
  const { open, quoteOpen } = scan(code);
  return open === 0 && !quoteOpen;
}

/**
 * A line read while waiting for a drawing statement's brackets to close that is plainly a spoken
 * sentence: it starts with a letter, has three words or more, ends like a sentence, and has none of
 * ( [ { = " or a backtick. An apostrophe inside a word (it's) and a comma or colon before a space
 * are fine, as in speech. Real continuation lines (`title: "x",`, `Text("…")`, `])`) fail this.
 */
function looksLikeSpeech(line: string): boolean {
  if (!/^[\p{L}\p{N}]/u.test(line) || !/[.!?।]$/.test(line)) return false;
  if (/[()[\]{}"=`]/.test(line) || /^[\p{L}\p{N}_]+\s*[:=]/u.test(line)) return false;
  if (/'(?!\p{L})|(?<!\p{L})'/u.test(line) || /[,:](?!\s)/.test(line.slice(0, -1))) return false;
  return line.split(/\s+/).length >= 3;
}

/**
 * What the splitter is doing with the line it is in the middle of:
 *   start    still deciding (the first few characters are held back)
 *   speech   sentences, passed to the SentenceSplitter as they arrive
 *   drawing  collecting a drawing line until its line break
 *   drop     throwing the rest of a useless line away
 */
type Mode = "start" | "speech" | "drawing" | "drop";

export class ReplySplitter {
  private readonly sentences = new SentenceSplitter();
  private mode: Mode = "start";
  /** The beginning of the current line while mode is "start". */
  private head = "";
  /** The drawing line collected so far while mode is "drawing". */
  private draft = "";
  /** True right after joining a multi-line drawing statement, so leading indentation is skipped. */
  private continued = false;
  /** Where the newest continuation line starts in `draft`, while collecting one. */
  private continuationFrom: number | undefined;
  /** How many sentences were handed out. A drawing line belongs to the last of them. */
  private said = 0;

  /** Add more text. Returns every sentence and drawing line that is now complete, in order. */
  push(text: string): ReplyPart[] {
    const out: ReplyPart[] = [];
    let i = 0;
    while (i < text.length) {
      if (this.mode === "start") {
        // Take one character at a time, so speech is released at the earliest possible moment.
        this.head += text[i++];
        this.decide(this.head.endsWith("\n"), out);
      } else {
        // The line is already decided: take everything up to and including its line break.
        const lineBreak = text.indexOf("\n", i);
        const end = lineBreak === -1 ? text.length : lineBreak + 1;
        this.continueLine(text.slice(i, end), out);
        i = end;
      }
    }
    return out;
  }

  /**
   * The reply is over: hand out whatever is left, even without a line break or full stop.
   * After a lookup the model goes on writing. Then this can be used again, and the numbers carry on.
   */
  flush(): ReplyPart[] {
    const out: ReplyPart[] = [];
    if (this.mode === "start") this.decide(true, out);
    if (this.mode === "drawing" && !this.rescueSpeech(out)) this.finishDrawing(out);
    this.say(this.sentences.flush(), out);
    this.mode = "start"; // Whatever comes next is a new line.
    this.head = "";
    return out;
  }

  /** Look at the start of the line again, now that one more character (or the end) is known. */
  private decide(finished: boolean, out: ReplyPart[]): void {
    const verdict = classify(this.head.trim(), finished);
    if (verdict === "wait") return;

    const head = this.head;
    this.head = "";
    if (verdict === "speech") {
      this.say(this.sentences.push(head), out);
      this.mode = "speech";
    } else if (verdict === "drawing") {
      // A sentence with no full stop may still be waiting inside the splitter. It must come out
      // first, or the drawing line would be numbered as if that sentence had not been said.
      this.say(this.sentences.flush(), out);
      this.draft = head;
      this.mode = "drawing";
    } else {
      this.mode = "drop";
    }
    // If the character we just read was the line break, the line is already over.
    if (finished) this.endLine(out);
  }

  /** More text of a line whose kind is known. `piece` ends with "\n" when the line ends. */
  private continueLine(piece: string, out: ReplyPart[]): void {
    const finished = piece.endsWith("\n");
    if (this.mode === "speech") {
      // The line break itself also ends the last sentence, even when it has no full stop.
      this.say(this.sentences.push(piece), out);
    } else if (this.mode === "drawing") {
      this.draft += this.continued ? piece.replace(/^[ \t]+/, "") : piece;
      this.continued = false;
    }
    // In "drop" mode the text is simply ignored.
    if (finished) this.endLine(out);
  }

  /**
   * The current line is over. If a drawing statement still has unclosed brackets (for example a
   * multi-line Paper or Group), keep collecting continuation lines until they close or hit the limit.
   */
  private endLine(out: ReplyPart[]): void {
    if (this.mode === "drawing") {
      if (this.rescueSpeech(out)) {
        this.mode = "start";
        this.head = "";
        return;
      }
      this.restartOnNewStatement();
      const { open, quoteOpen } = scan(this.draft.trim());
      // A quote left open at the end of a line can't be closed by later lines, and more closing than
      // opening brackets can never balance, so don't wait for more lines in either case.
      if (!quoteOpen && open > 0 && this.draft.length < MAX_DRAWING_CHARS) {
        this.draft = this.draft.replace(/\s*\r?\n$/, " ");
        this.continued = true;
        this.continuationFrom = this.draft.length;
        return;
      }
      this.finishDrawing(out);
    }
    this.mode = "start";
    this.head = "";
  }

  /**
   * A statement is missing a closing bracket and the next line starts a new statement
   * (`b = Text(...)`). A real continuation line never does, because a name can't be given inside
   * brackets. Without this every drawing line after the broken one would be joined onto it and
   * thrown away with it. Drops the broken statement and carries on with the new one.
   */
  private restartOnNewStatement(): void {
    if (this.continuationFrom === undefined) return;
    const line = this.draft.slice(this.continuationFrom);
    if (!DRAWING_START.test(line.trim())) return;
    this.draft = line.replace(/^[ \t]+/, "");
    this.continuationFrom = undefined;
    this.continued = false;
  }

  /**
   * The drawing statement never closed and the model went back to talking. Without this the
   * spoken lines would be swallowed into the broken statement and thrown away with it. Drops the
   * broken statement and says the line. True if it did.
   */
  private rescueSpeech(out: ReplyPart[]): boolean {
    if (this.continuationFrom === undefined) return false;
    const line = this.draft.slice(this.continuationFrom).trim();
    if (!looksLikeSpeech(line)) return false;
    this.draft = "";
    this.continued = false;
    this.continuationFrom = undefined;
    this.say(this.sentences.push(`${line}\n`), out);
    return true;
  }

  private finishDrawing(out: ReplyPart[]): void {
    const code = this.draft.trim();
    this.draft = "";
    this.continued = false;
    this.continuationFrom = undefined;
    this.mode = "start";
    if (code.length > MAX_DRAWING_CHARS || !bracketsClose(code)) return;
    out.push({ draw: code, line: Math.max(this.said - 1, 0) });
  }

  private say(sentences: string[], out: ReplyPart[]): void {
    for (const sentence of sentences) out.push({ say: sentence });
    this.said += sentences.length;
  }
}
