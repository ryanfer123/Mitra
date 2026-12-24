/**
 * Tries real questions that should make Mitra act on the Mac, against a real model, and prints which
 * action it asked for. Nothing happens on any Mac: every app.do gets a made-up "done". For checking
 * that the agent picks the right tool. Costs real money: keep it small.
 *
 *   NODE_USE_ENV_PROXY=1 node --experimental-strip-types dev/try-actions.ts [scenario ...]
 *
 * Reads OPENAI_API_KEY from ../.env and uses gpt-6-luna. Prints a cost estimate at the end.
 */
import { readFileSync } from "node:fs";
import { parseEnv } from "node:util";
import { AppActions } from "../src/actions/appActions.ts";
import { createAbilities } from "../src/abilities/index.ts";
import { createModel } from "../src/models/catalog.ts";
import type { HelperMessage } from "../src/protocol.ts";
import { TurnRunner } from "../src/turn.ts";

const env = parseEnv(readFileSync(new URL("../../.env", import.meta.url), "utf8"));

const scenarios: Record<string, { question: string; textBox?: boolean }> = {
  reply: { question: "Write a polite reply saying I'll be ten minutes late.", textBox: true },
  windows: { question: "Put Chrome on the left and Notion on the right." },
  reminder: { question: "Remind me at 6 pm tomorrow to call mum." },
  calendar: { question: "What's on my calendar tomorrow?" },
  tabs: { question: "Go to my GitHub tab." },
  darkmode: { question: "Turn on dark mode." },
  tests: { question: "Run the tests in mitra and tell me if they pass." },
  git: { question: "Is there anything uncommitted in mitra?" },
};

const used = { input: 0, output: 0 };
const countingFetch: typeof fetch = async (url, init) => {
  const response = await fetch(url, init);
  void response.clone().text().then((text) => {
    const match = [...text.matchAll(/"usage":(\{.*?"total_tokens":\d+\})/g)].at(-1);
    if (!match) return;
    const u = JSON.parse(match[1]!);
    used.input += u.input_tokens ?? 0;
    used.output += u.output_tokens ?? 0;
  });
  return response;
};

async function run(name: string, { question, textBox }: { question: string; textBox?: boolean }) {
  const asked: string[] = [];
  let actions: AppActions | undefined;
  const send = (m: HelperMessage) => {
    if (m.type !== "app.do") return;
    asked.push(JSON.stringify(m.action));
    // A pretend Mac: the calendar has one event, a script waits for a click, anything else is done.
    const text = m.action.kind === "readCalendar" ? "Sun 20 Dec, 11:00 to 12:00: Standup" : undefined;
    const status = m.action.kind === "script" || (m.action.kind === "command" && m.action.program !== "git") ? "waiting" : "done";
    setTimeout(() => actions?.answer({ type: "app.did", id: m.id, status, ...(text ? { text } : {}) }), 10);
  };
  actions = new AppActions(send);
  const runner = new TurnRunner({
    stt: () => ({ open: () => ({ write() {}, finish: async () => question }) }) as never,
    tts: () => ({ async *speak() { yield new Uint8Array([0]); } }) as never,
    model: () => createModel("gpt-6-luna", { openai: env.OPENAI_API_KEY }, { fetch: countingFetch }),
    modelService: () => "OpenAI",
    abilities: createAbilities({
      search: () => ({ search: async () => [] }),
      weather: () => ({ forecast: async () => undefined }) as never,
      city: () => "Pune",
      places: { find: async () => ({ places: [] }) } as never,
      send: () => {},
      actions,
    }),
    photo: async () => undefined,
    sightPhoto: async () => undefined,
    notes: () => actions!.note(),
    cardNews: () => actions!.news(),
    noteAboutNow: () => "[Today is Saturday 19 December 2026, 21:30. The user's region is IN. They live in Pune.]",
    send: () => {},
    log: () => {},
  });
  runner.start("t");
  const box = textBox ? { textBox: { state: "ready" as const } } : {};
  runner.screen("t", { status: "shown", app: textBox ? "WhatsApp" : "Finder", images: [], ...box });
  await runner.end("t");
  const said = (runner as unknown as { history: { lines: string[] }[] }).history.at(-1)?.lines ?? [];
  console.log(`\n=== ${name}: "${question}"\n    asked: ${asked.join(" | ") || "nothing"}\n    said: ${said.join(" ")}`);
  // A card was waiting: pretend the user clicked it, and see what Mitra says by itself.
  if (asked.some((a) => a.includes('"command"') && !a.includes('"git"'))) {
    actions.outcome({ type: "app.outcome", summary: "Run npm test", status: "failed", text: "Tests 2 failed | 731 passed\nFAIL test/weather.test.ts > reads the wind" });
    await runner.cardDone("t2");
    console.log(`    after the click: ${(runner as unknown as { history: { lines: string[] }[] }).history.at(-1)?.lines.join(" ")}`);
  }
}

const chosen = process.argv.slice(2).filter((a) => !a.startsWith("--"));
for (const name of chosen.length ? chosen : Object.keys(scenarios)) await run(name, scenarios[name]!);
console.log(`\ntokens in ${used.input}, out ${used.output}, about $${((used.input * 0.25 + used.output * 2) / 1e6).toFixed(4)}`);
