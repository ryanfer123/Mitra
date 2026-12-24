/**
 * Fish Audio "speaking": turns one sentence of text into sound, streamed as it is made.
 *
 * Where it fits: the second choice of voice. Sarvam (sarvamVoice.ts) is the default because it
 * starts sooner; Fish Audio stays for Ethan, an American English voice. voices.ts picks between them.
 */
import { ServiceError } from "../errors.ts";
import { streamSound } from "./streamSound.ts";
import type { TextToSpeech } from "./types.ts";

const URL = "https://api.fish.audio/v1/tts";

/**
 * The free version of Fish Audio's best voice model. It sounds the same as "s3-pro" but has a
 * fair-use limit and starts a little slower: it accepts latency "low" below, but runs as "balanced".
 * For the paid, faster version, change this to "s3-pro".
 */
const MODEL = "s3-pro-free";

export function createFish(opts: { key?: string; voiceId: string; fetch?: typeof fetch }): TextToSpeech {
  const key = (opts.key ?? "").trim();
  return {
    service: "Fish Audio",
    async *speak(text, signal) {
      if (key === "") throw new ServiceError("Fish Audio", "missing_key");
      yield* streamSound({
        service: "Fish Audio",
        url: URL,
        headers: { authorization: `Bearer ${key}`, model: MODEL },
        body: { text, reference_id: opts.voiceId, format: "pcm", sample_rate: 24000, latency: "low" },
        signal,
        fetch: opts.fetch,
      });
    },
  };
}
