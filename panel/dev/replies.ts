// replies.ts: reads a saved AI reply (protocol/replies/*.txt) into spoken sentences and drawing lines.
// Fits in: shared by the tests and the replay page (dev/replay.ts), so both play real replies the
// same way. It is NOT part of the shipped page. The helper's own splitter does the real job in the app.

/** One spoken sentence with the drawing statements that follow it. */
export interface ReplyLine {
  say: string;
  /** Each item is one statement, such as `fan = Cyl(0.2, 0.5)`. */
  draws: string[];
}

/** A drawing line looks like `name = Component(`. Everything else is spoken. */
const DRAWING = /^\$?\w+\s*=\s*[A-Z]\w*\(/;

/**
 * Split a reply. Drawing lines that come before any sentence (not the case in our files) would
 * go to line 0, like the helper does.
 */
export function parseReply(text: string): ReplyLine[] {
  const lines: ReplyLine[] = [];
  for (const raw of text.split("\n")) {
    const row = raw.trim();
    if (!row) continue;
    if (DRAWING.test(row)) {
      if (lines.length === 0) lines.push({ say: "", draws: [] });
      lines[lines.length - 1]!.draws.push(row);
    } else {
      lines.push({ say: row, draws: [] });
    }
  }
  return lines;
}

/** Rough speaking time of a sentence, in seconds (about 2.6 words a second). */
export function speakingSeconds(sentence: string): number {
  return Math.max(2, sentence.split(/\s+/).length / 2.6);
}
