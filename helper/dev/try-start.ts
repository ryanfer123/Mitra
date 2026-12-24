/**
 * Times how soon Mitra starts talking on 3D questions, with and without the opening line
 * (src/opening.ts). It asks the real model and the real voice, so it costs a cent or two.
 *
 *   node dev/try-start.ts [--save=folder] [--no-sarvam] [--model=gpt-6-luna] ["Your own question?" ...]
 *
 * --save writes every answer's sound as a WAV file, to hear how the opening joins the answer.
 * --no-sarvam pretends Sarvam is down, to hear the Mac's voice take over (only works on a Mac).
 *
 * Reads OPENAI_API_KEY and SARVAM_API_KEY from ../.env.
 */
import { mkdirSync, readFileSync, writeFileSync } from "node:fs";
import { join } from "node:path";
import { parseEnv } from "node:util";
import { createAbilities } from "../src/abilities/index.ts";
import { ServiceError } from "../src/errors.ts";
import { createModel } from "../src/models/catalog.ts";
import { writeOpening } from "../src/opening.ts";
import type { HelperMessage } from "../src/protocol.ts";
import { VoiceBackup } from "../src/speech/backup.ts";
import { createMacVoice } from "../src/speech/macVoice.ts";
import type { TextToSpeech } from "../src/speech/types.ts";
import { createVoice } from "../src/speech/voices.ts";
import { TurnRunner } from "../src/turn.ts";

const env = parseEnv(readFileSync(new URL("../../.env", import.meta.url), "utf8"));
const args = process.argv.slice(2);
const flag = (name: string) => args.find((a) => a.startsWith(`--${name}=`))?.split("=")[1];
const modelId = flag("model") ?? "gpt-6-luna";
const folder = flag("save");
const own = args.filter((a) => !a.startsWith("--"));
const questions = own.length > 0 ? own : [
  "How does the drum in a washing machine actually spin?",
  "Explain how a jet engine works.",
  "How does the heart pump blood?",
  "How does a door lock know the right key?",
];

// Count the tokens by reading the usage at the end of OpenAI's stream.
const used = { input: 0, cached: 0, output: 0 };
const countingFetch: typeof fetch = async (url, init) => {
  const response = await fetch(url, init);
  void response.clone().text().then((text) => {
    const found = [...text.matchAll(/"usage":(\{.*?"total_tokens":\d+\})/g)].at(-1);
    if (!found) return;
    const usage = JSON.parse(found[1]!);
    used.input += usage.input_tokens ?? 0;
    used.cached += usage.input_tokens_details?.cached_tokens ?? 0;
    used.output += usage.output_tokens ?? 0;
  }, () => {});
  return response;
};

const down: TextToSpeech = {
  service: "Sarvam",
  async *speak() {
    throw new ServiceError("Sarvam", "unavailable");
  },
};
const never = () => {
  throw new Error("not in this test");
};

interface Timed {
  first?: number;
  answer?: number;
  lines: string[];
  parts: number;
  problem?: string;
}

