// Everyday traffic: cars that keep left, slow for bends, queue, stop at red lights and pull over
// for a police car with its lights or siren on. No rendering here.
import { collideCars } from '../chase/collision.js';
import { findLights, groupOf, lightAt } from './lights.js';

export const TRAFFIC_DEFAULTS = {
  count: 44,
  appear: 130, // metres: cars join the traffic at least this far away, out of sight
  forget: 290, // and leave it beyond this
  acceleration: 2.4,
  braking: 5.5,
  gap: 2.4, // metres left to the car in front
  hearSiren: 55, // metres
  patience: 5, // seconds of waiting for other cars before squeezing past
  hitSpeed: 1.2, // a bump harder than this knocks a car out of its lane
};

const KINDS = [
  { name: 'hatch', half: 2, share: 0.46 },
  { name: 'suv', half: 2.25, share: 0.22 },
  { name: 'taxi', half: 2.3, share: 0.1 },
  { name: 'van', half: 2.6, share: 0.16 },
  { name: 'bus', half: 5.3, share: 0.06, circles: [4.2, 2.1, 0, -2.1, -4.2], big: true },
];

const wrap = (a) => Math.atan2(Math.sin(a), Math.cos(a));
const headingTo = (a, b) => Math.atan2(a.x - b.x, a.z - b.z);
const BIG_ROADS = new Set(['primary', 'secondary', 'trunk', 'tertiary']);

export class Traffic {
  /** `clearView(ax, az, bx, bz)` is true when nothing solid stands between two points. */
  constructor(map, { rules = {}, random = Math.random, clearView = () => true } = {}) {
    this.rules = { ...TRAFFIC_DEFAULTS, ...rules };
    this.random = random;
    this.clearView = clearView;
    this.time = 0;
    this.lights = findLights(map);
    this.lanes = [];
    this.leaving = new Map(); // node -> lanes that start there
    for (const road of map.roads) {
      if (road.cars !== 'open' || road.class === 'service' || road.points.length < 2) continue;
      this.#addLane(road, road.from, road.to, road.points);
      if (!road.oneway) this.#addLane(road, road.to, road.from, [...road.points].reverse());
    }
    this.#dropDeadEnds(map.nodes ?? []);
    this.cars = [];
  }

  /** Sends every car home, for a fresh start somewhere else. */
  clear() {
    this.cars = [];
  }

