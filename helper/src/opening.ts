/**
 * The opening line: one short sentence that is spoken while the AI is still planning a 3D model.
 *
 * Where it fits: planning a model takes the AI anywhere from 3 to 18 seconds, and it says nothing in
 * that time. So for such questions turn.ts asks twice, at the same moment:
 *
 *   the question ──┬──▶ quick, small request ──▶ "Picture a jet engine sliced open."   (about a second)
 *                  └──▶ the full answer      ──▶ (plans...) "Air rushes in at the front..."  + the model
 *
 *   what is heard:   opening line, then the full answer
 *
 * The two never see each other's words, so each is told its own job. The opening only sets the scene
 * and gives no facts (OPENING_PROMPT). The full answer starts with a fact and never introduces the
 * thing (NOTE_FOR_THE_ANSWER). That way they join up in any case, also when there is no opening.
 *
 * The opening is a bonus and never holds the answer up. As soon as the full answer writes its first
 * word, an opening that isn't ready is dropped. If the quick request fails, nobody notices.
 */
import type { ChatMessage, ChatModel } from "./models/types.ts";

/** Questions that may well be answered in 3D. The quick request then decides for sure, with SKIP. */
const MAY_BE_3D =
  /\b(how (?:does|do|did|would|could|can)|how (?:is|are|was|were) .+ (?:made|built|formed)|why (?:does|do|is|are)|explain|draw|3d|model|show me|inside|parts?|works?|working)\b/i;
/** Never those: a how-to for the user, or something that is looked up or shown on cards. */
const NEVER_3D =
  /\b(how (?:do|can|could|should|would) (?:i|we)|trip|itinerary|route|compare|comparison|table|chart|news|weather|e-?mails?|calendar|remind(?:er)?|pull requests?|issues?)\b/i;

export function mayNeedOpening(question: string): boolean {
  return MAY_BE_3D.test(question) && !NEVER_3D.test(question);
}

export const OPENING_PROMPT = `You say the first line of a voice assistant that explains physical things by drawing them in 3D while it talks. The explanation itself is written separately and is heard right after your line. Your line only opens it.

Write one spoken sentence of 6 to 13 words, or only the word SKIP.

Write SKIP unless the user asks how a physical thing works, how it is built, what is inside it, or to see it in 3D. A machine, a device, a body part, a building, a planet and a natural process are physical things. Also write SKIP when:
- the words don't say which thing is meant, such as "how does this work?"
- the user wants a change to a drawing that is already there, or wants something done on the computer
- the question is about software, a person, a place to go, the news, or an idea.

Your sentence:
- names the thing, and leads the ear to the spot where the answer is, the way you'd lift the cover for a friend
- gives no fact and explains nothing, because the next sentence does that
- never says that you are thinking, loading, drawing or preparing something
- has no greeting, no praise for the question, no question back, no dash and no quotation marks
- matches the language of the question, including Hindi or Hinglish. Write Hindi words in Devanagari.

Examples:
How does a washing machine spin the clothes? -> Take the back panel off a washing machine and look behind the drum.
Explain how a jet engine works. -> Picture a jet engine sliced open from front to back.
How does the heart pump blood? -> Follow one drop of blood as it arrives at the heart.
How does this work? -> SKIP
Why is my build failing? -> SKIP`;

/** Goes with the question to the AI that writes the full answer, whenever an opening is on its way. */
export const NOTE_FOR_THE_ANSWER =
  "[If you answer this with a 3D drawing, a short line that introduces the thing may already be playing while you plan. " +
  "So don't introduce it again and don't say what you are going to show: make your first sentence the first real fact.]\n\n";

/** After this long the opening is no use any more, and a stuck request must not stay open. */
const GIVE_UP_MS = 8_000;
const MAX_WORDS = 18;

export interface OpeningAsk {
  question: string;
  /** The last few questions and answers, so "and how does the turbo fit in?" makes sense. */
  past: ChatMessage[];
  /** Openings heard lately, so the next one starts differently. */
  used: string[];
}

/** Ask the model for an opening line. Gives undefined when there is none, and never throws. */
export async function writeOpening(model: ChatModel, ask: OpeningAsk, signal: AbortSignal): Promise<string | undefined> {
  const used = ask.used.length > 0 ? `[Lines you said before. Begin this one with other words: ${ask.used.join(" / ")}]\n\n` : "";
  let text = "";
  try {
    const pieces = model.stream({
      system: OPENING_PROMPT,
      messages: [...ask.past, { role: "user", content: `${used}The user said: ${ask.question}` }],
      effort: "low",
      signal,
    });
    for await (const piece of pieces) if (typeof piece === "string") text += piece;
  } catch {
    return undefined; // The full answer meets the same problem, and reports it.
  }
  return signal.aborted ? undefined : cleanOpening(text);
}

/** The sentence to say, or undefined if the model skipped or wrote something that isn't one. */
export function cleanOpening(text: string): string | undefined {
  const line = text.trim().split("\n")[0]!.trim().replace(/^["“”']+|["“”']+$/g, "");
  if (/^\W*skip\b/i.test(line)) return undefined;
  // Code, markdown, or a question: a question here would sound as if the user had to answer.
  if (/[=()[\]{}*#`?]/.test(line)) return undefined;
  const sentence = /^.+?[.!](?=\s|$)/.exec(line)?.[0] ?? line;
  const words = sentence.split(/\s+/).length;
  if (words < 3 || words > MAX_WORDS) return undefined;
  return /[.!]$/.test(sentence) ? sentence : `${sentence}.`;
}

/**
 * One opening on its way. It ends exactly once, whichever comes first:
 *   its sentence is ready          ──▶ it will be spoken, as line 0
 *   close(): the answer has begun  ──▶ dropped
 *   nothing to say, a failure, or 8 seconds ──▶ dropped
 */
export class Opening {
  /** The sentence to speak first, or undefined. Never rejects. */
  readonly line: Promise<string | undefined>;
  /** Set once the sentence is certain to be spoken. */
  text: string | undefined;
  private settle: (text: string | undefined) => void = () => {};
  private settled = false;

  constructor(write: (signal: AbortSignal) => Promise<string | undefined>, turnOver: AbortSignal) {
    const stop = new AbortController();
    this.line = new Promise((resolve) => {
      this.settle = (text) => {
        if (this.settled) return;
        this.settled = true;
        this.text = text;
        clearTimeout(timer);
        turnOver.removeEventListener("abort", drop);
        stop.abort(); // Stops the request if it is still going.
        resolve(text);
      };
    });
    const drop = () => this.settle(undefined);
    const timer = setTimeout(drop, GIVE_UP_MS);
    turnOver.addEventListener("abort", drop, { once: true });
    if (turnOver.aborted) drop();
    else write(stop.signal).then((text) => this.settle(text), drop);
  }

  /** The answer has begun. Gives how many spoken lines come before it: 1 with an opening, else 0. */
  close(): number {
    this.settle(undefined);
    return this.text === undefined ? 0 : 1;
  }
}
