// Tests for the coding robot and its project copies: real Git in temporary folders, and a fake
// `claude` program that prints saved events.
import { execFileSync } from "node:child_process";
import { chmodSync, existsSync, mkdirSync, mkdtempSync, readFileSync, writeFileSync } from "node:fs";
import { tmpdir, userInfo } from "node:os";
import { join } from "node:path";
import { describe, expect, it } from "vitest";
import type { Job, RobotTools } from "../src/jobs/types.ts";
import { claudeArguments, claudeReadiness, codexArguments, codingRobot, describeTool, finalAnswer, pickCliOrder, readCodexEvents, readEvents, testEvidence } from "../src/robots/coding.ts";
import { safeProjectPath } from "../src/robots/apiCoding.ts";
import type { ChatModel } from "../src/models/types.ts";
import { branchFor, makeCopy, merge } from "../src/robots/projectCopy.ts";

const run = (folder: string, ...args: string[]) => execFileSync("git", ["-C", folder, ...args], { encoding: "utf8" });

function project(): string {
  const folder = mkdtempSync(join(tmpdir(), "proj-"));
  run(folder, "init", "--quiet", "-b", "main");
  run(folder, "config", "user.name", "Jai Bhasin");
  run(folder, "config", "user.email", "jai@example.com");
  writeFileSync(join(folder, "app.txt"), "hello\n");
  run(folder, "add", ".");
  run(folder, "commit", "--quiet", "-m", "first");
  return folder;
}

const tools = (progress: string[] = []): RobotTools => ({
  signal: new AbortController().signal, progress: (t) => progress.push(t), log() {}, save() {},
});

describe("project copies", () => {
  it("copies without the uncommitted work, on its own branch, with the project's name", async () => {
    const original = project();
    writeFileSync(join(original, "draft.txt"), "not committed\n");
    const jobDir = mkdtempSync(join(tmpdir(), "job-"));
    const copy = await makeCopy(original, jobDir, "Fix the login bug");
    expect(copy.branch).toBe("mitra/fix-the-login-bug");
    expect(copy.leftOut).toBe(1);
    expect(existsSync(join(copy.path, "draft.txt"))).toBe(false);
    expect(run(copy.path, "remote").trim()).toBe("");
    expect(run(copy.path, "config", "user.name").trim()).toBe("Jai Bhasin");
  });

  it("merges into the current branch and leaves unrelated uncommitted work alone", async () => {
    const original = project();
    const jobDir = mkdtempSync(join(tmpdir(), "job-"));
    const copy = await makeCopy(original, jobDir, "Add a line");
    writeFileSync(join(copy.path, "new.txt"), "from the robot\n");
    run(copy.path, "add", ".");
    run(copy.path, "commit", "--quiet", "-m", "add new");
    writeFileSync(join(original, "mine.txt"), "my own work\n");
    expect(await merge(original, copy.path, copy.branch, "Add a line")).toEqual({ merged: true, into: "main" });
    expect(readFileSync(join(original, "new.txt"), "utf8")).toBe("from the robot\n");
    expect(readFileSync(join(original, "mine.txt"), "utf8")).toBe("my own work\n");
  });

  it("undoes a merge with a conflict, so the project is as it was", async () => {
    const original = project();
    const jobDir = mkdtempSync(join(tmpdir(), "job-"));
    const copy = await makeCopy(original, jobDir, "Change hello");
    writeFileSync(join(copy.path, "app.txt"), "robot\n");
    run(copy.path, "commit", "--quiet", "-am", "robot change");
    writeFileSync(join(original, "app.txt"), "mine\n");
    run(original, "commit", "--quiet", "-am", "my change");
    const result = await merge(original, copy.path, copy.branch, "Change hello");
    expect(result.merged).toBe(false);
    expect(readFileSync(join(original, "app.txt"), "utf8")).toBe("mine\n");
    expect(run(original, "status", "--porcelain").trim()).toBe("");
  });

  it("refuses a folder that isn't a Git project", async () => {
    await expect(makeCopy(mkdtempSync(join(tmpdir(), "plain-")), mkdtempSync(join(tmpdir(), "job-")), "x")).rejects.toThrow("isn't a Git project");
  });

  it("makes safe branch names", () => {
    expect(branchFor("Fix ../../etc; rm -rf")).toBe("mitra/fix-etc-rm-rf");
  });
});

