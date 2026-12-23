// Turns Overture Maps downloads into the shape that convert.mjs reads: OpenStreetMap ways and relations.
// Overture republishes OpenStreetMap and keeps each thing's OpenStreetMap number.
import { readFile } from 'node:fs/promises';

const read = async (folder, type) => JSON.parse(await readFile(`${folder}/${type}.geojson`, 'utf8')).features;
const DRIVEN = new Set([
  'motorway', 'trunk', 'primary', 'secondary', 'tertiary', 'unclassified', 'residential', 'living_street', 'service', 'pedestrian', 'unknown',
]);
const WATER = new Set(['water', 'river', 'dock', 'basin', 'canal', 'pond', 'reflecting_pool']);

/** ['way', 123] from Overture's "w123@4", or null when the thing is not from OpenStreetMap. */
export function osmId({ properties: { sources } }) {
  const match = /^([wr])(\d+)@/.exec(sources?.[0]?.record_id ?? '');
  return match && [{ w: 'way', r: 'relation' }[match[1]], Number(match[2])];
}

/** Cuts a line at shares of its length. Returns [{ from, to, points }], where points are [lon, lat]. */
export function cutLine(points, shares) {
  const scale = Math.cos((points[0][1] * Math.PI) / 180);
  const along = [0];
  points.slice(1).forEach((p, i) => along.push(along[i] + Math.hypot((p[0] - points[i][0]) * scale, p[1] - points[i][1])));
  const total = along.at(-1);
  const near = 0.6 / 111000; // a cut this close to a point is meant to be at it
  const line = points.map((p, i) => ({ p, at: along[i] }));
  const cuts = new Set();
  for (const share of shares) {
    const at = share * total;
    const same = line.find((q) => Math.abs(q.at - at) < near);
    if (same) {
      cuts.add(same);
      continue;
    }
    const i = line.findIndex((q) => q.at > at);
    if (i < 1) continue;
    const [a, b] = [line[i - 1], line[i]];
    const t = (at - a.at) / (b.at - a.at);
    const made = { p: [a.p[0] + (b.p[0] - a.p[0]) * t, a.p[1] + (b.p[1] - a.p[1]) * t], at };
    line.splice(i, 0, made);
    cuts.add(made);
  }
  const pieces = [];
  let piece = [line[0]];
  line.slice(1).forEach((q, i) => {
    piece.push(q);
    if (cuts.has(q) && i < line.length - 2) {
      pieces.push(piece);
      piece = [q];
    }
  });
  pieces.push(piece);
  return pieces.map((all) => ({ from: all[0].at / total, to: all.at(-1).at / total, points: all.map((q) => q.p) }));
}

/** The rule that holds at a share of the way along a segment. */
const ruleAt = (rules, at) => (rules ?? []).filter(({ between }) => !between || (between[0] <= at && at <= between[1]));

function accessTags(rules) {
  const tags = {};
  for (const { access_type: type, when } of rules) {
    const plain = !when || Object.keys(when).length === 0;
    const motor = !when?.mode || when.mode.some((m) => ['motor_vehicle', 'vehicle', 'car'].includes(m));
    if (when?.heading && !when.mode && type === 'denied') tags.oneway = when.heading === 'backward' ? 'yes' : '-1';
    else if (type === 'denied' && motor && !when?.vehicle && !when?.during && !when?.heading) tags.motor_vehicle = 'no';
    else if (type === 'allowed' && motor && when?.recognized?.includes('as_private')) tags.motor_vehicle = 'private';
    else if (type === 'allowed' && plain) delete tags.motor_vehicle;
  }
  return tags;
}

