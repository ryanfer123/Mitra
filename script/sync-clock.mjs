// Run with Node 24 after changing clockCard. Use --check to detect drift.
import { readFileSync, writeFileSync } from 'node:fs';
import { clockCard } from '../helper/src/drawing/clock.ts';

const script = new URL('../site/practice.js', import.meta.url);
const original = readFileSync(script, 'utf8');
const source = readFileSync(new URL('../helper/src/drawing/clock.ts', import.meta.url), 'utf8');
const zones = source.match(/const zones: Record<string, string\[\]> = (\{[\s\S]*?\n\});/)[1];
for (const [zone, names] of Object.entries(JSON.parse(zones.replace(/,\s*}/, '}')))) {
  for (const name of names) {
    const card = clockCard('Time in ' + name);
    if (!card?.lines[1].includes('zone:' + JSON.stringify(zone))) throw Error('Invalid clock city ' + name);
  }
}
const block = /const zones = \{[\s\S]*?\n\};/;
if (!block.test(original)) throw Error('Missing clock data block');
const next = original.replace(block, 'const zones = ' + zones + ';');
if (next !== original) {
  if (process.argv.includes('--check')) throw Error('Run node script/sync-clock.mjs to update city data');
  writeFileSync(script, next);
}
