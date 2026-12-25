/**
 * Keeps Mitra talking when the chosen voice doesn't answer: the Mac's own voice takes over.
 *
 * Where it fits: main.ts puts this around the voice from voices.ts, so turn.ts sees one voice that
 * simply works. It covers a missing or wrong key, a used-up limit, no internet, and a service that
 * is stuck.
 *
 *   line 1 ──▶ Sarvam ──▶ sound
 *   line 2 ──▶ Sarvam ──✗ fails or stays silent for 5 seconds
 *                       └─▶ Mac voice: line 2 again from its start ──▶ sound
 *   line 3 ──────────────▶ Mac voice, at once
 *   (a minute later, or new settings: Sarvam gets another try)
 *
 * A line that broke off halfway is said again as a whole. We can't know which word it stopped at, and
 * hearing half a sentence twice is better than missing the other half.
 */
import { ServiceError } from "../errors.ts";
import type { Service } from "../errors.ts";
import { withTimeLimit } from "../streams.ts";
import type { MacVoice } from "./macVoice.ts";
import type { TextToSpeech } from "./types.ts";

/** After this long without sound, the Mac's voice takes over. Leaves room for slower free voices while staying under turn.ts's 15 s cap. */
export const SILENCE_MS = 5_000;
/** How long the backup stays before the chosen voice is tried again. Each try can cost 5 seconds. */
export const STAY_MS = 60_000;
/** A short breath between half a line and the same line again: 0.3 s of silence at 24 kHz, 16 bits. */
const BREATH = new Uint8Array(24_000 * 2 * 0.3);

export class VoiceBackup {
  private readonly mac: MacVoice;
  private readonly tell: (message: string) => void;
  private readonly now: () => number;
  /** Until when the Mac voice speaks at once. 0 while the chosen voice works. */
  private until = 0;
  /** The user has been told, so they aren't told again until the chosen voice has worked. */
  private told = false;

  /** `tell` gets one short sentence for the notch when the backup takes over. */
  constructor(options: { mac: MacVoice; tell(message: string): void; now?: () => number }) {
    this.mac = options.mac;
    this.tell = options.tell;
    this.now = options.now ?? Date.now;
  }

  /** The settings changed, perhaps with a new key: try the chosen voice again. */
  reset(): void {
    this.until = 0;
    this.told = false;
  }

  /** The chosen voice, with the Mac's voice behind it. */
  behind(chosen: TextToSpeech): TextToSpeech {
    return { service: chosen.service, speak: (text, signal, language) => this.speak(chosen, text, signal, language) };
  }

  private async *speak(chosen: TextToSpeech, text: string, signal: AbortSignal, language?:string): AsyncGenerator<Uint8Array> {
    if (this.now() < this.until) {
      yield* this.mac.speak(text, signal);
      return;
    }
    let started = false;
    let problem: unknown;
    try {
      const sound = withTimeLimit({
        open: (stop) => chosen.speak(text, stop, language),
        signal,
        firstMs: SILENCE_MS,
        gapMs: 12_000,
        tooLate: new ServiceError(chosen.service, "unavailable"),
      });
      for await (const piece of sound) {
        started = true;
        yield piece;
      }
      if (started) this.told = false;
      return;
    } catch (error) {
      if (signal.aborted) return; // The user interrupted, so nobody is listening.
      problem = error;
    }

    let spoke = false;
    try {
      for await (const piece of this.mac.speak(text, signal)) {
        if (!spoke) {
          // Only now is it certain that the backup works.
          spoke = true;
          this.until = this.now() + STAY_MS;
          if (!this.told) this.tell(noticeFor(chosen.service, problem));
          this.told = true;
          if (started) yield BREATH;
        }
        yield piece;
      }
    } catch {
      if (!signal.aborted) throw problem; // No backup either: report what was wrong in the first place.
    }
  }
}

/** What the notch says. It has room for one line of about 55 letters. */
export function noticeFor(service: Service, problem: unknown): string {
  return `${whatHappened(service, problem)} Using your Mac's voice.`;
}

function whatHappened(service: Service, problem: unknown): string {
  switch (problem instanceof ServiceError ? problem.problem : "unavailable") {
    case "missing_key":
      return `No ${service} key.`;
    case "bad_key":
      return `${service} didn't take your key.`;
    case "limit":
      return `${service} limit reached.`;
    case "refused":
    case "flagged":
      return `${service} refused this voice.`;
    case "unavailable":
      return `Can't reach ${service}.`;
  }
}
