import { mkdtempSync, readFileSync, rmSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { it, expect } from "vitest";
import { rowFor } from "../src/abilities/jobs.ts";
import { JobManager } from "../src/jobs/manager.ts";
import { JobStore } from "../src/jobs/store.ts";
import { codingRobot } from "../src/robots/coding.ts";
import type { ChatModel } from "../src/models/types.ts";

// Exercise the real queue, repository setup, file tools and dock messages.
// Only model output is scripted. No account, coding CLI or user projects.
it("keeps two concurrent builds and their output buttons separate", async () => {
  const dir = mkdtempSync(join(tmpdir(), "mitra-pair-"));
  try {
    const store = new JobStore(join(dir, "jobs"));
    const apiModel = (): ChatModel => {
      let written = false;
      return { async *stream({ messages }) {
        const page = JSON.stringify(messages).includes("Toothbrush");
        if (!written) {
          written = true;
          yield { calls: [{id:"first", name:"write_file", input: {
            path: page ? "index.html" : "login.test.js",
            content: page ? "<h1>Toothbrush</h1>" : "export const loginCheck = true;",
          }}], replay: null };
        } else {
          yield { calls: [{id:"last", name:"finish", input:{summary: page ? "Page ready" : "Test written"}}], replay:null };
        }
      }};
    };
    const coding = codingRobot({ jobFolder: id => join(dir,id), apiModel });
    const manager = new JobManager({ store, robots:{ coding, research:coding, files:coding } });
    const start = (name:string) => manager.start({
      name, brief:name, kind:"coding", fresh:true, runner:"api", place:mkdtempSync(join(dir,"project-")),
    });
    const a = start("Toothbrush landing page");
    const b = start("Write a login test");
    expect(a.robot).not.toBe(b.robot);
    expect(manager.list().filter(job => job.state === "running")).toHaveLength(2);
    await new Promise<void>(resolve => {
      manager.onChange(jobs => {
        if (jobs.every(j => j.state === "done" || j.state === "failed")) resolve();
      });
    });
    const first = rowFor(manager.get(a.id)!);
    const second = rowFor(manager.get(b.id)!);
    expect(first.state).toBe("done");
    expect(second.state).toBe("done");
    expect(first.buttons).toContain("view");
    expect(second.buttons).not.toContain("view");
    expect(readFileSync(join(a.place!, "index.html"),"utf8")).toContain("Toothbrush");
    expect(readFileSync(join(b.place!, "login.test.js"),"utf8")).toContain("loginCheck");
  } finally {
    rmSync(dir, {recursive:true,force:true});
  }
}, 20000);
