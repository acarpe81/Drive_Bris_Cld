// Decides how each building looks. Well-known ones get their real shape and material; the rest are
// picked by size, by what OpenStreetMap says they are, and at random.
import { insideShape } from '../chase/collision.js';
import { random } from './plan.js';

export const [BRICK, STONE, RENDER, WAREHOUSE, CONCRETE, GLASS, GOTHIC, TIMBER, PENNANT, STONE_HOUSE] = [0, 1, 2, 3, 4, 5, 6, 7, 8, 9];

const RENDER_TINTS = [
  [1, 0.98, 0.92], [0.95, 0.78, 0.5], [0.62, 0.75, 0.86], [0.9, 0.6, 0.52], [0.72, 0.8, 0.66], [0.85, 0.85, 0.88],
];
// The painted terraces above Hotwells and on Redcliffe Parade are brighter than the rest of the city.
const TERRACE_TINTS = [
  [1.05, 0.62, 0.2], [0.28, 0.55, 0.85], [0.95, 0.32, 0.3], [0.45, 0.78, 0.5], [1.05, 0.9, 0.35], [0.9, 0.5, 0.62], [0.35, 0.7, 0.75], [1.1, 1.05, 0.95],
];
const inBox = ([x, z], [x0, z0, x1, z1]) => x > x0 && x < x1 && z > z0 && z < z1;
const PAINTED_TERRACES = [[-834, -330, -340, -18], [496, 228, 735, 300]];

/** Buildings drawn by landmarks.js instead. They still stop a car. */
const MODELLED = new Set(['relation/2623669', 'way/98503059']);

/** OpenStreetMap lists ships that never move as buildings. These are the ones lying in the water. */
export function shipsIn({ buildings, water }) {
  const wet = ([x, z]) => water.some((shape) => insideShape(x, z, shape));
  return buildings.filter(({ outer, kind }) => {
    if (['kiosk', 'service', 'toilets'].includes(kind)) return false;
    const long = Math.max(...outer.map((a) => Math.hypot(a[0] - outer[0][0], a[1] - outer[0][1])));
    return long > 11 && outer.every(wet);
  });
}

const PALE_STONE = [1.12, 1.05, 0.95];
const LANDMARKS = {
  'way/123982876': { style: WAREHOUSE, tint: [1.7, 1.6, 1.45] }, // Arnolfini
  'way/397358060': { style: WAREHOUSE, tint: [1.15, 1.0, 0.95], height: 11 }, // M Shed
  'way/24389708': { style: WAREHOUSE, tint: [1.15, 1.0, 0.95], height: 11 }, // L Shed
  'way/4309554': { style: BRICK, tint: [1.15, 1.05, 1] }, // City Hall
  'relation/1660675': { style: STONE, tint: [1.2, 1.15, 1.05], height: 17 }, // Lloyds amphitheatre
  'way/22751064': { style: STONE, tint: PALE_STONE, height: 17 }, // Central Library
  'way/123964058': { style: STONE, tint: PALE_STONE, height: 13 }, // Bristol Old Vic
  'way/39019573': { style: STONE, tint: PALE_STONE, height: 13 }, // Victoria Rooms
  'way/36990873': { style: STONE, tint: PALE_STONE, height: 17 }, // Museum & Art Gallery
  'way/91186164': { style: STONE, tint: PALE_STONE, height: 13 }, // Royal West of England Academy
  'way/4315318': { style: CONCRETE, tint: [1.25, 1.15, 1.1], height: 10 }, // Clifton Cathedral
  'way/541580046': { style: GLASS, tint: [0.9, 0.95, 1], height: 14 }, // We The Curious
};

/** A rectangle, from the middle of one end along a line. */
export function strip([x, z], [ux, uz], long, wide) {
  const at = (a, b) => [x + ux * a - uz * b, z + uz * a + ux * b];
  return [at(0, -wide / 2), at(long, -wide / 2), at(long, wide / 2), at(0, wide / 2)];
}

/** The way St Mary Redcliffe lies, and the middle of its tower. */
export const REDCLIFFE = { tower: [769, 233.6], along: [0.987, 0.16] };

/** The towers at the top of Park Street and on Clifton Down: the middle of each, and the way it lies. */
export const WILLS = { at: [-251.8, -622], along: [0.949, 0.316] };
export const CHRIST_CHURCH = { at: [-1307, -790.5], along: [0.956, -0.293] };

