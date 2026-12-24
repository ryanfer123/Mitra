/**
 * Tries real questions against a real model, with made-up search and map results, and prints what
 * Mitra would say and draw. For tuning the prompt without the Mac app. Costs real money: keep it small.
 *
 *   node --experimental-strip-types dev/try-answers.ts [scenario ...] [--effort=low|medium|high] [--model=gpt-6-luna] [--live]
 *
 * --save writes each reply to ../panel/dev/replies/live-<scenario>.txt, for the replay page and its
 * screenshots. --live uses real Brave search and real GitHub (keys from ../.env). Places stay made up, because
 * only the Mac app can find them.
 *
 * Reads OPENAI_API_KEY from ../.env. Prints the tokens used and a cost estimate at the end.
 */
import { readFileSync } from "node:fs";
import { parseEnv } from "node:util";
import { createAbilities } from "../src/abilities/index.ts";
import { createModel } from "../src/models/catalog.ts";
import type { Places } from "../src/places/appPlaces.ts";
import type { HelperMessage } from "../src/protocol.ts";
import type { SearchRequest, SearchResult, WebSearch } from "../src/search/brave.ts";
import { TurnRunner } from "../src/turn.ts";
import { createBrave } from "../src/search/brave.ts";
import { createPhotoDownload, createSightPhotos } from "../src/photos.ts";
import { writeFileSync } from "node:fs";
import { createGitHub } from "../src/builds/github.ts";
import { BuildWatcher } from "../src/builds/watcher.ts";
import type { Gmail } from "../src/google/gmail.ts";
import { mkdtempSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { MemoryBook } from "../src/memory/book.ts";

const env = parseEnv(readFileSync(new URL("../../.env", import.meta.url), "utf8"));
const args = process.argv.slice(2);
const flag = (name: string) => args.find((a) => a.startsWith(`--${name}=`))?.split("=")[1];
const effort = flag("effort");
const modelId = flag("model") ?? "gpt-6-luna";
const chosen = args.filter((a) => !a.startsWith("--"));
const live = args.includes("--live");
const save = args.includes("--save");
/** --raw: also print the model's text exactly as it wrote it. */
const raw = args.includes("--raw");
/** --memory: every question starts from a memory folder holding a few facts about Jai. */
const withMemory = args.includes("--memory");
function seededMemory(): MemoryBook {
  const book = new MemoryBook(mkdtempSync(join(tmpdir(), "mitra-try-memory-")));
  book.ensure();
  book.apply(
    [
      { action: "add", file: "user", section: "Who you are", text: "Name: Jai, final-year computer engineering student at Thapar" },
      { action: "add", file: "user", section: "Who you are", text: "Lives in Pune" },
      { action: "add", file: "user", section: "How you like things done", text: "Wants to be asked when a choice is unclear" },
      { action: "add", file: "work", section: "Projects", text: "Mitra (repo mitra): Mac voice assistant for OpenUI's Burn the Chat buildathon" },
      { action: "add", file: "work", section: "Plans and dates", text: "Burn the Chat entries close Dec 21, 2026 at 1:29 PM IST" },
    ],
    new Map(),
    "asked",
  );
  return book;
}

// ---- made-up results ----
const headlines = [
  ["OpenAI ships a faster small model", "The Verge"],
  ["EU agrees final AI Act guidance", "Reuters"],
  ["Nvidia shows next-gen chips", "Bloomberg"],
  ["Apple adds on-device agents to macOS", "9to5Mac"],
  ["Startups race to build voice assistants", "TechCrunch"],
] as const;
const news: SearchResult[] = headlines.map(([title, source], i) => ({
  title,
  source,
  age: `${i + 1} hours ago`,
  text: "A short summary line of the story.",
  forAI: "Longer text of the story with the key facts for the model to use.",
  url: `https://example.com/story-${i + 1}`,
  photoUrl: `https://imgs.search.brave.com/photo-${i + 1}.jpg`,
}));
const videos: SearchResult[] = [
  { title: "Avicii - Levels", source: "YouTube", text: "Official video", url: "https://www.youtube.com/watch?v=_ovdm2yX4MA", seconds: 200 },
  { title: "Avicii - Levels (Lyric Video)", source: "YouTube", text: "Lyrics", url: "https://www.youtube.com/watch?v=abcdefghijk", seconds: 210 },
];
const search: WebSearch = {
  async search(request: SearchRequest) {
    if (request.kind === "video") return videos;
    if (request.kind === "news") return news;
    // A web search gets a page about what was asked, so the model isn't sent searching again.
    return [{ title: `Guide: ${request.query}`, source: "Example Guide", text: "A useful page.", forAI: `Up-to-date facts about ${request.query}: what to know, good times to go, and how to get around.`, url: "https://example.com/guide" }];
  },
};
let placeId = 0;
const places: Places = {
  async find(queries, near) {
    if (!near && queries.length === 1) {
      return {
        places: [
          { placeId: `p${++placeId}`, title: "Starbucks", address: "MG Road, Camp", metres: 650, walkMinutes: 9, carMinutes: 4 },
          { placeId: `p${++placeId}`, title: "Starbucks", address: "Ambience Mall", metres: 2400, carMinutes: 8 },
          { placeId: `p${++placeId}`, title: "Starbucks", address: "Galleria Market", metres: 3900, carMinutes: 13 },
        ],
      };
    }
    return { from: near ?? "Kyoto", places: queries.map((q) => ({ placeId: `p${++placeId}`, title: q, address: `${q}, Kyoto` })) };
  },
};

// Gmail can't be signed in to from the cloud, so mail always uses made-up mail.
const gmail: Gmail = {
  search: async () => [
    { id: "m1", threadId: "t1", from: "Priya Shah <priya@example.com>", subject: "Dinner this week?", date: "Fri, 19 Dec 2026 15:10", snippet: "Hey! Are you free Friday or Saturday for dinner?" },
    { id: "m2", threadId: "t2", from: "Swiggy <noreply@swiggy.in>", subject: "Your order is on the way", date: "Fri, 19 Dec 2026 13:02", snippet: "Track your order" },
  ],
  read: async (id) => ({
    id, threadId: "t1", from: "Priya Shah <priya@example.com>", to: "jai@example.com", subject: "Dinner this week?",
    date: "Fri, 19 Dec 2026 15:10", snippet: "", messageId: "<abc@mail>",
    body: "Hey Jai! Are you free Friday or Saturday for dinner? There's a new place in MG Road. Priya",
  }),
  draft: async (mail) => (console.log(`    ✉ draft to ${mail.to}: ${mail.subject} | ${mail.body.replace(/\n/g, " / ")}`), { id: "d1" }),
};

const scenarios: Record<string, string> = {
  hi: "Hi Mitra, how are you?",
  capital: "What's the capital of Japan?",
  news: "What's the latest news in AI?",
  starbucks: "I want to drink coffee. How far is the nearest Starbucks from me?",
  kyoto: "Plan a three day trip to Kyoto for me.",
  levels: "Play Levels by Avicii on YouTube.",
  washer: "How does the drum in this washing machine actually spin?",
  build: "How's the build going on mitra?",
  issues: "Any open issues or pull requests on jaibhasin/mitra?",
  mail: "Did Priya reply about dinner? If she did, draft a reply saying Friday works.",
  // With --memory:
  knowme: "What do you know about me?",
  remember: "Remember that I only push to main after the tests pass.",
  forgetcity: "Forget where I live.",
  tonight: "What should I focus on tonight?",
  comparetwo: "Compare the MacBook Air and the Dell XPS 13 for me.",
  screenhelp: "Explain the chart in this article.",
  screenbump: "Why does the line go flat around 2022?",
  screensteps: "Walk me through this chart, point by point.",
};

/**
 * What the app would say about the screen. screenhelp has a made-up article with a chart in Safari
 * and Slack behind it (dev/screenhelp.jpg), with the windows the app would list.
 */
function screenFor(name: string): Parameters<TurnRunner["screen"]>[1] {
  if (name === "washer") return { status: "shown", app: "YouTube in Safari", images: [] };
  if (name.startsWith("screen")) {
    return {
      status: "shown",
      app: "Safari",
      images: [{ jpeg: readFileSync(new URL("./screenhelp.jpg", import.meta.url)).toString("base64") }],
      windows: [
        { app: "Safari", box: { x: 0, y: 30, width: 620, height: 950 }, front: true },
        { app: "Slack", box: { x: 640, y: 120, width: 360, height: 560 } },
      ],
    };
  }
  return { status: "shown", images: [] };
}

// ---- count tokens by reading the usage in OpenAI's stream ----
const used = { input: 0, cached: 0, output: 0, reasoning: 0, calls: 0 };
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
    used.reasoning += u.output_tokens_details?.reasoning_tokens ?? 0;
  });
  return response;
};

