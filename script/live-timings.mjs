// Read only the app's monotonic counters. Never send prompts or contact a provider.
import {readFileSync} from "node:fs";
import {homedir} from "node:os";
import {join} from "node:path";

const file = join(homedir(), "Library", "Logs", "Mitra", "timing.log");
const turns = [];
const startups = [];
const matches = [];
let active;
for (const line of readFileSync(file, "utf8").split("\n")) {
  const entry = /^(\d+) (startup|screen|voice|typed|hosted) ([a-z_]+) (\d+) ms$/.exec(line);
  if (!entry) continue;
  const [, id, mode, event, raw] = entry;
  const ms = Number(raw);
  if (mode === "startup") {
    if (event === "launcher_ready") active = undefined;
    if (["launcher_ready", "helper_ready", "accounts_ready"].includes(event)) startups.push({event, ms});
  } else if (mode === "screen") {
    if (["matched", "no_match"].includes(event)) matches.push({event, ms});
  } else if (event === "request") {
    active = {id, mode, times: new Map()};
    turns.push(active);
  } else if (active?.id === id && active.mode === mode) {
    active.times.set(event, ms);
  }
}
const recent = turns.filter(t => t.mode === "voice").slice(-10);
const metrics = ["queued", "transcribed", "widget_frame", "audio_received", "player_started", "reply_caption", "first_buffer_played"];
console.log("Latest startup events in ms");
console.table(startups.slice(-9));
if (matches.length) {
  console.log("Recent local screen lookups in ms");
  console.table(matches.slice(-5));
}
const hosted = turns.filter(t => t.mode === "hosted").slice(-10);
if (hosted.length) {
  console.log("Hosted voice in ms from the transcribed question, including the Mac speech callback.");
  console.table(hosted.map(({id, times}) => ({
    id, ...Object.fromEntries(["first_sentence", "speaker_started", "answer_complete"].map(key => [key, times.get(key) ?? "–"]))
  })));
}
console.log("Last ten direct microphone turns in ms from release. A dash means no event was recorded.");
console.table(recent.map(({id, times}) => ({
  id, ...Object.fromEntries(metrics.map(key => [key, times.get(key) ?? "–"]))
})));
const started = recent.map(t => t.times.get("player_started")).filter(Number.isFinite).sort((a,b) => a-b);
if (started.length) {
  const middle = Math.floor(started.length / 2);
  const median = (started[middle] + started[Math.floor((started.length - 1) / 2)]) / 2;
  console.log(`Player started on ${started.length}/${recent.length} turns. Median ${median} ms.`);
}
