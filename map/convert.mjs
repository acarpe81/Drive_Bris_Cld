// Turns OpenStreetMap data into the game's map format, which README.md describes.

// [assumed width in metres, open to cars]. Widths are used only when
// OpenStreetMap has neither a width nor a lane count.
const ROAD_CLASSES = {
  motorway: [11, true], motorway_link: [6, true],
  trunk: [10, true], trunk_link: [6, true],
  primary: [9, true], primary_link: [5.5, true],
  secondary: [8, true], secondary_link: [5.5, true],
  tertiary: [7, true], tertiary_link: [5, true],
  unclassified: [6, true], residential: [5.5, true],
  living_street: [5, true], road: [6, true], service: [3.5, true],
  busway: [6.5, true], pedestrian: [5, false],
};
const LANE_WIDTH = 3.2;
const STOREY_HEIGHT = 3;
const DEFAULT_BUILDING_HEIGHT = 9;
const DEFAULT_SPEED_MPH = 20;

const round = (n) => Math.round(n * 100) / 100 + 0;
const same = (a, b) => a[0] === b[0] && a[1] === b[1];

/** Metres from the area's centre, or from its `origin`: x grows east, z grows south (three.js, y up). */
export function projector(area) {
  const lat0 = area.origin?.lat ?? (area.south + area.north) / 2;
  const lon0 = area.origin?.lon ?? (area.west + area.east) / 2;
  const phi = (lat0 * Math.PI) / 180;
  const perLat = 111132.92 - 559.82 * Math.cos(2 * phi) + 1.175 * Math.cos(4 * phi);
  const perLon = 111412.84 * Math.cos(phi) - 93.5 * Math.cos(3 * phi);
  const project = ({ lat, lon }) => [(lon - lon0) * perLon, (lat0 - lat) * perLat];
  const [minX, minZ] = project({ lat: area.north, lon: area.west });
  const [maxX, maxZ] = project({ lat: area.south, lon: area.east });
  // An area need not be a box: `outline`, a ring of [lon, lat], says what to keep of it.
  const outline = area.outline?.map(([lon, lat]) => project({ lat, lon })) ?? null;
  return { project, origin: { lat: lat0, lon: lon0 }, bounds: { minX, minZ, maxX, maxZ }, outline };
}

/** Clips a segment to the bounds. Returns the kept part as fractions, or null. */
function clipSegment([ax, az], [bx, bz], b) {
  let t0 = 0;
  let t1 = 1;
  const dx = bx - ax;
  const dz = bz - az;
  for (const [p, q] of [[-dx, ax - b.minX], [dx, b.maxX - ax], [-dz, az - b.minZ], [dz, b.maxZ - az]]) {
    if (p === 0) {
      if (q < 0) return null;
    } else if (p < 0) t0 = Math.max(t0, q / p);
    else t1 = Math.min(t1, q / p);
  }
  return t0 < t1 ? [t0, t1] : null;
}

/** The parts of a segment that lie inside a ring, as fractions. */
export function insideRing([ax, az], [bx, bz], ring) {
  const cuts = [0, 1];
  ring.forEach(([px, pz], i) => {
    const [qx, qz] = ring.at(i - 1);
    const d = (bx - ax) * (qz - pz) - (bz - az) * (qx - px);
    if (Math.abs(d) < 1e-12) return;
    const t = ((px - ax) * (qz - pz) - (pz - az) * (qx - px)) / d;
    const s = ((px - ax) * (bz - az) - (pz - az) * (bx - ax)) / d;
    if (t > 0 && t < 1 && s >= 0 && s <= 1) cuts.push(t);
  });
  cuts.sort((a, b) => a - b);
  const kept = [];
  for (let i = 1; i < cuts.length; i++) {
    const [from, to] = [cuts[i - 1], cuts[i]];
    const middle = (from + to) / 2;
    if (from === to || !pointInRing([ax + (bx - ax) * middle, az + (bz - az) * middle], ring)) continue;
    if (kept.at(-1)?.[1] === from) kept.at(-1)[1] = to;
    else kept.push([from, to]);
  }
  return kept;
}

