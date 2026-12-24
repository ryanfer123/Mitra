// replay.ts: plays a saved AI reply into the page, with a timer standing in for the voice.
// Fits in: development only, loaded by dev/replay.html after the real page script. It calls
// window.mitra exactly as the Mac app will: start, draw (all at once, as if the AI is far
// ahead), then lineStarted for each sentence in turn, then finish. Read the result with
// `window.__replay` (state and errors) from the browser tools.
// A reply file may also hold lines like `@photo 1 blue`: the page then draws a small coloured
// picture (colours: blue, green, brown, map) and sends it as photo(1, ...) after that card's line.

import { parseReply, speakingSeconds } from "./replies.ts";

/** A small made-up picture as a PNG data URL, drawn with a canvas (the panel only accepts real image data URLs). */
function picture(kind: string): string {
  const canvas = document.createElement("canvas");
  canvas.width = kind === "map" ? 420 : 208;
  canvas.height = kind === "map" ? 300 : 144;
  const c = canvas.getContext("2d")!;
  const base: Record<string, [string, string]> = { blue: ["#3b5b8c", "#9cc3f0"], green: ["#38694f", "#a9dcb8"], brown: ["#8a5a3c", "#f0c9a0"], map: ["#dfe6d6", "#9fc4e8"] };
  const [back, front] = base[kind] ?? base.blue!;
  c.fillStyle = back;
  c.fillRect(0, 0, canvas.width, canvas.height);
  c.fillStyle = front;
  if (kind === "map") {
    c.fillRect(0, 150, 420, 22); // a river
    c.fillStyle = "#ffffff";
    c.fillRect(60, 0, 14, 300);
    c.fillRect(0, 80, 420, 12);
    c.fillStyle = "#d2453d";
    for (const [x, y] of [[130, 60], [250, 120], [330, 220]] as const) {
      c.beginPath();
      c.arc(x, y, 11, 0, Math.PI * 2);
      c.fill();
    }
  } else {
    c.beginPath();
    c.arc(canvas.width * 0.68, canvas.height * 0.42, canvas.height * 0.36, 0, Math.PI * 2);
    c.fill();
  }
  return canvas.toDataURL("image/png");
}

const params = new URLSearchParams(location.search);
const name = params.get("reply") ?? "rocket";
const speed = Number(params.get("speed") ?? 1); // 2 = twice as fast
// ?slot=map,day1 plays only those parts, as one of the app's split windows does: its root becomes
// `root = Stack([map, day1])` and the rest is left unused.
const slot = params.get("slot");

const status = { reply: name, line: -1, lines: 0, finished: false, errors: [] as string[] };
(window as unknown as { __replay: typeof status }).__replay = status;
window.addEventListener("error", (e) => status.errors.push(String(e.message)));

fetch(`/replies/${name}.txt`)
  .then((r) => r.text())
  .then((text) => {
    // Take the `@photo` lines out, remembering which spoken sentence each one follows.
    const photos: { after: number; number: number; kind: string }[] = [];
    const kept: string[] = [];
    let spoken = 0;
    for (const row of text.split("\n")) {
      // `@photo 3 blue` draws a made-up picture; `@photo 3 data:image/jpeg;base64,...` uses a real one.
      const photo = /^@photo (\d+) (\w+|data:image\/(?:jpeg|png|webp);base64,[A-Za-z0-9+/=]+)$/.exec(row.trim());
      if (photo) photos.push({ after: Math.max(spoken - 1, 0), number: Number(photo[1]), kind: photo[2]! });
      else if (row.trim().startsWith("@")) continue; // notes for desktop.html: the pen, the notch, the Mac
      else kept.push(row);
      if (row.trim() && !photo && !/^\$?\w+\s*=\s*[A-Z]\w*\(/.test(row.trim())) spoken++;
    }
    const lines = parseReply(kept.join("\n"));
    if (slot) {
      for (const l of lines) l.draws = l.draws.map((d) => (/^root\s*=/.test(d) ? `root = Stack([${slot}])` : d));
    }
    status.lines = lines.length;

    const api = window.mitra!;
    api.start();
    lines.forEach((l, i) => l.draws.forEach((d) => api.draw(i, d)));

    let delay = 800; // a short pause before the first sentence, as the voice would need
    lines.forEach((l, i) => {
      const seconds = speakingSeconds(l.say) / speed;
      setTimeout(() => {
        status.line = i;
        api.lineStarted(i, seconds);
        // The photo comes a moment after its card, as it will from the helper.
        photos.filter((p) => p.after === i).forEach((p) => setTimeout(() => api.photo(p.number, p.kind.startsWith("data:") ? p.kind : picture(p.kind)), 400));
      }, delay);
      delay += seconds * 1000;
    });
    setTimeout(() => {
      api.finish();
      status.finished = true;
    }, delay + 300);
  });
