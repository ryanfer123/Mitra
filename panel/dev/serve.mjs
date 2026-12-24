// serve.mjs: a tiny local server for looking at the page without the Mac app.
// Fits in: development only (not shipped). `node dev/serve.mjs` then open
//   http://127.0.0.1:5211/frame.html?reply=rocket   (rocket, heart, lock or car-engine-hinglish)
//   ...?reply=cards-news   (cards-news, cards-table, cards-weather, cards-places, cards-videos:
//   examples of the cards, kept in dev/replies/)
// frame.html shows the page in a box of exactly 720 x 560, the panel's size. ?speed=3 plays faster.
// It bundles the REAL page code (src/main.ts) plus dev/replay.ts on every request, so edits show
// after a reload. It listens on 127.0.0.1 only and makes no network calls of its own.

import { build } from "esbuild";
import { readFile } from "node:fs/promises";
import { createServer } from "node:http";
import { fileURLToPath } from "node:url";
import { scriptOptions } from "../build.mjs";

const panel = fileURLToPath(new URL("..", import.meta.url));
const replies = fileURLToPath(new URL("../../protocol/replies/", import.meta.url));
const cardReplies = fileURLToPath(new URL("./replies/", import.meta.url)); // our own card examples

/** Bundle one entry file in memory (nothing is written to disk). */
async function bundle(entry, format) {
  const out = await build({ ...scriptOptions, ...(format ? { format } : {}), minify: false, entryPoints: [entry], write: false, outfile: "out.js" });
  return out.outputFiles[0].text;
}

const routes = {
  "/": async () => ["text/html", await readFile(`${panel}dev/replay.html`)],
  "/frame.html": async () => ["text/html", await readFile(`${panel}dev/frame.html`)],
  "/style.css": async () => ["text/css", await readFile(`${panel}style.css`)],
  "/page.js": async () => ["text/javascript", await bundle(`${panel}src/main.ts`)],
  "/replay.js": async () => ["text/javascript", await bundle(`${panel}dev/replay.ts`)],
  // The clip page, for dev/clip.mjs. Its policy allows scripts from files only, so it is left out here.
  "/clip.html": async () => ["text/html", (await readFile(`${panel}clip.html`, "utf8")).replace(/<meta\s+http-equiv[^>]*>/, "")],
  "/clip.css": async () => ["text/css", await readFile(`${panel}clip.css`)],
  "/clip.js": async () => ["text/javascript", await bundle(`${panel}src/clip/page.ts`)],
  "/desktop.html": async () => ["text/html", await readFile(`${panel}dev/desktop.html`)],
  "/desktop.js": async () => ["text/javascript", await bundle(`${panel}dev/desktop.ts`, "esm")],
  "/screenhelp.jpg": async () => ["image/jpeg", await readFile(`${panel}../helper/dev/screenhelp.jpg`)],
};

createServer(async (req, res) => {
  const path = new URL(req.url ?? "/", "http://127.0.0.1").pathname;
  try {
    let found = routes[path]?.();
    const reply = /^\/replies\/([\w-]+)\.txt$/.exec(path);
    if (!found && reply) {
      const file = (dir) => readFile(`${dir}${reply[1]}.txt`).then((b) => ["text/plain", b]);
      found = file(cardReplies).catch(() => file(replies));
    }
    if (!found) throw Object.assign(new Error("not found"), { code: "ENOENT" });
    const [type, body] = await found;
    res.writeHead(200, { "content-type": `${type}; charset=utf-8`, "cache-control": "no-store" });
    res.end(body);
  } catch (err) {
    res.writeHead(err.code === "ENOENT" ? 404 : 500).end(String(err.message));
  }
}).listen(5211, "127.0.0.1", () => console.log("replay page on http://127.0.0.1:5211/?reply=rocket"));
