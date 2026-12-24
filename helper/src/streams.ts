/**
 * Small tools for streams: things that arrive piece by piece, such as the AI's words or a line's sound.
 *
 * Where it fits: turn.ts uses them for the AI and the voice, and speech/backup.ts for noticing quickly
 * that the voice doesn't answer.
 */
import type { ServiceError } from "./errors.ts";

/** Wait for a promise, but stop waiting as soon as the signal aborts. */
export function unlessAborted<T>(promise: Promise<T>, signal: AbortSignal): Promise<T> {
  return new Promise((resolve, reject) => {
    const onAbort = () => reject(signal.reason);
    if (signal.aborted) onAbort();
    signal.addEventListener("abort", onAbort, { once: true });
    promise.then(resolve, reject).finally(() => signal.removeEventListener("abort", onAbort));
  });
}

/**
 * Pass a service's stream on, but give up when it stays silent for too long.
 *
 *   open ──(at most firstMs)── item ──(at most gapMs)── item ──(at most gapMs)── end
 *
 * Giving up works like a cancel with a reason: aborting `clock` both stops the service and makes
 * the wait below fail with `tooLate`. Empty items are skipped and do not restart the clock.
 */
export async function* withTimeLimit<T extends string | object>(options: {
  /** `alive` restarts the gap clock without an item, for a service that is busy but not writing text. */
  open(signal: AbortSignal, alive: () => void): AsyncIterable<T>;
  signal: AbortSignal;
  firstMs: number;
  gapMs: number;
  tooLate: ServiceError;
}): AsyncGenerator<T> {
  const clock = new AbortController();
  const signal = AbortSignal.any([options.signal, clock.signal]);
  signal.throwIfAborted();

  const startTimer = (ms: number) => setTimeout(() => clock.abort(options.tooLate), ms);
  let timer = startTimer(options.firstMs);
  let started = false;
  const alive = () => {
    if (clock.signal.aborted) return;
    clearTimeout(timer);
    timer = startTimer(started ? options.gapMs : options.firstMs);
  };
  let items: AsyncIterator<T> | undefined;
  try {
    items = options.open(signal, alive)[Symbol.asyncIterator]();
    while (true) {
      const next = await unlessAborted(items.next(), signal);
      // Services end quietly when aborted. That must not look like a normal end.
      signal.throwIfAborted();
      if (next.done) return;
      if (next.value === "" || (next.value instanceof Uint8Array && next.value.length === 0)) continue;
      clearTimeout(timer);
      started = true;
      yield next.value;
      clearTimeout(timer); // alive() may have set one while we waited
      timer = startTimer(options.gapMs);
    }
  } finally {
    clearTimeout(timer);
    // Let the service clean up, but don't wait for it: a stuck one might never answer.
    items?.return?.()?.catch(() => {});
  }
}

/**
 * Read a stream at full speed and keep what arrives until someone asks for it.
 *
 * Normally a generator only runs while somebody waits for its next item. Here we want the opposite:
 * the model keeps writing while we speak, and the next line's sound loads while this one is sent.
 * An error is kept in its place in the queue, so everything before it is still delivered.
 */
export function readAhead<T>(source: AsyncIterable<T>): AsyncIterator<T, undefined> {
  const waiting: T[] = [];
  let over = false;
  let failure: { error: unknown } | undefined;
  let wake = () => {};

  const readAll = async () => {
    try {
      for await (const item of source) {
        waiting.push(item);
        wake();
      }
    } catch (error) {
      failure = { error };
    }
    over = true;
    wake();
  };
  void readAll(); // Never rejects: the catch above keeps every error.

  return {
    async next() {
      while (true) {
        if (waiting.length > 0) return { done: false, value: waiting.shift()! };
        if (failure) throw failure.error;
        if (over) return { done: true, value: undefined };
        await new Promise<void>((resolve) => (wake = resolve));
      }
    },
  };
}
