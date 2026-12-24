/**
 * The demo flows from start to finish, with the real abilities and the real turn code.
 *
 * Only the outside world is fake: the model's reply is written out here the way a model answers,
 * and search, places and GitHub give fixed results. Each test checks the messages the Mac app would
 * get, so it proves the plumbing (tools, cards, maps, placement, autoplay, live cards) works, not
 * how well a real model chooses. That part is checked live with dev/try-answers.ts.
 */
import { afterEach, describe, expect, it, vi } from "vitest";
import { createAbilities } from "../src/abilities/index.ts";
import type { GitHub } from "../src/builds/github.ts";
import { BuildWatcher } from "../src/builds/watcher.ts";
import type { ChatModel, ToolCalls } from "../src/models/types.ts";
import type { Places } from "../src/places/appPlaces.ts";
import type { HelperMessage } from "../src/protocol.ts";
import type { SearchResult, WebSearch } from "../src/search/brave.ts";
import { TurnRunner } from "../src/turn.ts";

type Step = string | ToolCalls;
const call = (name: string, input: unknown, id = name): ToolCalls => ({ calls: [{ id, name, input }], replay: "kept" });

const videos: SearchResult[] = [
  { title: "Avicii - Levels", source: "YouTube", text: "Official video", url: "https://www.youtube.com/watch?v=_ovdm2yX4MA", seconds: 200 },
  { title: "Levels (Lyric Video)", source: "YouTube", text: "Lyrics", url: "https://www.youtube.com/watch?v=abcdefghijk", seconds: 210 },
];
const news: SearchResult[] = [1, 2, 3].map((i) => ({
  title: `Story ${i}`, source: "Reuters", age: `${i} hours ago`, text: "A line.", forAI: "The facts.",
  url: `https://example.com/story-${i}`, photoUrl: `https://imgs.search.brave.com/photo-${i}.jpg`,
}));
const search: WebSearch = { search: async (request) => (request.kind === "video" ? videos : news) };
const places: Places = {
  async find() {
    return {
      places: [
        { placeId: "near", title: "Starbucks", address: "MG Road", metres: 650, walkMinutes: 9, carMinutes: 4 },
        { placeId: "far", title: "Starbucks", address: "Ambience Mall", metres: 2400, carMinutes: 8 },
      ],
    };
  },
};
const run = (status: string, conclusion: string | null) => ({
  id: 7, status, conclusion, display_title: "Fix login on Safari", html_url: "https://github.com/jaibhasin/mitra/actions/runs/7",
  run_started_at: "2026-12-19T12:00:00Z", created_at: "2026-12-19T12:00:00Z", updated_at: "2026-12-19T12:03:00Z",
});
let buildStep = 0;
const github: GitHub = {
  async get(path) {
    if (path.startsWith("user/repos")) return [{ full_name: "jaibhasin/mitra" }, { full_name: "jaibhasin/readflow" }];
    if (path.includes("/jobs")) return { jobs: [{ name: "Tests", status: "in_progress", conclusion: null, started_at: "2026-12-19T12:00:00Z", completed_at: null }] };
    if (path.includes("actions/runs?")) return { workflow_runs: [buildStep++ === 0 ? run("in_progress", null) : run("completed", "success")] };
    throw new Error(`unexpected ${path}`);
  },
};

/** Ask one question; the model answers each round with the next step of the script. */
async function ask(question: string, script: Step[][]) {
  const sent: HelperMessage[] = [];
  const seen: { tools: string[]; text: string }[] = [];
  const model: ChatModel = {
    async *stream(request) {
      seen.push({ tools: (request.tools ?? []).map((t) => t.name), text: JSON.stringify(request.messages) });
      for (const step of script[seen.length - 1] ?? []) yield step;
    },
  };
  const watcher = new BuildWatcher({ github: () => github, send: (m) => sent.push(m) });
  const runner = new TurnRunner({
    stt: () => ({ open: () => ({ write() {}, finish: async () => question }) }),
    tts: () => ({ service: "Sarvam", async *speak() { yield new Uint8Array([1]); } }),
    model: () => model,
    modelService: () => "OpenAI",
    abilities: createAbilities({
      search: () => search,
      weather: () => ({ forecast: async () => undefined }) as never,
      city: () => "Pune",
      places,
      send: (m) => sent.push(m),
      builds: { github: () => github, watcher },
    }),
    photo: async () => undefined,
    sightPhoto: async () => undefined,
    noteAboutNow: () => "",
    send: (m) => sent.push(m),
    log: () => {},
  });
  runner.start("t");
  runner.screen("t", { status: "shown", images: [] });
  await runner.end("t");
  watcher.stop();
  const drawn = sent.filter((m) => m.type === "turn.drawing").map((m) => m.code);
  return { sent, seen, drawn, types: sent.map((m) => m.type) };
}