  #addLane(road, from, to, line) {
    // Keep left: the middle of the left half, or of the whole of a one-way street.
    const off = road.oneway ? 0 : road.width / 4;
    const points = [];
    let long = 0;
    line.slice(1).forEach(([x, z], i) => {
      const [px, pz] = line[i];
      long += Math.hypot(x - px, z - pz);
    });
    line.forEach(([x, z], i) => {
      const [px, pz] = line[Math.max(0, i - 1)];
      const [nx, nz] = line[Math.min(line.length - 1, i + 1)];
      const d = Math.hypot(nx - px, nz - pz) || 1;
      points.push({ x: x + ((nz - pz) / d) * off, z: z - ((nx - px) / d) * off });
    });
    // Cut the corners off, so that a car turns through a junction in a curve.
    const cut = Math.min(5, long * 0.3);
    trim(points, cut);
    trim(points.reverse(), cut);
    points.reverse();
    const lane = { from, to, points, long, off, width: road.width, oneway: road.oneway, class: road.class, name: road.name, speed: Math.min(road.speedMph ?? 20, 30) * 0.44704, stops: [] };
    const direction = headingTo(points[0], points.at(-1));
    for (const light of this.lights) {
      let best = null;
      points.slice(1).forEach((b, i) => {
        const a = points[i];
        const [dx, dz] = [b.x - a.x, b.z - a.z];
        const t = Math.max(0, Math.min(1, ((light.x - a.x) * dx + (light.z - a.z) * dz) / (dx * dx + dz * dz || 1)));
        const d = Math.hypot(light.x - a.x - dx * t, light.z - a.z - dz * t);
        if (d < road.width / 2 + 1.5 && (!best || d < best.d)) best = { d, index: i + 1, x: a.x + dx * t, z: a.z + dz * t };
      });
      if (best) lane.stops.push({ ...best, group: groupOf(direction) });
    }
    // Put each stop line into the lane as a point of its own.
    lane.stops.sort((a, b) => b.index - a.index);
    for (const { index, x, z, group } of lane.stops) points.splice(index, 0, { x, z, light: group });
    this.lanes.push(lane);
  }

  // Lanes that lead nowhere would strand cars at the edge of the map.
  #dropDeadEnds(nodes) {
    for (;;) {
      this.leaving.clear();
      for (const lane of this.lanes) {
        if (!this.leaving.has(lane.from)) this.leaving.set(lane.from, []);
        this.leaving.get(lane.from).push(lane);
      }
      const kept = this.lanes.filter((lane) => (this.leaving.get(lane.to) ?? []).some((next) => next.to !== lane.from));
      if (kept.length === this.lanes.length) break;
      this.lanes = kept;
    }
    this.nodes = nodes;
  }

  #spawn(player, anywhere) {
    const { appear, forget } = this.rules;
    for (let attempt = 0; attempt < 14; attempt++) {
      const lane = this.lanes[Math.floor(this.random() * this.lanes.length)];
      if (!lane) return null;
      const at = lane.points[Math.floor(this.random() * (lane.points.length - 1))];
      const distance = Math.hypot(at.x - player.x, at.z - player.z);
      if (distance > forget - 30 || distance < (anywhere ? 22 : appear)) continue;
      if (!anywhere && distance < 230 && this.clearView(player.x, player.z, at.x, at.z)) continue;
      if (this.cars.some((c) => Math.hypot(c.x - at.x, c.z - at.z) < 16)) continue;
      let pick = this.random();
      let kind = KINDS.find((k) => (pick -= k.share) < 0) ?? KINDS[0];
      if (kind.big && (!BIG_ROADS.has(lane.class) || lane.width < 6)) [kind] = KINDS;
      const start = lane.points.indexOf(at);
      const car = {
        kind, lane, path: lane.points.slice(start), done: 0, speed: lane.speed * 0.6, shift: 0, waited: 0, squeeze: 0, passing: 0, loose: 0,
        x: at.x, z: at.z, vx: 0, vz: 0, spin: 0, heading: headingTo(at, lane.points[start + 1]), braking: false,
        circles: kind.circles, id: Math.floor(this.random() * 1e6), manner: 0.85 + 0.3 * this.random(),
      };
      this.#extend(car);
      this.#place(car);
      return car;
    }
    return null;
  }

  /** Adds roads to the end of a car's path until it can see far enough ahead. */
  #extend(car) {
    let ahead = -car.done;
    for (let i = 1; i < car.path.length; i++) ahead += Math.hypot(car.path[i].x - car.path[i - 1].x, car.path[i].z - car.path[i - 1].z);
    while (ahead < 60) {
      const arriving = headingTo(car.path.at(-2) ?? car.path[0], car.path.at(-1));
      const options = (this.leaving.get(car.lane.to) ?? []).filter((next) => next.to !== car.lane.from && (!car.kind.big || BIG_ROADS.has(next.class)));
      const all = options.length ? options : (this.leaving.get(car.lane.to) ?? []);
      let best = null;
      for (const next of all) {
        const turn = Math.abs(wrap(headingTo(next.points[0], next.points[1]) - arriving));
        const score = this.random() * 1.6 - turn - (next.to === car.lane.from ? 9 : 0) + (BIG_ROADS.has(next.class) ? 0.5 : 0);
        if (!best || score > best.score) best = { next, score };
      }
      if (!best) break;
      car.lane = best.next;
      const last = car.path.at(-1);
      ahead += best.next.long + Math.hypot(best.next.points[0].x - last.x, best.next.points[0].z - last.z);
      car.path.push(...best.next.points);
    }
    while (car.path.length > 2) {
      const d = Math.hypot(car.path[1].x - car.path[0].x, car.path[1].z - car.path[0].z);
      if (car.done < d + 7) break; // the back wheels still need the last stretch
      car.done -= d;
      car.path.shift();
    }
  }

  #pointAt(car, distance) {
    let d = Math.max(0, distance);
    const { path } = car;
    for (let i = 1; i < path.length; i++) {
      const long = Math.hypot(path[i].x - path[i - 1].x, path[i].z - path[i - 1].z);
      if (d <= long || i === path.length - 1) {
        const t = long ? Math.min(1, d / long) : 0;
        return { x: path[i - 1].x + (path[i].x - path[i - 1].x) * t, z: path[i - 1].z + (path[i].z - path[i - 1].z) * t };
      }
      d -= long;
    }
    return path[0];
  }

  /** Each axle follows the path, so a car turns the way a real one does. */
  #place(car) {
    const reach = car.kind.half * 0.62;
    const soft = (d) => {
      // The average of a few points rounds off the corners.
      let x = 0;
      let z = 0;
      for (const k of [-3, -1.5, 0, 1.5, 3]) {
        const p = this.#pointAt(car, d + k);
        x += p.x / 5;
        z += p.z / 5;
      }
      return { x, z };
    };
    const front = soft(car.done + reach);
    const back = soft(car.done - reach);
    if (Math.hypot(front.x - back.x, front.z - back.z) > 0.2) car.heading = headingTo(back, front);
    car.x = (front.x + back.x) / 2 - Math.cos(car.heading) * car.shift;
    car.z = (front.z + back.z) / 2 + Math.sin(car.heading) * car.shift;
  }

  /** The speed that the road, the lights and other cars allow. */
  #limit(car, others, siren) {
    const { braking, gap, patience } = this.rules;
    const brakeTo = (speed, distance) => Math.sqrt(speed * speed + 2 * braking * 0.55 * Math.max(0, distance));
    let limit = car.lane.speed * car.manner;
    let along = -car.done;
    const nose = car.kind.half;
    for (let i = 1; i < car.path.length && along < 45; i++) {
      const [a, b, c] = [car.path[i - 1], car.path[i], car.path[i + 1]];
      along += Math.hypot(b.x - a.x, b.z - a.z);
      if (b.light !== undefined) {
        const light = lightAt(b.light, this.time);
        const room = along - nose - 1.5;
        // At amber, stop only if there is room to.
        if (room > -1 && light !== 'green' && (light === 'red' || room > (car.speed * car.speed) / (2 * braking))) limit = Math.min(limit, brakeTo(0, room));
      }
      if (c && along > 0) {
        const turn = Math.abs(wrap(headingTo(b, c) - headingTo(a, b)));
        if (turn > 0.2) limit = Math.min(limit, brakeTo(Math.max(3.2, 9.5 - turn * 5), along - 4));
      }
    }
    const [fx, fz] = [-Math.sin(car.heading), -Math.cos(car.heading)];
    let held = false;
    let blocked = false;
    for (const other of others) {
      if (other === car) continue;
      const [dx, dz] = [other.x - car.x, other.z - car.z];
      const ahead = dx * fx + dz * fz;
      if (ahead < 0 || ahead > 32) continue;
      const across = Math.abs(dx * fz - dz * fx);
      const same = Math.cos(other.heading - car.heading);
      const long = other.kind?.half ?? 2.3;
      const wide = 1.75 + (1 - Math.abs(same)) * (long - 1);
      if (across > wide) continue;
      const theirs = Math.max(0, (other.vx ?? 0) * fx + (other.vz ?? 0) * fz);
      // A stopped police car or a wreck needs more room, to be able to pull out round it.
      const obstacle = theirs < 0.5 && Math.hypot(other.vx, other.vz) < 0.5 && (!other.kind || other.loose);
      if (obstacle && car.passing > 0) {
        limit = Math.min(limit, 3.2);
        continue;
      }
      const room = ahead - nose - Math.abs(same) * long - (1 - Math.abs(same)) - (obstacle ? 5 : gap);
      // Where streets cross, somebody has to go first.
      if (car.squeeze > 0 && other.kind && !other.loose && same < 0.6) continue;
      if (obstacle && room < 1) blocked = true;
      const safe = brakeTo(theirs, room);
      if (room < 1) held = true;
      limit = Math.min(limit, room < 0 ? 0 : safe);
    }
    car.held = held;
    // Pull out once nothing is coming the other way.
    const oncoming = others.some((o) => Math.cos(o.heading - car.heading) < -0.5 && Math.hypot(o.x - car.x, o.z - car.z) < 28 && (o.x - car.x) * fx + (o.z - car.z) * fz > 0 && Math.hypot(o.vx, o.vz) > 0.5);
    if (blocked && car.waited > patience * 0.5 && !oncoming) car.passing = 6.5;
    if (siren) limit = Math.min(limit, 2);
    return limit;
  }

  /**
   * `player` and `suspect` are the cars in the chase (`suspect` may be null). `siren` is true while the
   * police want to be let past. `collide(car)` moves a car out of walls.
   */
  update(dt, player, { suspect = null, siren = false, collide = () => 0 } = {}) {
    const { rules } = this;
    this.time += dt;
    const first = this.cars.length === 0;
    this.cars = this.cars.filter((c) => {
      const distance = Math.hypot(c.x - player.x, c.z - player.z);
      if (distance > rules.forget) return false;
      return !((c.loose < 0 || c.stuckFor > 40) && distance > 90 && !this.clearView(player.x, player.z, c.x, c.z)); // a wreck is towed away once nobody is looking
    });
    for (let i = this.cars.length; i < rules.count; i++) {
      const car = this.#spawn(player, first);
      if (car) this.cars.push(car);
      else if (!first) break;
    }
    const others = suspect ? [...this.cars, player, suspect] : [...this.cars, player];
    for (const car of this.cars) {
      if (car.loose) {
        this.#slide(car, dt, collide);
      } else {
        const hurry = this.#mustGiveWay(car, player, siren) || (suspect && this.#mustGiveWay(car, suspect, true));
        const limit = this.#limit(car, others, hurry);
        car.waited = car.held && car.speed < 0.4 ? car.waited + dt : 0;
        if (car.waited > rules.patience) {
          car.squeeze = 2.5;
          car.waited = 0;
        }
        car.squeeze = Math.max(0, car.squeeze - dt);
        car.passing = Math.max(0, car.passing - dt);
        car.stuckFor = car.speed < 0.3 ? (car.stuckFor ?? 0) + dt : 0;
        const before = car.speed;
        car.speed = car.speed < limit ? Math.min(limit, car.speed + rules.acceleration * car.manner * dt) : Math.max(limit, car.speed - rules.braking * dt);
        car.braking = car.speed < before - 1e-4 || car.speed < 0.3;
        // Pull in towards the kerb on the left, but only while rolling: cars do not move sideways.
        const toKerb = Math.max(0, car.lane.width / 2 - car.lane.off - 0.75);
        const kerb = car.passing > 1.5 ? -2.9 : hurry ? toKerb : 0;
        const step = Math.min(1.5, car.speed * 0.5) * dt;
        car.shift += Math.max(-step, Math.min(step, kerb - car.shift));
        car.done += car.speed * dt;
        this.#extend(car);
        this.#place(car);
        car.vx = -Math.sin(car.heading) * car.speed;
        car.vz = -Math.cos(car.heading) * car.speed;
      }
      for (const other of suspect ? [player, suspect] : [player]) {
        if (Math.hypot(other.x - car.x, other.z - car.z) > 9) continue;
        const hit = collideCars(other, car);
        if (other === suspect && hit) suspect.readVelocity?.();
        if (hit > rules.hitSpeed || (hit && car.loose)) {
          if (car.loose <= 0) car.loose = 0.001;
          const side = (car.x - other.x) * Math.cos(other.heading) - (car.z - other.z) * Math.sin(other.heading);
          car.spin += Math.max(-2.4, Math.min(2.4, side * hit * 0.12));
          car.speed = 0;
        }
      }
    }
  }

  #mustGiveWay(car, to, siren) {
    if (!siren) return false;
    const [dx, dz] = [car.x - to.x, car.z - to.z];
    const distance = Math.hypot(dx, dz);
    if (distance > this.rules.hearSiren) return false;
    // Once it has gone past, carry on.
    return dx * -Math.sin(to.heading) + dz * -Math.cos(to.heading) > -5;
  }

  // Knocked out of its lane: it skids to a stop and stays there, `loose` below zero, with its hazard lights on.
  #slide(car, dt, collide) {
    const speed = Math.hypot(car.vx, car.vz);
    if (car.loose > 0) car.loose += dt;
    const slower = Math.max(0, speed - 7.5 * dt);
    if (speed) {
      car.vx *= slower / speed;
      car.vz *= slower / speed;
    }
    car.x += car.vx * dt;
    car.z += car.vz * dt;
    car.heading += car.spin * dt;
    car.spin *= Math.exp(-2.6 * dt);
    if (speed > 0.05) collide(car);
    if (car.loose > 0.5 && speed < 0.05) car.loose = -1;
    car.braking = true;
  }
}

function trim(points, cut) {
  while (points.length > 2 && Math.hypot(points[1].x - points[0].x, points[1].z - points[0].z) <= cut) {
    cut -= Math.hypot(points[1].x - points[0].x, points[1].z - points[0].z);
    points.shift();
  }
  const [a, b] = points;
  const long = Math.hypot(b.x - a.x, b.z - a.z) || 1;
  const t = Math.min(0.45, cut / long);
  points[0] = { x: a.x + (b.x - a.x) * t, z: a.z + (b.z - a.z) * t };
}
