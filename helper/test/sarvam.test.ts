/**
 * Tests for the Sarvam hearing service (helper/src/speech/sarvam.ts).
 *
 * No real network: each test starts a tiny local WebSocket server on a free port (port 0)
 * that plays the part of Sarvam, then points createSarvam at it with the `url` option.
 */
import { afterEach, describe, expect, it, vi } from "vitest";
import { WebSocketServer } from "ws";
import type { WebSocket, RawData } from "ws";
import type { IncomingMessage } from "node:http";
import type { AddressInfo } from "node:net";
import { createSarvam } from "../src/speech/sarvam.ts";
import { ServiceError } from "../src/errors.ts";

/** One fake-Sarvam server plus everything it has seen. */
interface Fake {
  server: WebSocketServer;
  url: string;
  /** Parsed JSON messages from the client, in arrival order. */
  messages: Array<Record<string, unknown>>;
  request?: IncomingMessage;
  socket?: WebSocket;
  /** Called for each client message, so a test can play the server's side. */
  onMessage: (msg: Record<string, unknown>, socket: WebSocket) => void;
  closed: Promise<number>;
}

const open: WebSocketServer[] = [];

async function startFake(): Promise<Fake> {
  const server = new WebSocketServer({ port: 0, host: "127.0.0.1" });
  open.push(server);
  await new Promise<void>((r) => server.once("listening", () => r()));
  return wire(server);
}

function wire(server: WebSocketServer): Fake {
  const port = (server.address() as AddressInfo).port;
  let resolveClosed: (code: number) => void = () => {};
  const fake: Fake = {
    server,
    url: `ws://127.0.0.1:${port}/speech-to-text-realtime/ws`,
    messages: [],
    onMessage: () => {},
    closed: new Promise<number>((r) => (resolveClosed = r)),
  };
  server.on("connection", (socket, request) => {
    fake.socket = socket;
    fake.request = request;
    socket.on("message", (data: RawData) => {
      const msg = JSON.parse(data.toString()) as Record<string, unknown>;
      fake.messages.push(msg);
      fake.onMessage(msg, socket);
    });
    socket.on("close", (code) => resolveClosed(code));
  });
  return fake;
}

/** Resolve when `check` becomes true, polling on real events rather than a fixed delay. */
async function until(check: () => boolean): Promise<void> {
  await vi.waitFor(() => {
    if (!check()) throw new Error("not yet");
  });
}

const pcm = (n: number, fill = 1) => new Uint8Array(n).fill(fill);
const never = () => new AbortController().signal;

afterEach(async () => {
  vi.useRealTimers();
  for (const s of open.splice(0)) {
    for (const c of s.clients) c.terminate();
    await new Promise<void>((r) => s.close(() => r()));
  }
});

/** Server behaviour: answer the `end` message with the given finals then session.end. */
function replyOnEnd(fake: Fake, finals: string[]): void {
  fake.onMessage = (msg, socket) => {
    if (msg.event !== "end") return;
    finals.forEach((text, i) =>
      socket.send(JSON.stringify({ event: "transcript.final", utterance_idx: i, text })),
    );
    socket.send(JSON.stringify({ event: "session.end", audio_duration_s: 1 }));
  };
}

