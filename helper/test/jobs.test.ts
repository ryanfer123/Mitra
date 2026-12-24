// Tests for the main agent's robot tools: finding a project by name, and the dock's rows.
import { existsSync, mkdirSync, mkdtempSync, realpathSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { describe, expect, it } from "vitest";
import { toTool } from "../src/abilities/index.ts";
import { buttonsFor, documentPlace, findProject, jobAbilities, newPlaceFor, rowFor, tidyFolder } from "../src/abilities/jobs.ts";
import type { JobManager } from "../src/jobs/manager.ts";
import type { Job } from "../src/jobs/types.ts";

function places() {
  const home = mkdtempSync(join(tmpdir(), "home-"));
  for (const project of ["Desktop/readflow", "Desktop/mitra", "Documents/work/mitra-site", "Desktop/notes"]) {
    mkdirSync(join(home, project), { recursive: true });
    if (!project.endsWith("notes")) mkdirSync(join(home, project, ".git"));
  }
  return [join(home, "Desktop"), join(home, "Documents")];
}

const job = (change: Partial<Job>): Job => ({
  id: "j1", kind: "coding", name: "Fix it", robot: "Mochi", color: 0, brief: "", state: "running",
  answers: [], unread: false, createdAt: "", updatedAt: "", ...change,
});

it("start_job has no optional fields, because GPT-6 Luna gets stuck in them, but still works without them", () => {
  const start = jobAbilities({} as JobManager).find((a) => a.name === "start_job")!;
  const { properties, required } = toTool(start).parameters as { properties: object; required: string[] };
  expect([...required].sort()).toEqual(Object.keys(properties).sort());
  expect(start.input.parse({ kind: "research", name: "Monitors", brief: "Find some" })).toMatchObject({ project: "", folder: "" });
});

describe("finding a project", () => {
  it("by its spoken name, also two folders deep, and exact names win", () => {
    const where = places();
    expect(findProject("read flow", where)).toEqual({ path: expect.stringMatching(/Desktop\/readflow$/) });
    expect(findProject("mitra", where)).toEqual({ path: expect.stringMatching(/Desktop\/mitra$/) });
    expect(findProject("mitra-site", where)).toEqual({ path: expect.stringMatching(/work\/mitra-site$/) });
  });
  it("not a folder without Git, and nothing for an unknown name", () => {
    const where = places();
    expect(findProject("notes", where)).toEqual({ none: true });
    expect(findProject("photoshop", where)).toEqual({ none: true });
  });
});

describe("rows in the dock", () => {
  it("offers Merge only for a coding job that changed something and isn't merged yet", () => {
    const finished = job({ state: "done", copy: { path: "/c", branch: "b", base: "x" }, result: { summary: "Done.", changes: { files: 2, added: 5, removed: 1 }, test: { command: "npm test", passed: true } } });
    expect(buttonsFor(finished)).toEqual(["merge", "open", "dismiss"]);
    expect(rowFor(finished).line).toBe("Finished · 2 files changed · tests passed");
    expect(buttonsFor({ ...finished, merged: "main" })).toEqual(["dismiss"]);
    expect(rowFor({ ...finished, merged: "main" }).line).toBe("Merged into main");
  });
  it("says what a running or waiting robot is doing", () => {
    expect(rowFor(job({ progress: "Editing Login.tsx" })).line).toBe("Editing Login.tsx");
    expect(rowFor(job({ state: "question", question: { text: "Which bug?", options: [] } }))).toMatchObject({ line: "Needs you", buttons: ["stop"] });
    expect(buttonsFor(job({ state: "failed" }))).toEqual(["retry", "dismiss"]);
  });
});

describe("answering a robot through the main agent", () => {
  function manager(jobs: Job[]) {
    const answered: [string, string][] = [];
    const fake = {
      list: () => jobs,
      answer: (id: string, text: string) => (answered.push([id, text]), jobs.find((j) => j.id === id)?.state === "question"),
      stop: () => true,
    } as unknown as JobManager;
    const answer = jobAbilities(fake).find((a) => a.name === "answer_robot")!;
    const run = (input: { robot: string; answer: string }, question = "") =>
      answer.run(input, { signal: new AbortController().signal, turnId: "t", question } as never);
    return { answered, run };
  }

  it("moves files only on the user's own yes, never on one the AI wrote", async () => {
    const m = manager([job({ id: "f", kind: "files", robot: "Kiwi", name: "Tidy desktop", state: "question", question: { text: "Go ahead?", options: [] } })]);
    expect(await m.run({ robot: "kiwi", answer: "Go ahead" }, "what's on my desktop?")).toContain("only the user can say yes");
    expect(await m.run({ robot: "kiwi", answer: "Go ahead" }, "ok wait")).toContain("only the user can say yes");
    expect(m.answered).toEqual([]);
    expect(await m.run({ robot: "kiwi", answer: "Go ahead" }, "tell Kiwi to go ahead")).toBe("Told Kiwi. It carries on now.");
    expect(await m.run({ robot: "kiwi", answer: "leave the PDFs out" }, "leave the PDFs out")).toBe("Told Kiwi. It carries on now.");
  });

  it("finds the waiting robot by its name or its job, and passes the words on", async () => {
    const m = manager([
      job({ id: "a", robot: "Nova", name: "Find monitors", state: "question", question: { text: "Which size?", options: [] } }),
      job({ id: "b", robot: "Mochi", name: "Fix it", state: "running" }),
    ]);
    expect(await m.run({ robot: "nova", answer: "27 inch" })).toBe("Told Nova. It carries on now.");
    expect(await m.run({ robot: "monitors", answer: "32 inch" })).toBe("Told Nova. It carries on now.");
    expect(m.answered).toEqual([["a", "27 inch"], ["a", "32 inch"]]);
  });

  it("never answers a robot that isn't asking", async () => {
    const m = manager([job({ id: "b", robot: "Mochi", state: "running" })]);
    expect(await m.run({ robot: "Mochi", answer: "yes" })).toContain("No robot with that name is waiting");
    expect(m.answered).toEqual([]);
  });
});

describe("tidying jobs", () => {
  it("offer Undo once they moved something, until it is undone", () => {
    const tidied = job({ kind: "files", state: "done", result: { summary: "3 files sorted.", moved: 3 } });
    expect(rowFor(tidied)).toMatchObject({ line: "Finished · 3 files sorted", buttons: ["undo", "dismiss"] });
    expect(rowFor({ ...tidied, undone: { back: 3, left: [] } })).toMatchObject({ line: "Put everything back", buttons: ["dismiss"] });
    expect(rowFor({ ...tidied, undone: { back: 2, left: ["a.png"] } }).line).toBe("Put 2 back · 1 couldn't go back");
    expect(buttonsFor(job({ kind: "files", state: "done", result: { summary: "Nothing to do." } }))).toEqual(["dismiss"]);
  });

  it("find the folder from a spoken name", () => {
    expect(tidyFolder(undefined, "/Users/j")).toBe("/Users/j/Desktop");
    expect(tidyFolder("my downloads", "/Users/j")).toBe("/Users/j/Downloads");
    expect(tidyFolder("Documents folder", "/Users/j")).toBe("/Users/j/Documents");
    expect(tidyFolder("~/Desktop/Screens", "/Users/j")).toBe("/Users/j/Desktop/Screens");
    expect(tidyFolder("Desktop/Screens", "/Users/j")).toBe("/Users/j/Desktop/Screens");
  });
});

describe("making something new", () => {
  function starter() {
    const desktop = join(realpathSync(mkdtempSync(join(tmpdir(), "home-"))), "Desktop");
    mkdirSync(desktop);
    const started: Record<string, unknown>[] = [];
    const fake = { start: (input: Record<string, unknown>) => (started.push(input), job({ robot: "Mochi" })) } as unknown as JobManager;
    const start = jobAbilities(fake, [desktop], [desktop]).find((a) => a.name === "start_job")!;
    const run = (input: object) => start.run(start.input.parse({ brief: "Build it", ...input }), { signal: new AbortController().signal, turnId: "t" } as never);
    return { desktop, started, run };
  }

  it("makes a new folder for a new project, and never reuses one that exists", async () => {
    const t = starter();
    expect(await t.run({ kind: "coding", name: "Toothbrush page", folder: join(t.desktop, "Toothbrush") })).toContain("builds it in a new folder");
    expect(await t.run({ kind: "coding", name: "Toothbrush page", folder: join(t.desktop, "Toothbrush") })).toContain("Toothbrush 2");
    // Only "the Desktop" was said: the job's name becomes the folder's name.
    await t.run({ kind: "coding", name: "Toothbrush page", folder: t.desktop });
    expect(t.started.map((s) => s.place)).toEqual(["Toothbrush", "Toothbrush 2", "Toothbrush page"].map((n) => join(t.desktop, n)));
    expect(t.started.every((s) => s.fresh === true && existsSync(s.place as string))).toBe(true);
  });

  it("starts no coding robot when Claude Code can't work, and says why", async () => {
    const desktop = join(realpathSync(mkdtempSync(join(tmpdir(), "home-"))), "Desktop");
    mkdirSync(desktop);
    const started: unknown[] = [];
    const fake = { start: (input: unknown) => (started.push(input), job({ robot: "Mochi" })) } as unknown as JobManager;
    const ready = async () => "Claude Code isn't signed in on this Mac.";
    const start = jobAbilities(fake, [desktop], [desktop], ready).find((a) => a.name === "start_job")!;
    const said = await start.run(start.input.parse({ kind: "coding", name: "Page", folder: desktop, brief: "Build it" }), { signal: new AbortController().signal, turnId: "t" } as never);
    expect(said).toMatch(/^Not done: Claude Code isn't signed in/);
    expect(started).toEqual([]);
    expect(existsSync(join(desktop, "Page"))).toBe(false); // no empty folder left behind
  });

  it("only on the Desktop, in Documents or in Downloads", async () => {
    const t = starter();
    expect(await t.run({ kind: "coding", name: "Sneaky", folder: join(t.desktop, "../../elsewhere/x") })).toContain("Not done: New projects can only go");
    expect(t.started).toEqual([]);
  });

  it("tells the AI how to make something new when a project isn't found", async () => {
    expect(await starter().run({ kind: "coding", name: "Page", project: "toothbrush" })).toContain("project empty and the new folder");
  });

  it("understands how people name places", () => {
    expect(tidyFolder("desktop/Screens", "/Users/j")).toBe("/Users/j/Desktop/Screens");
    expect(newPlaceFor("", "/Users/j")).toBe("/Users/j/Desktop");
    expect(newPlaceFor("Toothbrush", "/Users/j")).toBe("/Users/j/Desktop/Toothbrush");
    expect(newPlaceFor("Documents/Toothbrush", "/Users/j")).toBe("/Users/j/Documents/Toothbrush");
    const home = mkdtempSync(join(tmpdir(), "home-"));
    mkdirSync(join(home, "Desktop"));
    mkdirSync(join(home, "Documents"));
    expect(documentPlace("Documents/Cars.docx", home)).toBe(join(home, "Documents"));
    expect(documentPlace("a folder that isn't there", home)).toBe(join(home, "Desktop"));
  });

  it("rows say what was made, and offer to open it", () => {
    const built = job({ state: "done", fresh: true, place: "/x/Desktop/Toothbrush", result: { summary: "Built.", file: "/x/Desktop/Toothbrush/index.html", changes: { files: 3, added: 9, removed: 0 } }, copy: { path: "/x", branch: "main", base: "b" } });
    expect(rowFor(built)).toMatchObject({ line: "Built in Toothbrush", buttons: ["view", "open", "reveal", "dismiss"], place: "Desktop › Toothbrush" });
    const written = job({ kind: "research", state: "done", saveTo: "/x/Desktop", result: { summary: "Found.", file: "/x/Desktop/Cars.docx" } });
    expect(rowFor(written)).toMatchObject({ line: "Saved Cars.docx", buttons: ["view", "reveal", "dismiss"] });
    expect(rowFor({ ...written, result: { summary: "Found.", notSaved: true } })).toMatchObject({ line: "Finished · couldn't save the document", buttons: ["dismiss"] });
  });
});
