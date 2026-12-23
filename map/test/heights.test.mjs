import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import test from 'node:test';
import { Grid, STEP, layGround, subdivide } from '../heights.mjs';
import { cutLine, osmId } from '../overture.mjs';

const bounds = { minX: 0, minZ: 0, maxX: 200, maxZ: 200 };
const road = (more) => ({ width: 6, lanes: 2, layer: 0, bridge: false, cars: 'open', class: 'residential', ...more });

test('the ground is flat between three corners of each half square', () => {
  const grid = new Grid(bounds);
  grid.each([0, 0, 200, 200], (n, x, z) => { grid.heights[n] = 3 + x * 0.1 - z * 0.05; });
  for (const [x, z] of [[1, 1], [4, 1], [1, 4], [103.3, 66.1]]) assert.ok(Math.abs(grid.at(x, z) - (3 + x * 0.1 - z * 0.05)) < 1e-4);
});

test('long straights are cut up and keep their ends', () => {
  const points = subdivide([[0, 0], [10, 0]], 4);
  assert.deepEqual(points[0], [0, 0]);
  assert.deepEqual(points.at(-1), [10, 0]);
  assert.ok(points.every((p, i) => !i || p[0] - points[i - 1][0] <= 4));
});

test('streets are level from side to side on a slope across them', () => {
  const map = { bounds, water: [], nodes: [{ x: 100, z: 5 }, { x: 100, z: 195 }], roads: [road({ id: 0, from: 0, to: 1, points: [[100, 5], [100, 195]] })] };
  const grid = layGround(map, (x) => x * 0.15);
  assert.ok(Math.abs(grid.at(97.5, 100) - grid.at(102.5, 100)) < 0.2);
  assert.ok(grid.at(180, 100) - grid.at(20, 100) > 20, 'the hill is still there');
});

test('the real map has the gorge, the Downs and a level Suspension Bridge', () => {
  const map = JSON.parse(readFileSync(new URL('../data/bristol.json', import.meta.url), 'utf8'));
  const bytes = readFileSync(new URL(`../data/${map.ground.file}`, import.meta.url));
  assert.equal(map.ground.step, STEP);
  assert.equal(bytes.length, map.ground.across * map.ground.down * 2);
  const at = (x, z) => bytes.readInt16LE((Math.round((z - map.bounds.minZ) / STEP) * map.ground.across + Math.round((x - map.bounds.minX) / STEP)) * 2) * map.ground.metres;
  const bridge = map.roads.filter((r) => r.name === 'Clifton Suspension Bridge').flatMap((r) => r.heights ?? []);
  assert.ok(Math.min(...bridge) > 70 && Math.max(...bridge) - Math.min(...bridge) < 4);
  assert.ok(at(-1860, -497) < 15, 'the river is far below it');
  assert.ok(at(-1700, -1900) > 70, 'the Downs are high');
  for (const r of map.roads) if (r.heights) assert.equal(r.heights.length, r.points.length);
});

test('Overture records keep their OpenStreetMap number', () => {
  assert.deepEqual(osmId({ properties: { sources: [{ record_id: 'w123@4' }] } }), ['way', 123]);
  assert.equal(osmId({ properties: { sources: [{ record_id: 'other' }] } }), null);
});

test('lines are cut at shares of their length', () => {
  const parts = cutLine([[0, 0], [1, 0]], [0.25]);
  assert.equal(parts.length, 2);
  assert.ok(Math.abs(parts[0].points.at(-1)[0] - 0.25) < 1e-9);
});
