/**
 * remember: the user adds to or updates Mitra's memory by asking ("remember that my main repo is
 * mitra", "that's wrong, I moved to Bengaluru"). Deleting long-term memory is intentionally not
 * exposed as a tool.
 *
 * Where it fits: one ability in index.ts. It writes through MemoryBook.apply(), the same way the
 * learning pass does, so the secret check and the day's history apply here too. The agent already
 * sees the memory with every question (book.note()), so "what do you know about me?" needs no tool.
 */
import { z } from "zod";
import type { Change, MemoryBook, Outcome } from "../memory/book.ts";
import { MAX_LINE } from "../memory/book.ts";
import type { Ability } from "./types.ts";

const rememberInput = z.object({
  text: z
    .string()
    .trim()
    .min(1)
    .max(MAX_LINE * 2)
    .describe('One short fact, in third person or as a label, e.g. "Main repo: mitra"'),
  about: z.enum(["user", "work"]).describe('"user" for the person and their preferences; "work" for projects, people, tools, dates'),
  section: z.string().max(60).optional().describe("A section of that file, such as Projects or People"),
  replaces: z.string().max(10).optional().describe("The id of a line this corrects, such as u3. Leave out for a new fact"),
});

/** The first refusal, said plainly, or undefined when everything went in. */
function problem(outcomes: Outcome[]): string | undefined {
  const failed = outcomes.find((o) => !o.ok);
  return failed && !failed.ok ? failed.why : undefined;
}

export function memoryAbilities(book: MemoryBook): Ability<any>[] {
  /** Ids the agent saw in this question's note, turned back into the text it saw. */
  const seen = (ids: string[]) => {
    const map = new Map<string, string>();
    for (const id of ids) {
      const text = book.shownText(id);
      if (text !== undefined) map.set(id, text);
    }
    return map;
  };

  const remember: Ability<z.infer<typeof rememberInput>> = {
    name: "remember",
    description: "Save a fact about the user or their work in your memory files, or correct a line.",
    input: rememberInput,
    rules:
      "remember: when the user asks you to remember something, or corrects something you remember, save it as one short fact (use replaces to correct a line). Then say back what you saved in a few words. You also learn on your own after conversations, so don't use it unasked. Never save passwords, keys, codes, or card or ID numbers, even when asked: say you don't keep those.",
    async run({ text, about, section, replaces }, { signal }) {
      signal.throwIfAborted();
      const change: Change = replaces
        ? { action: "update", id: replaces, text }
        : { action: "add", file: about, section, text };
      const outcomes = book.apply([change], seen(replaces ? [replaces] : []), "asked");
      const why = problem(outcomes);
      if (why === "already remembered") return "It was already in memory. Tell the user you already knew.";
      if (why) return `Not saved: ${why}. Tell the user briefly.`;
      return "Saved. Say back what you saved in a few words.";
    },
  };

  return [remember];
}
