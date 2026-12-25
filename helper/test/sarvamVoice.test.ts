/**
 * Tests for the Sarvam voice (src/speech/sarvamVoice.ts) and for choosing a voice (voices.ts).
 * A fake `fetch` stands in for the network. The streaming both voices share is tested in fish.test.ts.
 */
import { afterEach, describe, expect, it, vi } from "vitest";
import { createSarvamVoice } from "../src/speech/sarvamVoice.ts";
import { createVoice, DEFAULT_VOICE } from "../src/speech/voices.ts";

const signal = new AbortController().signal;
const collect = async (sound: AsyncIterable<Uint8Array>) => {
  const bytes: number[] = [];
  for await (const piece of sound) bytes.push(...piece);
  return bytes;
};
const answering = (status = 200) =>
  vi.fn(async (_url: string | URL | Request, _init?: RequestInit) => new Response(new Uint8Array([1, 2, 3, 4]), { status }));

describe("createSarvamVoice", () => {
  it("asks for raw 24 kHz sound in the chosen voice, and passes it on", async () => {
    const fetch = answering();
    const voice = createSarvamVoice({ key: " sk ", voiceId: "dev_en_conversational", fetch: fetch as typeof globalThis.fetch });
    expect(await collect(voice.speak("Hello there.", signal))).toEqual([1, 2, 3, 4]);
    const [url, init] = fetch.mock.calls[0]!;
    expect(String(url)).toBe("https://api.sarvam.ai/text-to-speech/stream");
    expect(new Headers(init?.headers).get("api-subscription-key")).toBe("sk");
    expect(JSON.parse(init?.body as string)).toEqual({
      text: "Hello there.",
      language_code: "en-IN",
      model: "bulbul:v4-flash",
      speaker: "dev_en_conversational",
      pace: 1.1,
      output_audio_codec: "linear16",
      speech_sample_rate: 24000,
    });
  });

  it("uses the v3 model for a voice with a plain name", async () => {
    const fetch = answering();
    await collect(createSarvamVoice({ key: "k", voiceId: "ishita", fetch: fetch as typeof globalThis.fetch }).speak("Hi.", signal));
    expect(JSON.parse(fetch.mock.calls[0]![1]?.body as string)).toMatchObject({ model: "bulbul:v3", speaker: "ishita" });
  });

  // Sarvam answers HTTP 400 to these, which would end the whole answer.
  it.each(["...", "🎉", "- ", "こんにちは。"])("stays silent for %j, which it can't read", async (text) => {
    const fetch = answering(400);
    const voice = createSarvamVoice({ key: "k", voiceId: "v", fetch: fetch as typeof globalThis.fetch });
    expect(await collect(voice.speak(text, signal))).toEqual([]);
    expect(fetch).not.toHaveBeenCalled();
  });

  it.each(["366.", "50%", "आज मौसम अच्छा है।", "வணக்கம்.", "Ça va?", "Hello means こんにちは."])("speaks %j", async (text) => {
    const voice = createSarvamVoice({ key: "k", voiceId: "v", fetch: answering() as typeof globalThis.fetch });
    expect(await collect(voice.speak(text, signal))).toHaveLength(4);
  });

  it.each([[403, "bad_key"], [429, "limit"], [500, "unavailable"]])("HTTP %i gives %s from Sarvam", async (status, problem) => {
    const voice = createSarvamVoice({ key: "k", voiceId: "v", fetch: answering(status) as typeof globalThis.fetch });
    await expect(collect(voice.speak("Hi.", signal))).rejects.toMatchObject({ service: "Sarvam", problem });
  });

  it("says when the key is missing, without calling Sarvam", async () => {
    const fetch = answering();
    const voice = createSarvamVoice({ key: "  ", voiceId: "v", fetch: fetch as typeof globalThis.fetch });
    await expect(collect(voice.speak("Hi.", signal))).rejects.toMatchObject({ service: "Sarvam", problem: "missing_key" });
    expect(fetch).not.toHaveBeenCalled();
  });
});

describe("createVoice", () => {
  afterEach(() => vi.unstubAllGlobals());
  const keys = { sarvam: "s", fish: "f" };

  it("uses Fish Audio for its 32-digit ids and Sarvam for every other voice", () => {
    expect(createVoice("536d3a5e000945adb7038665781a4aca", keys).service).toBe("Fish Audio");
    expect(createVoice("sophia_en_conversational", keys).service).toBe("Sarvam");
  });

  it("speaks with the default voice before any settings arrive", async () => {
    const fetch = answering();
    vi.stubGlobal("fetch", fetch);
    await collect(createVoice("", keys).speak("Hi.", signal));
    expect(JSON.parse(fetch.mock.calls[0]![1]?.body as string).speaker).toBe(DEFAULT_VOICE);
  });
});

it("normalizes mixed Hindi and English speech using hi-IN", async () => {
  const fetch = answering();
  const voice = createSarvamVoice({ key: "test", voiceId: "ishita", fetch });
  await collect(voice.speak("आपके Downloads में तीन PDF हैं।", signal));
  expect(JSON.parse(String(fetch.mock.calls[0]![1]?.body)).language_code).toBe("hi-IN");
});

