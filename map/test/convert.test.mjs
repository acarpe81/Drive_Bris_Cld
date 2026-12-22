import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import test from 'node:test';
import { convert, pointInRing, ringArea, serialise } from '../convert.mjs';

const read = (path) => JSON.parse(readFileSync(new URL(path, import.meta.url), 'utf8'));
const area = read('../sample/area.json');
const sample = () => read('../sample/made-up-overpass.json');
const { map, warnings } = convert(sample(), area, { madeUp: true });
const named = (name) => map.roads.filter((r) => r.name === name);

function checkMap(m) {
  const { minX, minZ, maxX, maxZ } = m.bounds;
  const inside = ([x, z]) => x >= minX - 0.01 && x <= maxX + 0.01 && z >= minZ - 0.01 && z <= maxZ + 0.01;
  for (const road of m.roads) {
    assert.ok(road.points.length > 1 && road.points.every(inside), `road ${road.id}`);
    for (const [node, point] of [[road.from, road.points[0]], [road.to, road.points.at(-1)]]) {
      assert.deepEqual([m.nodes[node].x, m.nodes[node].z], point, `road ${road.id} meets its node`);
    }
  }
  for (const shape of [...m.water, ...m.buildings]) {
    assert.ok([shape.outer, ...shape.holes].every((r) => r.length > 2 && r.every(inside)), shape.osm);
  }
}

test('everything fits the bounds and roads meet their nodes', () => {
  assert.deepEqual(warnings, []);
  checkMap(map);
});

test('north is negative z and east is positive x', () => {
  const [street] = named('Example Street');
  assert.ok(street.points[0][0] < 0);
  assert.ok(street.points.at(-1)[1] < street.points[0][1]);
});

test('roads split at junctions and are cut at the edge', () => {
  assert.equal(named('Sample Road').length, 4);
  assert.equal(map.nodes.filter((n) => n.edge).length, 2);
  assert.equal(named('Example Street')[0].from, named('Sample Road')[0].to);
});

test('footpaths are left out and pedestrian streets are closed to cars', () => {
  assert.ok(map.roads.every((r) => r.class !== 'footway'));
  assert.equal(named('Pretend Parade')[0].cars, 'none');
});

test('a reversed one-way street is turned round', () => {
  const [lane] = named('Placeholder Lane');
  assert.equal(lane.oneway, true);
  assert.equal(lane.to, named('Test Bridge')[0].to);
});

test('widths and heights say when they are guesses', () => {
  assert.deepEqual(named('Test Bridge')[0].guessed, ['speedMph']);
  assert.equal(named('Sample Road')[0].width, 6.4);
  assert.deepEqual(map.buildings.map((b) => [b.height, b.guessed.length]), [[12, 0], [13, 1], [9, 1]]);
});

test('a harbour in several ways is joined, cut and keeps its island', () => {
  assert.equal(map.water.length, 1);
  const [harbour] = map.water;
  assert.equal(harbour.holes.length, 1);
  assert.ok(pointInRing([0, 20], harbour.outer));
  const width = map.bounds.maxX - map.bounds.minX;
  assert.ok(Math.abs(ringArea(harbour.outer) - width * 88.46) < 60);
});

test('an outline that does not close is reported, not drawn', () => {
  const osm = sample();
  osm.elements.at(-1).members.shift();
  const result = convert(osm, area);
  assert.equal(result.map.water.length, 0);
  assert.equal(result.warnings.length, 1);
});

test('the committed sample is up to date', () => {
  assert.equal(readFileSync(new URL('../data/sample.json', import.meta.url), 'utf8'), serialise(map));
});

const harbourside = read('../data/harbourside.json');
test('the Harbourside data has the streets and water people know', () => {
  checkMap(harbourside);
  assert.equal(harbourside.madeUp, false);
  assert.match(harbourside.attribution.text, /OpenStreetMap/);
  const water = new Set(harbourside.water.map((w) => w.name));
  for (const name of ['Floating Harbour', 'New Cut', 'Bathurst Basin']) assert.ok(water.has(name), name);
});

test('the Queen Square loop and its spurs are joined up for cars', () => {
  const roads = harbourside.roads.filter((r) => r.cars !== 'none');
  const reached = new Set([roads.find((r) => r.name === 'Prince Street').from]);
  for (let size = 0; size < reached.size; ) {
    size = reached.size;
    for (const { from, to } of roads) {
      if (reached.has(from) || reached.has(to)) reached.add(from).add(to);
    }
  }
  const streets = ['Prince Street', 'The Grove', 'Redcliffe Way', 'Welsh Back', 'Queen Charlotte Street',
    'Baldwin Street', 'Broad Quay', 'Anchor Road', 'Prince Street Bridge'];
  for (const name of streets) {
    assert.ok(roads.some((r) => r.name === name && reached.has(r.from)), name);
  }
});
