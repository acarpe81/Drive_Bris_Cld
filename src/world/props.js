// Street furniture at its real places: benches, bins, bollards, post boxes, bus shelters, traffic
// lights and cycle stands.
import * as THREE from 'three';
import { mergeGeometries } from 'three/addons/utils/BufferGeometryUtils.js';
import { findLights, lightAt } from '../traffic/lights.js';
import { nearestOnLines, random, turnTo } from './plan.js';
import { createScatter } from './scatter.js';

const box = (w, h, d, x, y, z) => new THREE.BoxGeometry(w, h, d).translate(x, y, z);
const tube = (r0, r1, h, x, y, z, sides = 12) => new THREE.CylinderGeometry(r0, r1, h, sides).translate(x, y + h / 2, z);
const join = (...geometries) => mergeGeometries(geometries.map((g) => (g.index ? g.toNonIndexed() : g)));
const paint = (color, roughness = 0.5, metalness = 0, more = {}) => new THREE.MeshStandardMaterial({ color, roughness, metalness, ...more });

const iron = paint(0x17191a, 0.45, 0.5);
const steel = paint(0x8b9094, 0.32, 0.9);

// Every model faces −z.
function bench() {
  const slats = [];
  for (let i = 0; i < 4; i++) slats.push(box(1.75, 0.035, 0.095, 0, 0.45, -0.2 + i * 0.115));
  for (let i = 0; i < 3; i++) slats.push(box(1.75, 0.09, 0.03, 0, 0.6 + i * 0.125, 0.235 + i * 0.03));
  const legs = [];
  for (const x of [-0.75, 0.75]) {
    legs.push(box(0.055, 0.45, 0.055, x, 0.22, -0.2), box(0.055, 0.92, 0.055, x, 0.46, 0.27), box(0.055, 0.045, 0.52, x, 0.63, 0.03), box(0.055, 0.045, 0.5, x, 0.4, 0.03));
  }
  return [{ geometry: join(...slats), material: paint(0x4b3524, 0.55) }, { geometry: join(...legs), material: iron }];
}

const bin = () => [
  { geometry: join(tube(0.27, 0.25, 0.92, 0, 0.04, 0, 20), tube(0.05, 0.29, 0.12, 0, 1.12, 0, 20)), material: paint(0x141817, 0.4, 0.3) },
  { geometry: join(tube(0.275, 0.275, 0.05, 0, 0.84, 0, 20), box(0.24, 0.14, 0.02, 0, 0.6, -0.262)), material: paint(0xb8923c, 0.4, 0.6) },
];

const bollard = () => [
  { geometry: join(tube(0.075, 0.095, 0.86, 0, 0, 0), tube(0.1, 0.1, 0.05, 0, 0.78, 0), new THREE.SphereGeometry(0.085, 12, 8).translate(0, 0.9, 0)), material: iron },
];

const postBox = () => [
  { geometry: join(tube(0.24, 0.24, 1.35, 0, 0.12, 0, 24), tube(0.18, 0.3, 0.12, 0, 1.52, 0, 24), tube(0.29, 0.29, 0.06, 0, 1.46, 0, 24)), material: paint(0x9c0f12, 0.28) },
  { geometry: join(tube(0.26, 0.27, 0.14, 0, 0, 0, 24), box(0.24, 0.035, 0.03, 0, 1.28, -0.235)), material: iron },
];

const bikeStand = () => {
  const hoop = new THREE.CatmullRomCurve3([[-0.38, 0], [-0.38, 0.62], [-0.27, 0.78], [0.27, 0.78], [0.38, 0.62], [0.38, 0]].map(([z, y]) => new THREE.Vector3(0, y, z)), false, 'catmullrom', 0.2);
  const one = new THREE.TubeGeometry(hoop, 20, 0.024, 8);
  return [{ geometry: join(...[-0.9, 0, 0.9].map((x) => one.clone().translate(x, 0, 0))), material: steel }];
};

const shelter = () => [
  {
    geometry: join(
      ...[-1.75, 0, 1.75].map((x) => box(0.07, 2.35, 0.07, x, 1.17, 0.6)),
      box(3.8, 0.09, 1.5, 0, 2.39, 0.05),
      box(3.6, 0.05, 0.05, 0, 0.35, 0.6),
      box(2.2, 0.05, 0.28, -0.5, 0.52, 0.4),
      box(0.12, 2.2, 1.2, 1.78, 1.1, 0.05),
    ),
    material: paint(0x1d2123, 0.4, 0.4),
  },
  { geometry: box(3.5, 1.85, 0.015, 0, 1.3, 0.6), material: paint(0x9fb4ba, 0.05, 0.1, { transparent: true, opacity: 0.22 }), shadow: false },
  // The lit advert at the end, and the light under the roof.
  { geometry: join(box(0.02, 1.7, 0.95, 1.71, 1.2, 0.05), box(0.02, 1.7, 0.95, 1.85, 1.2, 0.05), box(2.6, 0.02, 0.1, -0.3, 2.33, 0.05)), material: new THREE.MeshBasicMaterial({ color: new THREE.Color(1.5, 1.6, 1.7) }), shadow: false },
];

