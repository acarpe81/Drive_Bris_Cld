import assert from 'node:assert/strict';
import { existsSync, readFileSync } from 'node:fs';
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

const real = '../data/harbourside.json';
test('the Harbourside data has the streets and water people know', { skip: !existsSync(new URL(real, import.meta.url)) && 'not downloaded yet' }, () => {
  const m = read(real);
  checkMap(m);
  assert.equal(m.madeUp, false);
  assert.match(m.attribution.text, /OpenStreetMap/);
  const streets = new Set(m.roads.map((r) => r.name));
  for (const name of ['Anchor Road', 'Prince Street', 'Cumberland Road', 'Queen Square', 'Redcliffe Way']) {
    assert.ok(streets.has(name), name);
  }
  assert.ok(m.water.some((w) => /harbour/i.test(w.name ?? '')), 'Floating Harbour');
});
