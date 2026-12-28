/**
 * Tests for main.ts: the real helper program, started the way the Mac app starts it.
 *
 * Every key here is empty, so each turn stops with "Add your Sarvam key" before any service could
 * be contacted. No test in this file uses the network or the project's own .env.
 */
import { spawn } from "node:child_process";
import { once } from "node:events";
import { mkdtempSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { createInterface } from "node:readline";
import { fileURLToPath } from "node:url";
import { afterAll, afterEach, beforeAll, expect, it } from "vitest";

const main = fileURLToPath(new URL("../src/main.ts", import.meta.url));
let folder: string;
let stop: () => void = () => {};

beforeAll(() => {
  folder = mkdtempSync(join(tmpdir(), "mitra-test-"));
  writeFileSync(
    join(folder, "test.env"),
    'SARVAM_API_KEY=""\nFISH_API_KEY=made-up-fish\nOPENAI_API_KEY=made-up-openai\n',
  );
});
afterAll(() => rmSync(folder, { recursive: true }));
afterEach(() => stop());

/** Start the helper with a nearly empty environment, so no real key can reach it. */
function startHelper(envFile?: string) {
  const child = spawn(process.execPath, [main], {
    // Robots are saved in a throwaway folder, never in the real Library.
    env: {
      MITRA_JOBS_DIR: mkdtempSync(join(tmpdir(), "mitra-jobs-")),
      MITRA_HISTORY_DIR: mkdtempSync(join(tmpdir(), "mitra-history-")),
      MITRA_MEMORY_DIR: mkdtempSync(join(tmpdir(), "mitra-memory-")),
      ...(envFile ? { MITRA_ENV_FILE: envFile } : {}),
    },
  });
  stop = () => void child.kill();
  let stderr = "";
  child.stderr.on("data", (chunk) => (stderr += chunk));
  const lines = createInterface({ input: child.stdout })[Symbol.asyncIterator]();
  return {
    child,
    stderr: () => stderr,
    exited: once(child, "close"),
    /** The next message. JSON.parse also proves that stdout holds nothing but messages. */
    next: async () => JSON.parse((await lines.next()).value ?? ""),
    write: (message: object) => child.stdin.write(JSON.stringify(message) + "\n"),
  };
}

const noKey = (turnId: string) => ({
  type: "turn.failed", turnId, message: "Add your Sarvam key in Settings.",
});

it("prints ready, survives broken lines, and exits when stdin closes", async () => {
  const helper = startHelper(join(folder, "test.env"));
  expect(await helper.next()).toEqual({ type: "ready" });
  expect(await helper.next()).toEqual({ type: "history", entries: [] });

  helper.child.stdin.write('{"broken-secret\n\n{"type":"unknown-secret"}\n');
  helper.write({ type: "turn.start", turnId: "a" });
  helper.write({ type: "turn.audio", turnId: "a", pcm: "AQI=" });
  helper.write({ type: "turn.end", turnId: "a" });
  expect(await helper.next()).toEqual(noKey("a"));

  helper.child.stdin.end();
  expect((await helper.exited)[0]).toBe(0);
  expect(helper.stderr()).not.toBe("");
  expect(helper.stderr()).not.toMatch(/secret|made-up/);
});

it("joins a message that arrives in pieces, even inside a Hindi letter", async () => {
  const helper = startHelper(join(folder, "test.env"));
  await helper.next(); // ready
  await helper.next(); // the saved conversation, empty here
  const turnId = "प्रश्न";
  const bytes = Buffer.from(
    `{"type":"turn.start","turnId":"${turnId}"}\n{"type":"turn.end","turnId":"${turnId}"}\n`,
  );
  // One byte per write: the harshest way a pipe could cut a message up.
  for (const byte of bytes) {
    await new Promise((done) => helper.child.stdin.write(Buffer.of(byte), done));
  }
  expect(await helper.next()).toEqual(noKey(turnId));
});

it("treats blank keys from the app as missing, and carries on without an env file", async () => {
  const helper = startHelper(join(folder, "does-not-exist.env"));
  expect(await helper.next()).toEqual({ type: "ready" });
  expect(await helper.next()).toEqual({ type: "history", entries: [] });
  const keys = { sarvam: " ", fish: "", openai: "" };
  helper.write({ type: "configure", keys, model: "gpt-6.2-sol", voiceId: "v" });
  helper.write({ type: "turn.start", turnId: "a" });
  helper.write({ type: "turn.end", turnId: "a" });
  expect(await helper.next()).toEqual(noKey("a"));
});

it("reads an 8 MB screen message quickly, although it arrives in small pieces", async () => {
  const helper = startHelper(join(folder, "test.env"));
  await helper.next(); // ready
  await helper.next(); // the saved conversation, empty here
  helper.write({ type: "turn.start", turnId: "a" });
  const images = [{ jpeg: "A".repeat(8 * 1024 * 1024) }];
  const bytes = Buffer.from(
    JSON.stringify({ type: "turn.screen", turnId: "a", status: "shown", images }) + "\n",
  );

  const started = performance.now();
  for (let at = 0; at < bytes.length; at += 64 * 1024) {
    helper.child.stdin.write(bytes.subarray(at, at + 64 * 1024));
  }
  // Messages are handled in order, so this answer proves that the big one has been read.
  helper.write({ type: "turn.end", turnId: "a" });
  expect(await helper.next()).toEqual(noKey("a"));
  expect(performance.now() - started).toBeLessThan(500);
  // It must have been understood, not thrown away as an unknown line.
  expect(helper.stderr()).not.toContain("ignored");
});

it("answers Settings: a key that isn't there is missing, and a voice without a key says so", async () => {
  const helper = startHelper(join(folder, "test.env"));
  await helper.next(); // ready
  await helper.next(); // the saved conversation, empty here
  helper.write({ type: "key.check", id: "k1", service: "sarvam" });
  expect(await helper.next()).toEqual({ type: "key.checked", id: "k1", result: "missing" });
  helper.write({ type: "voice.try", id: "v1", voiceId: "ishita" });
  expect(await helper.next()).toEqual({ type: "voice.sampleEnd", id: "v1", message: "Add your Sarvam key in Settings." });
});

it("rejects typed tools and lessons with only legacy providers configured", async () => {
  const helper = startHelper(join(folder, "does-not-exist.env"));
  await helper.next();
  await helper.next();
  helper.write({ type: "configure", keys: { openai: "placeholder", fish: "placeholder" }, model:"gpt-6-luna", voiceId:"ishita" });
  for (const text of ["Open Brave and search for Mumbai", "Show me the water cycle", "What is gravity?"]) {
    helper.write({type:"turn.text", turnId:"t", text});
    expect(await helper.next()).toEqual(noKey("t"));
  }
});
