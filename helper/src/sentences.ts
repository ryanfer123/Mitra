/**
 * Cuts the text a model streams out into whole sentences.
 *
 * Where it fits: the model writes a reply a few words at a time, but the voice (text to speech)
 * sounds best when it gets one sentence at a time. The turn runner pushes each piece in here and
 * sends every sentence that comes out to the voice straight away, so speaking starts early.
 */

// A sentence ends with one of these. The last one is the Hindi "danda".
const ENDINGS = new Set([".", "!", "?", "।"]);
// Quotes and brackets may sit between the ending and the space: He said "go." Then...
const CLOSERS = new Set(['"', "'", ")", "]", "”", "’"]);
// A full stop after one of these words is not the end of a sentence ("Dr. Rao").
const ABBREVIATIONS = new Set(["dr", "mr", "mrs", "ms", "st", "vs", "etc", "e.g", "i.e", "jr", "sr", "prof", "mt", "inc", "ltd", "approx"]);
// Nor after letters with dots between them, such as "U.S." or "a.m.": "the U.S. market" is one sentence.
const INITIALS = /^(?:\p{L}\.)+\p{L}$/u;
// A very long run with no ending is cut at a comma so the voice is not kept waiting.
const MAX_RUN = 200;

const isSpace = (ch: string | undefined): boolean => ch !== undefined && /\s/.test(ch);
const isDigit = (ch: string | undefined): boolean => ch !== undefined && ch >= "0" && ch <= "9";

export class SentenceSplitter {
  // Text received so far that has not been handed out yet.
  private buffer = "";

  /** Add more text. Returns every sentence that is now complete (often none). */
  push(text: string): string[] {
    this.buffer += text;
    const out: string[] = [];
    for (;;) {
      const cut = this.nextCut();
      if (cut === -1) break;
      this.take(cut, out);
    }
    return out;
  }

  /** The reply is over: hand out whatever is left, even without a full stop. */
  flush(): string[] {
    const out: string[] = [];
    this.take(this.buffer.length, out);
    return out;
  }

  /** Move the first `length` characters of the buffer to `out`, trimmed and never empty. */
  private take(length: number, out: string[]): void {
    const sentence = this.buffer.slice(0, length).trim();
    this.buffer = this.buffer.slice(length);
    if (sentence) out.push(sentence);
  }

  /**
   * Where the next piece ends (exclusive index into the buffer), or -1 if we must wait for more.
   * Usually that is the end of a sentence. If the sentence is longer than MAX_RUN, it is a comma.
   */
  private nextCut(): number {
    const end = this.findSentenceEnd();
    const length = end === -1 ? this.buffer.length : end;
    if (length > MAX_RUN) {
      const comma = this.findLongRunCut();
      if (comma !== -1) return comma;
    }
    return end;
  }

  /** Index just after the first finished sentence (including its trailing space), or -1. */
  private findSentenceEnd(): number {
    const s = this.buffer;
    for (let i = 0; i < s.length; i++) {
      const ch = s[i]!;
      if (ch === "\n") return i + 1;
      if (!ENDINGS.has(ch)) continue;

      // Skip over closing quotes/brackets, then we need whitespace. If the buffer ends before
      // that, we cannot tell yet ("3." might become "3.5"), so keep waiting.
      let j = i + 1;
      while (CLOSERS.has(s[j] ?? "")) j++;
      if (!isSpace(s[j])) continue;
      if (ch === "." && this.isAbbreviation(i)) continue;
      return j + 1;
    }
    return -1;
  }

  /** Is the full stop at `dot` the end of a word like "Dr" or "e.g"? */
  private isAbbreviation(dot: number): boolean {
    let start = dot;
    while (start > 0 && !isSpace(this.buffer[start - 1])) start--;
    // Drop an opening bracket or quote, then compare in lower case.
    const word = this.buffer.slice(start, dot).replace(/^["'(\[“‘]+/, "").toLowerCase();
    return ABBREVIATIONS.has(word) || INITIALS.test(word);
  }

  /** For a run that is too long: just after the last comma before MAX_RUN, else the last space. */
  private findLongRunCut(): number {
    const s = this.buffer;
    for (let i = MAX_RUN - 1; i > 0; i--) {
      // A comma between digits is a thousands separator (3,500), not a pause.
      if (s[i] === "," && !(isDigit(s[i - 1]) && isDigit(s[i + 1]))) return i + 1;
    }
    for (let i = MAX_RUN - 1; i > 0; i--) {
      if (isSpace(s[i])) return i + 1;
    }
    return -1;
  }
}
