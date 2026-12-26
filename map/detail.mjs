// Adds what stands between the buildings: grass, trees, paths, lamps, benches, and better building
// heights. npm run map:detail -- <folder of Overture Maps .geojson files> [area file]. See map/README.md.
import { readFile, writeFile } from 'node:fs/promises';
import { pointInRing, projector, ringArea } from './convert.mjs';

const [folder, areaFile = 'area.json'] = process.argv.slice(2);
if (!folder) {
  console.error('Usage: npm run map:detail -- <folder>. See map/README.md for the downloads.');
  process.exit(1);
}
const here = (path) => new URL(path, import.meta.url);
const area = JSON.parse(await readFile(here(areaFile), 'utf8'));
const map = JSON.parse(await readFile(here(`data/${area.id}.json`), 'utf8'));
const { project, bounds, outline } = projector(area);
const read = async (type) => JSON.parse(await readFile(`${folder}/${type}.geojson`, 'utf8')).features;

const round = (n) => Math.round(n * 10) / 10 + 0;
const at = ([lon, lat]) => project({ lat, lon }).map(round);
const inBounds = ([x, z]) => x > bounds.minX && x < bounds.maxX && z > bounds.minZ && z < bounds.maxZ && (!outline || pointInRing([x, z], outline));
const sorted = (list) => list.sort((a, b) => a[0] - b[0] || a[1] - b[1]); // the same data gives the same file

const ringOf = (ring) => {
  const points = ring.slice(0, -1).map(at);
  return points.filter((p, i) => p[0] !== points.at(i - 1)[0] || p[1] !== points.at(i - 1)[1]);
};
const shapesOf = ({ geometry }) => {
  const polygons = { Polygon: [geometry.coordinates], MultiPolygon: geometry.coordinates }[geometry.type] ?? [];
  return polygons
    .map(([outer, ...holes]) => ({ outer: ringOf(outer), holes: holes.map(ringOf).filter((r) => r.length > 2) }))
    .filter(({ outer }) => outer.length > 2 && outer.some(inBounds) && ringArea(outer) > 3);
};
// Some versions of the download tool write these as a list of pairs.
const tagsOf = ({ properties: { source_tags: tags } }) => (Array.isArray(tags) ? Object.fromEntries(tags) : tags ?? {});
const pointsOf = (features, ...classes) =>
  sorted(
    features
      .filter((f) => classes.includes(f.properties.class) && f.geometry.type === 'Point')
      .map((f) => at(f.geometry.coordinates))
      .filter(inBounds),
  );
const shapesIn = (features, ...classes) =>
  features.filter((f) => classes.includes(f.properties.class)).flatMap(shapesOf).sort((a, b) => a.outer[0][0] - b.outer[0][0]);
const linesIn = (features, ...classes) =>
  features
    .filter((f) => classes.includes(f.properties.class) && f.geometry.type === 'LineString')
    .map((f) => f.geometry.coordinates.map(at))
    .filter((points) => points.length > 1 && points.every(inBounds))
    .sort((a, b) => a[0][0] - b[0][0]);

const [land, landUse, things, segments, buildings, parts] = await Promise.all(
  ['land', 'land_use', 'infrastructure', 'segment', 'building', 'building_part'].map(read),
);

const woods = shapesIn(land, 'wood', 'forest');
const grass = [
  ...shapesIn(land, 'grass', 'wood', 'forest', 'grassland'),
  ...shapesIn(landUse, 'grass', 'park', 'garden', 'grave_yard', 'cemetery', 'recreation_ground', 'pitch', 'meadow', 'allotments', 'golf_course', 'nature_reserve'),
];
// The plots that houses stand on: their gardens are what is left between the streets and the walls.
const gardens = shapesIn(landUse, 'residential');
const planting = [...shapesIn(land, 'scrub', 'shrubbery'), ...shapesIn(landUse, 'flowerbed'), ...shapesIn(things, 'hedge')];
const inside = (p, shapes) => shapes.some(({ outer, holes }) => pointInRing(p, outer) && !holes.some((h) => pointInRing(p, h)));
// Pedestrian areas that lie in a park are its paths. Elsewhere the ground is paved anyway.
const middle = ({ outer }) => outer[0];
const pathAreas = shapesIn(landUse, 'pedestrian', 'plaza').filter((s) => inside(middle(s), grass) || s.outer.some((p) => inside(p, grass)));

