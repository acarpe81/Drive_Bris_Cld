// Works out where people can walk: points along the pavements, footpaths and squares, joined up.
const DETAIL = 4; // pixels for each metre
const STEP = 3; // metres between points
const BODY = 0.35; // half a person's width
const FREE = 0, BLOCKED = 1, ROAD = 2;

/**
 * `planOf` paints the map (export.js). Returns { points: [x, z, room], links: [a, b, crossing], stops: [x, z, turn] }.
 * Points on a footbridge have its height as well.
 */
export function findWalks(map, { land, roads: index, lamps, solids, parked, planOf }) {
  const { detail, roads, bounds } = map;
  const driven = roads.filter((r) => r.cars !== 'none');
  const footbridges = map.decks.filter((d) => d.footbridge);
  const walked = [...roads.filter((r) => r.cars === 'none'), ...detail.paths];
  const line = (points, width = 0.2) => ({ points, width });
  const dot = (x, z, radius) => line([[x, z], [x, z + 0.01]], radius * 2);
  // Red is what nobody can walk through, green is where cars drive.
  const [width, height] = ['X', 'Z'].map((k) => Math.ceil((bounds[`max${k}`] - bounds[`min${k}`]) * DETAIL));
  const pixels = new Uint8Array(width * height);
  planOf(bounds, DETAIL, ({ ctx, fill, stroke }) => {
    fill(map.water, '#f00');
    stroke(map.water.flatMap(({ outer, holes = [] }) => [outer, ...holes].map((ring) => line([...ring, ring[0]]))), '#f00', BODY * 2);
    stroke(footbridges, '#000', -BODY * 2);
    ctx.globalCompositeOperation = 'lighten';
    stroke(driven, '#0f0');
    fill([...map.buildings, ...detail.planting], '#f00');
    stroke(map.buildings.flatMap(({ outer, holes = [] }) => [outer, ...holes].map((ring) => line([...ring, ring[0]]))), '#f00', BODY * 2);
    stroke([...detail.walls, ...detail.fences].map((points) => line(points)), '#f00', BODY * 2);
    stroke([
      ...lamps.map(({ x, z }) => dot(x, z, 0.12)), ...solids.map(({ x, z, radius }) => dot(x, z, radius)),
      ...[...detail.benches, ...detail.bikeStands].map(([x, z]) => dot(x, z, 0.8)), ...detail.busStops.map(([x, z]) => dot(x, z, 1.6)),
      ...[...detail.bins, ...detail.bollards, ...detail.postBoxes].map(([x, z]) => dot(x, z, 0.3)),
      ...parked.map(({ x, z, turn }) => line([[x - Math.sin(turn) * 1.3, z - Math.cos(turn) * 1.3], [x + Math.sin(turn) * 1.3, z + Math.cos(turn) * 1.3]], 1.9)),
    ], '#f00', BODY * 2);
  }, (colours, y) => {
    for (let i = 0; i < colours.length / 4; i++) pixels[y * width + i] = colours[i * 4] > 127 ? BLOCKED : colours[i * 4 + 1] > 127 ? ROAD : FREE;
  });
  const at = (x, z) => {
    const px = Math.floor((x - bounds.minX) * DETAIL), pz = Math.floor((z - bounds.minZ) * DETAIL);
    if (px < 8 || pz < 8 || px >= width - 8 || pz >= height - 8) return BLOCKED;
    return pixels[pz * width + px];
  };
  /** The worst thing on a straight line. */
  const between = ([ax, az], [bx, bz]) => {
    const n = Math.max(1, Math.ceil(Math.hypot(bx - ax, bz - az) * DETAIL));
    let worst = FREE;
    for (let i = 0; i <= n; i++) {
      const found = at(ax + ((bx - ax) * i) / n, az + ((bz - az) * i) / n);
      if (found === BLOCKED) return BLOCKED;
      if (found === ROAD) worst = ROAD;
    }
    return worst;
  };
  /** How far there is nothing in any direction, up to 1.5 m. */
  const roomAt = (x, z) => {
    for (let r = 0.25; r <= 1.5; r += 0.25) {
      for (let k = 0; k < 12; k++) if (at(x + Math.cos((k * Math.PI) / 6) * r, z + Math.sin((k * Math.PI) / 6) * r) !== FREE) return r - 0.25;
    }
    return 1.5;
  };

  const points = [], links = [], joined = new Set();
  const join = (a, b, crossing) => {
    const key = a < b ? `${a}_${b}` : `${b}_${a}`;
    if (a === b || joined.has(key)) return;
    joined.add(key);
    links.push([a, b, crossing ? 1 : 0]);
  };
  const ends = [];
  /** Adds a line of points [x, z]; gaps in it are null. */
  const lay = (line) => {
    let last = null, start = null;
    line.forEach((p) => {
      if (!p) return;
      const id = points.push([p[0], p[1], roomAt(...p)]) - 1;
      p.id = id;
      const way = last && between(last, p);
      const long = last && Math.hypot(p[0] - last[0], p[1] - last[1]);
      if (last && way !== BLOCKED && long < (way === ROAD ? 16 : 7)) join(last.id, id, way === ROAD);
      else {
        if (last) ends.push(last.id);
        ends.push(id);
      }
      last = p;
    });
    if (last) ends.push(last.id);
  };
  /** Places along a line, with the direction there. */
  const along = (line) => {
    const out = [];
    let left = 0;
    for (let i = 1; i < line.length; i++) {
      const [ax, az] = line[i - 1], [bx, bz] = line[i];
      const long = Math.hypot(bx - ax, bz - az);
      if (!long) continue;
      for (; left < long; left += STEP) out.push([ax + ((bx - ax) * left) / long, az + ((bz - az) * left) / long, (bx - ax) / long, (bz - az) / long]);
      left -= long;
    }
    return out;
  };

  const lights = map.nodes && detail.signals;
  const crossings = [];
  for (const road of driven) {
    if (road.class === 'service' || road.heights) continue;
    const places = along(road.points);
    const sides = [-1, 1].map((side) => places.map(([x, z, dx, dz]) => {
      // As far from the kerb as the pavement allows.
      for (const off of [2.1, 1.7, 1.3, 0.95, 0.7]) {
        const p = [x + dz * side * (road.width / 2 + off), z - dx * side * (road.width / 2 + off)];
        if (at(...p) === FREE) return p;
      }
      return null;
    }));
    sides.forEach(lay);
    // Somewhere to cross near each end, at traffic lights, and every 60 m.
    let since = 45;
    places.forEach(([x, z], i) => {
      since += STEP;
      const [a, b] = [sides[0][i], sides[1][i]];
      const lit = lights.some(([sx, sz]) => Math.hypot(sx - x, sz - z) < 6);
      if (a && b && since > (lit ? 12 : 60) && between(a, b) !== BLOCKED) {
        crossings.push([a.id, b.id]);
        since = 0;
      }
    });
  }
  for (const { points: middle, width: wide } of walked) {
    const places = along(middle);
    for (const off of wide > 5 ? [-wide / 4, wide / 4] : [0]) {
      lay(places.map(([x, z, dx, dz]) => {
        const p = [x + dz * off, z - dx * off];
        return at(...p) === FREE ? p : null;
      }));
    }
  }
  crossings.forEach(([a, b]) => join(a, b, true));

  // Join the end of each line to what is near it.
  const cells = new Map();
  const cell = (x, z) => `${Math.floor(x / 10)}_${Math.floor(z / 10)}`;
  points.forEach(([x, z], id) => {
    const key = cell(x, z);
    if (!cells.has(key)) cells.set(key, []);
    cells.get(key).push(id);
  });
  for (const id of new Set(ends)) {
    const [x, z] = points[id];
    const near = [];
    for (const dx of [-10, 0, 10]) for (const dz of [-10, 0, 10]) near.push(...(cells.get(cell(x + dx, z + dz)) ?? []));
    near.filter((other) => Math.abs(other - id) > 2).map((other) => [Math.hypot(points[other][0] - x, points[other][1] - z), other])
      .filter(([d]) => d < 9).sort((a, b) => a[0] - b[0]).slice(0, 12)
      .filter(([, other]) => between(points[id], points[other]) === FREE).slice(0, 3).forEach(([, other]) => join(id, other, false));
  }

  // Over the mouths of side streets.
  const byPlace = new Map();
  for (const id of new Set(ends)) {
    const key = cell(points[id][0], points[id][1]);
    byPlace.set(key, [...(byPlace.get(key) ?? []), id]);
  }
  for (const id of new Set(ends)) {
    const around = [];
    for (const dx of [-20, -10, 0, 10, 20]) for (const dz of [-20, -10, 0, 10, 20]) around.push(...(byPlace.get(cell(points[id][0] + dx, points[id][1] + dz)) ?? []));
    around.map((other) => [Math.hypot(points[other][0] - points[id][0], points[other][1] - points[id][1]), other])
      .filter(([d, other]) => d > 3 && d < 17 && between(points[id], points[other]) === ROAD)
      .sort((a, b) => a[0] - b[0]).slice(0, 1).forEach(([, other]) => join(id, other, true));
  }

  // Drop bits joined to nothing much.
  const next = points.map(() => []);
  links.forEach(([a, b]) => { next[a].push(b); next[b].push(a); });
  const group = new Array(points.length).fill(-1);
  const sizes = [];
  points.forEach((_, start) => {
    if (group[start] >= 0) return;
    const todo = [start];
    group[start] = sizes.length;
    let size = 0;
    while (todo.length) {
      const id = todo.pop();
      size++;
      for (const other of next[id]) if (group[other] < 0) { group[other] = sizes.length; todo.push(other); }
    }
    sizes.push(size);
  });
  const number = new Map();
  const kept = points.filter((_, id) => sizes[group[id]] >= 25 && number.set(id, number.size));
  const round = (v) => Math.round(v * 100) / 100;

  // People wait beside bus stops, looking at the road.
  const stops = [];
  for (const [x, z] of detail.busStops) {
    const [best] = index.near(x, z, 11).filter(({ road }) => road.cars !== 'none' && !road.heights);
    if (!best) continue;
    const turn = Math.atan2(x - best.x, z - best.z);
    for (const along of [-3.4, -2.5, 2.4, 3.3]) {
      const p = [x + Math.cos(turn) * along, z - Math.sin(turn) * along];
      if (at(...p) === FREE) stops.push([...p, turn].map(round));
    }
  }
  console.info(`walks: ${kept.length} of ${points.length} points, groups ${sizes.filter((s) => s >= 25).sort((a, b) => b - a).slice(0, 8)}, ${crossings.length} crossings, ${stops.length} places at bus stops`);
  return {
    points: kept.map(([x, z, room]) => {
      const [bridge] = land.decksAt(x, z).filter(({ deck, off }) => deck.footbridge && off < 0.1);
      return (bridge ? [x, z, room, bridge.y] : [x, z, room]).map(round);
    }),
    links: links.filter(([a, b]) => number.has(a) && number.has(b)).map(([a, b, c]) => [number.get(a), number.get(b), c]),
    stops,
  };
}
