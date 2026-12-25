/**
 * The shapes of "hearing" and "speaking". Sarvam does both today, and Fish Audio is a second voice.
 * All sound here is raw 16-bit mono samples: 16 kHz coming in, 24 kHz going out.
 */
import type { Service } from "../errors.ts";

export interface SttSession {
  /** Add microphone sound. Works straight away, even before the service has connected. */
  write(pcm: Uint8Array): void;
  /** The user stopped talking. Resolves with everything they said, or "" for silence. */
  finish(): Promise<string>;
}

export interface SpeechToText {
  open(signal: AbortSignal, preview?: (text: string) => void): SttSession;
}

export interface TextToSpeech {
  /** The company behind the voice, named in the message when it doesn't answer. */
  readonly service: Service;
  /** Yields sound as it is made. Every piece holds whole samples (an even number of bytes). */
  speak(text: string, signal: AbortSignal, language?: string): AsyncIterable<Uint8Array>;
}