afterEach(() => vi.useRealTimers());

describe("demo flows, end to end", () => {
  it('"hi" is only talk: no tools run and nothing is drawn', async () => {
    const t = await ask("Hi Mitra", [["Hey Jai, good to hear you. What's up?"]]);
    expect(t.drawn).toEqual([]);
    expect(t.types).toContain("turn.done");
    expect(t.types).not.toContain("widget.place");
  });

  it("nearest Starbucks: a map of only the best place, the real times, a tip, sized by the AI", async () => {
    const t = await ask("How far is the nearest Starbucks?", [
      ["Let me look.", call("find_places", { queries: ["Starbucks"], near: "me" })],
      [
        "The nearest Starbucks is at MG Road, a nine minute walk.\n",
        'place = Place("medium")\nroot = Stack([map, times])\nmap = Map([1])\n',
        "Walking is quicker than parking there.\n",
        'times = Card("Getting there", [Stack([Fact("Walk", "9 min", "650 m"), Fact("Drive", "4 min", "by car")], "row"), tip])\n',
        'tip = Paper("Tip", "", [s1], {width: 440, height: 56})\ns1 = Sketch("an easy walk", [16, 18], 18)\n',
      ],
    ]);
    // The model saw the real walking and driving times from the place search.
    expect(t.seen[1]!.text).toContain("9 min walk");
    expect(t.sent).toContainEqual(expect.objectContaining({ type: "widget.place", size: "medium" }));
    const map = t.sent.find((m) => m.type === "turn.map");
    expect(map).toMatchObject({ placeIds: ["near"] }); // only the best place, so the route is drawn
    expect(t.drawn.join("\n")).toContain('Fact("Walk", "9 min"');
    expect(t.drawn.join("\n")).toContain("Sketch(");
    expect(t.drawn.join("\n")).not.toContain("Place("); // the Place line is not drawn
  });

  it('"play Levels": finds it and starts it with no card and no click', async () => {
    const t = await ask("Play Levels on YouTube", [
      [call("find_videos", { query: "Avicii Levels" })],
      [call("play_video", { number: 1 })],
      [
        "Playing Levels.\n",
        'place = Place("video", "small")\nroot = Stack([facts])\n',
        'facts = Card("Levels", [Fact("Artist", "Avicii", "2011")])\n',
      ],
    ]);
    expect(t.sent).toContainEqual({ type: "video.play", turnId: "t", videoId: "_ovdm2yX4MA", title: "Avicii - Levels" });
    expect(t.sent).toContainEqual(expect.objectContaining({ type: "widget.place", besideVideo: true, size: "small" }));
    expect(t.drawn.join("\n")).not.toMatch(/Video\(/); // no video card on top of the video
  });

  it("GitHub build: opens a live card that updates itself", async () => {
    vi.useFakeTimers({ toFake: ["setTimeout", "clearTimeout"] });
    const t = await ask("How's the mitra build going?", [
      [call("watch_builds", { repository: "mitra" })],
      ["The mitra build is running its tests now."],
    ]);
    const cards = t.sent.filter((m) => m.type === "widget.update");
    expect(cards[0]).toMatchObject({ id: "build:jaibhasin/mitra", state: "running" });
    expect(t.seen[1]!.text).toContain("live card is on screen");
    expect(t.drawn).toEqual([]); // the live card is the visual
  });

  it("news: real stories become verified cards with their photos and links", async () => {
    const t = await ask("What's the news?", [
      ["Let me check.", call("search_web", { query: "news today", kind: "news", freshness: "day" })],
      ["Three big stories today.\nroot = Stack([a, b])\na = Show(1)\nb = Show(2)\n"],
    ]);
    expect(t.drawn.join("\n")).toMatch(/News\(1, "Story 1", "Reuters"/);
    expect(t.sent).toContainEqual({ type: "turn.source", turnId: "t", number: 1, url: "https://example.com/story-1" });
  });
});
