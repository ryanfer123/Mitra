/**
 * Checks the backup voice for real: makes the Mac say two sentences into memory, and prints how long
 * that took. Free, and needs no keys. Also run by the Mac job in .github/workflows/checks.yml.
 *
 *   node dev/try-mac-voice.ts
 */
import { createMacVoice } from "../src/speech/macVoice.ts";

for (const text of ["The motor turns the drum through a belt.", "Café owners don’t mind 25 °C – and 50% agree."]) {
  const start = performance.now();
  let bytes = 0;
  let loudest = 0;
  for await (const piece of createMacVoice().speak(text, new AbortController().signal)) {
    bytes += piece.length;
    const samples = new DataView(piece.buffer, piece.byteOffset, piece.byteLength);
    for (let i = 0; i + 1 < piece.length; i += 2) loudest = Math.max(loudest, Math.abs(samples.getInt16(i, true)));
  }
  const seconds = bytes / 2 / 24_000;
  console.log(`${seconds.toFixed(1)} s of sound after ${Math.round(performance.now() - start)} ms, loudest ${loudest}: ${text}`);
  if (seconds < 1 || seconds > 10 || loudest < 1000) {
    console.error("That doesn't sound like a sentence.");
    process.exit(1);
  }
}
