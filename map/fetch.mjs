// Downloads the area's OpenStreetMap data from the Overpass API.
import { execFile } from 'node:child_process';
import { readFile } from 'node:fs/promises';
import { promisify } from 'node:util';

const [areaFile, output] = process.argv.slice(2);
if (!output) {
  console.error('Usage: node map/fetch.mjs <area.json> <overpass.json>');
  process.exit(1);
}
const { south, west, north, east } = JSON.parse(await readFile(areaFile, 'utf8'));
const query = `[out:json][timeout:90][bbox:${south},${west},${north},${east}];
(
  way["highway"];
  way["building"];
  relation["building"]["type"="multipolygon"];
  way["natural"="water"];
  relation["natural"="water"]["type"="multipolygon"];
  way["waterway"~"^(dock|riverbank)$"];
  relation["waterway"~"^(dock|riverbank)$"]["type"="multipolygon"];
);
out body geom;`;

// curl rather than fetch, because curl follows the machine's proxy settings.
await promisify(execFile)('curl', [
  '--fail', '--silent', '--show-error', '--max-time', '120',
  '--user-agent', 'game-map-converter/1.0',
  '--data-urlencode', `data=${query}`,
  '--output', output,
  'https://overpass-api.de/api/interpreter',
]);
const { elements, remark } = JSON.parse(await readFile(output, 'utf8'));
if (remark || !elements.length) throw new Error(remark ?? 'Overpass returned nothing for this area');
console.log(`${output}: ${elements.length} OpenStreetMap elements`);
