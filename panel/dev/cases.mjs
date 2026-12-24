// cases.mjs: a picture of every saved use case (dev/replies/case-*.txt) on a pretend MacBook Air
// screen, through desktop.html. Development only.
//   node dev/serve.mjs &   then   node dev/cases.mjs [out-folder] [case-name ...]
// Needs Playwright with Chromium. PRINT_SCREENS=1 also prints each picture into the log, as
// screens.mjs does. DARK=1 adds dark-mode pictures.
import { mkdir, readdir, readFile } from "node:fs/promises";
import { chromium } from "playwright";

const out = process.argv[2] ?? "cases";
const asked = process.argv.slice(3);
const all = (await readdir(new URL("./replies/", import.meta.url))).filter((f) => f.startsWith("case-")).map((f) => f.replace(/\.txt$/, ""));
const names = asked.length ? all.filter((n) => asked.some((a) => n.includes(a))) : all;

await mkdir(out, { recursive: true });
const browser = await chromium.launch({ args: ["--use-angle=swiftshader", "--enable-unsafe-swiftshader"] });
for (const scheme of process.env.DARK ? ["light", "dark"] : ["light"]) {
  const page = await browser.newPage({ viewport: { width: 1470, height: 956 }, deviceScaleFactor: 1, colorScheme: scheme });
  for (const name of names.sort()) {
    const started = Date.now();
    await page.goto(`http://127.0.0.1:5211/desktop.html?reply=${name}`);
    try {
      await page.waitForFunction(() => window.__desktop?.finished, null, { timeout: 90_000 });
    } catch {
      console.log(`${name}: did not finish`);
    }
    const state = await page.evaluate(() => window.__desktop);
    if (state?.errors?.length) console.log(`${name}: page errors: ${state.errors.join("; ")}`);
    const file = `${out}/${name}-${scheme}.jpg`;
    await page.screenshot({ path: file, type: "jpeg", quality: 82 });
    if (process.env.PRINT_SCREENS) {
      const data = (await readFile(file)).toString("base64");
      console.log(`SCREEN-BEGIN ${name}-${scheme}.jpg`);
      for (let i = 0; i < data.length; i += 8000) console.log(`SCREEN ${data.slice(i, i + 8000)}`);
      console.log("SCREEN-END");
    }
    console.log(`saved ${name}-${scheme}.jpg: ${state?.windows} windows, ${((Date.now() - started) / 1000).toFixed(1)} s`);
  }
  await page.close();
}
await browser.close();
