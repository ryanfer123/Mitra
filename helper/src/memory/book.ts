/**
 * Mitra's memory: plain Markdown files on the Mac that the user can open, read and correct.
 *
 *   ~/Library/Application Support/Mitra/memory/
 *     USER.md               who the user is and how they like things done
 *     MEMORY.md             their work: projects, people, tools, plans and dates
 *     notes/2026-12-19.md   what changed that day, oldest first (the history; never sent to the AI)
 *
 * Each "- " line under a "## " heading is one fact. The user may edit, add or delete any line, and
 * headings of their own count too. Nothing else in the files is read as a fact.
 *
 * Where it fits: before every answer, turn.ts puts note() into the question, so the agent knows the
 * user. Two writers change the files: the remember and forget abilities (when the user asks), and
 * the learning pass in learner.ts (on its own, after a conversation). Both go through apply().
 *
 * Ids such as u3 or m12 are made up each time the files are read: the third fact in USER.md, the
 * twelfth in MEMORY.md. They are never written into the files. Because the user (or the learning
 * pass) can change the files between the moment the agent saw an id and the moment it uses it, an
 * id is always turned back into the exact text that was seen, and that text is looked up again.
 */
import { appendFileSync, existsSync, mkdirSync, readdirSync, readFileSync, realpathSync, renameSync, writeFileSync } from "node:fs";
import { join } from "node:path";
import { looksSecret } from "./secrets.ts";

export type MemoryFile = "user" | "work";

export interface Fact {
  /** u1, u2... for USER.md, m1, m2... for MEMORY.md, in the order they appear. */
  id: string;
  file: MemoryFile;
  /** The "## " heading the fact is under, or "" above the first heading. */
  section: string;
  text: string;
}

export type Change =
  | { action: "add"; file: MemoryFile; section?: string | undefined; text: string }
  | { action: "update"; id: string; text: string }
  /** forgotten: the user asked to forget it, so no trace of its text is kept, the history included. */
  | { action: "remove"; id: string; forgotten?: boolean | undefined };

export type Outcome =
  | { ok: true; change: Change; text: string; before?: string }
  | { ok: false; change: Change; why: string };

/** Who made a change, for the day's notes. Forgetting on request leaves no text behind. */
export type Writer = "learned" | "asked";

/** Most facts a file may hold. The learning pass is asked to merge lines before this. */
export const MAX_FACTS: Record<MemoryFile, number> = { user: 40, work: 80 };
/** Longest fact line, in characters. */
export const MAX_LINE = 240;
/** The most memory one question carries, in characters (about 1,500 tokens). */
const NOTE_BUDGET = 6_000;

const FILE_NAMES: Record<MemoryFile, string> = { user: "USER.md", work: "MEMORY.md" };

const TEMPLATES: Record<MemoryFile, string> = {
  user: `# About you

Mitra keeps this file up to date as you talk, and reads it before every answer.
It's yours to edit: change a line, delete it, or add your own. One fact per line, starting with "- ".
Mitra never writes passwords, keys, codes or card numbers here.

## Who you are

## How you like things done
`,
  work: `# Your work

Projects, people, tools and dates Mitra has learned from your conversations.
Edit freely. Mitra updates lines when things change instead of piling up new ones.

## Projects

## People

## Tools and setup

## Plans and dates

## Other
`,
};

/** One line of text, tidied: no line breaks, no leading "- " or [id], at most MAX_LINE characters. */
export function cleanLine(text: string): string {
  return text
    .replace(/\s+/g, " ")
    .trim()
    .replace(/^([-*•]\s+)+/, "")
    .replace(/^\[[um]\d+\]\s*/, "")
    .slice(0, MAX_LINE)
    .trim();
}

/** For spotting the same fact twice: lower case, no punctuation, single spaces. */
function sameText(a: string, b: string): boolean {
  const norm = (s: string) => s.toLowerCase().replace(/[^\p{L}\p{N}]+/gu, " ").trim();
  return norm(a) === norm(b);
}

const FACT_LINE = /^\s*[-*]\s+(.*\S)\s*$/;
const HEADING = /^##\s+(.*\S)\s*$/;

interface ParsedFile {
  lines: string[];
  /** For each fact: its line number in `lines`. */
  facts: (Fact & { line: number })[];
  /** Headings in order, with the line they're on. */
  sections: { name: string; line: number }[];
}