describe("createSarvam", () => {
  it("sends the key header and the agreed query", async () => {
    const fake = await startFake();
    replyOnEnd(fake, ["hi"]);
    const s = createSarvam({ key: "k-123", url: fake.url }).open(never());
    s.write(pcm(10));
    await s.finish();
    expect(fake.request?.headers["api-subscription-key"]).toBe("k-123");
    const q = new URL(fake.request!.url!, "http://x").searchParams;
    expect(Object.fromEntries(q)).toEqual({
      model: "saaras:v4",
      language_code: "auto",
      mode: "codemix",
      endpointing: "manual",
      stream_type: "balanced",
      encoding: "linear16",
      sample_rate: "16000",
    });
  });

  it("replaces partial words without committing them to the final question", async () => {
    const fake = await startFake();
    fake.onMessage = (msg, socket) => {
      if (msg.event !== "end") return;
      socket.send(JSON.stringify({ event: "transcript.partial", text: "नम" }));
      socket.send(JSON.stringify({ event: "transcript.partial", text: "नमस्ते" }));
      socket.send(JSON.stringify({ event: "transcript.final", text: "नमस्ते Mitra" }));
      socket.send(JSON.stringify({ event: "session.end" }));
    };
    const updates: string[] = [];
    const session = createSarvam({ key: "k", url: fake.url }).open(never(), text => updates.push(text));
    session.write(pcm(10));
    expect(await session.finish()).toBe("नमस्ते Mitra");
    expect(updates).toEqual(["नम", "नमस्ते", "नमस्ते Mitra"]);
  });

  it("keeps audio written before the socket opened, complete and in order", async () => {
    const fake = await startFake();
    replyOnEnd(fake, ["ok"]);
    const s = createSarvam({ key: "k", url: fake.url }).open(never());
    // Written synchronously, so the socket cannot be open yet.
    const sent = new Uint8Array(1000).map((_, i) => i % 251);
    s.write(sent.subarray(0, 300));
    s.write(sent.subarray(300, 301 + 400)); // odd-sized pieces on purpose
    s.write(sent.subarray(701));
    await s.finish();
    const audio = fake.messages
      .filter((m) => m.event === "audio_input")
      .map((m) => Buffer.from(m.audio as string, "base64"));
    expect(Buffer.concat(audio)).toEqual(Buffer.from(sent));
  });

  it("sends speech_start, audio_input..., speech_end, end in that order", async () => {
    const fake = await startFake();
    replyOnEnd(fake, ["x"]);
    const s = createSarvam({ key: "k", url: fake.url }).open(never());
    s.write(pcm(100));
    await s.finish();
    const events = fake.messages.map((m) => m.event);
    expect(events[0]).toBe("speech_start");
    expect(events.slice(-2)).toEqual(["speech_end", "end"]);
    expect(events.slice(1, -2).every((e) => e === "audio_input")).toBe(true);
    expect(events.length).toBeGreaterThan(3);
  });

  it("splits big writes into pieces of at most 3,200 bytes", async () => {
    const fake = await startFake();
    replyOnEnd(fake, ["x"]);
    const s = createSarvam({ key: "k", url: fake.url }).open(never());
    s.write(pcm(10_000));
    await s.finish();
    const sizes = fake.messages
      .filter((m) => m.event === "audio_input")
      .map((m) => Buffer.from(m.audio as string, "base64").length);
    expect(Math.max(...sizes)).toBeLessThanOrEqual(3200);
    expect(sizes.reduce((a, b) => a + b, 0)).toBe(10_000);
  });

  it("joins two finals with a space and resolves on session.end", async () => {
    const fake = await startFake();
    replyOnEnd(fake, ["hello there", "how are you"]);
    const s = createSarvam({ key: "k", url: fake.url }).open(never());
    s.write(pcm(10));
    expect(await s.finish()).toBe("hello there how are you");
  });

  it("closes the socket itself after session.end", async () => {
    const fake = await startFake();
    replyOnEnd(fake, ["a"]);
    const s = createSarvam({ key: "k", url: fake.url }).open(never());
    await s.finish();
    await expect(fake.closed).resolves.toBeTypeOf("number");
  });

  it("gives an empty string for silence", async () => {
    const fake = await startFake();
    replyOnEnd(fake, []);
    const s = createSarvam({ key: "k", url: fake.url }).open(never());
    s.write(pcm(10));
    expect(await s.finish()).toBe("");
  });

  it("maps an invalid_subscription_key error event to bad_key", async () => {
    const fake = await startFake();
    fake.onMessage = (msg, socket) => {
      if (msg.event !== "end") return;
      socket.send(JSON.stringify({ event: "error", code: "invalid_subscription_key", is_fatal: true }));
      socket.close(1003);
    };
    const s = createSarvam({ key: "k", url: fake.url }).open(never());
    await expect(s.finish()).rejects.toMatchObject({ service: "Sarvam", problem: "bad_key" });
  });

  it("maps any other close with code 1003 to limit", async () => {
    const fake = await startFake();
    fake.onMessage = (msg, socket) => {
      if (msg.event === "end") socket.close(1003);
    };
    const s = createSarvam({ key: "k", url: fake.url }).open(never());
    await expect(s.finish()).rejects.toMatchObject({ problem: "limit" });
  });

  it("maps a handshake rejected with HTTP 401 or 403 to bad_key", async () => {
    for (const status of [401, 403]) {
      const server = new WebSocketServer({
        port: 0,
        host: "127.0.0.1",
        verifyClient: (_info, cb) => cb(false, status, "nope"),
      });
      open.push(server);
      await new Promise<void>((r) => server.once("listening", () => r()));
      const url = `ws://127.0.0.1:${(server.address() as AddressInfo).port}/x`;
      const s = createSarvam({ key: "k", url }).open(never());
      await expect(s.finish()).rejects.toMatchObject({ problem: "bad_key" });
    }
  });

  it("maps an unreachable server to unavailable", async () => {
    const s = createSarvam({ key: "k", url: "ws://127.0.0.1:1/x" }).open(never());
    await expect(s.finish()).rejects.toMatchObject({ problem: "unavailable" });
  });

  it("remembers a failure that happened before finish() and reports it there", async () => {
    const unhandled: unknown[] = [];
    const onUnhandled = (e: unknown) => unhandled.push(e);
    process.on("unhandledRejection", onUnhandled);
    try {
      const s = createSarvam({ key: "k", url: "ws://127.0.0.1:1/x" }).open(never());
      // Give the connection time to fail with nobody calling finish().
      await new Promise((r) => setTimeout(r, 200));
      await expect(s.finish()).rejects.toBeInstanceOf(ServiceError);
      await new Promise((r) => setImmediate(r));
      expect(unhandled).toEqual([]);
    } finally {
      process.off("unhandledRejection", onUnhandled);
    }
  });

  it("gives unavailable when no session.end comes within 8 seconds of finish()", async () => {
    const fake = await startFake();
    vi.useFakeTimers({ toFake: ["setTimeout", "clearTimeout"] });
    const s = createSarvam({ key: "k", url: fake.url }).open(never());
    const outcome = s.finish().then(
      () => "resolved",
      (e: unknown) => e,
    );
    await until(() => fake.messages.some((m) => m.event === "end"));
    await vi.advanceTimersByTimeAsync(8000);
    const e = await outcome;
    expect(e).toBeInstanceOf(ServiceError);
    expect(e).toMatchObject({ service: "Sarvam", problem: "unavailable" });
  });

  it("returns the finals it already has when no session.end comes within 8 seconds", async () => {
    const fake = await startFake();
    fake.onMessage = (msg, socket) => {
      if (msg.event === "end") socket.send(JSON.stringify({ event: "transcript.final", text: "what time is it" }));
    };
    vi.useFakeTimers({ toFake: ["setTimeout", "clearTimeout"] });
    const s = createSarvam({ key: "k", url: fake.url }).open(never());
    const outcome = s.finish();
    await until(() => fake.messages.some((m) => m.event === "end"));
    // Let the final arrive over the real socket before the clock moves.
    for (let i = 0; i < 20; i++) await new Promise((r) => setImmediate(r));
    await vi.advanceTimersByTimeAsync(8000);
    expect(await outcome).toBe("what time is it");
  });

  it("returns the finals if the socket closes cleanly without session.end", async () => {
    const fake = await startFake();
    fake.onMessage = (msg, socket) => {
      if (msg.event !== "end") return;
      socket.send(JSON.stringify({ event: "transcript.final", text: "partial answer" }));
      socket.close(1000);
    };
    const s = createSarvam({ key: "k", url: fake.url }).open(never());
    expect(await s.finish()).toBe("partial answer");
  });

  it("fails with unavailable if the socket closes cleanly with no finals and no session.end", async () => {
    const fake = await startFake();
    fake.onMessage = (msg, socket) => {
      if (msg.event === "end") socket.close(1000);
    };
    const s = createSarvam({ key: "k", url: fake.url }).open(never());
    await expect(s.finish()).rejects.toMatchObject({ problem: "unavailable" });
  });

  it("aborting closes the socket at once and a pending finish() resolves with an empty string", async () => {
    const fake = await startFake();
    const ctl = new AbortController();
    const s = createSarvam({ key: "k", url: fake.url }).open(ctl.signal);
    s.write(pcm(10));
    const pending = s.finish();
    await until(() => fake.messages.some((m) => m.event === "end"));
    ctl.abort();
    expect(await pending).toBe("");
    await expect(fake.closed).resolves.toBeTypeOf("number");
  });

  it("an already-aborted signal makes no connection and finish() gives an empty string", async () => {
    const fake = await startFake();
    const connected = vi.fn();
    fake.server.on("connection", connected);
    const ctl = new AbortController();
    ctl.abort();
    const s = createSarvam({ key: "k", url: fake.url }).open(ctl.signal);
    s.write(pcm(10));
    expect(await s.finish()).toBe("");
    expect(connected).not.toHaveBeenCalled();
  });

  it.each([undefined, "", "   "])("a missing key (%j) does not throw on create; finish() says missing_key", async (key) => {
    const fake = await startFake();
    const connected = vi.fn();
    fake.server.on("connection", connected);
    const svc = createSarvam({ key, url: fake.url });
    const s = svc.open(never());
    s.write(pcm(10));
    await expect(s.finish()).rejects.toMatchObject({ service: "Sarvam", problem: "missing_key" });
    expect(connected).not.toHaveBeenCalled();
  });
});