/** Draws one building as one or more simple ones: { outer, holes, height, style, tint, roof }. */
function special(building) {
  const { osm, outer } = building;
  if (osm === 'way/48937931') {
    // Bristol Cathedral, from its mapped parts.
    return building.parts?.map((part) => ({ ...part, style: GOTHIC, tint: PALE_STONE, roof: part.roof === 'gabled' && part.height > 14 ? 'gabled' : 'parapet' }));
  }
  if (osm === 'way/15718953') {
    // St Mary Redcliffe: aisles, then the taller nave and transepts over them, then the tower.
    const { tower: [tx, tz], along: [ux, uz] } = REDCLIFFE;
    const over = (a, b) => [tx + ux * a - uz * b, tz + uz * a + ux * b];
    const more = { style: GOTHIC, tint: PALE_STONE };
    return [
      { outer, holes: [], height: 12, roof: 'parapet', ...more },
      { outer: strip(over(-6, 11), [ux, uz], 62, 9.5), holes: [], height: 21, roof: 'gabled', ...more },
      { outer: strip(over(30, -5), [-uz, ux], 32, 9), holes: [], height: 20.5, roof: 'gabled', ...more },
      { outer: strip([tx - ux * 5, tz - uz * 5], [ux, uz], 10, 10), holes: [], height: 37, roof: 'parapet', ...more },
    ];
  }
  if (osm === 'way/175488942') {
    // The Wills Memorial Building: long halls and the tower at the top of Park Street, with its lantern.
    const { at: [x, z], along } = WILLS;
    const more = { style: GOTHIC, tint: PALE_STONE, holes: [], roof: 'parapet' };
    return [
      { ...more, outer, holes: building.holes ?? [], height: 17 },
      { ...more, outer: strip([x - along[0] * 8, z - along[1] * 8], along, 16, 16), height: 46 },
      { ...more, outer: octagon([x, z], 6.2, Math.atan2(along[1], along[0]) + Math.PI / 8), height: 59 },
    ];
  }
  if (osm === 'way/79848361') {
    // Christ Church on Clifton Down: the nave, and the tower that carries its spire.
    const { at: [x, z], along } = CHRIST_CHURCH;
    const more = { style: GOTHIC, tint: [1.0, 0.95, 0.86], holes: [] };
    return [
      { ...more, outer, height: 11, roof: 'parapet' },
      { ...more, outer: strip([-1336, -796], [0.956, -0.293], 38, 10), height: 18, roof: 'gabled' },
      { ...more, outer: strip([x - along[0] * 4, z - along[1] * 4], along, 8, 8), height: 29, roof: 'parapet' },
    ];
  }
  if (osm === 'way/22751075') {
    // Cabot Tower, in its red sandstone.
    return [{ outer: strip([-407.3, -392.8], [1, 0], 5.6, 5.6), holes: [], height: 24, style: STONE, tint: [1.0, 0.68, 0.52], roof: 'parapet' }];
  }
  if (osm === 'way/123960477') {
    // The Llandoger Trow: three timbered gables in a row on King Street.
    const [east, west, , , , ] = outer;
    const back = outer[3];
    const run = Math.hypot(west[0] - east[0], west[1] - east[1]);
    const along = [(west[0] - east[0]) / run, (west[1] - east[1]) / run];
    const deep = [back[0] - west[0], back[1] - west[1]];
    const depth = Math.hypot(...deep);
    const inward = deep.map((d) => d / depth);
    return [0, 1, 2].map((i) => {
      const middle = (run * (i + 0.5)) / 3;
      return {
        outer: strip([east[0] + along[0] * middle, east[1] + along[1] * middle], inward, depth, run / 3 - 0.02),
        holes: [], height: 9.6, style: TIMBER, tint: [1, 1, 1], roof: 'gabled',
      };
    });
  }
  return null;
}

// Bath stone and cream paint in Clifton; dark local stone and red brick in Redland and Cotham.
const CREAMS = [[1.25, 1.13, 0.92], [1.18, 1.08, 0.9], [1.3, 1.24, 1.12], [1.12, 1.0, 0.8], [1.2, 1.2, 1.16], [1.28, 1.16, 0.88]];
const VILLAS = [[1.02, 0.86, 0.76], [0.92, 0.84, 0.78], [1.1, 0.98, 0.84], [0.85, 0.8, 0.78]];
const HARBOURSIDE = [-834, -556, 834, 556];