const paths = [];
const footbridges = [];
for (const { geometry, properties: p } of segments) {
  if (!['footway', 'path', 'cycleway', 'pedestrian', 'steps'].includes(p.class) || p.subclass === 'sidewalk') continue;
  const points = geometry.coordinates.map(at);
  if (!points.some(inBounds)) continue;
  const flags = (p.road_flags ?? []).flatMap((f) => f.values);
  if (flags.includes('is_tunnel')) continue;
  const width = p.width_rules?.at(-1)?.value ?? 2.4;
  if (flags.includes('is_bridge')) {
    if (p.class !== 'steps') footbridges.push({ name: p.names?.primary ?? null, width: Math.max(width, 2.4), points });
    continue;
  }
  let run = [];
  points.slice(1).forEach((b, i) => {
    const a = points[i];
    if (inside([(a[0] + b[0]) / 2, (a[1] + b[1]) / 2], grass)) run.push(...(run.length ? [b] : [a, b]));
    else if (run.length) {
      paths.push({ width, points: run });
      run = [];
    }
  });
  if (run.length) paths.push({ width, points: run });
}

// Only some of Queen Square's trees are in OpenStreetMap. The real square is lined with plane trees,
// so the gaps in the rows are filled in, and listed apart because their places are guesses.
const rows = land
  .filter((f) => f.properties.class === 'tree_row' && f.geometry.type === 'LineString')
  .flatMap((f) => spaced(f.geometry.coordinates.map(at), 9))
  .filter(inBounds);
const trees = sorted([...pointsOf(land, 'tree'), ...rows]);
const guessedTrees = [];
const square = landUse.find((f) => f.properties.names?.primary === 'Queen Square' && f.properties.class === 'park');
if (square) {
  const [{ outer }] = shapesOf(square);
  const cx = outer.reduce((s, p) => s + p[0], 0) / outer.length;
  const cz = outer.reduce((s, p) => s + p[1], 0) / outer.length;
  const nearPath = (p) => paths.some(({ points, width }) => points.slice(1).some((b, i) => toSegment(p, points[i], b) < width / 2 + 1.2));
  const free = (p, gap) => !nearPath(p) && !inside(p, pathAreas) && [...trees, ...guessedTrees].every((t) => Math.hypot(t[0] - p[0], t[1] - p[1]) > gap);
  for (const inset of [0.9, 0.76]) {
    const row = outer.map(([x, z]) => [cx + (x - cx) * inset, cz + (z - cz) * inset]);
    row.forEach((a, i) => {
      const b = row[(i + 1) % row.length];
      const length = Math.hypot(b[0] - a[0], b[1] - a[1]);
      const count = Math.floor(length / 11);
      for (let k = 0; k < count; k++) {
        const t = (k + 0.5) / count;
        const p = [round(a[0] + (b[0] - a[0]) * t), round(a[1] + (b[1] - a[1]) * t)];
        if (free(p, 8)) guessedTrees.push(p);
      }
    });
  }
}
/** Places every so many metres along a line. */
function spaced(points, gap) {
  const out = [];
  let next = 0;
  points.slice(1).forEach((b, i) => {
    const a = points[i];
    const long = Math.hypot(b[0] - a[0], b[1] - a[1]);
    for (; next < long; next += gap) out.push([a[0] + ((b[0] - a[0]) * next) / long, a[1] + ((b[1] - a[1]) * next) / long].map(round));
    next -= long;
  });
  return out;
}
function toSegment([x, z], [ax, az], [bx, bz]) {
  const [dx, dz] = [bx - ax, bz - az];
  const t = Math.max(0, Math.min(1, ((x - ax) * dx + (z - az) * dz) / (dx * dx + dz * dz || 1)));
  return Math.hypot(x - ax - t * dx, z - az - t * dz);
}