/** Clips a line to the bounds, or to the outline where there is one. Points made by the cut have node "null". */
function clipLine(points, bounds, outline) {
  const pieces = [];
  let piece = null;
  for (let i = 1; i < points.length; i++) {
    const a = points[i - 1];
    const b = points[i];
    const parts = outline ? insideRing(a.at, b.at, outline) : [clipSegment(a.at, b.at, bounds)].filter(Boolean);
    if (!parts.length) piece = null;
    const along = (t) => ({
      at: [a.at[0] + t * (b.at[0] - a.at[0]), a.at[1] + t * (b.at[1] - a.at[1])],
      node: null,
    });
    for (const kept of parts) {
      if (!piece || kept[0] > 0) {
        piece = [kept[0] > 0 ? along(kept[0]) : a];
        pieces.push(piece);
      }
      piece.push(kept[1] < 1 ? along(kept[1]) : b);
      if (kept[1] < 1) piece = null;
    }
  }
  return pieces;
}

/** Clips a ring to the bounds (Sutherland-Hodgman). */
function clipRing(ring, b) {
  const sides = [[0, b.minX, 1], [0, b.maxX, -1], [1, b.minZ, 1], [1, b.maxZ, -1]];
  let points = ring;
  for (const [axis, limit, sign] of sides) {
    const inside = (p) => (p[axis] - limit) * sign >= 0;
    const input = points;
    points = [];
    input.forEach((p, i) => {
      const prev = input.at(i - 1);
      if (inside(p) !== inside(prev)) {
        const t = (limit - prev[axis]) / (p[axis] - prev[axis]);
        const cut = [prev[0] + t * (p[0] - prev[0]), prev[1] + t * (p[1] - prev[1])];
        cut[axis] = limit;
        points.push(cut);
      }
      if (inside(p)) points.push(p);
    });
  }
  return points;
}

/** Rounds a ring, drops repeated points and the closing point. */
function tidyRing(ring) {
  const out = [];
  for (const p of ring.map(([x, z]) => [round(x), round(z)])) {
    if (!out.length || !same(out.at(-1), p)) out.push(p);
  }
  while (out.length > 1 && same(out[0], out.at(-1))) out.pop();
  return out;
}

export function ringArea(ring) {
  let sum = 0;
  ring.forEach(([x, z], i) => {
    const [px, pz] = ring.at(i - 1);
    sum += px * z - x * pz;
  });
  return Math.abs(sum / 2);
}

export function pointInRing([x, z], ring) {
  let inside = false;
  ring.forEach(([ax, az], i) => {
    const [bx, bz] = ring.at(i - 1);
    if (az > z !== bz > z && x < ((bx - ax) * (z - az)) / (bz - az) + ax) inside = !inside;
  });
  return inside;
}

/** Joins the ways of a multipolygon into closed rings. Null if one won't close. */
function joinRings(lines) {
  const left = lines.map((line) => [...line]);
  const rings = [];
  while (left.length) {
    const ring = left.pop();
    while (ring.length < 4 || !same(ring[0], ring.at(-1))) {
      const end = ring.at(-1);
      const i = left.findIndex((l) => same(l[0], end) || same(l.at(-1), end));
      if (i < 0) return null;
      const [next] = left.splice(i, 1);
      if (!same(next[0], end)) next.reverse();
      ring.push(...next.slice(1));
    }
    rings.push(ring);
  }
  return rings;
}

/** Reads a closed way or multipolygon as [{ outer, holes }], clipped to the bounds. */
function polygons(element, project, bounds, warnings) {
  const label = `${element.type}/${element.id}`;
  const lineOf = (geometry) => geometry.map((p) => [p.lon, p.lat]);
  const toGame = (ring) =>
    tidyRing(clipRing(ring.slice(0, -1).map(([lon, lat]) => project({ lat, lon })), bounds));
  let outers;
  let inners = [];
  if (element.type === 'way') {
    outers = joinRings([lineOf(element.geometry)]);
  } else {
    const members = (element.members ?? []).filter((m) => m.type === 'way' && m.geometry);
    const role = (wanted) => members.filter((m) => wanted.includes(m.role)).map((m) => lineOf(m.geometry));
    outers = joinRings(role(['outer', '']));
    inners = joinRings(role(['inner']));
  }
  if (!outers || !inners) {
    warnings.push(`${label} skipped: its outline does not close`);
    return [];
  }
  const result = outers
    .map((ring) => ({ outer: toGame(ring), holes: [] }))
    .filter((p) => p.outer.length > 2 && ringArea(p.outer) > 1);
  for (const inner of inners.map(toGame)) {
    if (inner.length < 3 || ringArea(inner) <= 1) continue;
    const owner = result.find((p) => inner.some((point) => pointInRing(point, p.outer)));
    owner?.holes.push(inner);
  }
  return result;
}