describe("reading Claude Code", () => {
  async function* lines(...events: object[]) {
    for (const event of events) yield JSON.stringify(event);
  }
  const tool = (id: string, name: string, input: object) => ({ type: "assistant", message: { content: [{ type: "tool_use", id, name, input }] } });
  const result = (id: string, isError = false) => ({ type: "user", message: { content: [{ type: "tool_result", tool_use_id: id, is_error: isError }] } });

  it("says what it is doing in plain words, and keeps the evidence", async () => {
    const progress: string[] = [];
    const record = await readEvents(
      lines(
        { type: "system", subtype: "init", session_id: "s1" },
        tool("a", "Read", { file_path: "/p/Login.tsx" }),
        tool("b", "Edit", { file_path: "/p/Login.tsx" }),
        tool("c", "Bash", { command: "npm test" }),
        result("c"),
        { type: "result", subtype: "success", result: 'Fixed.\n{"status": "done", "summary": "Fixed the crash.", "testCommand": "npm test"}', session_id: "s1" },
      ),
      (t) => progress.push(t),
    );
    expect(progress).toEqual(["Reading the code", "Editing Login.tsx", "Running the tests"]);
    expect(record.session).toBe("s1");
    expect(finalAnswer(record.final)).toMatchObject({ status: "done", summary: "Fixed the crash.", testCommand: "npm test" });
    expect(testEvidence(record, "npm test")).toEqual({ command: "npm test", passed: true });
  });

  it("doesn't count tests that ran before the last edit, or failed", async () => {
    const before = await readEvents(lines(tool("c", "Bash", { command: "npm test" }), result("c"), tool("e", "Edit", { file_path: "/p/a.ts" })), () => {});
    expect(testEvidence(before, "npm test")?.passed).toBe(false);
    const failing = await readEvents(lines(tool("c", "Bash", { command: "npm test" }), result("c", true)), () => {});
    expect(testEvidence(failing, "npm test")?.passed).toBe(false);
    expect(testEvidence(failing, "pytest")).toBeUndefined();
  });

  it("doesn't count a test run piped or chained so its exit code is lost", async () => {
    for (const command of ["npm test 2>&1 | tail -20", "npm test; echo done", "npm test || true"]) {
      const record = await readEvents(lines(tool("c", "Bash", { command }), result("c")), () => {});
      expect(testEvidence(record, "npm test")?.passed).toBe(false);
    }
    const chained = await readEvents(lines(tool("c", "Bash", { command: "cd app && npm test" }), result("c")), () => {});
    expect(testEvidence(chained, "npm test")?.passed).toBe(true);
  });

  it("reads the final line inside a code fence or with a space before status", () => {
    expect(finalAnswer('All done.\n```json\n{"status":"done","summary":"Fixed it."}\n```')).toMatchObject({ status: "done", summary: "Fixed it." });
    expect(finalAnswer('Done.\n{ "status": "question", "summary": "", "question": "Which one?" }')).toMatchObject({ status: "question", question: "Which one?" });
    expect(finalAnswer("No JSON here.")).toBeUndefined();
  });

  it("lets Claude Code build, test, install and read docs, but never push, publish or act in the user's name", () => {
    const args = claudeArguments({ model: "sonnet" });
    const from = args.indexOf("--disallowedTools") + 1;
    const never = args.slice(from, args.indexOf("--model"));
    for (const rule of ["Bash(git push:*)", "Bash(gh pr create:*)", "Bash(npm publish:*)", "Bash(sudo:*)", "Bash(osascript:*)", "Read(~/.ssh/**)"]) {
      expect(never).toContain(rule);
    }
    // What ordinary coding needs stays open.
    for (const open of ["WebFetch", "WebSearch", "Bash(curl:*)", "Bash(gh:*)", "Bash(git:*)", "Bash(npm:*)"]) expect(never).not.toContain(open);
    expect(args[args.indexOf("--allowedTools") + 1]).toContain("Bash");
    expect(never.some((r) => r.includes(","))).toBe(false);
    expect(args).not.toContain("--settings"); // the sandbox is off unless asked for
  });

  it("can still run Claude Code in its sandbox when asked", () => {
    const args = claudeArguments({ model: "sonnet", sandbox: true });
    expect(JSON.parse(args[args.indexOf("--settings") + 1]!).sandbox.enabled).toBe(true);
  });

  it("names tools in plain words", () => {
    expect(describeTool("Bash", { command: "swift test" })).toBe("Running the tests");
    expect(describeTool("Bash", { command: "python3 -m unittest test_convert" })).toBe("Running the tests");
    expect(describeTool("Grep", {})).toBe("Reading the code");
  });
});

