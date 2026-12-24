/**
 * Sarvam "speaking": turns one sentence of text into sound, streamed as it is made.
 *
 * Where it fits: the default voice. (sarvam.ts is the other half of Sarvam: hearing the user.)
 * It uses the same key as the hearing.
 *
 * Sarvam has two voice models, and the voice's name tells which one it belongs to:
 *
 *   "ishita"                    ──▶ bulbul:v3        a plain name; first sound after about 0.3 s
 *   "amelia_en_conversational"  ──▶ bulbul:v4-flash  person_language_style; about 0.2 s
 *
 * Measured on 20 December 2026. The free Fish Audio voice took 0.5 to 1.2 s.
 */
import { ServiceError } from "../errors.ts";
import { streamSound } from "./streamSound.ts";
import type { TextToSpeech } from "./types.ts";

const URL = "https://api.sarvam.ai/text-to-speech/stream";
const modelFor = (voiceId: string) => (voiceId.includes("_") ? "bulbul:v4-flash" : "bulbul:v3");

/** How fast it talks: 1 is normal, and Sarvam allows 0.5 to 2. Jai's pick, a touch quicker than normal. */
const PACE = 1.1;

/**
 * The writing Sarvam can read: digits, Latin letters, Indian scripts and Arabic. It answers HTTP 400
 * to a text with none of these, such as "..." or "🎉", and that would end the whole answer.
 */
const READABLE =
  /[0-9\p{Script=Latin}\p{Script=Devanagari}\p{Script=Bengali}\p{Script=Gurmukhi}\p{Script=Gujarati}\p{Script=Oriya}\p{Script=Tamil}\p{Script=Telugu}\p{Script=Kannada}\p{Script=Malayalam}\p{Script=Arabic}]/u;

// Use the Indic script of each spoken line for text normalization. Hindi and
// Marathi share a script, so plain Devanagari defaults to Hindi.
const languages: [RegExp, string][] = [
  [/\p{Script=Devanagari}/u, "hi-IN"], [/\p{Script=Tamil}/u, "ta-IN"],
  [/\p{Script=Telugu}/u, "te-IN"], [/\p{Script=Bengali}/u, "bn-IN"],
  [/\p{Script=Kannada}/u, "kn-IN"], [/\p{Script=Malayalam}/u, "ml-IN"],
  [/\p{Script=Gujarati}/u, "gu-IN"], [/\p{Script=Gurmukhi}/u, "pa-IN"],
  [/\p{Script=Oriya}/u, "od-IN"],
];

export function createSarvamVoice(opts: { key?: string; voiceId: string; fetch?: typeof fetch }): TextToSpeech {
  const key = (opts.key ?? "").trim();
  return {
    service: "Sarvam",
    async *speak(text, signal) {
      if (key === "") throw new ServiceError("Sarvam", "missing_key");
      if (!READABLE.test(text)) return; // nothing to say: a silent line, and the answer goes on
      yield* streamSound({
        service: "Sarvam",
        url: URL,
        headers: { "api-subscription-key": key },
        body: {
          text,
          language_code: languages.find(([script]) => script.test(text))?.[1] ?? "en-IN",
          model: modelFor(opts.voiceId),
          speaker: opts.voiceId,
          pace: PACE,
          // Raw samples, the same shape the app already plays.
          output_audio_codec: "linear16",
          speech_sample_rate: 24000,
        },
        signal,
        fetch: opts.fetch,
      });
    },
  };
}
