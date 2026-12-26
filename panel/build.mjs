// build.mjs: builds the panel's page (index.html, style.css, page.js) and the clip page (clip.html,
// clip.css, clip.js) into dist/.
// Fits in: `npm run build` runs this; scripts/make-app.sh copies dist/ into the app.
// The script is a classic one (format "iife", not an ES module) because WKWebView loads the page
// from a file:// URL, where module scripts are blocked. three and zod come from node_modules and
// esbuild bundles only one copy of each into page.js.

import { build } from "esbuild";
import { cpSync, mkdirSync, rmSync } from "node:fs";
import { fileURLToPath, pathToFileURL } from "node:url";

const here = fileURLToPath(new URL(".", import.meta.url));

/** Shared with dev/serve.mjs, so the replay page runs exactly the code that ships. */
export const scriptOptions = {
  bundle: true,
  format: "iife",
  platform: "browser",
  target: "safari16",
  minify: true,
  legalComments: "eof", // keep the open-source licence notices at the end of the script
  logLevel: "warning",
  define: { "process.env.NODE_ENV": '"production"' },
};

// Only build when run directly (`node build.mjs`), not when dev/serve.mjs imports scriptOptions.
if (import.meta.url === pathToFileURL(process.argv[1] ?? "").href) {
  rmSync(`${here}dist`, { recursive: true, force: true });
  mkdirSync(`${here}dist`);
  await build({ ...scriptOptions, entryPoints: [`${here}src/main.ts`], outfile: `${here}dist/page.js` });
  await build({ ...scriptOptions, entryPoints: [`${here}src/clip/page.ts`], outfile: `${here}dist/clip.js` });
  cpSync(`${here}index.html`, `${here}dist/index.html`);
  cpSync(`${here}discovery.css`, `${here}dist/discovery.css`);
  cpSync(`${here}conversion.css`, `${here}dist/conversion.css`);
  cpSync(`${here}clock.css`, `${here}dist/clock.css`);
  cpSync(`${here}study.css`, `${here}dist/study.css`);
  cpSync(`${here}style.css`, `${here}dist/style.css`);
  cpSync(`${here}clip.html`, `${here}dist/clip.html`);
  cpSync(`${here}clip.css`, `${here}dist/clip.css`);
  console.log("built panel/dist");
}