async function run(question: string, withOpening: boolean, name: string): Promise<Timed> {
  const model = () =>
    createModel(modelId, { openai: env.OPENAI_API_KEY, anthropic: env.ANTHROPIC_API_KEY }, { waiting: true, fetch: countingFetch });
  const backup = new VoiceBackup({ mac: createMacVoice(), tell: (message) => console.log(`  (${message})`) });
  const sound: Buffer[] = [];
  const result: Timed = { lines: [], parts: 0 };
  const runner = new TurnRunner({
    stt: () => ({ open: () => ({ write() {}, finish: async () => question }) }),
    tts: () => backup.behind(args.includes("--no-sarvam") ? down : createVoice("", { sarvam: env.SARVAM_API_KEY })),
    model,
    modelService: () => "OpenAI",
    ...(withOpening ? { opening: (ask, signal) => writeOpening(model(), ask, signal) } : {}),
    abilities: createAbilities({
      search: never,
      weather: never,
      gmail: never,
      city: () => undefined,
      places: { find: async () => ({ error: "failed" }) } as never,
      send: () => {},
      builds: { github: never, watcher: {} } as never,
    }),
    photo: async () => undefined,
    sightPhoto: async () => undefined,
    noteAboutNow: () => "[Today is Tuesday 22 December 2026, 11 AM.]",
    said: ({ lines }) => void (result.lines = lines),
    send: (message: HelperMessage) => {
      if (message.type === "turn.speech") sound.push(Buffer.from(message.pcm, "base64"));
      if (message.type === "turn.drawing") result.parts++;
      if (message.type === "turn.failed") result.problem = message.message;
    },
    log: (event, ms) => {
      if (event === "first_audio") result.first = ms / 1000;
      if (event === "answer_audio") result.answer = ms / 1000;
    },
  });
  runner.start("t");
  runner.screen("t", { status: "shown", images: [] });
  await runner.end("t");
  if (folder) {
    mkdirSync(folder, { recursive: true });
    writeFileSync(join(folder, `${name}.wav`), wav(Buffer.concat(sound)));
  }
  return result;
}

/** Raw 24 kHz sound with the 44 bytes in front that make it a WAV file. */
function wav(pcm: Buffer): Buffer {
  const head = Buffer.alloc(44);
  head.write("RIFF", 0);
  head.writeUInt32LE(36 + pcm.length, 4);
  head.write("WAVEfmt ", 8);
  head.writeUInt32LE(16, 16);
  head.writeUInt16LE(1, 20); // plain samples
  head.writeUInt16LE(1, 22); // one channel
  head.writeUInt32LE(24_000, 24);
  head.writeUInt32LE(48_000, 28);
  head.writeUInt16LE(2, 32);
  head.writeUInt16LE(16, 34);
  head.write("data", 36);
  head.writeUInt32LE(pcm.length, 40);
  return Buffer.concat([head, pcm]);
}

const seconds = (n: number | undefined) => (n === undefined ? "   -  " : `${n.toFixed(1)} s`.padStart(6));
const problem = ({ problem }: Timed) => (problem ? `  ✗ ${problem}` : "");
const firsts: { before: number[]; after: number[] } = { before: [], after: [] };
for (const [i, question] of questions.entries()) {
  console.log(`\n${question}`);
  // Both at the same time, so a slow moment at the service counts for both.
  const [before, after] = await Promise.all([
    run(question, false, `${i + 1}-before`),
    run(question, true, `${i + 1}-after`),
  ]);
  console.log(`  without an opening: first sound ${seconds(before.first)}${problem(before)}`);
  console.log(
    `  with an opening:    first sound ${seconds(after.first)}, the answer itself ${seconds(after.answer ?? after.first)}${problem(after)}`,
  );
  console.log(`    said: ${after.lines.slice(0, 3).join(" | ")}   (${after.lines.length} lines, ${after.parts} drawing lines)`);
  if (before.first !== undefined) firsts.before.push(before.first);
  if (after.first !== undefined) firsts.after.push(after.first);
}
const middle = (list: number[]) => [...list].sort((a, b) => a - b)[Math.floor(list.length / 2)];
console.log(`\nmiddle value: ${seconds(middle(firsts.before))} without, ${seconds(middle(firsts.after))} with an opening`);
await new Promise((resolve) => setTimeout(resolve, 500));
// The same prices as in try-answers.ts, doubled because spoken answers use the fast mode.
const cost = (2 * ((used.input - used.cached) * 0.25 + used.cached * 0.025 + used.output * 2)) / 1e6;
console.log(`tokens ${JSON.stringify(used)}, about $${cost.toFixed(3)} for the model (the voice comes on top)`);
if (folder) console.log(`sound saved in ${folder}`);
process.exit(0);
