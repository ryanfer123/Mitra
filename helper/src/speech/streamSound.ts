/**
 * Sends one sentence to a speaking service and hands back the sound as it arrives.
 *
 * Where it fits: every voice (sarvamVoice.ts, fish.ts) only describes its own request. The parts
 * that are the same for all of them live here: cancelling, errors, and tidy pieces of sound.
 *
 *   sarvamVoice.ts ─┐
 *                   ├─ request ──▶ streamSound() ──▶ pieces of 24 kHz 16-bit mono sound
 *   fish.ts ────────┘
 *
 * One sample is 2 bytes, but network pieces arrive in any size, so we regroup them: a piece that
 * ends mid-sample leaves its last byte for the next one.
 */
import { ServiceError, problemForStatus } from "../errors.ts";
import type { Service } from "../errors.ts";

export async function* streamSound(options: {
  /** Whose name an error carries. */
  service: Service;
  url: string;
  headers: Record<string, string>;
  /** Sent as JSON. */
  body: unknown;
  signal: AbortSignal;
  /** Tests pass a fake one, so nothing real is called. */
  fetch?: typeof fetch;
}): AsyncGenerator<Uint8Array> {
  const { service, signal } = options;
  if (signal.aborted) return;

  let response: Response;
  try {
    response = await (options.fetch ?? fetch)(options.url, {
      method: "POST",
      redirect: "error",
      headers: { "content-type": "application/json", ...options.headers },
      body: JSON.stringify(options.body),
      signal,
    });
  } catch {
    if (signal.aborted) return; // cancelled: end quietly
    throw new ServiceError(service, "unavailable");
  }

  if (!response.ok) {
    await response.body?.cancel().catch(() => {});
    throw new ServiceError(service, problemForStatus(response.status));
  }
  if (response.body === null) throw new ServiceError(service, "unavailable");

  const reader = response.body.getReader();
  let leftover: number | undefined; // a single byte waiting for its partner
  try {
    while (true) {
      let chunk: Awaited<ReturnType<typeof reader.read>>;
      try {
        chunk = await reader.read();
      } catch {
        if (signal.aborted) return;
        throw new ServiceError(service, "unavailable"); // the stream broke midway
      }
      if (signal.aborted) return;
      if (chunk.done) return; // a lone leftover byte is dropped: half a sample is noise

      let bytes = chunk.value;
      if (leftover !== undefined) {
        const joined = new Uint8Array(bytes.length + 1);
        joined[0] = leftover;
        joined.set(bytes, 1);
        bytes = joined;
        leftover = undefined;
      }
      if (bytes.length % 2 === 1) {
        leftover = bytes[bytes.length - 1];
        bytes = bytes.subarray(0, bytes.length - 1);
      }
      if (bytes.length > 0) yield bytes;
    }
  } finally {
    // Also runs when the caller stops listening early: free the connection.
    reader.cancel().catch(() => {});
  }
}
