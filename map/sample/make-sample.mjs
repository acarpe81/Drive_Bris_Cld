// Writes a small made-up town in the shape of an Overpass response, for tests
// and for working without a download. It is not Bristol: it sits at 0°N 0°E.
import { writeFile } from 'node:fs/promises';

const D = 1e-5; // about 1.1 m
const ids = new Map();
const nodeId = (p) => {
  const key = p.join();
  if (!ids.has(key)) ids.set(key, ids.size + 1);
  return ids.get(key);
};
const geometry = (points) => points.map(([x, y]) => ({ lat: +(y * D).toFixed(7), lon: +(x * D).toFixed(7) }));
let next = 1;
const way = (tags, points) => ({ type: 'way', id: next++, nodes: points.map(nodeId), geometry: geometry(points), tags });
const box = (x, y, w, h) => [[x, y], [x + w, y], [x + w, y + h], [x, y + h], [x, y]];

const elements = [
  // Runs off both sides of the area.
  way({ highway: 'primary', name: 'Sample Road', lanes: '2', maxspeed: '30 mph' }, [[-400, 60], [-150, 60], [0, 60], [150, 60], [400, 60]]),
  way({ highway: 'residential', name: 'Example Street', oneway: 'yes' }, [[-150, 60], [-150, 120], [-150, 170]]),
  way({ highway: 'tertiary', name: 'Test Bridge', bridge: 'yes', layer: '1', width: '7.5' }, [[0, 60], [0, -100]]),
  way({ highway: 'residential', name: 'Placeholder Lane', oneway: '-1' }, [[0, -100], [150, -100], [150, -160]]),
  way({ highway: 'pedestrian', name: 'Pretend Parade' }, [[150, 60], [150, 170]]),
  way({ highway: 'footway' }, [[-150, 120], [150, 120]]),
  way({ building: 'yes', height: '12 m', name: 'Fake Hall' }, box(-120, 80, 80, 40)),
  way({ building: 'yes', 'building:levels': '4' }, box(30, 80, 60, 40)),
  way({ building: 'yes' }, box(-100, -160, 60, 40)),
];
// A harbour in two halves with an island, larger than the area.
const member = (role, points) => ({ type: 'way', ref: next++, role, geometry: geometry(points) });
elements.push({
  type: 'relation',
  id: 1,
  tags: { type: 'multipolygon', natural: 'water', name: 'Imaginary Harbour' },
  members: [
    member('outer', [[-500, 20], [500, 20], [500, -60]]),
    member('outer', [[-500, 20], [-500, -60], [500, -60]]),
    member('inner', box(-220, -40, 60, 30)),
  ],
});

const osm = { note: 'MADE-UP SAMPLE. Not OpenStreetMap data and not a real place.', elements };
await writeFile(new URL('made-up-overpass.json', import.meta.url), `${JSON.stringify(osm, null, 1)}\n`);
