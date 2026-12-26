/**
 * Decides with which spoken sentence a card appears.
 *
 * Where it fits: turn.ts passes every drawing line through here before it goes to the panel.
 *
 * Why: we ask the AI to write each card right after its sentence, but the cheaper models often say
 * everything first and write all the cards at the end. The first card would then appear only while
 * the LAST sentence is spoken, which can be 20 seconds later. Cards need no explaining to be useful,
 * so a batch like that is spread over the sentences instead:
 *
 *   the AI wrote:   sentence 1, sentence 2, sentence 3, root, card a, card b, card c
 *   the user sees:  sentence 1 + a,  sentence 2 + b,  sentence 3 + c
 *
 * Cards that were written next to their sentence stay there. 3D drawings are never moved, because
 * their parts only make sense together with the words about them.
 */
export interface Placed {
  code: string;
  line: number;
}

/** A statement that is a card of its own on the panel. */
const CARD = /^\s*\$?\w+\s*=\s*(Show|Map|Card|Day|Fact|Table|Pathway|RainCycle|Conversion|WorldClock|LanguageSample|Phrase|Metric|Paper|Tabs)\(/;
const ROOT = /^\s*root\s*=/;
/** root may also hold its cards directly: root = Stack([Show(1), Show(2)]). */
const CARD_INSIDE = /\b(Show|Map|Card|Day|Fact|Table|Pathway|RainCycle|Conversion|WorldClock|LanguageSample|Phrase|Metric|Paper|Tabs)\(/;

export class CardTiming {
  /** The first sentence since the answer began, or since the last lookup. */
  private firstLine = 0;
  private cards = 0;
  /** The line of the latest card, which the smaller parts written after it share. */
  private cardLine: number | undefined;
  /** root, kept back until the next statement tells us whether this is a 3D drawing or cards. */
  private root: Placed | undefined;

  /** Call this when the model starts writing, first and after every lookup. */
  startRound(firstLine: number): void {
    this.firstLine = firstLine;
    this.cards = 0;
    this.cardLine = undefined;
  }

  /** Takes one statement as written. Returns what can go to the panel now, in order. */
  place(code: string, line: number): Placed[] {
    const waiting = this.flush();
    if (ROOT.test(code)) {
      if (CARD_INSIDE.test(code)) return [...waiting, { code, line: Math.min(line, this.firstLine) }];
      this.root = { code, line };
      return waiting;
    }
    if (CARD.test(code)) {
      this.cardLine = Math.min(line, this.firstLine + this.cards);
      this.cards++;
      for (const root of waiting) root.line = Math.min(root.line, this.cardLine);
    }
    // Text or a Tag written after a card usually sits inside it, so it must not come later.
    return [...waiting, { code, line: this.cardLine ?? line }];
  }

  /** The model stopped writing: hand out a root that nothing followed. */
  flush(): Placed[] {
    const { root } = this;
    this.root = undefined;
    return root ? [root] : [];
  }
}