function parse(file: MemoryFile, text: string): ParsedFile {
  const lines = text.split("\n");
  const facts: ParsedFile["facts"] = [];
  const sections: ParsedFile["sections"] = [];
  let section = "";
  const prefix = file === "user" ? "u" : "m";
  lines.forEach((line, i) => {
    const heading = HEADING.exec(line);
    if (heading) {
      section = heading[1]!;
      sections.push({ name: section, line: i });
      return;
    }
    const fact = FACT_LINE.exec(line);
    // A "- " line above the first heading belongs to the file's explanation, not the facts.
    if (fact && sections.length > 0) {
      facts.push({ id: `${prefix}${facts.length + 1}`, file, section, text: fact[1]!, line: i });
    }
  });
  return { lines, facts, sections };
}

export class MemoryBook {
  readonly dir: string;
  private readonly now: () => Date;
  /** What each id meant the last time the agent was shown the memory. */
  private shown = new Map<string, string>();

  constructor(dir: string, now: () => Date = () => new Date()) {
    this.dir = dir;
    this.now = now;
  }

  /** Make the folder and the two files, if they aren't there yet. Never overwrites. */
  ensure(): void {
    mkdirSync(join(this.dir, "notes"), { recursive: true });
    for (const file of ["user", "work"] as const) {
      const path = this.path(file);
      if (!existsSync(path)) writeFileSync(path, TEMPLATES[file]);
    }
  }

  path(file: MemoryFile): string {
    return join(this.dir, FILE_NAMES[file]);
  }

  /** Every fact in both files, as they are on disk right now. A missing file has none. */
  facts(): Fact[] {
    return (["user", "work"] as const).flatMap((file) =>
      this.parsed(file).facts.map(({ id, section, text }) => ({ id, file, section, text })),
    );
  }

  /** The headings of a file, so the learning pass can put a fact in the right place. */
  sections(file: MemoryFile): string[] {
    return this.parsed(file).sections.map(({ name }) => name);
  }

  /** The facts with their ids, as a map from id to text. The learning pass keeps one of these. */
  snapshot(facts: Fact[] = this.facts()): Map<string, string> {
    return new Map(facts.map(({ id, text }) => [id, text]));
  }

  /**
   * The [note] that goes with every question. Empty when Mitra knows nothing yet. It also records
   * which id meant what, for the remember and forget abilities.
   */
  note(): string {
    const facts = this.facts();
    this.shown = this.snapshot(facts);
    if (facts.length === 0) return "";
    const block = (file: MemoryFile) => {
      let section = "";
      const out: string[] = [];
      for (const fact of facts.filter((f) => f.file === file)) {
        if (fact.section !== section) {
          section = fact.section;
          out.push(`${section}:`);
        }
        out.push(`[${fact.id}] ${fact.text}`);
      }
      return out.join("\n");
    };
    let body = [
      `About the user (USER.md):\n${block("user")}`,
      `Their work (MEMORY.md):\n${block("work")}`,
    ]
      .filter((part) => !part.endsWith(":\n"))
      .join("\n\n");
    // Cut at a line break, so no line (or its id) is shown half.
    if (body.length > NOTE_BUDGET) body = `${body.slice(0, body.lastIndexOf("\n", NOTE_BUDGET))}\n(more in the files)`;
    return (
      "[What you remember about the user, from your memory files on their Mac. Use it when it makes an " +
      "answer better, as a friend would; don't recite it unasked. The ids in brackets are only for the " +
      `remember tool; never say them.\n${body}]\n\n`
    );
  }

  /** What an id meant when the agent last saw the memory, if it saw that id at all. */
  shownText(id: string): string | undefined {
    return this.shown.get(id);
  }

