/**
 * Sarvam "hearing": turns microphone sound into text over a WebSocket.
 *
 * Where it fits: the turn runner opens one session per key press, pushes microphone pieces
 * in with write(), and calls finish() when the user lets go to get the full sentence back.
 *
 * Why the `ws` package: Node's built-in WebSocket cannot send the `api-subscription-key`
 * header, which Sarvam needs.
 *
 * How the conversation with Sarvam goes (we mark turns ourselves: endpointing=manual):
 *   us:     speech_start, audio_input, audio_input, ..., speech_end, end
 *   Sarvam: transcript.final (one per utterance) ..., session.end
 * After session.end the server does not close the socket, so we do.
 *
 * Safety rules this file keeps (a crash here would take down the whole helper):
 *  - a failure before finish() is remembered and reported by finish(), never thrown elsewhere;
 *  - the socket always has an 'error' listener, so no unhandled 'error' event;
 *  - nothing here logs audio or text.
 */
import WebSocket from "ws";
import type { RawData } from "ws";
import { ServiceError, problemForStatus } from "../errors.ts";
import type { Problem } from "../errors.ts";
import type { SpeechToText, SttSession } from "./types.ts";

const DEFAULT_URL = "wss://api.sarvam.ai/speech-to-text-realtime/ws";
/** 3,200 bytes = 100 ms of 16 kHz 16-bit mono sound. Sarvam is happiest with pieces this size. */
const MAX_PIECE = 3200;
/** How long we wait for session.end after finish() before giving up. */
const FINISH_TIMEOUT_MS = 8000;

/** The fixed connection settings, sent as the URL's query string. */
const QUERY: Record<string, string> = {
  model: "saaras:v4",
  language_code: "auto",
  mode: "codemix",
  endpointing: "manual",
  stream_type: "balanced",
  encoding: "linear16",
  sample_rate: "16000",
};

export function createSarvam(opts: { key?: string; url?: string }): SpeechToText {
  const key = (opts.key ?? "").trim();
  const baseUrl = opts.url ?? DEFAULT_URL;
  return {
    open(signal: AbortSignal, preview?: (text: string) => void): SttSession {
      return openSession(key, baseUrl, signal, preview);
    },
  };
}