const signal = () => [
  { geometry: join(tube(0.055, 0.055, 3.3, 0, 0, 0), box(0.3, 0.95, 0.2, 0, 2.95, -0.02), box(0.5, 1.15, 0.02, 0, 2.95, 0.02), box(0.16, 0.24, 0.12, 0, 1.15, -0.09)), material: iron },
];

function lens(y, colour) {
  return { geometry: new THREE.CircleGeometry(0.095, 20).rotateY(Math.PI).translate(0, y, -0.125), material: new THREE.MeshBasicMaterial({ color: colour }), shadow: false };
}

export function createProps(map, isClear) {
  const { detail } = map;
  const roads = map.roads.filter((r) => r.cars !== 'none' && r.class !== 'service');
  const allRoads = map.roads.filter((r) => r.cars !== 'none');
  const group = new THREE.Group();
  const parts = [];
  const scatter = (parts_, places, until) => {
    if (!places.length) return;
    const made = createScatter([{ until, parts: parts_ }], places);
    parts.push(made);
    group.add(made.group);
  };
  const clear = (list) => list.filter(([x, z]) => isClear(x, z));
  /** Turns a thing towards the nearest of some lines, or away from it. */
  const facing = (list, lines, away = 0) =>
    clear(list).map(([x, z], i) => {
      const near = nearestOnLines(x, z, lines, 30);
      return { x, z, turn: near ? turnTo(x, z, near.x, near.z) + away : random(i) * 6.28 };
    });

  const walks = [...detail.paths, ...detail.pathAreas.flatMap(({ outer, holes }) => [outer, ...holes].map((ring) => ({ points: [...ring, ring[0]] })))];
  // A bench in a park looks across the path and onto the grass; elsewhere it looks at the street.
  scatter(bench(), facing(detail.benches, [...walks, ...allRoads]), 150);
  scatter(bin(), facing(detail.bins, allRoads), 150);
  scatter(bollard(), clear(detail.bollards).map(([x, z]) => ({ x, z })), 130);
  scatter(postBox(), facing(detail.postBoxes, allRoads), 200);
  scatter(bikeStand(), facing(detail.bikeStands, allRoads), 120);
  // Shelters stand back from the kerb, open to the road.
  const shelters = facing(detail.busStops, roads).map((p) => ({ ...p, x: p.x + Math.sin(p.turn) * 0.8, z: p.z + Math.cos(p.turn) * 0.8 }));
  scatter(shelter(), shelters.filter(({ x, z }) => [[0, 0], [1.8, 0], [-1.8, 0]].every(([dx, dz]) => isClear(x + dx, z + dz))), 260);

  // Stand each traffic light on the kerb to the left of the cars it is for.
  const lights = findLights(map).flatMap(({ x, z, line, along, group: streets }) => {
    const off = line.width / 2 + 0.6;
    const [ax, az] = [-Math.sin(along), -Math.cos(along)];
    return (line.oneway ? [1] : [1, -1])
      .map((way) => ({ x: x + az * off * way, z: z - ax * off * way, turn: along + (way > 0 ? Math.PI : 0), streets }))
      .filter((p) => isClear(p.x, p.z));
  });
  scatter([...signal(), lens(3.26, 0x240505), lens(2.95, 0x241503), lens(2.64, 0x04200c)], lights, 260);
  const lamps = [0, 1].map((streets) => {
    const mine = lights.filter((l) => l.streets === streets);
    return Object.fromEntries(
      [['red', 3.265, [6, 0.25, 0.1]], ['amber', 2.955, [5, 1.9, 0.1]], ['green', 2.645, [0.1, 4.5, 1.6]]].map(([name, y, colour]) => {
        const made = createScatter([{ until: 420, parts: [lens(y, new THREE.Color(...colour))] }], mine);
        group.add(made.group);
        return [name, made];
      }),
    );
  });
  return {
    group,
    /** `time` is the traffic's clock, so that the lamps match what the cars do. */
    update(camera, time) {
      parts.forEach((part) => part.update(camera));
      lamps.forEach((set, streets) => {
        const on = lightAt(streets, time);
        for (const [name, lamp] of Object.entries(set)) {
          lamp.group.visible = name === on;
          if (name === on) lamp.update(camera);
        }
      });
    },
  };
}
