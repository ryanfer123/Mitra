import { expect, it } from "vitest";
import { cachedVoice } from "../src/speech/cache.ts";

function setup() {
  const calls: string[] = [];
  const voice = cachedVoice({
    service: "Sarvam",
    async *speak(text) {
      calls.push(text);
      yield new Uint8Array([1,2]);
      if (text === "error") throw Error("offline");
      yield new Uint8Array([3,4]);
    }
  }, 8);
  async function play(text: string, signal = new AbortController().signal) {
    const result: number[] = [];
    for await (const chunk of voice.speak(text, signal)) result.push(...chunk);
    return result;
  }
  return { calls, play, voice };
}
it("replays completed speech and evicts the least recently used audio by byte budget", async () => {
  const { calls, play } = setup();
  for (const text of ["a", "b", "a", "c", "b"]) expect(await play(text)).toEqual([1,2,3,4]);
  expect(calls).toEqual(["a", "b", "c", "b"]);
});
it("never replays failed or incomplete lines and respects cancellation on hits", async () => {
  const { calls, play, voice } = setup();
  for (let i=0; i<2; i++) await expect(play("error")).rejects.toThrow("offline");
  for await (const _ of voice.speak("a", new AbortController().signal)) break;
  await play("a");
  expect(await play("a", AbortSignal.abort())).toEqual([]);
  expect(calls).toEqual(["error","error","a","a"]);
});

it("keeps automatic, Hindi and Marathi pronunciation separate for identical text", async () => {
  const calls: (string | undefined)[] = [];
  const voice = cachedVoice({
    service: "Sarvam",
    async *speak(_text, _signal, language) {
      calls.push(language);
      yield Uint8Array.of(calls.length, 0);
    },
  });
  const heard: number[] = [];
  for (const language of [undefined, "hi-IN", "mr-IN", "hi-IN", undefined, "mr-IN"]) {
    for await (const pcm of voice.speak("१२", new AbortController().signal, language)) heard.push(pcm[0]!);
  }
  expect(calls).toEqual([undefined, "hi-IN", "mr-IN"]);
  expect(heard).toEqual([1, 2, 3, 2, 1, 3]);
});