/** The look of the streets up the hill, or null for the rest of the town. */
function uphill({ outer: [[x, z]], kind }, area, height, r, seed) {
  if (inBox([x, z], HARBOURSIDE) || area > 900 || height > 19 || ['industrial', 'warehouse', 'office', 'commercial'].includes(kind)) return null;
  const tone = 0.82 + 0.3 * random(seed + 2);
  const pick = (list) => list[Math.floor(random(seed + 4) * list.length)].map((c) => c * tone);
  if (x < -640 && z < -60 && z > -1500) return r < 0.62 ? { style: RENDER, tint: pick(CREAMS) } : r < 0.92 ? { style: STONE_HOUSE, tint: pick(CREAMS) } : { style: BRICK, tint: pick(VILLAS) };
  if (z < -700) return r < 0.6 ? { style: PENNANT, tint: pick(VILLAS) } : r < 0.85 ? { style: BRICK, tint: pick(VILLAS) } : { style: RENDER, tint: pick(CREAMS) };
  return null;
}

/** Eight sides round a point. */
const octagon = ([x, z], r, turn) => Array.from({ length: 8 }, (_, i) => [x + r * Math.cos(turn + (i * Math.PI) / 4), z + r * Math.sin(turn + (i * Math.PI) / 4)]);

const CHURCH = new Set(['church', 'cathedral', 'chapel', 'religious']);

function pickStyle({ kind, material }, area, height, r) {
  if (CHURCH.has(kind)) return GOTHIC;
  if (material === 'brick') return BRICK;
  if (material === 'stone') return STONE;
  if (['house', 'terrace', 'semidetached_house', 'detached'].includes(kind)) return [BRICK, RENDER, RENDER, STONE, STONE, BRICK][Math.floor(r * 6)];
  if (height > 19) return r < 0.5 ? GLASS : CONCRETE;
  if (['office', 'commercial'].includes(kind) && area > 350) return [GLASS, CONCRETE, STONE, BRICK, GLASS][Math.floor(r * 5)];
  if (['warehouse', 'industrial'].includes(kind)) return WAREHOUSE;
  if (area > 900) return [WAREHOUSE, GLASS, CONCRETE, BRICK, WAREHOUSE][Math.floor(r * 5)];
  if (area > 350) return [BRICK, WAREHOUSE, STONE, CONCRETE, STONE, BRICK][Math.floor(r * 6)];
  return [BRICK, BRICK, BRICK, RENDER, RENDER, STONE, STONE, WAREHOUSE][Math.floor(r * 8)];
}

/** Returns the simple buildings to draw for one building of the map. */
export function dress(building, index, area) {
  if (MODELLED.has(building.osm) || building.ship) return [];
  const seed = 1 + (index % 997);
  const shapes = special(building);
  if (shapes) return shapes.map((shape, i) => ({ ...shape, seed: seed + i }));
  const known = LANDMARKS[building.osm] ?? {};
  // Most heights are guesses, so vary them a little instead of drawing one flat skyline.
  const guessed = building.guessed?.includes('height');
  let height = known.height ?? Math.max(3.2, building.height + (guessed ? (random(seed + 9) - 0.5) * 2.4 : 0));
  if (guessed && CHURCH.has(building.kind)) height = Math.max(height, 12);
  const local = known.style === undefined && !CHURCH.has(building.kind) && !building.material ? uphill(building, area, height, random(seed + 0.5), seed) : null;
  let style = known.style ?? local?.style ?? pickStyle(building, area, height, random(seed + 0.5));
  const tone = 0.75 + 0.45 * random(seed + 2);
  let tint = known.tint ?? local?.tint ?? [tone, tone * (0.95 + 0.08 * random(seed + 6)), tone * 0.97];
  if (!known.tint && area < 260 && PAINTED_TERRACES.some((box) => inBox(building.outer[0], box)) && random(seed + 11) < 0.75) {
    style = RENDER;
    tint = TERRACE_TINTS[Math.floor(random(seed + 4) * TERRACE_TINTS.length)].map((c) => c * (0.85 + 0.3 * random(seed + 2)));
  } else if (style === RENDER && !known.tint && !local) {
    tint = RENDER_TINTS[Math.floor(random(seed + 4) * RENDER_TINTS.length)].map((c) => c * tone);
  }
  return [{ outer: building.outer, holes: building.holes ?? [], height, style, tint, seed, roof: building.roof }];
}
