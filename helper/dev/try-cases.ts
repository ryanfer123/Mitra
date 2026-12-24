/**
 * Runs a set of everyday asks through the real turn path with a real model, the way the Mac app would,
 * and saves each answer for the replay page and its screenshots. A use-case check before a demo.
 * Costs real money: keep it small.
 *
 *   NODE_USE_ENV_PROXY=1 node --experimental-strip-types dev/try-cases.ts [case ...] [--live] [--save]
 *
 * One case can hold several questions asked one after another in the same conversation, to check
 * follow-ups. The Mac is pretend: every app.do is "done", robots start and stay running, places are
 * made up. --live uses real Brave search, real photos and real Open-Meteo weather.
 * --save writes ../panel/dev/replies/case-<name>-<n>.txt for each question.
 *
 * Reads OPENAI_API_KEY from ../.env and uses gpt-6-luna. Prints a cost estimate at the end.
 */
import { mkdtempSync, readFileSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { parseEnv } from "node:util";
import { AppActions } from "../src/actions/appActions.ts";
import { createAbilities } from "../src/abilities/index.ts";
import { JobManager } from "../src/jobs/manager.ts";
import { JobStore } from "../src/jobs/store.ts";
import type { Robot } from "../src/jobs/types.ts";
import { createModel } from "../src/models/catalog.ts";
import { createPhotoDownload, createSightPhotos } from "../src/photos.ts";
import type { Places } from "../src/places/appPlaces.ts";
import type { HelperMessage } from "../src/protocol.ts";
import { createBrave, type SearchResult, type WebSearch } from "../src/search/brave.ts";
import { TurnRunner } from "../src/turn.ts";
import { createOpenMeteo } from "../src/weather/openMeteo.ts";

const env = parseEnv(readFileSync(new URL("../../.env", import.meta.url), "utf8"));
const args = process.argv.slice(2);
const live = args.includes("--live");
const save = args.includes("--save");
const raw = args.includes("--raw");
const chosen = args.filter((a) => !a.startsWith("--"));

type Case = { asks: string[]; screen?: "chart" | "finder" | "safari" };
const cases: Record<string, Case> = {
  trip: { asks: ["Plan a three day trip to Kyoto for me."] },
  coffee: { asks: ["Find me a good coffee place near me."] },
  weather: { asks: ["What's the weather like this week?"] },
  news: { asks: ["What's going on in AI today?"] },
  exploded: { asks: ["Show me an exploded view of a jet engine."] },
  chart: { asks: ["Explain this chart to me."], screen: "chart" },
  walkchart: { asks: ["Walk me through this chart, point by point."], screen: "chart" },
  compare: { asks: ["Compare the iPhone 17 Pro and the Pixel 10 Pro."] },
  music: { asks: ["Open Spotify and play Blinding Lights."] },
  tidy: { asks: ["Tidy up my Downloads folder."], screen: "finder" },
  robot: { asks: ["Build me a small to-do list web app on my desktop."] },
  chat: { asks: ["Why do cats purr?"] },
  followup: { asks: ["How tall is the Eiffel Tower?", "And how long would it take to climb the stairs?"] },
  vague: { asks: ["Can you sort this out?"], screen: "safari" },
  howto: { asks: ["How do I make a pivot table in Excel?"] },
};

// ---- made-up places and search ----
let placeId = 0;
const places: Places = {
  async find(queries, near) {
    if (!near && queries.length === 1) {
      return {
        places: [
          { placeId: `p${++placeId}`, title: "Blue Tokai Coffee", address: "MG Road, Camp", metres: 650, walkMinutes: 9, carMinutes: 4 },
          { placeId: `p${++placeId}`, title: "Third Wave Coffee", address: "Galleria Market", metres: 2400, carMinutes: 8 },
          { placeId: `p${++placeId}`, title: "Starbucks", address: "Ambience Mall", metres: 3900, carMinutes: 13 },
        ],
      };
    }
    return { from: near ?? "Kyoto", places: queries.map((q) => ({ placeId: `p${++placeId}`, title: q, address: `${q}, ${near ?? "Kyoto"}` })) };
  },
};
const madeUp: WebSearch = {
  async search(request) {
    const one = (title: string, i: number): SearchResult => ({
      title, source: "Example", age: `${i + 1} hours ago`, text: "A short summary.", forAI: `Facts about ${request.query}.`, url: `https://example.com/${i}`,
    });
    return [one(`About ${request.query}`, 0), one(`More on ${request.query}`, 1)];
  },
};

// ---- a pretend Mac and robots that stay busy ----
const busy: Robot = { run: (_job, _answer, tools) => new Promise((resolve) => tools.signal.addEventListener("abort", () => resolve({ state: "failed", problem: "stopped" } as never))) };

const used = { input: 0, cached: 0, output: 0, calls: 0 };
const countingFetch: typeof fetch = async (url, init) => {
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

function screenFor(kind: Case["screen"]): Parameters<TurnRunner["screen"]>[1] {
  if (kind === "chart") {
    return {
      status: "shown", app: "Safari",
      images: [{ jpeg: readFileSync(new URL("./screenhelp.jpg", import.meta.url)).toString("base64") }],
      windows: [
        { app: "Safari", box: { x: 0, y: 30, width: 620, height: 950 }, front: true },
        { app: "Slack", box: { x: 640, y: 120, width: 360, height: 560 } },
      ],
    };
  }
  if (kind === "finder") return { status: "shown", app: "Finder", images: [] };
  if (kind === "safari") return { status: "shown", app: "Safari", images: [] };
  return { status: "shown", images: [] };
}

async function run(name: string, c: Case) {
  const sent: HelperMessage[] = [];
  let actions: AppActions | undefined;
  const send = (m: HelperMessage) => {
    sent.push(m);
    if (m.type === "app.do") setTimeout(() => actions?.answer({ type: "app.did", id: m.id, status: "done" }), 10);
  };
  actions = new AppActions(send);
  const jobs = new JobManager({
    store: new JobStore(mkdtempSync(join(tmpdir(), "mitra-cases-jobs-"))),
    robots: { research: busy, coding: busy, files: busy },
  });
  let question = "";
  const runner = new TurnRunner({
    stt: () => ({ open: () => ({ write() {}, finish: async () => question }) }) as never,
    tts: () => ({ async *speak() { yield new Uint8Array([0]); } }) as never,
    model: () => {
      const model = createModel("gpt-6-luna", { openai: env.OPENAI_API_KEY }, { fetch: countingFetch });
      if (!raw) return model;
      return {
        async *stream(request) {
          let text = "";
          for await (const piece of model.stream(request)) {
            if (typeof piece === "string") text += piece;
            yield piece;
          }
          console.log(`    --- raw ---\n${text.replace(/^/gm, "    | ")}`);
        },
      };
    },
    modelService: () => "OpenAI",
    abilities: createAbilities({
      search: () => (live ? createBrave({ key: env.BRAVE_API_KEY }) : madeUp),
      weather: () => createOpenMeteo({ region: "IN" }),
      city: () => "Pune",
      places,
      send,
      jobs,
      actions,
    }),
    photo: live ? createPhotoDownload() : async () => undefined,
    sightPhoto: live ? createSightPhotos() : async () => undefined,
    noteAboutNow: () => "[Today is Sunday 20 December 2026, 4 PM. The user is in Pune, India.]",
    send,
    log: (event) => marks.push(event),
  });
  const marks: string[] = [];
  for (const [n, ask] of c.asks.entries()) {
    question = ask;
    const before = sent.length;
    marks.length = 0;
    const start = performance.now();
    let first = 0;
    const watch = setInterval(() => {
      if (!first && sent.slice(before).some((m) => m.type === "turn.speech" || m.type === "turn.drawing")) first = performance.now() - start;
    }, 20);
    const id = `t${n}`;
    runner.start(id);
    runner.screen(id, screenFor(c.screen));
    await runner.end(id);
    clearInterval(watch);
    await new Promise((resolve) => setTimeout(resolve, save && live ? 2500 : 50)); // pictures come after the answer
    const mine = sent.slice(before);
    const said = (runner as unknown as { history: { lines: string[] }[] }).history.at(-1)?.lines ?? [];
    console.log(`\n=== ${name}#${n}: "${ask}"  first ${(first / 1000).toFixed(1)}s, total ${((performance.now() - start) / 1000).toFixed(1)}s`);
    console.log(`    said: ${said.join(" | ")}`);
    for (const m of mine) {
      if (m.type === "turn.drawing") console.log(`    ✎ [${m.line}] ${m.code.slice(0, 300)}`);
      if (m.type === "canvas.draw") console.log(`    ✐ [${m.line}] ${JSON.stringify(m.item)}`);
      if (m.type === "widget.place") console.log(`    ◎ place ${JSON.stringify({ anchor: m.anchor, size: m.size })}`);
      if (m.type === "app.do") console.log(`    ⚙ app.do ${JSON.stringify(m.action)}`);
      if (m.type === "video.play") console.log(`    ▶ video ${m.title}`);
      if (m.type === "jobs") console.log(`    🤖 jobs ${m.jobs.map((j) => `${j.robot}:${j.kind}:${j.name}`).join(", ")}`);
      if (m.type === "turn.question") console.log(`    ? ${JSON.stringify(m).slice(0, 300)}`);
      if (m.type === "turn.failed") console.log(`    ✗ failed: ${m.message}`);
      if (m.type === "places.find") console.log(`    📍 ${JSON.stringify(m).slice(0, 200)}`);
    }
    const dropped = marks.filter((m) => m.endsWith("_dropped"));
    if (dropped.length) console.log(`    dropped: ${dropped.join(", ")}`);
    console.log(`    abilities: ${marks.filter((m) => m.startsWith("ability")).join(", ") || "none"}`);
    if (save) {
      const rows: string[] = [];
      said.forEach((sentence, i) => {
        rows.push(sentence);
        for (const m of mine) if (m.type === "turn.drawing" && m.line === i) rows.push(m.code);
      });
      for (const m of mine) {
        if (m.type === "canvas.draw") rows.push(`@pen ${JSON.stringify(m.item)}`);
        if (m.type === "turn.question") rows.push(`@question ${m.text}`);
        if (m.type === "app.do") rows.push(`@did ${JSON.stringify(m.action)}`);
        if (m.type === "jobs") rows.push(`@robots ${m.jobs.filter((j) => j.state !== "failed").map((j) => `${j.robot}: ${j.name}`).join(", ")}`);
        if (m.type === "turn.photo") rows.push(`@photo ${m.number} data:${m.mime};base64,${m.data}`);
        if (m.type === "turn.map") rows.push(`@photo ${m.number} map`);
      }
      // Only the Mac app draws maps: a made-up one stands in, so the Map card isn't empty.
      for (const m of rows.join("\n").matchAll(/\bMap\((\d+)/g)) if (!rows.some((r) => r.startsWith(`@photo ${m[1]} `))) rows.push(`@photo ${m[1]} map`);
      writeFileSync(new URL(`../../panel/dev/replies/case-${name}-${n}.txt`, import.meta.url), rows.join("\n") + "\n");
    }
  }
  for (const job of jobs.list()) jobs.stop(job.id);
}

for (const name of chosen.length ? chosen : Object.keys(cases)) {
  if (!cases[name]) { console.log(`no case ${name}`); continue; }
  await run(name, cases[name]);
}
await new Promise((resolve) => setTimeout(resolve, 800));
const cost = ((used.input - used.cached) * 0.25 + used.cached * 0.025 + used.output * 2) / 1e6;
console.log(`\ntokens: ${JSON.stringify(used)}  estimated cost $${cost.toFixed(4)}`);
process.exit(0);