async function run(name: string, question: string) {
  const sent: HelperMessage[] = [];
  const github = () => createGitHub({ token: env.GITHUB_TOKEN });
  const watcher = new BuildWatcher({ github, send: (m) => sent.push(m) });
  const marks: string[] = [];
  const start = performance.now();
  let firstText = 0;
  const memory = withMemory ? seededMemory() : undefined;
  const runner = new TurnRunner({
    stt: () => ({ open: () => ({ write() {}, finish: async () => question }) }) as never,
    tts: () => ({ async *speak() { yield new Uint8Array([0]); } }) as never,
    model: () => {
      const model = createModel(modelId, { openai: env.OPENAI_API_KEY }, { fetch: countingFetch });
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
      search: () => (live ? createBrave({ key: env.BRAVE_API_KEY }) : search),
      weather: () => ({ forecast: async () => undefined }) as never,
      city: () => "Pune",
      places,
      send: (m) => sent.push(m),
      builds: { github, watcher },
      gmail: () => gmail,
      ...(memory ? { memory } : {}),
    }),
    ...(memory ? { memory: () => memory.note() } : {}),
    photo: live ? createPhotoDownload() : async () => undefined,
    sightPhoto: live ? createSightPhotos() : async () => undefined,
    noteAboutNow: () => "[Today is Saturday 19 December 2026, 6 PM. The user is in Pune, India.]",
    send: (m) => {
      if (!firstText && (m.type === "turn.speech" || m.type === "turn.drawing")) firstText = performance.now() - start;
      sent.push(m);
    },
    log: (event) => marks.push(event),
  });
  runner.start("t");
  runner.screen("t", screenFor(name));
  await runner.end("t");
  watcher.stop();
  await new Promise((resolve) => setTimeout(resolve, save ? 2500 : 0)); // pictures can come after the answer
  const lines: string[] = [];
  for (const m of sent) {
    if (m.type === "turn.drawing") lines.push(`    ✎ [${m.line}] ${m.code.slice(0, 240)}`);
    if (m.type === "canvas.draw") lines.push(`    ✐ [${m.line}] canvas ${m.item.kind} ${JSON.stringify(m.item)}`);
    if (m.type === "widget.place") lines.push(`    ◎ place ${JSON.stringify({ anchor: m.anchor, size: m.size })}`);
    if (m.type === "video.play") lines.push(`    ▶ video.play ${m.videoId} ${m.title}`);
    if (m.type === "widget.update") lines.push(`    ▣ live card ${m.id} ${m.state}: ${m.title}`);
    if (m.type === "turn.source") lines.push(`    🔗 ${m.number} ${m.url}`);
    if (m.type === "turn.failed") lines.push(`    ✗ failed: ${m.message}`);
  }
  const said = (runner as unknown as { history: { lines: string[] }[] }).history.at(-1)?.lines ?? [];
  console.log(
    `\n=== ${name}: "${question}"  first output ${(firstText / 1000).toFixed(1)}s, total ${((performance.now() - start) / 1000).toFixed(1)}s`,
  );
  console.log(`    said: ${said.join(" | ")}`);
  console.log(lines.join("\n") || "    (no drawing)");
  if (save) {
    // Sentences, then the drawing lines and pictures that came with each one, as the replay page reads them.
    const rows: string[] = [];
    said.forEach((sentence, i) => {
      rows.push(sentence);
      for (const m of sent) {
        if (m.type === "turn.drawing" && m.line === i) rows.push(m.code);
      }
    });
    for (const m of sent) {
      if (m.type === "turn.photo") rows.push(`@photo ${m.number} data:${m.mime};base64,${m.data}`);
      if (m.type === "turn.map") rows.push(`@photo ${m.number} map`);
    }
    writeFileSync(new URL(`../../panel/dev/replies/live-${name}.txt`, import.meta.url), rows.join("\n") + "\n");
  }
  const dropped = marks.filter((m) => m.endsWith("_dropped"));
  if (dropped.length) console.log(`    dropped: ${dropped.join(", ")}`);
  console.log(`    abilities: ${marks.filter((m) => m.startsWith("ability")).join(", ") || "none"}`);
  if (memory) console.log(`    memory now: ${memory.facts().map((f) => f.text).join(" | ")}`);
}

for (const name of chosen.length ? chosen : Object.keys(scenarios)) {
  await run(name, scenarios[name] ?? name);
}
await new Promise((resolve) => setTimeout(resolve, 800));
// Prices per million tokens. Pass the model's real prices with --in, --cached and --out.
const price = { input: Number(flag("in") ?? 0.25), cached: Number(flag("cached") ?? 0.025), output: Number(flag("out") ?? 2) };
const cost = ((used.input - used.cached) * price.input + used.cached * price.cached + used.output * price.output) / 1e6;
console.log(`\ntokens: ${JSON.stringify(used)}  estimated cost $${cost.toFixed(4)} at $${price.input} in / $${price.output} out per M`);