// Measured heights, materials and named parts, matched to the buildings already in the map.
const known = new Set(map.buildings.map((b) => b.osm));
const osmOf = ({ properties: p }) => {
  const id = p.sources?.[0]?.record_id?.split('@')[0] ?? '';
  return id && `${{ w: 'way', r: 'relation' }[id[0]]}/${id.slice(1)}`;
};
const partsOf = Map.groupBy(parts, (f) => f.properties.building_id);
const better = {};
for (const f of buildings) {
  const id = osmOf(f);
  if (!known.has(id)) continue;
  const p = f.properties;
  const entry = {};
  if (p.height) entry.height = round(p.height);
  if (p.class) entry.kind = p.class;
  if (p.roof_shape) entry.roof = p.roof_shape;
  if (p.facade_material) entry.material = p.facade_material;
  const pieces = (partsOf.get(p.id) ?? [])
    .filter((q) => q.properties.height)
    .flatMap((q) => shapesOf(q).map((s) => ({ height: round(q.properties.height), roof: q.properties.roof_shape ?? 'flat', ...s })));
  if (pieces.length > 1) entry.parts = pieces;
  if (Object.keys(entry).length) better[id] = entry;
}

const detail = {
  format: 'drive-bristol-detail',
  version: 1,
  attribution: { text: '© OpenStreetMap contributors, Overture Maps Foundation', url: 'https://www.openstreetmap.org/copyright', licence: 'ODbL-1.0' },
  grass,
  woods,
  gardens,
  planting,
  pathAreas,
  paths: paths.sort((a, b) => a.points[0][0] - b.points[0][0]),
  footbridges: footbridges.sort((a, b) => a.points[0][0] - b.points[0][0]),
  carParks: shapesIn(things.filter((f) => ['surface', 'street_side', 'lane'].includes(tagsOf(f).parking)), 'parking'),
  piers: shapesIn(things, 'pier'),
  walls: linesIn(things, 'wall', 'retaining_wall'),
  fences: linesIn(things, 'fence', 'guard_rail'),
  trees,
  guessedTrees,
  lamps: pointsOf(things, 'street_lamp'),
  benches: pointsOf(things, 'bench'),
  bins: pointsOf(things, 'waste_basket'),
  bollards: pointsOf(things, 'bollard'),
  postBoxes: pointsOf(things, 'post_box'),
  busStops: pointsOf(things, 'bus_stop'),
  signals: pointsOf(things, 'traffic_signals'),
  bikeStands: pointsOf(things, 'bicycle_parking'),
  buildings: Object.fromEntries(Object.entries(better).sort(([a], [b]) => a.localeCompare(b))),
};
const line = (v) => JSON.stringify(v);
const text = Object.entries(detail).map(([key, value]) => {
  if (key === 'buildings') return `  "buildings": {\n${Object.entries(value).map(([k, v]) => `    ${line(k)}: ${line(v)}`).join(',\n')}\n  }`;
  const onePerLine = Array.isArray(value) && value.length && !Number.isFinite(value[0]?.[0]);
  return `  ${line(key)}: ${onePerLine ? `[\n${value.map((v) => `    ${line(v)}`).join(',\n')}\n  ]` : line(value)}`;
});
await writeFile(here(`data/${area.id}-detail.json`), `{\n${text.join(',\n')}\n}\n`);
console.log(Object.entries(detail).slice(3).map(([k, v]) => `${k} ${v.length ?? Object.keys(v).length}`).join(', '));
