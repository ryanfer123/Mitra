// Tests for the tidying robot, with a fake model and a made-up Desktop: it shows its plan first, moves
// only after a yes, plans again with other words, and never sees more than file names.
import { existsSync, mkdirSync, mkdtempSync, readdirSync, utimesSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { describe, expect, it } from "vitest";
import type { Job, Outcome, RobotTools } from "../src/jobs/types.ts";
import type { ChatMessage, ChatModel, ToolCalls } from "../src/models/types.ts";
import { describePlan, filesRobot, readAnswer } from "../src/robots/files.ts";
import { undoMoves } from "../src/robots/moves.ts";

const plan = (folders: { name: string; files: number[] }[]): ToolCalls => ({ calls: [{ id: "p", name: "plan", input: { folders } }], replay: null });

function setup(files = ["IMG_1.png", "IMG_2.png", "invoice-march.pdf", "notes.txt"]) {
  const root = mkdtempSync(join(tmpdir(), "home-"));
  const desktop = join(root, "Desktop");
  mkdirSync(join(desktop, "readflow", ".git"), { recursive: true });
  const old = new Date(Date.now() - 3_600_000);
  for (const name of files) {
    writeFileSync(join(desktop, name), name);
    utimesSync(join(desktop, name), old, old);
  }
  const jobs = mkdtempSync(join(tmpdir(), "jobs-"));
  const asked: ChatMessage[][] = [];
  const replies: ToolCalls[] = [];
  const model: ChatModel = {
    async *stream({ messages }) {
      asked.push(messages);
      const reply = replies.shift();
      if (reply) yield reply;
    },
  };
  const robot = filesRobot({ model: () => model, jobFolder: (id) => join(jobs, id), places: [desktop] });
  const job: Job = {
    id: "job-1", kind: "files", name: "Clean up desktop", robot: "Kiwi", color: 5, brief: "Clean up my desktop", place: desktop,
    state: "running", answers: [], unread: false, createdAt: "", updatedAt: "",
  };
  const tools: RobotTools = { signal: new AbortController().signal, progress() {}, log() {}, save() {} };
  /** Carry the job on as the manager would: with the question's memory and the user's answer. */
  const answer = (asked: Outcome, words: string) => {
    if (asked.kind !== "question") throw new Error("expected a question");
    job.memory = asked.memory;
    job.answers.push(words);
    return robot.run(job, words, tools);
  };
  return { desktop, jobs, robot, job, tools, replies, asked, answer };
}

describe("the tidying robot", () => {
  it("shows its plan first and moves nothing until the user says yes", async () => {
    const t = setup();
    t.replies.push(plan([{ name: "Screenshots", files: [1, 2] }, { name: "Invoices", files: [3] }]));
    const first = await t.robot.run(t.job, undefined, t.tools);
    expect(first).toMatchObject({
      kind: "question",
      question: { text: "Move 3 files into 2 folders: Screenshots 2, Invoices 1? Nothing is deleted, and Undo puts them back.", options: ["Go ahead", "Cancel"] },
    });
    expect(readdirSync(t.desktop).sort()).toEqual(["IMG_1.png", "IMG_2.png", "invoice-march.pdf", "notes.txt", "readflow"]);

    const done = await t.answer(first, "Go ahead");
    expect(done).toEqual({ kind: "done", result: { summary: "3 files sorted into 2 folders. Folders and projects weren't touched.", moved: 3 } });
    expect(readdirSync(t.desktop).sort()).toEqual(["Invoices", "Screenshots", "notes.txt", "readflow"]);
    expect(readdirSync(join(t.desktop, "Screenshots")).sort()).toEqual(["IMG_1.png", "IMG_2.png"]);

    // The dock's Undo button runs the journal backwards.
    expect(undoMoves(join(t.jobs, "job-1", "moves.jsonl"))).toEqual({ back: 3, left: [] });
    expect(readdirSync(t.desktop).sort()).toEqual(["IMG_1.png", "IMG_2.png", "invoice-march.pdf", "notes.txt", "readflow"]);
  });

  it("only sends names, kinds and dates to the AI, never projects or contents", async () => {
    const t = setup();
    t.replies.push(plan([{ name: "Screenshots", files: [1] }]));
    await t.robot.run(t.job, undefined, t.tools);
    const sent = JSON.stringify(t.asked[0]);
    expect(sent).toContain("1. IMG_1.png (screenshot or image, ");
    expect(sent).toContain("There are no folders here yet."); // readflow is a code project, not a folder to fill
    expect(sent).not.toContain("readflow");
    expect(sent).not.toContain("contents");
  });

  it("never puts files into a code project or a document package, even when the plan says so", async () => {
    const t = setup();
    mkdirSync(join(t.desktop, "Essay.rtfd"));
    t.replies.push(plan([{ name: "readflow", files: [1] }, { name: "Essay.rtfd", files: [2] }, { name: "Screenshots", files: [3] }]));
    const first = await t.robot.run(t.job, undefined, t.tools);
    await t.answer(first, "Go ahead");
    expect(readdirSync(join(t.desktop, "readflow"))).toEqual([".git"]);
    expect(readdirSync(join(t.desktop, "Essay.rtfd"))).toEqual([]);
    expect(readdirSync(join(t.desktop, "Screenshots"))).toEqual(["invoice-march.pdf"]);
  });

  it("leaves everything alone on Cancel", async () => {
    const t = setup();
    t.replies.push(plan([{ name: "Screenshots", files: [1, 2] }]));
    const done = await t.answer(await t.robot.run(t.job, undefined, t.tools), "Cancel");
    expect(done).toEqual({ kind: "done", result: { summary: "Left everything where it was. Nothing was moved." } });
    expect(existsSync(join(t.desktop, "Screenshots"))).toBe(false);
  });

  it("plans again when the user asks for something else, with their words", async () => {
    const t = setup();
    t.replies.push(plan([{ name: "Screenshots", files: [1, 2] }, { name: "Docs", files: [3, 4] }]));
    t.replies.push(plan([{ name: "Screenshots", files: [1, 2] }]));
    const again = await t.answer(await t.robot.run(t.job, undefined, t.tools), "only the screenshots please");
    expect(again).toMatchObject({ kind: "question", question: { text: expect.stringContaining("Move 2 files into 1 folder: Screenshots 2?") } });
    expect(JSON.stringify(t.asked[1])).toContain("only the screenshots please");
  });

  it("refuses a folder outside the Desktop, Downloads and Documents", async () => {
    const t = setup();
    const outcome = await t.robot.run({ ...t.job, place: tmpdir() }, undefined, t.tools);
    expect(outcome).toEqual({ kind: "failed", problem: "I can only tidy the Desktop, Downloads and Documents, and folders inside them." });
  });

  it("says so when there is nothing to sort, without asking the AI", async () => {
    const t = setup([]);
    expect(await t.robot.run(t.job, undefined, t.tools)).toMatchObject({ kind: "done" });
    expect(t.asked).toEqual([]);
  });
});

describe("the plan as a question", () => {
  it("fits in 200 characters however many folders there are", () => {
    const moves = Array.from({ length: 40 }, (_, i) => ({ name: `f${i}`, folder: `A rather long folder name ${i % 12}` }));
    const text = describePlan(moves, 7);
    expect(text.length).toBeLessThanOrEqual(200);
    expect(text).toMatch(/^Move 40 files into 12 folders: .*, and more\? Nothing is deleted/);
  });
});

describe("reading the answer to the plan", () => {
  it("takes a plain yes or no, and anything more as a change of plan", () => {
    for (const yes of ["Go ahead", "yes", "Yes please.", "ok do it", "sure", "go", "Go!"]) expect(readAnswer(yes)).toBe("yes");
    for (const no of ["Cancel", "no", "No thanks", "leave it", "never mind"]) expect(readAnswer(no)).toBe("no");
    for (const notYes of ["ok stop", "okay no", "great, no wait", "go away", "sure, hold on"]) expect(readAnswer(notYes)).not.toBe("yes");
    for (const change of ["sure, but leave the PDFs", "yes but only screenshots", "no, put photos in their own folder", "keep the invoices out", "yes, and group the school files by subject please"])
      expect(readAnswer(change)).toBe("change");
  });

  it("fails, and never says 'done', when the job isn't about sorting", async () => {
    const t = setup();
    t.replies.push({ calls: [{ id: "n", name: "not_sorting", input: {} }], replay: null });
    expect(await t.robot.run({ ...t.job, brief: "Create a landing page" }, undefined, t.tools)).toMatchObject({ kind: "failed", problem: expect.stringContaining("only sort files") });
  });
});
