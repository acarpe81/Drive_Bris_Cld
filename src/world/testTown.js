// A small made-up town for tests, and for playing without the Harbourside map. It is not Bristol.

/** A grid of streets with a building in each block and a dock crossed by a bridge, as map data. */
export function createTestTown({ columns = 7, rows = 6, block = 70, width = 11 } = {}) {
  const x = (c) => (c - (columns - 1) / 2) * block;
  const z = (r) => (r - (rows - 1) / 2) * block;
  const position = (c, r) => r * columns + c;
  const inset = width / 2 + 3; // leaves a pavement
  const rectangle = (c0, r0, c1, r1) => [
    [x(c0) + inset, z(r0) + inset],
    [x(c0) + inset, z(r1) - inset],
    [x(c1) - inset, z(r1) - inset],
    [x(c1) - inset, z(r0) + inset],
  ];
  const isDock = (c, r) => r === 3 && (c === 2 || c === 3);

  const nodes = [];
  const roads = [];
  const buildings = [];
  for (let r = 0; r < rows; r++) {
    for (let c = 0; c < columns; c++) {
      nodes.push({ x: x(c), z: z(r), edge: false });
      const addRoad = (c1, r1) =>
        roads.push({
          from: position(c, r),
          to: position(c1, r1),
          points: [[x(c), z(r)], [x(c1), z(r1)]],
          width,
          oneway: false,
          cars: 'open',
          bridge: c === 3 && c1 === 3 && r === 3,
        });
      if (c + 1 < columns) addRoad(c + 1, r);
      if (r + 1 < rows) addRoad(c, r + 1);
      if (c + 1 < columns && r + 1 < rows && !isDock(c, r)) {
        const height = 8 + (((r * columns + c) * 7) % 5) * 3;
        buildings.push({ outer: rectangle(c, r, c + 1, r + 1), holes: [], height });
      }
    }
  }
  const margin = 25;
  return {
    format: 'drive-bristol-map',
    version: 1,
    madeUp: true,
    attribution: { text: 'Made-up test town, not Bristol', url: null, licence: null },
    bounds: { minX: x(0) - margin, minZ: z(0) - margin, maxX: x(columns - 1) + margin, maxZ: z(rows - 1) + margin },
    nodes,
    roads,
    water: [{ outer: rectangle(2, 3, 4, 4), holes: [] }],
    buildings,
  };
}
