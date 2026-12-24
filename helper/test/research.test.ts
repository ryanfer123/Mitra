// Tests for Mitra's own background agent, with a fake model that follows a script.
import { describe, expect, it } from "vitest";
import { z } from "zod";
import type { Ability } from "../src/abilities/types.ts";
import type { Job, RobotTools } from "../src/jobs/types.ts";
import type { ChatMessage, ChatModel, ToolCalls } from "../src/models/types.ts";
import { researchRobot } from "../src/robots/research.ts";

const call = (id: string, name: string, input: unknown): ToolCalls => ({ calls: [{ id, name, input }], replay: null });

function scriptedModel(replies: (string | ToolCalls)[][]) {
  const seen: ChatMessage[][] = [];
  const model: ChatModel = {
    async *stream({ messages }) {
      seen.push(structuredClone(messages));
      for (const piece of replies.shift() ?? []) yield piece;
    },
  };
  return { model, seen };
}

const search: Ability<{ query: string }> = {
  name: "search_web", description: "Search.", input: z.object({ query: z.string() }), rules: "",
  async run(_input, { results }) {
    return results.forModel(results.add([{ kind: "web", title: "Monitor review", source: "Example", text: "Good.", url: "https://example.com/review" }]));
  },
};

const job = (memory?: string): Job => ({
  id: "job-123456", kind: "research", name: "Monitors", robot: "Nova", color: 1, brief: "Best monitor under 30,000.",
  state: "running", answers: [], unread: false, createdAt: "", updatedAt: "", ...(memory ? { memory } : {}),
});
const tools = (): RobotTools => ({ signal: new AbortController().signal, progress() {}, log() {}, save() {} });

describe("the research robot", () => {
  it("looks things up, then finishes with sources it really found", async () => {
    const { model } = scriptedModel([
      [call("c1", "search_web", { query: "monitors" })],
      [call("c2", "finish", { summary: "The Dell S2725QS is the best pick.", sources: [1, 99] })],
    ]);
    const robot = researchRobot({ model: () => model, abilities: [search] });
    const outcome = await robot.run(job(), undefined, tools());
    expect(outcome).toEqual({
      kind: "done",
      result: { summary: "The Dell S2725QS is the best pick.", sources: [{ title: "Monitor review", url: "https://example.com/review" }] },
    });
  });

  it("asks one question, and carries on from where it stopped with the answer", async () => {
    const first = scriptedModel([
      [call("c1", "search_web", { query: "monitors" })],
      [call("c2", "ask_user", { question: "27 or 32 inch?", options: ["27 inch", "32 inch"] })],
    ]);
    const robot = researchRobot({ model: () => first.model, abilities: [search] });
    const asked = await robot.run(job(), undefined, tools());
    expect(asked.kind).toBe("question");
    if (asked.kind !== "question") return;
    expect(asked.question).toEqual({ text: "27 or 32 inch?", options: ["27 inch", "32 inch"] });

    const second = scriptedModel([[call("c3", "finish", { summary: "Get the 32 inch.", sources: [1] })]]);
    const again = researchRobot({ model: () => second.model, abilities: [search] });
    const outcome = await again.run(job(asked.memory), "32 inch", tools());
    const last = second.seen[0]!.at(-1)!;
    expect(last).toMatchObject({ role: "tools", results: [{ id: "c2", text: "The user answered: 32 inch" }] });
    expect(outcome).toEqual({ kind: "done", result: { summary: "Get the 32 inch.", sources: [{ title: "Monitor review", url: "https://example.com/review" }] } });
  });

  describe("when the user wants a document", () => {
    const wants = (): Job => ({ ...job(), saveTo: "/made/up/Desktop" });
    const text = "# Monitors\n\n" + "A useful report about monitors. ".repeat(10);

    it("is done only once the document is saved, and asks again when the AI forgets to write it", async () => {
      const { model, seen } = scriptedModel([
        [call("c1", "finish", { summary: "Get the Dell.", sources: [] })],
        [call("c2", "finish", { sources: [], summary: "Get the Dell.", document: text })],
      ]);
      const saved: object[] = [];
      const robot = researchRobot({ model: () => model, abilities: [search], save: async (input) => (saved.push(input), { path: "/made/up/Desktop/Monitors.docx" }) });
      expect(await robot.run(wants(), undefined, tools())).toEqual({ kind: "done", result: { summary: "Get the Dell.", file: "/made/up/Desktop/Monitors.docx" } });
      expect(JSON.stringify(seen[1]!.at(-1))).toContain("the whole document");
      expect(saved).toEqual([{ folder: "/made/up/Desktop", name: "Monitors", markdown: text, sources: [] }]);
    });

    it("has only finish left in its last round, so searching too long never loses the document", async () => {
      const offered: string[][] = [];
      const model: ChatModel = {
        async *stream({ tools }) {
          offered.push((tools ?? []).map((tool) => tool.name));
          yield offered.at(-1)!.length > 1
            ? call("s", "search_web", { query: "monitors" })
            : call("f", "finish", { sources: [1], summary: "Get the Dell.", document: `${text} It costs less [49, 79–81]. See [this](https://example.com).` });
        },
      };
      const saved: { markdown: string }[] = [];
      const robot = researchRobot({ model: () => model, abilities: [search], save: async (input) => (saved.push(input), { path: "/made/up/M.docx" }) });
      expect(await robot.run(wants(), undefined, tools())).toMatchObject({ kind: "done", result: { file: "/made/up/M.docx" } });
      expect(offered).toHaveLength(8);
      expect(offered.at(-1)).toEqual(["finish"]);
      expect(saved[0]!.markdown).toContain("It costs less. See [this](https://example.com).");
    });

    it("says so when it can't be saved, and keeps what it found", async () => {
      const { model } = scriptedModel([[call("c1", "finish", { sources: [], summary: "Get the Dell.", document: text })]]);
      const robot = researchRobot({ model: () => model, abilities: [search], save: async () => ({ why: "macOS didn't let me save the document there." }) });
      expect(await robot.run(wants(), undefined, tools())).toEqual({
        kind: "done", result: { summary: "macOS didn't let me save the document there. Here is what I found. Get the Dell.", notSaved: true },
      });
    });
  });
});
