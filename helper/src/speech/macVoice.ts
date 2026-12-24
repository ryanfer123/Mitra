/**
 * The Mac's own voice, through Apple's `say` command. It needs no key and no internet.
 *
 * Where it fits: the backup for when the chosen voice doesn't answer (backup.ts). `say` can also play
 * the sound itself, but here it writes a file that we send to the app like any other voice. So
 * everything that follows the voice, such as drawings, Esc and "how much was heard", works the same.
 *
 *   text ──stdin──▶ say ──▶ line.wav ──▶ pieces of 24 kHz 16-bit mono sound
 *
 * It speaks with the voice chosen in System Settings > Accessibility > Read & Speak.
 */
import { spawn } from "node:child_process";
import { mkdtemp, readFile, rm } from "node:fs/promises";
import { tmpdir } from "node:os";
import { join } from "node:path";

const SAY = "/usr/bin/say";
/** Half a second of sound: 24,000 samples a second, 2 bytes each. */
const PIECE = 24_000;

export interface MacVoice {
  speak(text: string, signal: AbortSignal): AsyncIterable<Uint8Array>;
}

export function createMacVoice(tool = SAY): MacVoice {
  return {
    async *speak(text, signal) {
      if (signal.aborted) return;
      if (!/[\p{L}\p{N}]/u.test(text)) return; // nothing to say, such as "...": a silent line
      const folder = await mkdtemp(join(tmpdir(), "mitra-voice-"));
      try {
        const file = join(folder, "line.wav");
        await run(tool, ["-o", file, "--file-format=WAVE", "--data-format=LEI16@24000", "-f", "-"], plainWords(text), signal);
        if (signal.aborted) return;
        const sound = samplesIn(await readFile(file));
        if (sound.length === 0) throw new Error("say made no sound");
        for (let at = 0; at < sound.length; at += PIECE) yield sound.subarray(at, at + PIECE);
      } finally {
        await rm(folder, { recursive: true, force: true }).catch(() => {});
      }
    },
  };
}

/** `say` takes [[...]] in a text as commands, such as a new speed, so the brackets go. */
function plainWords(text: string): string {
  return text.replaceAll("[[", " ").replaceAll("]]", " ");
}

/** Run a program to its end. The text goes in through its input, so it never shows in a list of processes. */
function run(program: string, args: string[], input: string, signal: AbortSignal): Promise<void> {
  return new Promise((resolve, reject) => {
    const child = spawn(program, args, { stdio: ["pipe", "ignore", "ignore"], signal });
    child.on("error", reject); // Not a Mac, or the turn was cancelled.
    child.on("close", (code) => (code === 0 ? resolve() : reject(new Error(`say exited with ${code}`))));
    child.stdin.on("error", () => {}); // It closed early. "close" above says how it went.
    child.stdin.end(input);
  });
}

/**
 * The samples inside a WAV file. The file is a row of named blocks, each with its size in front, and
 * the sound is in the one called "data":   RIFF size WAVE | fmt  size ... | data size (samples)
 */
export function samplesIn(wav: Uint8Array): Uint8Array {
  const view = new DataView(wav.buffer, wav.byteOffset, wav.byteLength);
  const name = (at: number) => String.fromCharCode(...wav.subarray(at, at + 4));
  if (wav.length < 12 || name(0) !== "RIFF" || name(8) !== "WAVE") throw new Error("not a WAV file");
  for (let at = 12; at + 8 <= wav.length; ) {
    const size = view.getUint32(at + 4, true);
    const start = at + 8;
    if (name(at) === "data") {
      const end = Math.min(start + size, wav.length);
      return wav.subarray(start, end - ((end - start) % 2)); // whole samples only
    }
    at = start + size + (size % 2); // a block of odd length has one empty byte after it
  }
  throw new Error("no sound in the WAV file");
}
