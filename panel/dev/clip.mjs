// clip.mjs: makes a clip from a saved reply without the Mac app, to judge its look. Development only.
//   node dev/serve.mjs &   then   node dev/clip.mjs rocket [out-folder] [dark|light] [seconds,seconds...]
// With a list of seconds it saves just those pictures; without one it draws every frame and, if ffmpeg is
// installed, makes a silent mp4. The voice is added by the app (app/Sources/Mitra/ClipFile.swift).
// Needs Playwright. CHROMIUM may name the browser program to use.
import { execFileSync } from "node:child_process";
import { mkdir, readFile, rm, writeFile } from "node:fs/promises";
import { fileURLToPath } from "node:url";
import { chromium } from "playwright-core";

const [name = "rocket", out = "clips", scheme = "dark", moments] = process.argv.slice(2);
const DRAWING = /^\$?\w+\s*=\s*[A-Z]\w*\(/;

/** A saved reply as the app would hand it over, with a guess at how long each sentence takes. */
async function takeOf(reply) {
  const at = (folder) => readFile(fileURLToPath(new URL(`${folder}${reply}.txt`, import.meta.url)), "utf8");
  const text = await at("./replies/").catch(() => at("../../protocol/replies/"));
  const take = { before: [], draws: [], lines: [] };
  for (const row of text.split("\n").map((r) => r.trim())) {
    if (!row || row.startsWith("@")) continue;
    if (DRAWING.test(row)) take.draws.push({ line: Math.max(0, take.lines.length - 1), code: row });
    else take.lines.push({ line: take.lines.length, text: row, seconds: Math.max(2, row.split(/\s+/).length / 2.6) });
  }
  return take;
}

await mkdir(out, { recursive: true });
const browser = await chromium.launch({
  executablePath: process.env.CHROMIUM || undefined,
  args: ["--no-sandbox", "--use-gl=angle", "--use-angle=swiftshader", "--enable-unsafe-swiftshader"],
});
const page = await browser.newPage({ viewport: { width: 450, height: 450 }, colorScheme: scheme });
page.on("console", (m) => console.log("page:", m.text()));
page.on("pageerror", (e) => console.log("page error:", e.message));
await page.goto("http://127.0.0.1:5211/clip.html");
const take = await takeOf(name);
const plan = await page.evaluate((t) => window.clip.load(t), take);
console.log(`${name}: "${plan.title}", ${plan.seconds.toFixed(1)} s, ${plan.frames} frames`);
const save = async (file, url) => writeFile(file, Buffer.from(url.split(",")[1], "base64"));

const wanted = moments?.split(",").map((s) => Math.min(plan.frames - 1, Math.round(Number(s) * plan.fps)));
const folder = `${out}/${name}-${scheme}-frames`;
if (!wanted) await mkdir(folder, { recursive: true });
const began = Date.now();
for (let i = 0; i < plan.frames && i <= Math.max(...(wanted ?? [plan.frames])); i++) {
  const keep = !wanted || wanted.includes(i);
  const url = await page.evaluate(async ([n, k]) => { const c = await window.clip.frame(n); return k ? c.toDataURL("image/jpeg", 0.95) : ""; }, [i, keep]);
  if (keep) await save(wanted ? `${out}/${name}-${scheme}-${(i / plan.fps).toFixed(1)}.jpg` : `${folder}/${String(i).padStart(5, "0")}.jpg`, url);
}
console.log(`drawn in ${((Date.now() - began) / 1000).toFixed(1)} s`);
await page.evaluate((t) => window.clip.load(t), take);
await save(`${out}/${name}-${scheme}-still.jpg`, await page.evaluate(() => window.clip.still(480, 360)));
await browser.close();
if (!wanted) {
  execFileSync("ffmpeg", ["-y", "-loglevel", "error", "-framerate", String(plan.fps), "-i", `${folder}/%05d.jpg`, "-c:v", "libx264", "-crf", "20", "-pix_fmt", "yuv420p", `${out}/${name}-${scheme}.mp4`]);
  await rm(folder, { recursive: true });
}
