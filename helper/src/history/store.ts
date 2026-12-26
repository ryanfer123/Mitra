/**
 * The saved conversation: what the user said, and the words Mitra really spoke back.
 *
 * Where it fits: turn.ts reports each finished exchange here. The notch's home shows the list, so the
 * user can look back at it. One file, readable only by the user, and it never leaves this Mac:
 *
 *   ~/Library/Application Support/Mitra/conversations/history.json
 *
 *   turn ends ──▶ add({question, lines}) ──▶ saved ──▶ the app gets the newest 100
 *   the user had interrupted ──▶ add() again with fewer lines ──▶ the same entry is corrected
 *
 * Nothing from here goes to an AI or into a log. The Clear button in the notch deletes the file.
 */
import { chmodSync, mkdirSync, readFileSync, renameSync, rmSync, writeFileSync } from "node:fs";
import { join } from "node:path";
import { followsUp } from "./followUp.ts";
import type { HelperMessage } from "../protocol.ts";

export type Entry = Extract<HelperMessage, { type: "history" }>["entries"][number];

/** Older exchanges than this are forgotten. */
const MOST_SAVED = 1000;
/** How many the notch gets. */
const MOST_SHOWN = 100;

export class ConversationStore {
  private readonly file: string;
  private readonly now: () => Date;
  /** Oldest first, as in the file. */
  private entries: Entry[] = [];

  constructor(folder: string, now = () => new Date()) {
    this.file = join(folder, "history.json");
    this.now = now;
    mkdirSync(folder, { recursive: true, mode: 0o700 });
    chmodSync(folder, 0o700);
    try {
      const saved: unknown = JSON.parse(readFileSync(this.file, "utf8"));
      if (Array.isArray(saved)) {
        this.entries = saved.filter((e): e is Entry => ["id", "at", "question", "reply"].every((key) => typeof (e as Record<string, unknown> | null)?.[key] === "string"));
        // Pre-thread history has no IDs for grouping. Only join clear edits
        // made in quick succession. Never load saved text into model context.
        for (const [i,item] of this.entries.entries()) {
          const previous = this.entries[i-1];
          if (typeof item.threadId === "string") continue;
          delete item.threadId;
          if (!previous) continue;
          const gap = Date.parse(item.at) - Date.parse(previous.at);
          if (gap >= 0 && gap < 300000 && followsUp(item.question)) item.threadId = previous.threadId ?? previous.id;
        }
      }
    } catch {
      // No file yet, or a damaged one: start with an empty list.
    }
  }

  /** Save one exchange. The same turn again replaces its entry, because less of it was heard. */
  add(exchange: { turnId: string; threadId?: string; question: string; lines: string[] }): void {
    const known = this.entries.find((e) => e.id === exchange.turnId);
    const entry: Entry = {
      id: exchange.turnId,
      ...(known?.threadId || exchange.threadId ? { threadId:known?.threadId ?? exchange.threadId } : {}),
      at: known?.at ?? this.now().toISOString(),
      question: exchange.question.slice(0, 2000),
      reply: exchange.lines.join(" ").slice(0, 4000),
    };
    this.entries = [...this.entries.filter((e) => e !== known), entry].slice(-MOST_SAVED);
    // Written beside the file and then renamed, so a crash never leaves half a file.
    writeFileSync(`${this.file}.tmp`, JSON.stringify(this.entries), { mode: 0o600 });
    renameSync(`${this.file}.tmp`, this.file);
  }

  /** Newest first. */
  newest(): Entry[] {
    return this.entries.slice(-MOST_SHOWN).reverse();
  }

  clear(): void {
    this.entries = [];
    rmSync(this.file, { force: true });
  }
}
