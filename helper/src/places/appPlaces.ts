/**
 * Finds places by asking the Mac app, which uses Apple's maps.
 *
 * Where it fits: every other ability calls a service on the internet itself. Places are different:
 * only the app may know where the user is. So the helper sends a question over the same pipe as all
 * other messages, and the answer comes back later with the same id:
 *
 *   abilities/places.ts ── find() ──▶ places.find {id: "p1"} ──▶ app ──▶ Apple's maps
 *                        ◀─────────── places.found {id: "p1"} ◀── main.ts calls answer()
 *
 * The app never sends coordinates, only names, addresses, metres and minutes.
 */
import type { AppMessage, HelperMessage } from "../protocol.ts";
import { randomUUID } from "node:crypto";

export type PlacesFound = Omit<Extract<AppMessage, { type: "places.found" }>, "type" | "id">;

export interface Places {
  /** `near` is the name of an area. Without it, the app searches around the user. */
  find(queries: string[], near: string | undefined, signal: AbortSignal): Promise<PlacesFound>;
}

export class AppPlaces implements Places {
  /** Questions the app hasn't answered yet, by id. */
  private waiting = new Map<string, (found: PlacesFound) => void>();
  private last = 0;
  private readonly send: (message: HelperMessage) => void;

  /**
   * Starts every id, so ids from an earlier helper (the app restarts it after a crash) never match
   * this one's: a late answer for the old "p1" can't settle the new one. Tests pass "".
   */
  private readonly run: string;

  constructor(send: (message: HelperMessage) => void, run = `${randomUUID().slice(0, 8)}-`) {
    this.send = send;
    this.run = run;
  }

  find(queries: string[], near: string | undefined, signal: AbortSignal): Promise<PlacesFound> {
    signal.throwIfAborted();
    const id = `p${this.run}${++this.last}`;
    return new Promise((resolve, reject) => {
      // The user interrupted, or it took too long (runAbility has the time limit).
      const stop = () => {
        this.waiting.delete(id);
        this.send({ type: "places.cancel", id });
        reject(signal.reason);
      };
      signal.addEventListener("abort", stop, { once: true });
      this.waiting.set(id, (found) => {
        signal.removeEventListener("abort", stop);
        resolve(found);
      });
      this.send({ type: "places.find", id, queries, ...(near ? { near } : {}) });
    });
  }

  /** The app answered. An answer nobody waits for any more is ignored. */
  answer({ id, type: _, ...found }: Extract<AppMessage, { type: "places.found" }>): void {
    const resolve = this.waiting.get(id);
    this.waiting.delete(id);
    resolve?.(found);
  }
}
