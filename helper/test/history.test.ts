// Tests for the saved conversation and for the ready answers under a question.
import { existsSync, mkdtempSync, statSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { describe, expect, it } from "vitest";
import { closingQuestion, isChoices, readChoices } from "../src/drawing/choices.ts";
import { ConversationStore } from "../src/history/store.ts";

describe("the saved conversation", () => {
  const folder = () => mkdtempSync(join(tmpdir(), "history-"));

  it("survives a restart, newest first, and only the user can read the file", () => {
    const where = folder();
    const store = new ConversationStore(where, () => new Date("2026-12-20T10:00:00Z"));
    store.add({ turnId: "a", question: "Hi", lines: ["Hello.", "How are you?"] });
    store.add({ turnId: "b", question: "Bye", lines: ["See you."] });
    expect(new ConversationStore(where).newest()).toEqual([
      { id: "b", at: "2026-12-20T10:00:00.000Z", question: "Bye", reply: "See you." },
      { id: "a", at: "2026-12-20T10:00:00.000Z", question: "Hi", reply: "Hello. How are you?" },
    ]);
    expect(statSync(join(where, "history.json")).mode & 0o777).toBe(0o600);
  });

  it("corrects an answer the user interrupted, instead of saving it twice", () => {
    const store = new ConversationStore(folder());
    store.add({ turnId: "a", question: "Tell me", lines: ["One.", "Two.", "Three."] });
    store.add({ turnId: "a", question: "Tell me", lines: ["One."] });
    expect(store.newest()).toMatchObject([{ id: "a", reply: "One." }]);
  });

  it("starts empty with a damaged file, and Clear deletes it", () => {
    const where = folder();
    writeFileSync(join(where, "history.json"), '[{"id":');
    const store = new ConversationStore(where);
    expect(store.newest()).toEqual([]);
    store.add({ turnId: "a", question: "Hi", lines: [] });
    store.clear();
    expect(existsSync(join(where, "history.json"))).toBe(false);
    expect(new ConversationStore(where).newest()).toEqual([]);
  });
});

describe("a question's ready answers", () => {
  it("reads at most three short ones", () => {
    expect(readChoices('choices = Choices(["27 inch", "32 inch", "27 inch"])')).toEqual(["27 inch", "32 inch"]);
    expect(readChoices('c = Choices(["a", "b", "c", "d"])')).toEqual(["a", "b", "c"]);
    expect(readChoices("c = Choices(broken)")).toEqual([]);
    expect(isChoices("c = Choices(broken)")).toBe(true);
    expect(isChoices('card = Card("Choices")')).toBe(false);
  });

  it("only counts a question at the very end", () => {
    expect(closingQuestion(["I can help.", "Which size do you want?"])).toBe("Which size do you want?");
    expect(closingQuestion(["Which one? The big one.", "It is on its way."])).toBeUndefined();
    expect(closingQuestion([])).toBeUndefined();
  });
});

it("retains conversation links across restarts and interrupted answers", () => {
  const where = mkdtempSync(join(tmpdir(), "threads-"));
  const store = new ConversationStore(where);
  store.add({ turnId: "a", threadId: "a", question: "Draw water", lines: ["Here."] });
  store.add({ turnId: "b", threadId: "a", question: "Make the oxygen blue", lines: ["Blue.", "Done."] });
  store.add({ turnId: "b", question: "Make the oxygen blue", lines: ["Blue."] });
  store.add({ turnId: "c", threadId: "c", question: "Change the time", lines: [] });
  expect(new ConversationStore(where).newest()).toMatchObject([
    { id: "c", threadId: "c" }, { id: "b", threadId: "a", reply: "Blue." }, { id: "a", threadId: "a" },
  ]);
});
