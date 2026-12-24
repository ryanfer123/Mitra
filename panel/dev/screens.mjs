// screens.mjs: plays saved replies in a real browser and saves a picture of each, so the look, size
// and contents of the widgets can be judged without the Mac app. Development only.
//   node dev/serve.mjs &   then   node dev/screens.mjs [out-folder]
// Needs Playwright with Chromium (npm i --no-save playwright && npx playwright install chromium).
// Each reply is shown at the width the Mac app gives that widget size on a 13-inch MacBook Air,
// at Retina scale, in light and dark mode.
import { mkdir, readFile } from "node:fs/promises";
import { chromium } from "playwright";

const out = process.argv[2] ?? "screens";
// The width of one widget window for each size on a 1470-point-wide screen (see WidgetLayout.swift).
const WIDTH = { small: 360, medium: 540, large: 680 };
const shots = [
  { reply: "live-news", size: "medium" },
  { reply: "live-starbucks", size: "medium" },
  { reply: "live-kyoto", size: "large" },
  { reply: "cards-places", size: "medium" },
  { reply: "cards-weather", size: "small" },
];

await mkdir(out, { recursive: true });
const browser = await chromium.launch();
for (const scheme of ["light", "dark"]) {
  const page = await browser.newPage({ viewport: { width: 1100, height: 2000 }, deviceScaleFactor: 2, colorScheme: scheme });
  for (const { reply, size } of shots) {
    const width = WIDTH[size];
    await page.goto(`http://127.0.0.1:5211/frame.html?reply=${reply}&speed=6&w=${width}&h=1900`);
    // The replay runs inside the iframe, so wait on that frame, not the outer page.
    const frame = await (await page.locator("#panel").elementHandle()).contentFrame();
    await frame.waitForLoadState("load");
    try {
      await frame.waitForFunction(() => window.__replay?.finished, null, { timeout: 60_000 });
    } catch {
      console.log(`${reply}: did not finish: ${JSON.stringify(await frame.evaluate(() => window.__replay ?? null))}`);
    }
    await page.waitForTimeout(1500); // let pictures and fades settle
    // Crop to what was drawn, so the picture shows the widget's real height.
    const height = await frame.evaluate(() => {
      let bottom = 0;
      for (const el of document.querySelectorAll("#stage *")) bottom = Math.max(bottom, el.getBoundingClientRect().bottom);
      return Math.ceil(bottom + 24);
    });
    const errors = await frame.evaluate(() => window.__replay.errors);
    if (errors.length) console.log(`${reply}: page errors: ${errors.join("; ")}`);
    await page.locator("#panel").evaluate((el, h) => (el.style.height = `${Math.min(h, 1900)}px`), height);
    await page.waitForTimeout(300);
    const file = `${out}/${reply}-${size}-${scheme}.png`;
    await page.locator("#panel").screenshot({ path: file });
    // Also into the log, because some places can read a run's log but not its downloads.
    if (process.env.PRINT_SCREENS) {
      const data = (await readFile(file)).toString("base64");
      console.log(`SCREEN-BEGIN ${reply}-${size}-${scheme}.png`);
      for (let i = 0; i < data.length; i += 8000) console.log(`SCREEN ${data.slice(i, i + 8000)}`);
      console.log("SCREEN-END");
    }
    console.log(`saved ${reply}-${size}-${scheme}.png (${width} x ${height})`);
  }
  await page.close();
}
await browser.close();
