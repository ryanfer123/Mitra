// Build only the shared interactive lesson. No panel runtime or API client on the website.
import { build } from 'esbuild';
import { readFile, writeFile } from 'node:fs/promises';
import { fileURLToPath } from 'node:url';

const { outputFiles } = await build({
  entryPoints:[fileURLToPath(new URL('src/waterCycle.ts', import.meta.url))],
  banner:{ js:'// Generated from panel/src/waterCycle.ts by node panel/sync-lesson.mjs.' },
  bundle:true, write:false, format:'esm', target:'safari16', charset:'utf8',
  absWorkingDir:fileURLToPath(new URL('.', import.meta.url)),
});
const file = new URL('../site/lesson.js', import.meta.url);
if (process.argv.includes('--check')) {
  if (outputFiles[0].text !== await readFile(file, 'utf8')) throw Error('Run node panel/sync-lesson.mjs to refresh the website lesson');
} else {
  await writeFile(file, outputFiles[0].text);
}
