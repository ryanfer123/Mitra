// Mitra's memory: the files, the secret check, the remember and forget abilities, and the learning pass.
import { existsSync, lstatSync, mkdtempSync, readFileSync, readdirSync, rmSync, symlinkSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { afterEach, describe, expect, it, vi } from "vitest";
import { memoryAbilities } from "../src/abilities/memory.ts";
import { ResultMemory } from "../src/abilities/results.ts";
import { MAX_FACTS, MemoryBook, cleanLine, localDay } from "../src/memory/book.ts";
import { BATCH, Learner, QUIET_MS } from "../src/memory/learner.ts";
import { looksSecret } from "../src/memory/secrets.ts";
import type { ChatModel, ToolCalls } from "../src/models/types.ts";

const NOW = new Date(2026, 11, 19, 21, 40);
function freshBook() {
  const dir = mkdtempSync(join(tmpdir(), "mitra-memory-"));
  const book = new MemoryBook(dir, () => NOW);
  book.ensure();
  return { dir, book, user: () => readFileSync(join(dir, "USER.md"), "utf8"), work: () => readFileSync(join(dir, "MEMORY.md"), "utf8") };
}
const today = (dir: string) => readFileSync(join(dir, "notes", `${localDay(NOW)}.md`), "utf8");

describe("looksSecret", () => {
  it.each([
    "OpenAI key: sk-proj-abcdEFGH1234567890xyz",
    "GitHub token ghp_A1b2C3d4E5f6G7h8I9j0K1l2M3n4",
    "AWS key AKIAIOSFODNN7EXAMPLE",
    "Wifi password is hunter22",
    "Bank PIN: 4321",
    "OTP = 839201",
    "Card 4111 1111 1111 1111",
    "Aadhaar 1234 5678 9012",
    "SSN 123-45-6789",
    "PAN ABCDE1234F",
    "token a8f9d7c6b5a4e3d2c1b0a9f8e7d6c5b4a3",
    "ASIAIOSFODNN7EXAMPLE",
    "aws secret wJalrXUtnFEMI/K7MDENG/bPxRfiCYEXAMPLEKEY",
    "sk_live_4eC39HqLyjWD",
    "Card 4111 1111 1111 1111 123",
    "4111 1111 1111 1111 09 26",
    "password hunter22",
    "wifi password's hunter22",
    "door code is 4821",
    "my pin 4821",
    "hunter2 is my Netflix password",
    "Password for gmail: hunter2",
    "The password to his laptop is alex2024",
    "Gmail password changed to Hunter2024",
    "Wi-Fi: HomeNet / sunshine123",
    "His 2FA code was 123456",
    "Locker code 4821",
    "Aadhaar number 123456789012",
    "Google Authenticator secret JBSWY3DPEHPK3PXP",
    "GOCSPX-abcdefghijklmnop",
    "OPENAI_API_KEY=sk-abc",
    "hf_abcdefghijklmnop1234",
  ])("refuses %s", (text) => expect(looksSecret(text)).toBe(true));

  it.each([
    "Keeps passwords in 1Password",
    "Uses Touch ID for npm two-factor sign-in",
    "Main project: mitra, a Mac voice assistant",
    "Phone call with Sam every Monday at 10",
    "Buildathon entries close Dec 21, 2026 at 1:29 PM IST",
    "Repo github.com/jaibhasin/openui/tree/feat/threejs-lang/packages/threejs-lang",
    "Class of 2027, GPA 3.8",
    "API key is in 1Password",
    "OTP is sent by SMS",
    "Project 019cbe0b-b570-7094-8358-4953a3e6197d",
    "Two passwords to change this week",
    "Lives in Bengaluru, pin code 560001",
    "Amazon order 402-1234567-1234567",
    "Flipkart order OD123456789012345678",
    "Commit 3f2a9c1e8b7d6a5f4e3d2c1b0a9f8e7d6c5b4a3f is the fix",
    "Password reset feature is done",
    "Uses a password manager",
    "Building OTP login feature",
    "Testing with gpt-5.2-codex-mini-2026-12-01-preview-build",
  ])("lets %s through", (text) => expect(looksSecret(text)).toBe(false));
});

describe("MemoryBook", () => {
  it("makes two readable files and never overwrites them", () => {
    const { dir, book, user } = freshBook();
    expect(user()).toContain("## Who you are");
    writeFileSync(join(dir, "USER.md"), "# Mine\n\n## Me\n\n- Name: Jai\n");
    book.ensure();
    expect(user()).toBe("# Mine\n\n## Me\n\n- Name: Jai\n");
    expect(book.facts()).toEqual([{ id: "u1", file: "user", section: "Me", text: "Name: Jai" }]);
  });

  it("knows nothing at first, so the note is empty", () => {
    expect(freshBook().book.note()).toBe("");
  });

  it("adds facts under their section and lists them with ids in the note", () => {
    const { dir, book, user, work } = freshBook();
    const out = book.apply(
      [
        { action: "add", file: "user", section: "Who you are", text: "Name: Jai" },
        { action: "add", file: "user", section: "Who you are", text: "Lives in Pune" },
        { action: "add", file: "work", section: "Projects", text: "Main project: mitra" },
        { action: "add", file: "work", section: "Pets", text: "Has a dog called Bruno" },
      ],
      new Map(),
      "learned",
    );
    expect(out.every((o) => o.ok)).toBe(true);
    expect(user()).toContain("## Who you are\n\n- Name: Jai\n- Lives in Pune\n\n## How you like things done");
    expect(work()).toContain("## Projects\n\n- Main project: mitra\n\n## People");
    expect(work().trimEnd().endsWith("## Pets\n\n- Has a dog called Bruno")).toBe(true);
    const note = book.note();
    expect(note).toContain("[u1] Name: Jai\n[u2] Lives in Pune");
    expect(note).toContain("Projects:\n[m1] Main project: mitra");
    expect(today(dir)).toContain('- 21:40 learned: added "Lives in Pune"');
  });

  it("updates a line in place, even after the user edited the file by hand", () => {
    const { dir, book, user } = freshBook();
    book.apply([{ action: "add", file: "user", section: "Who you are", text: "Lives in Pune" }], new Map(), "learned");
    book.note(); // the agent sees [u1] Lives in Pune
    // The user adds a line above it by hand, so u1 now means something else on disk.
    writeFileSync(join(dir, "USER.md"), user().replace("- Lives in Pune", "- Name: Jai\n- Lives in Pune"));
    const out = book.apply([{ action: "update", id: "u1", text: "Lives in Bengaluru since Jan 2027" }], new Map([["u1", "Lives in Pune"]]), "learned");
    expect(out[0]!.ok).toBe(true);
    expect(user()).toContain("- Name: Jai\n- Lives in Bengaluru since Jan 2027");
    expect(today(dir)).toContain('changed "Lives in Pune" to "Lives in Bengaluru since Jan 2027"');
  });

  it("refuses secrets, repeats and empty lines, and changes nothing for them", () => {
    const { book, user } = freshBook();
    const before = user();
    const out = book.apply(
      [
        { action: "add", file: "user", text: "Mac password is opensesame" },
        { action: "add", file: "user", text: "   " },
      ],
      new Map(),
      "asked",
    );
    expect(out.map((o) => o.ok)).toEqual([false, false]);
    expect(user()).toBe(before);
    book.apply([{ action: "add", file: "work", section: "Projects", text: "Main project: mitra" }], new Map(), "asked");
    const again = book.apply([{ action: "add", file: "work", text: "main project - Mitra" }], new Map(), "asked");
    expect(again[0]).toMatchObject({ ok: false, why: "already remembered" });
  });

  it("does not expose a forget tool to the agent", () => {
    const { book } = freshBook();
    expect(memoryAbilities(book).map((a) => a.name)).toEqual(["remember"]);
  });

  it("forgetting a changed line also clears its earlier versions from the history", () => {
    const { dir, book } = freshBook();
    book.apply([{ action: "add", file: "work", section: "People", text: "Sees a therapist on Tuesdays" }], new Map(), "learned");
    book.note();
    book.apply([{ action: "update", id: "m1", text: "Sees a therapist on Fridays" }], new Map(), "learned");
    book.note();
    book.apply([{ action: "remove", id: "m1" }], new Map([["m1", book.shownText("m1")!]]), "asked");
    expect(today(dir)).not.toContain("therapist");
  });

  it("writes through a linked memory file, so the link stays a link", () => {
    const { dir, book } = freshBook();
    const elsewhere = mkdtempSync(join(tmpdir(), "icloud-"));
    const real = join(elsewhere, "MEMORY.md");
    writeFileSync(real, readFileSync(join(dir, "MEMORY.md"), "utf8"));
    rmSync(join(dir, "MEMORY.md"));
    symlinkSync(real, join(dir, "MEMORY.md"));
    book.apply([{ action: "add", file: "work", section: "Projects", text: "Building Mitra" }], new Map(), "asked");
    expect(lstatSync(join(dir, "MEMORY.md")).isSymbolicLink()).toBe(true);
    expect(readFileSync(real, "utf8")).toContain("- Building Mitra");
  });

  it("removes a line via MemoryBook without writing the forgotten text into the history", () => {
    const { dir, book, work } = freshBook();
    book.apply([{ action: "add", file: "work", section: "People", text: "Dating someone from college" }], new Map(), "learned");
    book.note();
    const outcomes = book.apply([{ action: "remove", id: "m1" }], new Map([["m1", "Dating someone from college"]]), "asked");
    expect(outcomes.filter((o) => o.ok).length).toBe(1);
    expect(work()).not.toContain("Dating");
    expect(today(dir)).toContain("forgot a line, as you asked");
    // Even the earlier "added" line is gone from the history.
    expect(today(dir)).not.toContain("Dating");
  });

  it("stops adding when a file is full", () => {
    const { book } = freshBook();
    const many = Array.from({ length: MAX_FACTS.user }, (_, i) => ({ action: "add" as const, file: "user" as const, text: `Fact number ${i}` }));
    expect(book.apply(many, new Map(), "learned").every((o) => o.ok)).toBe(true);
    const out = book.apply([{ action: "add", file: "user", text: "One more" }], new Map(), "learned");
    expect(out[0]).toMatchObject({ ok: false });
  });

  it("cleans a line: one line, no bullet, no id the model copied", () => {
    expect(cleanLine("- [u3] Lives in\nPune  ")).toBe("Lives in Pune");
  });
});

describe("MemoryBook guards", () => {
  it("keeps a section name to one heading, so nothing rides in past the checks", () => {
    const { book, user } = freshBook();
    const [sneaky] = book.apply([{ action: "add", file: "user", section: "Pets\n- sk-proj-abcdEFGH1234567890xyz\n## X", text: "Has a cat" }], new Map(), "asked");
    expect(sneaky!.ok).toBe(false);
    expect(user()).not.toContain("sk-proj");
    const [ok] = book.apply([{ action: "add", file: "user", section: "Pets\n## More", text: "Has a cat" }], new Map(), "asked");
    expect(ok!.ok).toBe(true);
    expect(user()).toContain("## Pets More\n");
    expect(book.facts().map((f) => f.text)).toEqual(["Has a cat"]);
  });

  it("checks the whole line for a secret before cutting it to length", () => {
    const { book } = freshBook();
    const text = `${"a ".repeat(118)}sk-proj-abcdEFGH1234567890xyz`;
    expect(book.apply([{ action: "add", file: "work", text }], new Map(), "asked")[0]!.ok).toBe(false);
  });
});

describe("remember ability", () => {
  const context = () => ({ signal: new AbortController().signal, turnId: "t", results: new ResultMemory() });

  it("saves, corrects by id, and refuses a password", async () => {
    const { book, work } = freshBook();
    const [remember] = memoryAbilities(book);
    expect(await remember!.run({ text: "Main repo: readflow", about: "work", section: "Projects" }, context())).toMatch(/^Saved/);
    book.note();
    expect(await remember!.run({ text: "Main repo: mitra", about: "work", replaces: "m1" }, context())).toMatch(/^Saved/);
    expect(work()).toContain("- Main repo: mitra");
    expect(work()).not.toContain("readflow");
    expect(await remember!.run({ text: "Wifi password is abc12345", about: "user" }, context())).toMatch(/^Not saved: it looks like a password/);
  });
});

/** A fake model that answers with a save_memory call built by the test. */
function fakeModel(answer: (content: string) => ToolCalls | string | Error) {
  const seen: { content: string; effort?: string | undefined }[] = [];
  const model: ChatModel = {
    async *stream({ messages, effort }) {
      const first = messages[0]!;
      const content = first.role === "tools" ? "" : first.content;
      seen.push({ content, effort });
      const out = answer(content);
      if (out instanceof Error) throw out;
      yield typeof out === "string" ? out : out;
    },
  };
  return { model, seen };
}
const save = (changes: unknown[]): ToolCalls => ({ calls: [{ id: "1", name: "save_memory", input: { changes } }], replay: [] });

describe("Learner", () => {
  afterEach(() => vi.useRealTimers());

  it("waits for quiet, then learns from the talk with the cheap, low-effort call", async () => {
    vi.useFakeTimers();
    const { dir, book, user } = freshBook();
    const { model, seen } = fakeModel(() => save([{ action: "add", file: "user", section: "Who you are", text: "Lives in Pune" }]));
    const learned = vi.fn();
    const learner = new Learner({ book, model: () => model, enabled: () => true, now: () => NOW, learned });
    learner.heard({ turnId: "a", question: "I live in Pune, what's the weather?", lines: ["It's 14 degrees and clear."] });
    expect(existsSync(join(dir, ".pending.json"))).toBe(true);
    await vi.advanceTimersByTimeAsync(QUIET_MS - 1000);
    expect(seen).toHaveLength(0);
    await vi.advanceTimersByTimeAsync(2000);
    await learner.flush();
    expect(seen).toHaveLength(1);
    expect(seen[0]!.effort).toBe("low");
    expect(seen[0]!.content).toContain("User: I live in Pune, what's the weather?\nMitra: It's 14 degrees and clear.");
    expect(seen[0]!.content).toContain("user (USER.md): 0 of 40 lines used");
    expect(user()).toContain("- Lives in Pune");
    expect(learned).toHaveBeenCalledOnce();
    expect(existsSync(join(dir, ".pending.json"))).toBe(false);
  });

  it(`runs at once with ${BATCH} exchanges waiting, and keeps a shortened turn as one`, async () => {
    vi.useFakeTimers();
    const { book } = freshBook();
    const { model, seen } = fakeModel(() => "nothing");
    const learner = new Learner({ book, model: () => model, enabled: () => true });
    learner.heard({ turnId: "a", question: "one", lines: ["x", "y"] });
    learner.heard({ turnId: "a", question: "one", lines: ["x"] }); // the user interrupted
    learner.heard({ turnId: "b", question: "two", lines: [] });
    learner.heard({ turnId: "c", question: "three", lines: [] });
    expect(seen).toHaveLength(0);
    learner.heard({ turnId: "d", question: "four", lines: [] });
    await vi.advanceTimersByTimeAsync(1);
    await learner.flush();
    expect(seen).toHaveLength(1);
    expect(seen[0]!.content.match(/User: /g)).toHaveLength(4);
    expect(seen[0]!.content).toContain("User: one\nMitra: x\n");
  });

  it("runs one pass at a time, even when several flushes wait on the same pass", async () => {
    const { book } = freshBook();
    let live = 0;
    let most = 0;
    let release: () => void = () => {};
    const model: ChatModel = {
      async *stream() {
        live++;
        most = Math.max(most, live);
        await new Promise<void>((resolve) => (release = resolve));
        live--;
        yield "nothing";
      },
    };
    const learner = new Learner({ book, model: () => model, enabled: () => true });
    learner.heard({ turnId: "a", question: "one", lines: [] });
    const first = learner.flush();
    await new Promise((r) => setTimeout(r, 0));
    learner.heard({ turnId: "b", question: "two", lines: [] });
    const second = learner.flush();
    const third = learner.flush();
    for (let i = 0; i < 4; i++) {
      await new Promise((r) => setTimeout(r, 5));
      release();
    }
    await Promise.all([first, second, third]);
    learner.stop();
    expect(most).toBe(1);
  });

  it("never keeps or sends a spoken password, and drops waiting talk when the user has something forgotten", async () => {
    const { dir, book } = freshBook();
    const { model, seen } = fakeModel(() => new Error("offline"));
    const learner = new Learner({ book, model: () => model, enabled: () => true });
    learner.heard({ turnId: "a", question: "my wifi password is sunshine2024", lines: ["Got it."] });
    expect(readFileSync(join(dir, ".pending.json"), "utf8")).not.toContain("sunshine2024");
    await learner.flush();
    expect(seen[0]!.content).not.toContain("sunshine2024");
    book.apply([{ action: "add", file: "user", text: "Sees a therapist" }], new Map(), "asked");
    learner.heard({ turnId: "b", question: "I see a therapist on Tuesdays", lines: [] });
    book.note();
    book.apply([{ action: "remove", id: "u1" }], new Map([["u1", "Sees a therapist"]]), "asked");
    expect(existsSync(join(dir, ".pending.json"))).toBe(false);
    learner.stop();
  });

  it("keeps the talk for next time when the model fails, even across a restart", async () => {
    const { dir, book, work } = freshBook();
    let fail = true;
    const { model } = fakeModel(() => (fail ? new Error("offline") : save([{ action: "add", file: "work", section: "Projects", text: "Building Mitra's memory" }])));
    const first = new Learner({ book, model: () => model, enabled: () => true });
    first.heard({ turnId: "a", question: "I'm building Mitra's memory today", lines: ["Sounds good."] });
    await first.flush();
    first.stop();
    expect(existsSync(join(dir, ".pending.json"))).toBe(true);
    fail = false;
    const second = new Learner({ book, model: () => model, enabled: () => true });
    await second.flush();
    second.stop();
    expect(work()).toContain("- Building Mitra's memory");
  });

  it("turns ids back into the text it saw, so a hand edit during the pass doesn't hit the wrong line", async () => {
    const { dir, book, user } = freshBook();
    book.apply([{ action: "add", file: "user", section: "Who you are", text: "Lives in Pune" }], new Map(), "asked");
    const { model } = fakeModel(() => {
      // While the model thinks, the user puts a line above it.
      writeFileSync(join(dir, "USER.md"), user().replace("- Lives in Pune", "- Name: Jai\n- Lives in Pune"));
      return save([{ action: "update", id: "u1", text: "Lives in Bengaluru" }]);
    });
    const learner = new Learner({ book, model: () => model, enabled: () => true });
    learner.heard({ turnId: "a", question: "I moved to Bengaluru", lines: [] });
    await learner.flush();
    learner.stop();
    expect(user()).toContain("- Name: Jai\n- Lives in Bengaluru\n");
  });

  it("does nothing, and drops what waited, when learning is off", async () => {
    const { dir, book } = freshBook();
    let on = true;
    const { model, seen } = fakeModel(() => "nothing");
    const learner = new Learner({ book, model: () => model, enabled: () => on });
    learner.heard({ turnId: "a", question: "I like tea", lines: [] });
    on = false;
    learner.heard({ turnId: "b", question: "I like coffee", lines: [] });
    await learner.flush();
    learner.stop();
    expect(seen).toHaveLength(0);
    expect(existsSync(join(dir, ".pending.json"))).toBe(false);
  });

  it("leaves no trace of a line the user asked it to forget", async () => {
    const { dir, book, user } = freshBook();
    book.apply([{ action: "add", file: "user", section: "How you like things done", text: "Likes tea in the morning" }], new Map(), "learned");
    const { model } = fakeModel(() => save([{ action: "remove", id: "u1", forgotten: true }]));
    const learner = new Learner({ book, model: () => model, enabled: () => true });
    learner.heard({ turnId: "a", question: "Forget the thing about tea", lines: ["Forgotten."] });
    await learner.flush();
    learner.stop();
    expect(user()).not.toContain("tea");
    expect(today(dir)).not.toContain("tea");
    expect(today(dir)).toContain("forgot a line, as you asked");
  });

  it("ignores calls with the wrong shape and keeps at most six changes", async () => {
    const { book } = freshBook();
    const seven = Array.from({ length: 7 }, (_, i) => ({ action: "add", file: "work", text: `Thing ${i}` }));
    const { model } = fakeModel(() => ({
      calls: [
        { id: "1", name: "save_memory", input: { changes: [{ action: "explode" }] } },
        { id: "2", name: "save_memory", input: { changes: seven } },
      ],
      replay: [],
    }));
    const learner = new Learner({ book, model: () => model, enabled: () => true });
    learner.heard({ turnId: "a", question: "lots", lines: [] });
    await learner.flush();
    learner.stop();
    expect(book.facts().filter((f) => f.file === "work")).toHaveLength(6);
    expect(readdirSync(book.dir)).toContain("notes");
  });
});
