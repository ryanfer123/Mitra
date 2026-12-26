import type { TextToSpeech } from "./types.ts";

// One instance per configured voice. Keep short completed lines in RAM only.
export function cachedVoice(voice: TextToSpeech, budget = 4 * 1024 * 1024): TextToSpeech {
  const lines = new Map<string, Buffer>();
  let used = 0;
  return {
    service: voice.service,
    async *speak(text, signal, language) {
      if (signal.aborted) return;
      const cacheKey = JSON.stringify([language ?? null, text]);
      const hit = lines.get(cacheKey);
      if (hit) {
        lines.delete(cacheKey);
        lines.set(cacheKey, hit);
        for (let i = 0; i < hit.length && !signal.aborted; i += 16384)
          yield Buffer.from(hit.subarray(i, i + 16384));
        return;
      }
      let size = 0;
      const chunks: Buffer[] = [];
      const limit = text.length <= 240 ? Math.min(budget, 512 * 1024) : 0;
      for await (const chunk of voice.speak(text, signal, language)) {
        if (signal.aborted) return;
        size += chunk.length;
        if (size <= limit) chunks.push(Buffer.from(chunk));
        else chunks.length = 0;
        yield chunk;
      }
      if (signal.aborted || !size || size > limit || lines.has(cacheKey)) return;
      for (const [key, audio] of lines) {
        if (used + size <= budget && lines.size < 48) break;
        lines.delete(key);
        used -= audio.length;
      }
      lines.set(cacheKey, Buffer.concat(chunks, size));
      used += size;
    },
  };
}
