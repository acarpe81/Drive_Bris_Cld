// The fleeing car: it picks roads that lead away from the police and drives along them.

const wrap = (a) => Math.atan2(Math.sin(a), Math.cos(a));
// 0 faces north (−Z) and positive turns left, as in the rest of the game.
const headingTo = (from, to) => Math.atan2(from.x - to.x, from.z - to.z);
const clamp = (v, lo, hi) => Math.max(lo, Math.min(hi, v));

export const SUSPECT_DEFAULTS = {
  topSpeed: 23, // m/s, about 51 mph
  acceleration: 7,
  braking: 13,
  cornerGrip: 9, // sideways m/s² it will accept in a bend
  maxTurnRate: 1.9, // rad/s
};

export class Suspect {
  constructor(roads, { spec = {}, random = Math.random } = {}) {
    this.roads = roads;
    this.spec = { ...SUSPECT_DEFAULTS, ...spec };
    this.random = random;
  }

  /** Puts the car on the road from one node to a linked one, facing the second. */
  place(fromId, toId, police) {
    const a = this.roads.nodes.get(fromId);
    const b = this.roads.nodes.get(toId);
    this.x = (a.x + b.x) / 2;
    this.z = (a.z + b.z) / 2;
    this.heading = headingTo(a, b);
    this.speed = 0;
    this.vx = 0;
    this.vz = 0;
    this.damage = 0; // 0 is undamaged, 1 is wrecked
    this.stuckFor = 0;
    this.reversingFor = 0;
    this.visits = new Map(); // how often each node has been planned into the route
    this.previous = fromId;
    this.path = [toId];
    this.#extendPath(police);
  }

  #choose(from, at, police) {
    const { roads } = this;
    const here = roads.nodes.get(at);
    const came = roads.nodes.get(from);
    const inbound = headingTo(came, here);
    const options = roads.links.get(at).filter((id) => id !== from);
    if (!options.length) return from; // dead end, turn round
    let best = null;
    for (const id of options) {
      const next = roads.nodes.get(id);
      const end = roads.nodes.get(roads.followToJunction(at, id));
      const turn = Math.abs(wrap(headingTo(here, next) - inbound));
      const gain =
        Math.hypot(end.x - police.x, end.z - police.z) - Math.hypot(here.x - police.x, here.z - police.z);
      const score =
        clamp(gain, -60, 60) -
        turn * 8 -
        (roads.loops.has(id) ? 0 : 300) -
        (this.visits.get(id) ?? 0) * 70 + // or it would circle traffic islands
        this.random() * 110; // enough chance that no two chases take the same route
      if (!best || score > best.score) best = { id, score };
    }
    return best.id;
  }

  #extendPath(police) {
    const { nodes } = this.roads;
    let length = 0;
    let last = this;
    for (const id of this.path) {
      const n = nodes.get(id);
      length += Math.hypot(n.x - last.x, n.z - last.z);
      last = n;
    }
    while (length < 60) {
      const at = this.path[this.path.length - 1];
      const from = this.path.length > 1 ? this.path[this.path.length - 2] : this.previous;
      const next = this.#choose(from, at, police);
      const a = nodes.get(at);
      const b = nodes.get(next);
      length += Math.max(1, Math.hypot(b.x - a.x, b.z - a.z));
      this.path.push(next);
      this.visits.set(next, (this.visits.get(next) ?? 0) + 1);
    }
  }

  // The point a set distance ahead along the planned roads.
  #aim(distance) {
    const { nodes } = this.roads;
    const prev = nodes.get(this.previous);
    let at = this.path.length ? nodes.get(this.path[0]) : prev;
    // Start from the car's place on the current road, so it is drawn back to the middle.
    const dx = at.x - prev.x;
    const dz = at.z - prev.z;
    const len = Math.hypot(dx, dz) || 1;
    const t = clamp(((this.x - prev.x) * dx + (this.z - prev.z) * dz) / (len * len), 0, 1);
    let x = prev.x + dx * t;
    let z = prev.z + dz * t;
    for (const id of this.path) {
      at = nodes.get(id);
      const d = Math.hypot(at.x - x, at.z - z);
      if (d >= distance) return { x: x + ((at.x - x) * distance) / d, z: z + ((at.z - z) * distance) / d };
      distance -= d;
      ({ x, z } = at);
    }
    return { x, z };
  }

  #cornerLimit() {
    const { nodes } = this.roads;
    const { cornerGrip, braking, topSpeed } = this.spec;
    let limit = topSpeed;
    let from = nodes.get(this.previous);
    let travelled = 0;
    let x = this.x;
    let z = this.z;
    for (let i = 0; i < this.path.length - 1; i++) {
      const at = nodes.get(this.path[i]);
      const next = nodes.get(this.path[i + 1]);
      travelled += Math.hypot(at.x - x, at.z - z);
      const turn = Math.abs(
        wrap(headingTo(at, next) - headingTo(from, at)),
      );
      if (turn > 0.15) {
        const corner = Math.sqrt((cornerGrip * 9) / turn);
        const slowIn = Math.max(0, travelled - 6);
        limit = Math.min(limit, Math.sqrt(corner * corner + 2 * braking * 0.7 * slowIn));
      }
      ({ x, z } = at);
      from = at;
    }
    return limit;
  }

  update(dt, police) {
    const { nodes } = this.roads;
    const { acceleration, braking, topSpeed, maxTurnRate, cornerGrip } = this.spec;

    // Move on once past the next node, measured along the road, so a wide line still counts.
    for (;;) {
      const at = nodes.get(this.path[0]);
      const prev = nodes.get(this.previous);
      const len = Math.hypot(at.x - prev.x, at.z - prev.z) || 1;
      const left = ((at.x - this.x) * (at.x - prev.x) + (at.z - this.z) * (at.z - prev.z)) / len;
      if (left > 2 || this.path.length < 2) break;
      this.previous = this.path.shift();
    }
    this.#extendPath(police);

    const aim = this.#aim(6 + Math.abs(this.speed) * 0.35);
    const error = wrap(headingTo(this, aim) - this.heading);

    if (this.reversingFor > 0) {
      this.reversingFor -= dt;
      this.speed = Math.max(-6, this.speed - acceleration * dt);
      this.heading += clamp(error, -1, 1) * dt;
    } else {
      const damaged = topSpeed * (1 - 0.6 * this.damage);
      let target = Math.min(damaged, this.#cornerLimit());
      if (Math.abs(error) > 1) target = Math.min(target, 6);
      this.speed =
        this.speed < target
          ? Math.min(target, this.speed + acceleration * dt)
          : Math.max(target, this.speed - braking * dt);
      const speed = Math.abs(this.speed);
      const turnRate = Math.min(maxTurnRate, speed / 4.5, (cornerGrip * 1.5) / Math.max(speed, 1));
      this.heading += clamp(error * 4, -turnRate, turnRate) * dt;
      this.stuckFor = speed < 1.5 ? this.stuckFor + dt : 0;
      if (this.stuckFor > 1.2) {
        this.stuckFor = 0;
        this.reversingFor = 0.9;
      }
    }
    this.vx = -Math.sin(this.heading) * this.speed;
    this.vz = -Math.cos(this.heading) * this.speed;
    this.x += this.vx * dt;
    this.z += this.vz * dt;
  }

  /** Call after something else has changed vx and vz, such as a collision. */
  readVelocity() {
    this.speed = -Math.sin(this.heading) * this.vx - Math.cos(this.heading) * this.vz;
  }
}