  /**
   * Make the changes, in order, and write each file once. `seen` turns ids back into the text that
   * was seen (see the top of this file). Each change gets an outcome; a refused one changes nothing.
   */
  apply(changes: Change[], seen: Map<string, string>, writer: Writer): Outcome[] {
    const files = { user: this.parsed("user"), work: this.parsed("work") };
    const changed = new Set<MemoryFile>();
    const outcomes: Outcome[] = [];
    /** Lines removed so far are set to null, so the line numbers of the others stay right. */
    const lines = { user: files.user.lines as (string | null)[], work: files.work.lines as (string | null)[] };
    // Facts whose text was replaced in this call, so a later change can't find the old text again.
    const replaced = new Set<string>();

    const find = (id: string) => {
      const text = seen.get(id);
      if (text === undefined) return undefined;
      for (const file of ["user", "work"] as const) {
        // The same file first (u ids live in USER.md), but a fact moved by hand is still found.
        const fact = files[file].facts.find(
          (f) => !replaced.has(`${file}:${f.line}`) && lines[file][f.line] !== null && f.text === text,
        );
        if (fact) return { file, fact };
      }
      return undefined;
    };
    const live = (file: MemoryFile) => files[file].facts.filter((f) => lines[file][f.line] !== null);
    const count = (file: MemoryFile) => live(file).length;
    /** The text of every fact as it stands now, updates in this call included. */
    const allTexts = (file: MemoryFile) => live(file).map((f) => FACT_LINE.exec(lines[file][f.line]!)?.[1] ?? f.text);

    for (const change of changes) {
      if (change.action === "remove") {
        const found = find(change.id);
        if (!found) {
          outcomes.push({ ok: false, change, why: "that line isn't there any more" });
          continue;
        }
        lines[found.file][found.fact.line] = null;
        changed.add(found.file);
        outcomes.push({ ok: true, change, text: found.fact.text });
        continue;
      }
      const text = cleanLine(change.text);
      if (!text) {
        outcomes.push({ ok: false, change, why: "empty" });
        continue;
      }
      // Check the whole text and the section name: a key cut in half at the line limit, or one
      // hidden in a section name, must not slip past.
      const section = change.action === "add" ? sectionName(change.section) : undefined;
      if (looksSecret(change.text.replace(/\s+/g, " ")) || looksSecret(text) || (section && looksSecret(section))) {
        outcomes.push({ ok: false, change, why: "it looks like a password, key, code or card number, which Mitra never saves" });
        continue;
      }
      if (change.action === "update") {
        const found = find(change.id);
        if (!found) {
          outcomes.push({ ok: false, change, why: "that line isn't there any more" });
          continue;
        }
        const old = lines[found.file][found.fact.line]!;
        const bullet = /^\s*[-*]\s+/.exec(old)?.[0] ?? "- ";
        lines[found.file][found.fact.line] = bullet + text;
        replaced.add(`${found.file}:${found.fact.line}`);
        changed.add(found.file);
        outcomes.push({ ok: true, change, text, before: found.fact.text });
        continue;
      }
      // Adding.
      const file = change.file;
      if (allTexts(file).some((t) => sameText(t, text)) || allTexts(file === "user" ? "work" : "user").some((t) => sameText(t, text))) {
        outcomes.push({ ok: false, change, why: "already remembered" });
        continue;
      }
      if (count(file) >= MAX_FACTS[file]) {
        outcomes.push({ ok: false, change, why: `${FILE_NAMES[file]} is full; merge or remove lines first` });
        continue;
      }
      if (lines[file].length === 1 && lines[file][0] === "") {
        // The file was missing or empty: start it from the template.
        const fresh = parse(file, TEMPLATES[file]);
        files[file] = fresh;
        lines[file] = fresh.lines;
      }
      lines[file] = insertFact(lines[file], files[file], section, text);
      // Inserting moved later lines down, so read the file again before the next change.
      const kept = lines[file].filter((l): l is string => l !== null).join("\n");
      files[file] = parse(file, kept);
      lines[file] = files[file].lines;
      for (const key of [...replaced]) if (key.startsWith(`${file}:`)) replaced.delete(key);
      changed.add(file);
      outcomes.push({ ok: true, change, text });
    }

    for (const file of changed) {
      this.write(file, lines[file].filter((l): l is string => l !== null).join("\n"));
    }
    const forgotten = outcomes.flatMap((o) => (o.ok && o.change.action === "remove" && (writer === "asked" || o.change.forgotten) ? [o.text] : []));
    if (forgotten.length) {
      this.scrubHistory(forgotten);
      for (const listener of this.forgetListeners) listener();
    }
    this.log(outcomes.filter((o) => o.ok), writer);
    return outcomes;
  }

  private readonly forgetListeners: (() => void)[] = [];

  /** Called after the user had something forgotten, so talk waiting to be learned from can go too. */
  onForget(listener: () => void): void {
    this.forgetListeners.push(listener);
  }

  /** Take every history line that quotes a forgotten fact out of the day notes. */
  private scrubHistory(texts: string[]): void {
    const folder = join(this.dir, "notes");
    let names: string[] = [];
    try {
      names = readdirSync(folder).filter((name) => name.endsWith(".md"));
    } catch {
      return;
    }
    const notes = names.map((name) => ({ path: join(folder, name), before: readFileSync(join(folder, name), "utf8") }));
    // A fact may have been changed before it was forgotten: 'changed "A" to "B"'. Forgetting B
    // forgets A too, and whatever A once was, so no earlier version stays behind.
    const gone = new Set(texts);
    for (let grew = true; grew; ) {
      grew = false;
      for (const { before } of notes) {
        for (const match of before.matchAll(/changed "(.*)" to "(.*)"$/gm)) {
          if (gone.has(match[2]!) && !gone.has(match[1]!)) {
            gone.add(match[1]!);
            grew = true;
          }
        }
      }
    }
    for (const { path, before } of notes) {
      const after = before
        .split("\n")
        .filter((line) => ![...gone].some((text) => line.includes(`"${text}"`)))
        .join("\n");
      if (after !== before) writeWhole(path, after);
    }
  }

