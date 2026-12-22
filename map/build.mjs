// Builds a map file: npm run map -- <bristol-latest.osm.pbf>, or npm run map:sample
import { readFile, writeFile } from 'node:fs/promises';
import { convert, serialise } from './convert.mjs';
import { extract } from './extract.mjs';

const [input] = process.argv.slice(2);
if (!input) {
  console.error('Usage: npm run map -- <bristol-latest.osm.pbf>. See map/README.md for the download.');
  process.exit(1);
}
const here = (path) => new URL(path, import.meta.url);
const read = async (path) => JSON.parse(await readFile(here(path), 'utf8'));
const madeUp = input === '--sample';
const area = await read(madeUp ? 'sample/area.json' : 'area.json');
const osm = madeUp ? await read('sample/made-up-overpass.json') : await extract(input, area);
const { map, warnings } = convert(osm, area, { madeUp });
await writeFile(here(`data/${area.id}.json`), serialise(map));
warnings.forEach((warning) => console.warn(`Warning: ${warning}`));
console.log(
  `map/data/${area.id}.json: ${map.roads.length} road pieces, ${map.nodes.length} road nodes, ` +
    `${map.water.length} water areas, ${map.buildings.length} buildings`,
);