/** Reads "7.5", "7.5 m" or "7,5" as metres. Other units are not guessed at. */
function metres(text) {
  const match = /^\s*(\d+(?:[.,]\d+)?)\s*(?:m|metres?|meters?)?\s*$/i.exec(text ?? '');
  const value = match ? Number(match[1].replace(',', '.')) : 0;
  return value > 0 ? value : null;
}

function mph(text) {
  const match = /^\s*(\d+)\s*(mph)?\s*$/.exec(text ?? '');
  if (!match) return null;
  return match[2] ? Number(match[1]) : Math.round(Number(match[1]) * 0.621371);
}

function roadDetails(tags) {
  const [classWidth, carClass] = ROAD_CLASSES[tags.highway];
  const guessed = [];
  const lanes = Number.parseInt(tags.lanes, 10) || null;
  let width = metres(tags.width);
  if (!width) {
    width = lanes ? lanes * LANE_WIDTH : classWidth;
    guessed.push('width');
  }
  let speedMph = mph(tags.maxspeed);
  if (speedMph === null) {
    speedMph = DEFAULT_SPEED_MPH;
    guessed.push('speedMph');
  }
  const access = tags.motor_vehicle ?? tags.vehicle ?? tags.access ?? 'yes';
  const roundabout = ['roundabout', 'circular'].includes(tags.junction);
  return {
    name: tags.name ?? null,
    ref: tags.ref ?? null,
    class: tags.highway,
    width: round(width),
    lanes,
    speedMph,
    oneway: ['yes', '1', 'true', '-1'].includes(tags.oneway) || (roundabout && tags.oneway !== 'no'),
    cars: !carClass ? 'none' : ['no', 'private'].includes(access) || tags.highway === 'busway' ? 'restricted' : 'open',
    bridge: Boolean(tags.bridge) && tags.bridge !== 'no',
    tunnel: Boolean(tags.tunnel) && tags.tunnel !== 'no',
    layer: Number.parseInt(tags.layer, 10) || 0,
    guessed,
  };
}

function buildRoads(ways, project, bounds, outline) {
  const uses = new Map();
  for (const way of ways) {
    way.nodes.forEach((node, i) => {
      const end = i === 0 || i === way.nodes.length - 1;
      // An end counts once, a mid-point twice, so a side road meeting a
      // through road scores 3 and two roads joined end to end score 2.
      uses.set(node, (uses.get(node) ?? 0) + (end ? 1 : 2));
    });
  }
  const splits = new Set();
  for (const way of ways) {
    way.nodes.forEach((node, i) => {
      if (i === 0 || i === way.nodes.length - 1 || uses.get(node) > 2) splits.add(node);
    });
  }

  const nodes = [];
  const indexOf = new Map();
  const nodeAt = (point) => {
    if (point.node !== null && indexOf.has(point.node)) return indexOf.get(point.node);
    nodes.push({ x: round(point.at[0]), z: round(point.at[1]), edge: point.node === null });
    if (point.node !== null) indexOf.set(point.node, nodes.length - 1);
    return nodes.length - 1;
  };

  const roads = [];
  for (const way of ways) {
    const details = roadDetails(way.tags);
    const points = way.geometry.map((p, i) => ({ at: project(p), node: way.nodes[i] }));
    if (way.tags.oneway === '-1') points.reverse();
    for (const piece of clipLine(points, bounds, outline)) {
      let start = 0;
      for (let i = 1; i < piece.length; i++) {
        if (i < piece.length - 1 && !splits.has(piece[i].node)) continue;
        const part = piece.slice(start, i + 1);
        start = i;
        const line = part
          .map(({ at }) => [round(at[0]), round(at[1])])
          .filter((p, j, all) => j === 0 || !same(p, all[j - 1]));
        if (line.length < 2) continue;
        roads.push({
          id: roads.length,
          osm: `way/${way.id}`,
          ...details,
          from: nodeAt(part[0]),
          to: nodeAt(part.at(-1)),
          points: line,
        });
      }
    }
  }
  return { nodes, roads };
}

