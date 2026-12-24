/**
 * Tries a guided walkthrough against a real model with real screenshots, and prints each step: what
 * was circled, where, and what Mitra said. For tuning the walkthrough without the Mac app. Costs
 * real money: keep it small.
 *
 *   node dev/try-walk.ts "How do I download this page as a PDF?" Safari shot1.jpg shot2.jpg ... [--effort=low|medium] [--out=marks.json]
 *
 * The first picture goes with the question. After each step the user is taken to have done it (clicked
 * the circle, or scrolled), and the next picture is the screen after that click. --out writes every step's marks, for
 * drawing them onto the pictures.
 *
 * Reads OPENAI_API_KEY from ../.env. Prints the tokens used and a cost estimate at the end.
 */
import { mkdtempSync, readFileSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { parseEnv } from "node:util";
import { createAbilities } from "../src/abilities/index.ts";
import { walkthroughAbilities } from "../src/abilities/walkthrough.ts";
import { AppActions } from "../src/actions/appActions.ts";
import { createModel } from "../src/models/catalog.ts";
import type { HelperMessage } from "../src/protocol.ts";
import { TurnRunner } from "../src/turn.ts";
import { WalkBook } from "../src/walk/book.ts";
import { WalkGuide } from "../src/walk/guide.ts";

const env = parseEnv(readFileSync(new URL("../../.env", import.meta.url), "utf8"));
const args = process.argv.slice(2);
const flag = (name: string) => args.find((a) => a.startsWith(`--${name}=`))?.split("=")[1];
const effort = flag("effort");
const out = flag("out");
const [question, app, ...shots] = args.filter((a) => !a.startsWith("--"));
if (!question || !app || shots.length === 0) throw new Error("usage: try-walk.ts question app shot1.jpg [shot2.jpg ...]");

const used = { input: 0, cached: 0, output: 0, calls: 0 };
const countingFetch: typeof fetch = async (url, init) => {
  if (effort && typeof init?.body === "string") {
    const body = JSON.parse(init.body);
    if (body.reasoning) body.reasoning.effort = effort;
    init = { ...init, body: JSON.stringify(body) };
  }
  const response = await fetch(url, init);
  void response.clone().text().then((text) => {
    const match = [...text.matchAll(/"usage":(\{.*?"total_tokens":\d+\})/g)].at(-1);
    if (!match) return;
    const u = JSON.parse(match[1]!);
    used.calls++;
    used.input += u.input_tokens ?? 0;
    used.cached += u.input_tokens_details?.cached_tokens ?? 0;
    used.output += u.output_tokens ?? 0;
  });
  return response;
};

const sent: HelperMessage[] = [];
const book = new WalkBook(mkdtempSync(join(tmpdir(), "mitra-try-walk-")));
const guide = new WalkGuide({ book, send: (m) => sent.push(m) });
const picture = (i: number) => readFileSync(shots[Math.min(i, shots.length - 1)]!).toString("base64");
let lookAt = 0;
const holder: { runner?: TurnRunner } = {};
const runner = new TurnRunner({
  stt: () => ({ open: () => ({ write() {}, finish: async () => question }) }) as never,
  tts: () => ({ async *speak() { yield new Uint8Array([0]); } }) as never,
  model: () => createModel("gpt-6-luna", { openai: env.OPENAI_API_KEY }, { fetch: countingFetch }),
  modelService: () => "OpenAI",
  walk: guide,
  abilities: [
    ...createAbilities({
      search: () => ({ search: async () => [] }) as never,
      weather: () => ({ forecast: async () => undefined }) as never,
      city: () => "Pune",
      places: { find: async () => ({ places: [] }) } as never,
      send: (m) => sent.push(m),
      actions: new AppActions(() => {}),
    }),
    ...walkthroughAbilities(guide, (id) => holder.runner!.turnInfo(id)),
  ],
  photo: async () => undefined,
  sightPhoto: async () => undefined,
  noteAboutNow: () => "[Today is Sunday 20 December 2026, 3 PM. The user is in Pune, India.]",
  send: (m) => {
    sent.push(m);
    // The app answers walk.look with the next picture.
    if (m.type === "walk.look") holder.runner!.screen(m.turnId, { status: "shown", app, images: [{ jpeg: picture(lookAt) }] });
  },
  log: () => {},
});
holder.runner = runner;

const steps: { picture: string; marks: unknown; said: string; seconds: number }[] = [];
const lines: string[] = [];
function show(turn: string, shot: number, start: number) {
  const seconds = (performance.now() - start) / 1000;
  const step = sent.find((m) => m.type === "walk.step" && m.turnId === turn);
  const end = sent.find((m) => m.type === "walk.end");
  const said = (runner as unknown as { live?: unknown; history: { lines: string[] }[] }).history.at(-1)?.lines.join(" ") ?? "";
  if (step?.type === "walk.step") {
    const line = `step ${step.step} (${seconds.toFixed(1)} s) on ${shots[shot]}: ${JSON.stringify(step.marks)} waitFor=${step.waitFor} words=${step.words ?? ""}`;
    console.log(line);
    steps.push({ picture: shots[shot]!, marks: step.marks, said, seconds });
  } else if (end) {
    console.log(`end (${seconds.toFixed(1)} s): ${JSON.stringify(end)}`);
  } else {
    console.log(`no step (${seconds.toFixed(1)} s): ${sent.filter((m) => m.type === "turn.failed").map((m) => JSON.stringify(m)).join(" ")}`);
  }
}
// Every spoken line, from the sound messages: one per line number per turn.
const spoken = () => sent.filter((m) => m.type === "turn.speechEnd").length;

let start = performance.now();
runner.start("t0");
runner.screen("t0", { status: "shown", app, images: [{ jpeg: picture(0) }] });
await runner.end("t0");
show("t0", 0, start);
console.log("  said:", (runner as unknown as { history: { lines: string[] }[] }).history.at(-1)?.lines.join(" "));
console.log("  sent:", sent.filter((m) => m.type !== "turn.speech" && m.type !== "turn.speechEnd").map((m) => m.type + ("marks" in m ? JSON.stringify(m.marks) : "")).join(", "));
for (let i = 1; i <= shots.length && guide.isOn; i++) {
  const walkId = guide.walkId!;
  lookAt = i;
  start = performance.now();
  const stepNumber = Math.max(0, ...sent.map((m) => (m.type === "walk.step" ? m.step : 0)));
  const lastWait = sent.flatMap((m) => (m.type === "walk.step" ? [m.waitFor] : [])).at(-1);
  await runner.walkNext(`t${i}`, { walkId, step: stepNumber, happened: [lastWait?.startsWith("scroll") ? "scrolled" : "clicked_target"], front: { app } });
  show(`t${i}`, Math.min(i, shots.length - 1), start);
  console.log("  sent:", sent.filter((m) => "turnId" in m && m.turnId === `t${i}` && m.type !== "turn.speech").map((m) => m.type + ("marks" in m ? JSON.stringify(m.marks) : "") + ("line" in m ? m.line : "")).join(", "));
}
const saved = book.all()[0];
if (saved) for (const [i, step] of saved.steps.entries()) lines.push(`  ${i + 1}. ${step.target}: "${step.say}"`);
console.log(`\nspoken lines: ${spoken()}\n${lines.join("\n") || "(walkthrough not finished, so nothing remembered)"}`);
if (out) writeFileSync(out, JSON.stringify({ steps, remembered: saved ?? null }, null, 2));
const cost = ((used.input - used.cached) * 0.25 + used.cached * 0.025 + used.output * 2) / 1e6;
console.log(`\n${used.calls} model calls, ${used.input} in (${used.cached} cached), ${used.output} out, about $${cost.toFixed(4)}`);