function waysOf(segment) {
  const { geometry, properties: p } = segment;
  if (p.subtype !== 'road' || geometry.type !== 'LineString' || !DRIVEN.has(p.class)) return [];
  // Break the line wherever a bridge or tunnel starts or ends.
  const shares = [...(p.road_flags ?? []), ...(p.level_rules ?? [])].flatMap(({ between }) => between ?? []).filter((s) => s > 0 && s < 1);
  return cutLine(geometry.coordinates, shares).map(({ from, to, points }) => {
    const middle = (from + to) / 2;
    const flags = ruleAt(p.road_flags, middle).flatMap((r) => r.values);
    const source = p.sources.find(({ between }) => !between || (between[0] <= middle && middle <= between[1])) ?? p.sources[0];
    const speed = ruleAt(p.speed_limits, middle).find((r) => r.max_speed)?.max_speed;
    const tags = {
      highway: (p.class === 'unknown' ? 'road' : p.class) + (flags.includes('is_link') ? '_link' : ''),
      ...accessTags(ruleAt(p.access_restrictions, middle)),
    };
    if (p.names?.primary) tags.name = p.names.primary;
    if (speed) tags.maxspeed = speed.unit === 'mph' ? `${speed.value} mph` : String(speed.value);
    if (flags.includes('is_bridge')) tags.bridge = 'yes';
    if (flags.includes('is_tunnel')) tags.tunnel = 'yes';
    const level = ruleAt(p.level_rules, middle)[0]?.value;
    if (level) tags.layer = String(level);
    // Overture has no lane counts. A one-way piece of a main road is half of a dual carriageway.
    if (tags.oneway && ['trunk', 'primary'].includes(p.class) && !flags.includes('is_link')) tags.lanes = '2';
    const width = ruleAt(p.width_rules, middle)[0]?.value;
    if (width >= 3) tags.width = String(width);
    return {
      type: 'way',
      id: Number(/^w(\d+)@/.exec(source.record_id ?? '')?.[1] ?? 0),
      // Overture joins roads by shared points, so a point's place is its name.
      nodes: points.map(([lon, lat]) => `${lon.toFixed(7)},${lat.toFixed(7)}`),
      geometry: points.map(([lon, lat]) => ({ lat, lon })),
      tags,
    };
  });
}

/** A shape as a relation, which can have holes and several parts. */
function shapesOf(feature, id, tags) {
  const { type, coordinates } = feature.geometry;
  const polygons = { Polygon: [coordinates], MultiPolygon: coordinates }[type] ?? [];
  const line = (ring) => ring.map(([lon, lat]) => ({ lat, lon }));
  const members = polygons.flatMap((rings) => rings.map((ring, i) => ({ type: 'way', ref: 0, role: i ? 'inner' : 'outer', geometry: line(ring) })));
  const osm = id.join('/');
  if (members.length === 1) return { type: 'way', id: id[1], osm, nodes: [], geometry: members[0].geometry, tags };
  return { type: 'relation', id: id[1], osm, tags, members };
}

/**
 * Reads a folder of Overture .geojson files. `known` are roads of an older map of the same places, whose
 * lanes, widths and speeds are kept, because Overture leaves out some of what OpenStreetMap knows.
 */
export async function fromOverture(folder, known = []) {
  const [segments, buildings, water] = await Promise.all(['segment', 'building', 'water'].map((type) => read(folder, type)));
  const before = new Map(known.map((r) => [r.osm, r]));
  const elements = [];
  const ways = segments.flatMap(waysOf);
  for (const way of ways) {
    const old = before.get(`way/${way.id}`);
    if (!old) continue;
    if (old.lanes) way.tags.lanes = String(old.lanes);
    if (!old.guessed.includes('width')) way.tags.width = String(old.width);
    if (!old.guessed.includes('speedMph')) way.tags.maxspeed = `${old.speedMph} mph`;
  }
  let unnamed = 0;
  for (const f of water) {
    const id = osmId(f);
    if (id && WATER.has(f.properties.class)) elements.push(shapesOf(f, id, { natural: 'water', name: f.properties.names?.primary }));
  }
  for (const f of buildings) {
    const p = f.properties;
    if (p.is_underground) continue;
    const tags = { building: 'yes', name: p.names?.primary };
    if (p.height) tags.height = String(p.height);
    if (p.num_floors) tags['building:levels'] = String(p.num_floors);
    elements.push(shapesOf(f, osmId(f) ?? ['way', -++unnamed], tags));
  }
  // Several pieces of road can come from one way, so each needs a key of its own.
  ways.forEach((way, i) => elements.push({ ...way, key: `road ${i}` }));
  const timestamp = segments.flatMap((f) => f.properties.sources.map((s) => s.version ?? '')).sort().at(-1);
  return { osm3s: { timestamp_osm_base: timestamp || null }, elements };
}