it.each([["வணக்கம்", "ta-IN"], ["ನಮಸ್ಕಾರ", "kn-IN"], ["হ্যালো", "bn-IN"]])("selects speech language for %s", async (text, code) => {
  const fetch = answering();
  await collect(createSarvamVoice({ key: "test", voiceId: "ishita", fetch }).speak(text, signal));
  expect(JSON.parse(String(fetch.mock.calls[0]![1]?.body)).language_code).toBe(code);
});

it.each([
  ["तुमच्या फोल्डरमध्ये १२ फोटो आहेत.", "mr-IN"],
  ["मुंबई में १२ लोग हैं।", "hi-IN"],
  ["The word नमस्ते is a common greeting.", "en-IN"],
  ["नमस्ते என்றால் வணக்கம் என்று பொருள்.", "ta-IN"],
  ["ଓଡ଼ିଆ ଭାଷା", "od-IN"], ["తెలుగు", "te-IN"], ["മലയാളം", "ml-IN"],
  ["ગુજરાતી", "gu-IN"], ["ਪੰਜਾਬੀ", "pa-IN"],
])("normalizes %s as %s without changing the chosen voice", async (text, language_code) => {
  const fetch = answering();
  await collect(createSarvamVoice({ key: "test", voiceId: "ishita", fetch }).speak(text, signal));
  expect(JSON.parse(String(fetch.mock.calls[0]![1]?.body))).toMatchObject({text, language_code, speaker: "ishita"});
});

it("splits oversized speech without cutting emoji or losing text", async () => {
  const fetch = answering();
  const voice = createSarvamVoice({ key: "test", voiceId: "ishita", fetch });
  const text = "x".repeat(3499) + "🎉 next";
  await collect(voice.speak(text, signal));
  const parts = fetch.mock.calls.map(call => JSON.parse(String(call[1]?.body)).text);
  expect(parts).toEqual(["x".repeat(3499), "🎉 next"]);
});

it("interrupts before fetching another passage", async () => {
  const fetch = answering();
  const voice = createSarvamVoice({ key: "test", voiceId: "ishita", fetch });
  const abort = new AbortController();
  for await (const _ of voice.speak("hello ".repeat(700), abort.signal)) abort.abort();
  expect(fetch).toHaveBeenCalledTimes(1);
});

describe("optional narration", () => {
  const settings = {key:"k", voiceId:"narration", narrationModel:"test-narration"};
  it("limits each segment, drops performance controls and blocks redirects", async () => {
    const fetch = answering();
    const voice = createSarvamVoice({...settings,fetch:fetch as typeof globalThis.fetch});
    await collect(voice.speak("<happy>" + "हिन्दी शब्द ".repeat(100) + "[LAUGH]",signal));
    expect(fetch.mock.calls.length).toBeGreaterThan(1);
    for (const [,init] of fetch.mock.calls) {
      const body = JSON.parse(String(init?.body));
      expect(body.text.length).toBeLessThanOrEqual(500);
      expect(body.text).not.toMatch(/happy|LAUGH/);
      expect(body.language_code).toBe("hi-IN");
      expect(body.model).toBe("test-narration");
      expect(init?.redirect).toBe("error");
    }
  });

  it("uses the standard audio response when streaming is not available", async () => {
    const transport=vi.fn().mockResolvedValueOnce(new Response(null,{status:422}))
      .mockImplementation(async()=>Response.json({audios:["AQIDBA=="]}));
    const voice=createSarvamVoice({...settings,fetch:transport});
    for(const words of ["Hello.","Next."]) expect(await collect(voice.speak(words,signal))).toEqual([1,2,3,4]);
    expect(transport.mock.calls.map(c=>c[0].endsWith("/stream"))).toEqual([true,false,false]);
  });

  it("does not substitute a different voice during preview or after playback begins", async () => {
    const denied=vi.fn().mockImplementation(async()=>new Response(null,{status:403}));
    const preview=createSarvamVoice({...settings,sample:true,fetch:denied});
    await expect(collect(preview.speak("Hello.",signal))).rejects.toMatchObject({problem:"bad_key"});
    expect(denied).toHaveBeenCalledTimes(2);
    const broken=vi.fn(async()=>new Response(new ReadableStream({
      start(c){ c.enqueue(new Uint8Array([0,1])); },pull(c){ c.error(new Error("ended")); }
    })));
    await expect(collect(createSarvamVoice({...settings,fetch:broken}).speak("Hello.",signal))).rejects.toMatchObject({problem:"unavailable"});
    expect(broken).toHaveBeenCalledTimes(1);
  });

  it("recovers to the standard voice for normal replies when access ends", async () => {
    const transport=vi.fn().mockImplementationOnce(async()=>new Response(null,{status:422}))
      .mockImplementationOnce(async()=>new Response(null,{status:422}))
      .mockImplementation(async()=>new Response(new Uint8Array([0,1])));
    const voice=createSarvamVoice({...settings,fetch:transport});
    expect(await collect(voice.speak("Hello.",signal))).toEqual([0,1]);
    expect(JSON.parse(transport.mock.calls[2]![1].body).speaker).toBe("ishita");
  });
});
