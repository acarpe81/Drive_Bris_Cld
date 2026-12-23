// Builds the large map used by the Godot game, with hills: npm run map:bristol -- <Overture folder> <heights folder>
// See map/README.md for the downloads. Run detail.mjs afterwards with the same area.
import { readFile, writeFile } from 'node:fs/promises';
import { convert, projector, serialise } from './convert.mjs';
import { layGround, readTiles } from './heights.mjs';
import { fromOverture } from './overture.mjs';

const [overture, tiles] = process.argv.slice(2);
if (!tiles) {
  console.error('Usage: npm run map:bristol -- <Overture folder> <heights folder>. See map/README.md for the downloads.');
  process.exit(1);
}
const here = (path) => new URL(path, import.meta.url);
const read = async (path) => JSON.parse(await readFile(here(path), 'utf8'));
const area = await read('areas/bristol.json');
const { map, warnings } = convert(await fromOverture(overture, (await read('data/harbourside.json')).roads), area);
warnings.forEach((warning) => console.warn(`Warning: ${warning}`));

// The deck of the Suspension Bridge carries one narrow lane each way.
for (const road of map.roads) if (road.bridge && road.name === 'Clifton Suspension Bridge') road.width = 6.1;

const { project } = projector(area);
const [ox, oz] = project({ lat: area.origin.lat - 0.01, lon: area.origin.lon + 0.01 });
const height = await readTiles(tiles);
const grid = layGround(map, (x, z) => height(area.origin.lat - (z / oz) * 0.01, area.origin.lon + (x / ox) * 0.01));
const { crossings } = map;
delete map.crossings;
map.ground = { file: `${area.id}-ground.bin`, step: grid.step, across: grid.across, down: grid.down, metres: 0.01 };
map.attribution.text += ', Environment Agency';
await writeFile(here(`data/${map.ground.file}`), new Uint8Array(Int16Array.from(grid.heights, (h) => Math.round(h * 100)).buffer));
await writeFile(here(`data/${area.id}.json`), serialise(map));
console.log(
  `${map.roads.length} road pieces, ${map.nodes.length} road nodes, ${map.water.length} water areas, ${map.buildings.length} buildings, ` +
    `${map.roads.filter((r) => r.heights).length} pieces on bridges, ${crossings.length} places where a road passes under one`,
);
if (process.env.DEBUG) for (const c of crossings) console.log(c.upper, 'over', c.lower, c.x.toFixed(), c.z.toFixed(), c.ground.toFixed(1));