function buildingHeight(tags) {
  const height = metres(tags.height);
  if (height) return { height: round(height), guessed: [] };
  const levels = Number.parseFloat(tags['building:levels']);
  if (levels > 0) return { height: round(levels * STOREY_HEIGHT + 1), guessed: ['height'] };
  return { height: DEFAULT_BUILDING_HEIGHT, guessed: ['height'] };
}

const hidden = (tags) =>
  (tags.tunnel && tags.tunnel !== 'no') || tags.covered === 'yes' || tags.location === 'underground';
const isWater = (tags) =>
  (tags.natural === 'water' || ['dock', 'riverbank'].includes(tags.waterway)) && !hidden(tags);
const isBuilding = (tags) => tags.building && tags.building !== 'no' && tags.location !== 'underground';

/**
 * @param {object} osm from extract.mjs, or an Overpass response made with "out body geom"
 * @param {object} area { id, name, south, west, north, east }
 * @param {{ madeUp?: boolean }} options madeUp marks data that is not real
 */
export function convert(osm, area, { madeUp = false } = {}) {
  if (osm.remark) throw new Error(`Overpass reported a problem: ${osm.remark}`);
  const { project, origin, bounds, outline } = projector(area);
  // Houses are kept whole or not at all.
  const wanted = ({ outer }) => !outline || pointInRing([0, 1].map((k) => outer.reduce((sum, p) => sum + p[k], 0) / outer.length), outline);
  const warnings = [];
  const ways = [];
  const water = [];
  const buildings = [];

  const nameOf = (e) => e.osm ?? `${e.type}/${e.id}`;
  // Sorted so that the same data always gives the same file.
  const elements = [...new Map(osm.elements.map((e) => [e.key ?? nameOf(e), e])).values()].sort(
    (a, b) => a.type.localeCompare(b.type) || a.id - b.id,
  );
  // An outline way is skipped when a relation already draws the same thing.
  const drawn = { water: new Set(), building: new Set() };
  for (const e of elements) {
    if (e.type !== 'relation' || !e.tags) continue;
    const kind = isWater(e.tags) ? 'water' : isBuilding(e.tags) ? 'building' : null;
    if (kind) e.members?.forEach((m) => m.role !== 'inner' && drawn[kind].add(m.ref));
  }

  for (const e of elements) {
    const tags = e.tags ?? {};
    const covered = (kind) => e.type === 'way' && drawn[kind].has(e.id);
    const osmId = nameOf(e);
    if (e.type === 'way' && Object.hasOwn(ROAD_CLASSES, tags.highway ?? '')) {
      if (tags.area !== 'yes' && e.geometry?.length > 1) ways.push(e);
    } else if (isWater(tags) && !covered('water')) {
      for (const shape of polygons(e, project, bounds, warnings)) {
        water.push({ osm: osmId, name: tags.name ?? null, ...shape });
      }
    } else if (isBuilding(tags) && !covered('building')) {
      for (const shape of polygons(e, project, bounds, warnings).filter(wanted)) {
        buildings.push({ osm: osmId, name: tags.name ?? null, ...buildingHeight(tags), ...shape });
      }
    }
  }

  const map = {
    format: 'drive-bristol-map',
    version: 1,
    area: { id: area.id, name: area.name },
    madeUp,
    attribution: madeUp
      ? { text: 'Made-up sample, not a real place', url: null, licence: null }
      : {
          text: '© OpenStreetMap contributors',
          url: 'https://www.openstreetmap.org/copyright',
          licence: 'ODbL-1.0',
        },
    dataTimestamp: osm.osm3s?.timestamp_osm_base ?? null,
    origin,
    bounds: Object.fromEntries(Object.entries(bounds).map(([k, v]) => [k, round(v)])),
    ...(outline && { outline: outline.map((p) => p.map(round)) }),
    ...buildRoads(ways, project, bounds, outline),
    water,
    buildings,
  };
  return { map, warnings };
}

/** One feature per line, so that changes to the data can be reviewed. */
export function serialise(map) {
  const fields = Object.entries(map).map(([key, value]) => {
    const text = Array.isArray(value)
      ? `[\n${value.map((v) => `    ${JSON.stringify(v)}`).join(',\n')}\n  ]`
      : JSON.stringify(value);
    return `  ${JSON.stringify(key)}: ${text}`;
  });
  return `{\n${fields.join(',\n')}\n}\n`;
}
