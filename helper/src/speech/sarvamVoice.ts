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
import { ServiceError, problemForStatus } from "../errors.ts";
import { streamSound } from "./streamSound.ts";
import type { TextToSpeech } from "./types.ts";

const URL = "https://api.sarvam.ai/text-to-speech/stream";
const modelFor = (voiceId: string) => (voiceId.includes("_") ? "bulbul:v4-flash" : "bulbul:v3");

/** A little faster than the selected speaker’s natural pace. */
const PACE = 1.1;

/**
 * The writing Sarvam can read: digits, Latin letters, Indian scripts and Arabic. It answers HTTP 400
 * to a text with none of these, such as "..." or "🎉", and that would end the whole answer.
 */
const READABLE =
  /[0-9\p{Script=Latin}\p{Script=Devanagari}\p{Script=Bengali}\p{Script=Gurmukhi}\p{Script=Gujarati}\p{Script=Oriya}\p{Script=Tamil}\p{Script=Telugu}\p{Script=Kannada}\p{Script=Malayalam}\p{Script=Arabic}]/u;

// Prefer the dominant script over a fixed priority list. Short English product
// names in Indic sentences should not change how numbers are pronounced.
const languages: [RegExp, string][] = [
  [/\p{Script=Devanagari}/gu, "hi-IN"], [/\p{Script=Tamil}/gu, "ta-IN"],
  [/\p{Script=Telugu}/gu, "te-IN"], [/\p{Script=Bengali}/gu, "bn-IN"],
  [/\p{Script=Kannada}/gu, "kn-IN"], [/\p{Script=Malayalam}/gu, "ml-IN"],
  [/\p{Script=Gujarati}/gu, "gu-IN"], [/\p{Script=Gurmukhi}/gu, "pa-IN"],
  [/\p{Script=Oriya}/gu, "od-IN"],
];

// Marathi and Hindi share Devanagari. Only switch for strong Marathi cues.
const marathi = /(?:^|[^\p{L}\p{M}])(?:आहे|आहेत|नाही|तुम्ही|तुमच्या|आपल्या|माझ्या|तुम्हाला|करा|म्हणजे|मध्ये|किंवा|आणि|होतेच|मिळेल|असेल|आहोत|पाहिजे|आहेस)(?=$|[^\p{L}\p{M}])/u;
function languageFor(text: string): string {
  if (/^[\x00-\x7F]*$/.test(text)) return "en-IN";
  let best = 0;
  let code = "en-IN";
  for (const [script, language] of languages) {
    const count = text.match(script)?.length ?? 0;
    if (count > best) { best = count; code = language; }
  }
  if (best * 2 < (text.match(/\p{Script=Latin}/gu)?.length ?? 0)) return "en-IN";
  return code === "hi-IN" && marathi.test(text) ? "mr-IN" : code;
}

// Bulbul HTTP streaming accepts up to 3,500 characters per request. Split
// unusually long pasted passages at a space, or a grapheme for unbroken text.
function* passages(text: string, max = 3500) {
  while (text.length > max) {
    const part = text.slice(0, max);
    let end = Math.max(part.lastIndexOf(" "), part.lastIndexOf("\n")) + 1;
    if (end < max / 2) {
      const segmenter = new Intl.Segmenter(undefined, { granularity: "grapheme" });
      end = segmenter.segment(text).containing(max)?.index || max;
      if (/[\uD800-\uDBFF]/.test(text[end - 1]!)) end--;
    }
    yield text.slice(0, end);
    text = text.slice(end);
  }
  yield text;
}

type VoiceOptions = {
  key?: string; voiceId: string; fetch?: typeof fetch; narrationModel?: string; sample?: boolean;
};

// Keep markup in a quoted passage from becoming a performance direction.
function spokenText(text: string) {
  return text.replace(/<\/?(?:happy|sad|angry|fear|confused|lust|whisper|shout)>|\[(?:laugh|cry|sigh|cough)\]/gi, " ").trim();
}

async function recorded(body: object, key: string, signal: AbortSignal, transport = fetch) {
  const response = await transport("https://api.sarvam.ai/text-to-speech", {
    method: "POST", redirect: "error", signal,
    headers: { "api-subscription-key": key, "content-type": "application/json" },
    body: JSON.stringify(body),
  });
  if (!response.ok) {
    await response.body?.cancel().catch(() => {});
    throw new ServiceError("Sarvam", problemForStatus(response.status));
  }
  const data = await response.json() as { audios?: unknown[] };
  const encoded = data?.audios?.[0];
  if (typeof encoded !== "string" || encoded.length > 12_000_000)
    throw new ServiceError("Sarvam", "unavailable");
  const pcm = Buffer.from(encoded, "base64");
  if (!pcm.length || pcm.length % 2 !== 0) throw new ServiceError("Sarvam", "unavailable");
  return pcm;
}

export function createSarvamVoice(opts: VoiceOptions): TextToSpeech {
  const key = (opts.key ?? "").trim();
  const expressive = opts.voiceId === "narration";
  const model = expressive ? opts.narrationModel : undefined;
  let streamAllowed = true;
  let disabled = !model;
  const standard = expressive ? "ishita" : opts.voiceId;
  return {
    service: "Sarvam",
    async *speak(text, signal, requestedLanguage) {
      if (key === "") throw new ServiceError("Sarvam", "missing_key");
      const stream = (body: object) => streamSound({
        service:"Sarvam", url:URL, headers:{"api-subscription-key":key}, body, signal, fetch:opts.fetch,
      });
      for (const part of passages(expressive ? spokenText(text) : text, expressive ? 500 : 3500)) {
        if (signal.aborted) return;
        if (!READABLE.test(part)) continue;
        const language = requestedLanguage ?? languageFor(part);
        const audio = { text:part, language_code:language, output_audio_codec:"linear16", speech_sample_rate:24000 };
        if (expressive && opts.sample && !model) throw new ServiceError("Sarvam", "refused");
        if (model && !disabled) {
          const speaker = language === "hi-IN" ? "ishita_hi_edtech" : "aparna_en_companion";
          const body = { ...audio, model, speaker, pace: 1 };
          let played = false;
          try {
            if (streamAllowed) {
              try {
                for await (const bytes of stream(body)) { played = true; yield bytes; }
                if (played || signal.aborted) continue;
              } catch (error) {
                if (played || signal.aborted || !(error instanceof ServiceError) ||
                    !["bad_key", "refused"].includes(error.problem)) throw error;
                streamAllowed = false;
              }
            }
            const pcm = await recorded(body, key, signal, opts.fetch);
            if (signal.aborted) return;
            for (let i=0; i<pcm.length && !signal.aborted; i+=48000) yield pcm.subarray(i,i+48000);
            continue;
          } catch (error) {
            if (signal.aborted) return;
            // Never repeat audio after a partial stream or mask a failed audition.
            const failure = error instanceof ServiceError ? error : new ServiceError("Sarvam","unavailable");
            if (played || opts.sample || failure.problem === "limit") throw failure;
            if (["bad_key","refused"].includes(failure.problem)) disabled = true;
          }
        }
        yield* stream({ ...audio, model:modelFor(standard), speaker:standard, pace:PACE });
      }
    },
  };
}