  /** Add lines to today's note, the history of what changed. */
  private log(done: Outcome[], writer: Writer): void {
    if (done.length === 0) return;
    const now = this.now();
    const day = localDay(now);
    const time = `${String(now.getHours()).padStart(2, "0")}:${String(now.getMinutes()).padStart(2, "0")}`;
    const how = writer === "asked" ? "you asked" : "learned";
    const entries = done.flatMap((o) => {
      if (!o.ok) return [];
      if (o.change.action === "add") return [`- ${time} ${how}: added "${o.text}"`];
      if (o.change.action === "update") return [`- ${time} ${how}: changed "${o.before}" to "${o.text}"`];
      // Something the user asked Mitra to forget isn't copied into the history either.
      return [writer === "asked" || o.change.forgotten ? `- ${time} forgot a line, as you asked` : `- ${time} learned: removed "${o.text}" (no longer true)`];
    });
    const path = join(this.dir, "notes", `${day}.md`);
    mkdirSync(join(this.dir, "notes"), { recursive: true });
    if (!existsSync(path)) writeFileSync(path, `# ${day}\n\nWhat Mitra's memory learned or changed today.\n\n`);
    appendFileSync(path, entries.join("\n") + "\n");
  }

  private parsed(file: MemoryFile): ParsedFile {
    let text = "";
    try {
      text = readFileSync(this.path(file), "utf8");
    } catch {
      // No file yet: no facts.
    }
    return parse(file, text);
  }

  /** Write the whole file at once, so a crash halfway never leaves half a file behind. */
  private write(file: MemoryFile, text: string): void {
    mkdirSync(this.dir, { recursive: true });
    writeWhole(this.path(file), text.endsWith("\n") ? text : `${text}\n`);
  }
}

/**
 * Write a file at once, through a temp file beside it. A file the user linked elsewhere (to iCloud,
 * say) is written where the link points, so the link stays a link.
 */
function writeWhole(path: string, text: string): void {
  let real = path;
  try {
    real = realpathSync(path);
  } catch {
    // Not there yet.
  }
  const temp = `${real}.${process.pid}.tmp`;
  writeFileSync(temp, text);
  renameSync(temp, real);
}

/** The date on the Mac's own calendar, such as 2026-12-19. */
export function localDay(date: Date): string {
  const p = (n: number) => String(n).padStart(2, "0");
  return `${date.getFullYear()}-${p(date.getMonth() + 1)}-${p(date.getDate())}`;
}

/**
 * A section name fit for a "## " heading: one line, no "#", at most 60 characters. A line break in
 * it would otherwise write extra lines into the file, past every check a fact goes through.
 */
function sectionName(section: string | undefined): string | undefined {
  if (section === undefined) return undefined;
  const name = cleanLine(section).replace(/#+/g, "").replace(/\s+/g, " ").trim().slice(0, 60).trim();
  return name || undefined;
}

/**
 * Put a fact at the end of its section. A section that doesn't exist yet is added at the end of the
 * file. With no section, it goes at the end of the last section.
 */
function insertFact(lines: (string | null)[], file: ParsedFile, section: string | undefined, text: string): (string | null)[] {
  const out = [...lines];
  const wanted = section?.trim().replace(/^#+\s*/, "");
  const match = wanted ? file.sections.find((s) => s.name.toLowerCase() === wanted.toLowerCase()) : file.sections.at(-1);
  if (!match) {
    // A new section, or a file with no headings at all.
    while (out.length && (out.at(-1) === "" || out.at(-1) === null)) out.pop();
    out.push("", `## ${wanted || "Other"}`, "", `- ${text}`, "");
    return out;
  }
  // The section runs until the next heading. Put the fact after its last fact, or right after the heading.
  const next = file.sections.find((s) => s.line > match.line)?.line ?? out.length;
  let at = match.line + 1;
  for (let i = match.line + 1; i < next; i++) {
    const line = out[i];
    if (line !== null && line !== undefined && FACT_LINE.test(line)) at = i + 1;
  }
  // Right after a heading, keep the blank line under it.
  if (at === match.line + 1 && out[at] === "") at++;
  out.splice(at, 0, `- ${text}`);
  // A section that ends right before the next heading gets a blank line back, for readability.
  if (out[at + 1] !== undefined && out[at + 1] !== null && HEADING.test(out[at + 1]!)) out.splice(at + 1, 0, "");
  return out;
}