describe("when Claude Code isn't signed in", () => {
  it("the robot says so plainly instead of blaming the limit", async () => {
    const fake = join(mkdtempSync(join(tmpdir(), "bin-")), "claude");
    // What Claude Code really prints when it has no sign-in (seen on 20 December 2026).
    writeFileSync(
      fake,
      `#!/bin/sh
cat > /dev/null
echo '{"type":"system","subtype":"init","session_id":"s1"}'
echo '{"type":"result","subtype":"success","is_error":true,"session_id":"s1","result":"Not logged in · Please run /login"}'
`,
    );
    chmodSync(fake, 0o755);
    const robot = codingRobot({ jobFolder: () => tmpdir(), claudePlaces: [fake] });
    const place = mkdtempSync(join(tmpdir(), "new-"));
    const outcome = await robot.run({ id: "job-abcdeh", name: "X", brief: "Make it.", place, fresh: true, answers: [] } as unknown as Job, undefined, tools());
    expect(outcome).toEqual({ kind: "failed", problem: expect.stringContaining("isn't signed in") });
  });

  it("is found out before a robot starts, and a yes is remembered", async () => {
    const fake = join(mkdtempSync(join(tmpdir(), "bin-")), "claude");
    writeFileSync(fake, "#!/bin/sh\n");
    let asked = 0;
    let answer = '{"loggedIn": false}';
    const ready = claudeReadiness({ claudePlaces: [fake], ask: async () => (asked++, answer) });
    expect(await ready()).toMatch(/isn't signed in/);
    answer = '{"loggedIn": true}';
    expect(await ready()).toBeUndefined();
    expect(await ready()).toBeUndefined();
    expect(asked).toBe(2);
    expect(await claudeReadiness({ claudePlaces: ["/nowhere/claude"] })()).toMatch(/isn't installed/);
  });

  it("tells Claude Code the Mac user's name even when the app started the helper without one", async () => {
    // Claude Code looks up its saved sign-in under this name. Without it, it says "not signed in".
    const before = process.env.USER;
    delete process.env.USER;
    try {
      const fake = join(mkdtempSync(join(tmpdir(), "bin-")), "claude");
      writeFileSync(fake, "");
      let given: string | undefined;
      await claudeReadiness({ claudePlaces: [fake], ask: async (_claude, env) => ((given = env.USER), '{"loggedIn": true}') })();
      expect(given).toBe(userInfo().username);
    } finally {
      if (before !== undefined) process.env.USER = before;
    }
  });
});

describe("the coding robot with a fake claude", () => {
  it("works on a copy, commits what is left, and reports the changes", async () => {
    const original = project();
    const bin = mkdtempSync(join(tmpdir(), "bin-"));
    const fake = join(bin, "claude");
    // Writes a file in the copy (its working folder), then prints the events Claude Code would.
    writeFileSync(
      fake,
      `#!/bin/sh
cat > /dev/null
echo "fixed" > fix.txt
echo '{"type":"system","subtype":"init","session_id":"s9"}'
echo '{"type":"assistant","message":{"content":[{"type":"tool_use","id":"w","name":"Write","input":{"file_path":"fix.txt"}}]}}'
echo '{"type":"result","subtype":"success","session_id":"s9","result":"Done. {\\"status\\": \\"done\\", \\"summary\\": \\"Added the fix.\\"}"}'
`,
    );
    chmodSync(fake, 0o755);
    const jobs = mkdtempSync(join(tmpdir(), "jobs-"));
    const robot = codingRobot({ jobFolder: (id) => join(jobs, id), claudePlaces: [fake] });
    const job: Job = {
      id: "job-abcdef", kind: "coding", name: "Add the fix", robot: "Mochi", color: 0, brief: "Add a fix.", place: original,
      state: "running", answers: [], unread: false, createdAt: "", updatedAt: "",
    };
    const saved: Partial<Job>[] = [];
    const outcome = await robot.run(job, undefined, { ...tools(), save: (c) => saved.push(c) });
    expect(outcome).toEqual({ kind: "done", result: { summary: "Added the fix.", changes: { files: 1, added: 1, removed: 0 } } });
    const copy = saved[0]!.copy!;
    expect(run(copy.path, "log", "--format=%an %s", "-1").trim()).toBe("Jai Bhasin Mitra: Add the fix");
    expect(existsSync(join(original, "fix.txt"))).toBe(false); // the project itself is untouched
  });

  it("builds a new project right in its own new folder, with nothing to merge", async () => {
    const place = mkdtempSync(join(tmpdir(), "new-"));
    const fake = join(mkdtempSync(join(tmpdir(), "bin-")), "claude");
    writeFileSync(
      fake,
      `#!/bin/sh
cat > /dev/null
printf '%s\\n' "$@" | grep -c "in a new, empty folder" > rules.txt
echo "<h1>Brush</h1>" > index.html
echo '{"type":"result","subtype":"success","session_id":"s9","result":"{\\"status\\": \\"done\\", \\"summary\\": \\"Built the page.\\"}"}'
`,
    );
    chmodSync(fake, 0o755);
    const robot = codingRobot({ jobFolder: () => tmpdir(), claudePlaces: [fake] });
    const outcome = await robot.run({ id: "job-abcdeg", name: "Brush page", brief: "Make it.", place, fresh: true, answers: [] } as unknown as Job, undefined, tools());
    expect(outcome).toEqual({ kind: "done", result: { summary: "Built the page.", changes: { files: 2, added: 2, removed: 0 }, file: join(place, "index.html") } });
    expect(readFileSync(join(place, "rules.txt"), "utf8").trim()).toBe("1"); // it got the rules for new projects
    expect(run(place, "log", "--format=%s").trim().split("\n")).toEqual(["Mitra: Brush page", "Start the project"]);
  });

  it("says so when Claude Code isn't installed", async () => {
    mkdirSync(join(tmpdir(), "none"), { recursive: true });
    const robot = codingRobot({ jobFolder: () => tmpdir(), claudePlaces: ["/no/claude"] });
    const outcome = await robot.run({ place: "/x" } as Job, undefined, tools());
    expect(outcome).toMatchObject({ kind: "failed", problem: expect.stringContaining("isn't installed") });
  });
});

describe("Codex ordering and API fallback", () => {
  it("orders Claude Code and Codex by most recent history mtime", () => {
    const dir = mkdtempSync(join(tmpdir(), "hist-"));
    const claudeFile = join(dir, "claude.jsonl");
    const codexFile = join(dir, "codex.jsonl");
    writeFileSync(claudeFile, "{}\n");
    writeFileSync(codexFile, "{}\n");
    const now = Date.now() / 1000;
    execFileSync("touch", ["-t", "202612201200", claudeFile]);
    execFileSync("touch", ["-t", "202612211200", codexFile]);
    expect(pickCliOrder({ claudeRecent: [claudeFile], codexRecent: [codexFile] })).toEqual(["codex", "claude"]);
    execFileSync("touch", ["-t", "202612221200", claudeFile]);
    expect(pickCliOrder({ claudeRecent: [claudeFile], codexRecent: [codexFile] })).toEqual(["claude", "codex"]);
    expect(now).toBeGreaterThan(0);
  });

  it("reads Codex JSONL events and builds safe exec arguments", async () => {
    const args = codexArguments({ cwd: "/tmp/proj" });
    expect(args).toEqual(["exec", "--json", "--sandbox", "workspace-write", "--skip-git-repo-check", "-C", "/tmp/proj", "-"]);
    expect(codexArguments({ cwd: "/tmp/proj", resume: "t123" })).toEqual(["exec", "resume", "--json", "--skip-git-repo-check", "t123", "-"]);

    async function* lines() {
      yield JSON.stringify({ type: "thread.started", thread_id: "t42" });
      yield JSON.stringify({ type: "item.started", item: { type: "command_execution", command: "npm test" } });
      yield JSON.stringify({ type: "item.completed", item: { type: "command_execution", command: "npm test", exit_code: 0 } });
      yield JSON.stringify({ type: "item.completed", item: { type: "agent_message", text: '{"status":"done","summary":"Built it."}' } });
    }
    const progress: string[] = [];
    const record = await readCodexEvents(lines(), (t) => progress.push(t));
    expect(progress).toEqual(["Running the tests"]);
    expect(record.session).toBe("t42");
    expect(finalAnswer(record.final)).toMatchObject({ status: "done", summary: "Built it." });
  });

  it("blocks path traversal outside the project folder", () => {
    const root = mkdtempSync(join(tmpdir(), "safe-"));
    expect(safeProjectPath(root, "index.html")).toBeDefined();
    expect(safeProjectPath(root, "../escape.txt")).toBeUndefined();
    expect(safeProjectPath(root, "/etc/passwd")).toBeUndefined();
  });

  it("falls back to Mitra's API model when Claude Code fails", async () => {
    const place = mkdtempSync(join(tmpdir(), "new-"));
    const fake = join(mkdtempSync(join(tmpdir(), "bin-")), "claude");
    writeFileSync(
      fake,
      `#!/bin/sh
cat > /dev/null
echo '{"type":"result","subtype":"success","is_error":true,"result":"Usage limit reached"}'
`,
    );
    chmodSync(fake, 0o755);

    let step = 0;
    const apiModel: ChatModel = {
      async *stream() {
        step++;
        if (step === 1) {
          yield {
            calls: [{ id: "c1", name: "write_file", input: { path: "index.html", content: "<h1>Hello</h1>\n" } }],
            replay: null,
          };
        } else {
          yield {
            calls: [{ id: "c2", name: "finish", input: { summary: "Built index.html via API." } }],
            replay: null,
          };
        }
      },
    };

    const progress: string[] = [];
    const robot = codingRobot({
      jobFolder: () => tmpdir(),
      claudePlaces: [fake],
      codexPlaces: ["/no/codex"],
      apiModel: () => apiModel,
    });
    const outcome = await robot.run(
      { id: "job-api-1", name: "API page", brief: "Make an HTML page.", place, fresh: true, answers: [] } as unknown as Job,
      undefined,
      tools(progress),
    );
    expect(outcome).toEqual({
      kind: "done",
      result: { summary: "Built index.html via API.", changes: { files: 1, added: 1, removed: 0 }, file: join(place, "index.html") },
    });
    expect(progress).toContain("Using Mitra's API");
    expect(readFileSync(join(place, "index.html"), "utf8")).toBe("<h1>Hello</h1>\n");
  });

  it("skips CLIs directly when runner is api", async () => {
    const place = mkdtempSync(join(tmpdir(), "new-"));
    const fake = join(mkdtempSync(join(tmpdir(), "bin-")), "claude");
    writeFileSync(fake, "#!/bin/sh\nexit 99\n");
    chmodSync(fake, 0o755);

    let step = 0;
    const apiModel: ChatModel = {
      async *stream() {
        step++;
        if (step === 1) {
          yield {
            calls: [{ id: "c1", name: "write_file", input: { path: "index.html", content: "<h1>Direct</h1>\n" } }],
            replay: null,
          };
        } else {
          yield {
            calls: [{ id: "c2", name: "finish", input: { summary: "Created directly." } }],
            replay: null,
          };
        }
      },
    };

    const robot = codingRobot({
      jobFolder: () => tmpdir(),
      claudePlaces: [fake],
      codexPlaces: ["/no/codex"],
      apiModel: () => apiModel,
    });
    const outcome = await robot.run(
      { id: "job-api-2", name: "Direct page", brief: "Make it.", place, fresh: true, runner: "api", answers: [] } as unknown as Job,
      undefined,
      tools(),
    );
    expect(outcome).toMatchObject({ kind: "done", result: { summary: "Created directly.", file: join(place, "index.html") } });
  });
});
