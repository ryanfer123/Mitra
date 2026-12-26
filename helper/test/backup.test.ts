/**
 * Tests for the backup voice: speech/backup.ts (when the Mac's voice takes over) and
 * speech/macVoice.ts (a stand-in for the `say` command, because these tests also run on Linux).
 */
import { chmodSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { afterAll, afterEach, describe, expect, it, vi } from "vitest";
import { ServiceError } from "../src/errors.ts";
import type { Problem } from "../src/errors.ts";
import { SILENCE_MS, STAY_MS, VoiceBackup } from "../src/speech/backup.ts";
import { createMacVoice, samplesIn } from "../src/speech/macVoice.ts";
import type { TextToSpeech } from "../src/speech/types.ts";

const live = () => new AbortController().signal;
/** Sarvam's sound is all 1s, the Mac's all 2s, and the breath between them all 0s. */
const SARVAM = new Uint8Array([1, 1]);
const MAC = new Uint8Array([2, 2]);
async function listen(sound: AsyncIterable<Uint8Array>): Promise<number[]> {
  const heard: number[] = [];
  for await (const piece of sound) if (heard.at(-1) !== piece[0]) heard.push(piece[0]!);
  return heard;
}

function setup(speak: TextToSpeech["speak"]) {
  let time = 1_000_000;
  const told: string[] = [];
  const macSaid: string[] = [];
  const asked: string[] = [];
  const state = { macWorks: true };
  const backup = new VoiceBackup({
    mac: {
      async *speak(text) {
        if (!state.macWorks) throw new Error("not a Mac");
        macSaid.push(text);
        yield MAC;
      },
    },
    tell: (message) => told.push(message),
    now: () => time,
  });
  const voice = backup.behind({ service: "Sarvam", speak: (text, signal) => (asked.push(text), speak(text, signal)) });
  return { backup, voice, told, macSaid, asked, state, wait: (ms: number) => (time += ms) };
}
const failing = (problem: Problem): TextToSpeech["speak"] =>
  async function* () {
    throw new ServiceError("Sarvam", problem);
  };

describe("VoiceBackup", () => {
  afterEach(() => void vi.useRealTimers());

  it("stays out of the way while the voice works", async () => {
    const { voice, told, macSaid } = setup(async function* () { yield SARVAM; });
    expect(await listen(voice.speak("One.", live()))).toEqual([1]);
    expect(voice.service).toBe("Sarvam");
    expect([told, macSaid]).toEqual([[], []]);
  });

  it.each([
    ["missing_key", "No Sarvam key. Using your Mac's voice."],
    ["bad_key", "Sarvam didn't take your key. Using your Mac's voice."],
    ["limit", "Sarvam limit reached. Using your Mac's voice."],
    ["refused", "Sarvam refused this voice. Using your Mac's voice."],
    ["unavailable", "Can't reach Sarvam. Using your Mac's voice."],
  ] as const)("takes over for %s, and says so once", async (problem, message) => {
    const { voice, told, macSaid, asked } = setup(failing(problem));
    expect(await listen(voice.speak("One.", live()))).toEqual([2]);
    expect(await listen(voice.speak("Two.", live()))).toEqual([2]);
    expect(macSaid).toEqual(["One.", "Two."]);
    expect(asked).toEqual(["One."]); // the second line doesn't wait for Sarvam to fail again
    expect(told).toEqual([message]);
    expect(message.length).toBeLessThanOrEqual(55); // one line in the notch
  });

  it("says a line that broke off halfway again from its start, after a breath", async () => {
    const { voice, macSaid } = setup(async function* () {
      yield SARVAM;
      throw new ServiceError("Sarvam", "unavailable");
    });
    expect(await listen(voice.speak("The whole line.", live()))).toEqual([1, 0, 2]);
    expect(macSaid).toEqual(["The whole line."]);
  });

  it("starts the backup after 3.5 seconds without a first packet", async () => {
    vi.useFakeTimers();
    let stopped = false;
    const { voice, told } = setup((_text, signal) => ({
      async *[Symbol.asyncIterator]() {
        signal.addEventListener("abort", () => (stopped = true));
        await new Promise(() => {});
      },
    }));
    const heard = listen(voice.speak("One.", live()));
    expect(SILENCE_MS).toBe(3500);
    await vi.advanceTimersByTimeAsync(SILENCE_MS - 1);
    expect(told).toEqual([]);
    await vi.advanceTimersByTimeAsync(1);
    expect(await heard).toEqual([2]);
    expect(stopped).toBe(true); // the stuck request isn't left open
    expect(vi.getTimerCount()).toBe(0);
  });

  it("tries the voice again after a minute, or at once with new settings", async () => {
    let works = false;
    const { backup, voice, wait, told } = setup(async function* () {
      if (!works) throw new ServiceError("Sarvam", "limit");
      yield SARVAM;
    });
    await listen(voice.speak("One.", live()));
    works = true;
    expect(await listen(voice.speak("Two.", live()))).toEqual([2]);
    wait(STAY_MS);
    expect(await listen(voice.speak("Three.", live()))).toEqual([1]);
    works = false;
    await listen(voice.speak("Four.", live()));
    expect(told).toHaveLength(2); // it had worked in between, so this is news again
    works = true;
    backup.reset();
    expect(await listen(voice.speak("Five.", live()))).toEqual([1]);
  });

  it("reports the first problem when there is no backup either", async () => {
    const { voice, state, told } = setup(failing("limit"));
    state.macWorks = false;
    await expect(listen(voice.speak("One.", live()))).rejects.toMatchObject({ service: "Sarvam", problem: "limit" });
    expect(told).toEqual([]);
  });

  it("stays silent when the user interrupts", async () => {
    const stop = new AbortController();
    const { voice, macSaid, told } = setup(async function* () {
      yield SARVAM;
      stop.abort();
      throw new ServiceError("Sarvam", "unavailable");
    });
    expect(await listen(voice.speak("One.", stop.signal))).toEqual([1]);
    expect([macSaid, told]).toEqual([[], []]);
  });
});

/** A small WAV file, with a block we don't know in front of the sound, as `say` writes one too. */
function wavFile(samples: number[]): Buffer {
  const block = (name: string, body: Buffer) => {
    const size = Buffer.alloc(4);
    size.writeUInt32LE(body.length);
    return Buffer.concat([Buffer.from(name), size, body, Buffer.alloc(body.length % 2)]);
  };
  const blocks = [block("fmt ", Buffer.alloc(16)), block("FLLR", Buffer.alloc(7)), block("data", Buffer.from(samples))];
  return block("RIFF", Buffer.concat([Buffer.from("WAVE"), ...blocks]));
}

describe("samplesIn", () => {
  it("finds the sound behind other blocks", () => expect([...samplesIn(wavFile([5, 6, 7, 8]))]).toEqual([5, 6, 7, 8]));
  it("refuses anything else", () => expect(() => samplesIn(Buffer.from("not a sound file"))).toThrow());
});

describe("createMacVoice", () => {
  const folder = mkdtempSync(join(tmpdir(), "mitra-say-"));
  afterAll(() => rmSync(folder, { recursive: true }));
  writeFileSync(join(folder, "sound.wav"), wavFile([5, 6, 7, 8]));
  /** Stands in for `say`: notes its arguments and its input, then writes the sound where asked. */
  const tool = (last: string) => {
    const path = join(folder, `say-${Math.random()}`);
    writeFileSync(path, `#!/bin/sh\necho "$@" > ${folder}/arguments\ncat > ${folder}/input\n${last}\n`);
    chmodSync(path, 0o755);
    return path;
  };
  const collect = async (sound: AsyncIterable<Uint8Array>) => {
    const bytes: number[] = [];
    for await (const piece of sound) bytes.push(...piece);
    return bytes;
  };

  it("gives the sound, and passes the words through the input only", async () => {
    const mac = createMacVoice(tool(`cp ${folder}/sound.wav "$2"`));
    expect(await collect(mac.speak("Air [[rate 900]] rushes in.", live()))).toEqual([5, 6, 7, 8]);
    expect(readFileSync(join(folder, "input"), "utf8")).toBe("Air  rate 900  rushes in.");
    expect(readFileSync(join(folder, "arguments"), "utf8")).not.toContain("rushes");
  });

  it("says nothing for a line without words", async () => {
    expect(await collect(createMacVoice("/no/such/tool").speak("...", live()))).toEqual([]);
  });

  it("fails when there is no `say`, or it fails", async () => {
    await expect(collect(createMacVoice("/no/such/tool").speak("Hi.", live()))).rejects.toThrow();
    await expect(collect(createMacVoice(tool("exit 1")).speak("Hi.", live()))).rejects.toThrow();
  });

  it("stops at once when the user interrupts", async () => {
    const stop = new AbortController();
    const sound = collect(createMacVoice(tool("exec sleep 30")).speak("Hi.", stop.signal));
    setTimeout(() => stop.abort(), 50);
    await expect(sound).rejects.toThrow();
  });
});

it("matches installed speech voices without guessing unavailable names", async () => {
  const {matchingVoice} = await import("../src/speech/macVoice.ts");
  const list = "Lekha (Hindi (India)) hi_IN   # नमस्ते\nVani ta_IN  # Hi\nOther mr_IN # नमस्कार";
  expect(matchingVoice(list, "hi")).toBe("Lekha (Hindi (India))");
  expect(matchingVoice(list, "hi", "mr-IN")).toBe("Other");
  expect(matchingVoice(list, "ta")).toBe("Vani");
  expect(matchingVoice(list, "kn")).toBeUndefined();
});
