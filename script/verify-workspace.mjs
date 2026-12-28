// Exercise the shipping helper in a temporary profile. No Mac actions or model calls.
import { spawn } from "node:child_process";
import { createInterface } from "node:readline";
import { mkdtempSync, rmSync } from "node:fs";
import { tmpdir } from "node:os";
import { join, resolve } from "node:path";
import assert from "node:assert/strict";
import { once } from "node:events";

const home = mkdtempSync(join(tmpdir(), "mitra-workspace-"));
const app = resolve(process.argv[2], "Contents");
const prompts = [
  "Open Brave and search for monsoon in Mumbai, then open Dictionary and search for monsoon, then put them side by side.",
  "Search the web for Mumbai monsoon rainfall",
  "Open Sample Reader and select the Reading Queue tab",
  "Open Field Lab and search for rainfall",
  "Close Calculator",
  "Quit PDFgear",
  "Open hotels for me on Brave",
  "Open Safari and search for hotels in Mumbai",
  "Open Music and search for folk",
  "Open Activity Monitor and select Memory",
  "Open Activity Monitor and select Memory, then open Calculator and tile them",
  "Search for rainfall in Pune in Brave, open Calculator, put them side by side, then focus for 20 minutes",
  "Open Brave and search for accessible color palettes, then open Calculator, put both windows side by side and start a 20-minute focus timer",
  "Open Brave and search for accessible color palettes. Then open Calculator. Put both windows side by side and start a 20 minute focus timer.",
  "Open IINA, open PDFgear, then open Brave and search for hiking trails near Pune",
  "Open Brave and search for बारिश, open Maps, then look up the same term in Dictionary",
  "Open Activity Monitor and select Memory, then open Calculator, then put them side by side, then focus for 20 minutes",
  "Open Activity Monitor and select Memory, then open Brave and search for virtual memory, then look up the same term in Dictionary",
  "Open Activity Monitor and click Search",
  "Show the Network tab in Activity Monitor",
  "Open IINA and VS Code",
  "Put them side by side",
  "Swap sides",
  "Replace the left app with Clock",
  "Open VS Code and Clock side by side and start a 25-minute focus timer.",
  "Open VS Code and show About",
  "Open IINA and show About",
  "Put PDFgear and VS Code side by side",
  "Arrange Clock and VS Code side-by-side and focus for 25 minutes",
  "Pause focus",
  "Resume focus",
  "Stop focus",
];

async function check(restart) {
  // Exercise routing without a real credential. Any attempt to reach an
  // online model during this test is a failure, even if the caller retries.
  const offline = "data:text/javascript," + encodeURIComponent(`
    globalThis.fetch = () => process.exit(91);
    globalThis.WebSocket = class { constructor() { process.exit(92); } };
  `);
  const child = spawn(join(app, "Helpers/node"), ["--import", offline, join(app, "Resources/helper/src/main.mjs")], {
    cwd: home,
    env: {
      HOME: home, PATH: "/usr/bin:/bin", MITRA_HISTORY_DIR: join(home, "history"),
      MITRA_MEMORY_DIR: join(home, "memory"), MITRA_JOBS_DIR: join(home, "jobs"),
    },
  });
  const closed = once(child, "close");
  child.stderr.resume();
  const send = message => child.stdin.write(JSON.stringify(message) + "\n");
  const timeout = setTimeout(() => child.kill(), 20000);
  let n = 0, initialized = false, routed = false, checkedMissingKey = false;
  const configure = keys => send({ type: "configure", keys, model: "sarvam-105b-conversations", voiceId: "", region: "IN", learn: false });
  const ask = () => send({ type: "turn.text", turnId: String(n), text: prompts[n] });
  try {
    for await (const line of createInterface({ input: child.stdout })) {
      const msg = JSON.parse(line);
      if (msg.type === "ready") {
        configure({});
        if (!restart) {
          for (const [i, summary] of prompts.slice(0, 4).entries()) {
            send({ type: "history.local", turnId: "w" + i, id: "pair", summary, text: "Fixture " + i });
          }
        }
      }
      if (msg.type === "history" && msg.entries.length === 4 && !initialized) {
        assert.deepEqual(msg.entries.map(v => v.threadId), Array(4).fill("pair"));
        assert.deepEqual(msg.entries.map(v => v.question), prompts.slice(0, 4).reverse());
        initialized = true;
        if (restart) break;
        send({ type: "turn.text", turnId: "missing", text: prompts[0] });
      }
      if (msg.type === "turn.failed" && msg.turnId === "missing") {
        assert.equal(msg.message, "Add your Sarvam key in Settings.");
        assert.equal(checkedMissingKey, false);
        checkedMissingKey = true;
        configure({ sarvam: "offline-routing-fixture" });
        ask();
        continue;
      }
      if (msg.type === "turn.localTool") {
        assert.ok(checkedMissingKey);
        assert.equal(msg.turnId, String(n));
        assert.equal(msg.text, prompts[n]);
        assert.equal(routed, false);
        routed = true;
      }
      if (msg.type === "turn.done") {
        assert.ok(routed);
        routed = false;
        if (++n === prompts.length) break;
        ask();
      }
      if (msg.type === "turn.failed") throw new Error("Local routing failed for " + prompts[n]);
    }
    assert.ok(initialized, "History missing");
    if (!restart) assert.equal(n, prompts.length);
  } finally {
    clearTimeout(timeout);
    child.kill();
    await closed;
  }
}

try {
  await check(false);
  await check(true);
  console.log("Verified missing-key rejection,", prompts.length, "packaged commands and history grouping across restarts.");
} finally {
  rmSync(home, { recursive: true, force: true });
}