function openSession(key: string, baseUrl: string, signal: AbortSignal, preview?: (text: string) => void): SttSession {
  // `done` is the answer finish() hands out. It is settled exactly once, by whichever comes
  // first: session.end, a failure, an abort or the timeout. Settling early is fine: finish()
  // just returns the already-settled promise later.
  let settle: (r: { text: string } | { error: ServiceError }) => void = () => {};
  const done = new Promise<string>((resolve, reject) => {
    let settled = false;
    settle = (r) => {
      if (settled) return;
      settled = true;
      if ("error" in r) reject(r.error);
      else resolve(r.text);
    };
  });
  // A promise that rejects with nobody listening yet would crash Node. This empty catch marks
  // it as "handled"; finish() still sees the rejection because it returns `done` itself.
  done.catch(() => {});

  const fail = (problem: Problem) =>
    settle({ error: new ServiceError("Sarvam", problem) });

  // No key: make no connection at all. finish() reports it.
  if (key === "") {
    fail("missing_key");
    return { write: () => {}, finish: () => done };
  }
  // Already cancelled: nothing to do, and finish() gives "".
  if (signal.aborted) {
    settle({ text: "" });
    return { write: () => {}, finish: () => done };
  }

  const url = new URL(baseUrl);
  for (const [k, v] of Object.entries(QUERY)) url.searchParams.set(k, v);
  const socket = new WebSocket(url, { headers: { "api-subscription-key": key } });

  // Messages waiting to be sent. Until the socket opens we cannot send, so we queue here and
  // flush in order when it does. This is what keeps the user's first words.
  const queue: string[] = [JSON.stringify({ event: "speech_start" })];
  let isOpen = false;
  let finishCalled = false;
  let timer: ReturnType<typeof setTimeout> | undefined;
  const finals: string[] = [];
  let lastErrorCode: string | undefined;
  // Microphone pieces can be any size, but a sample is 2 bytes. If a piece ends mid-sample we
  // hold that one byte back and put it in front of the next piece.
  let carry: Uint8Array | undefined;

  const send = (message: string) => {
    if (isOpen) socket.send(message);
    else queue.push(message);
  };

  const sendAudio = (bytes: Uint8Array) => {
    for (let at = 0; at < bytes.length; at += MAX_PIECE) {
      const piece = bytes.subarray(at, at + MAX_PIECE);
      send(JSON.stringify({ event: "audio_input", audio: Buffer.from(piece).toString("base64") }));
    }
  };

  /** Stop the clock and close the socket without waiting for a polite goodbye. */
  const shutdown = () => {
    if (timer !== undefined) clearTimeout(timer);
    signal.removeEventListener("abort", onAbort);
    if (socket.readyState === WebSocket.CONNECTING || socket.readyState === WebSocket.OPEN) {
      // terminate() works in both states; close() on a still-connecting socket would throw.
      socket.terminate();
    }
  };

  function onAbort() {
    settle({ text: "" }); // a cancelled turn is silent
    shutdown();
  }
  signal.addEventListener("abort", onAbort, { once: true });

  socket.on("open", () => {
    isOpen = true;
    for (const message of queue.splice(0)) socket.send(message);
  });

  socket.on("message", (data: RawData, isBinary: boolean) => {
    if (isBinary) return;
    let event: { event?: string; text?: unknown; code?: unknown };
    try {
      event = JSON.parse(data.toString()) as typeof event;
    } catch {
      return; // ignore anything that is not JSON
    }
    if (signal.aborted) return;
    if (event.event === "transcript.partial" && typeof event.text === "string") {
      preview?.([...finals, event.text.trim()].join(" ").trim());
    } else if (event.event === "transcript.final" && typeof event.text === "string") {
      const text = event.text.trim();
      if (text !== "") finals.push(text);
      preview?.(finals.join(" "));
    } else if (event.event === "session.end") {
      settle({ text: finals.join(" ") });
      socket.close(); // the server will not close for us
      shutdown();
    } else if (event.event === "error") {
      if (typeof event.code === "string") lastErrorCode = event.code;
      if (lastErrorCode === "invalid_subscription_key") fail("bad_key");
    }
  });

  // The handshake itself was refused (for example HTTP 401 for a wrong key).
  socket.on("unexpected-response", (_request, response) => {
    fail(problemForStatus(response.statusCode ?? 0));
    response.resume();
    shutdown();
  });

  // Must exist, or an 'error' event would crash the process. The 'close' handler decides the problem.
  socket.on("error", () => {
    fail("unavailable");
  });

  socket.on("close", (code: number) => {
    if (timer !== undefined) clearTimeout(timer);
    signal.removeEventListener("abort", onAbort);
    if (lastErrorCode === "invalid_subscription_key") fail("bad_key");
    else if (code === 1003) fail("limit");
    else if ((code === 1000 || code === 1005) && finals.length > 0) settle({ text: finals.join(" ") });
    else fail("unavailable"); // no-op if already settled by session.end
  });

  return {
    write(pcm: Uint8Array): void {
      if (finishCalled || signal.aborted) return;
      let bytes = pcm;
      if (carry !== undefined) {
        const joined = new Uint8Array(carry.length + pcm.length);
        joined.set(carry);
        joined.set(pcm, carry.length);
        bytes = joined;
        carry = undefined;
      }
      if (bytes.length % 2 === 1) {
        carry = bytes.slice(bytes.length - 1);
        bytes = bytes.subarray(0, bytes.length - 1);
      }
      if (bytes.length > 0) sendAudio(bytes);
    },

    finish(): Promise<string> {
      if (finishCalled) return done;
      finishCalled = true;
      if (carry !== undefined) sendAudio(carry); // a lone byte: send it rather than lose it
      carry = undefined;
      send(JSON.stringify({ event: "speech_end" }));
      send(JSON.stringify({ event: "end" }));
      timer = setTimeout(() => {
        // The words heard so far are still the user's question: answer it rather than give an error.
        if (finals.length > 0) settle({ text: finals.join(" ") });
        else fail("unavailable");
        shutdown();
      }, FINISH_TIMEOUT_MS);
      return done;
    },
  };
}
