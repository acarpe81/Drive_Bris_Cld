// Chase rules. No rendering here: call update() each frame and draw what it holds.
import { Obstacles, collideCars, collideWithObstacles } from './collision.js';
import { RoadNetwork } from './roads.js';
import { Suspect } from './suspect.js';

export const CHASE_DEFAULTS = {
  startDistance: 60, // how far away the suspect appears
  startSpeed: 14, // m/s, already on the move
  catchDistance: 11, // stay this close to fill the arrest bar
  catchSeconds: 3, // with the suspect stopped or nearly stopped
  tailSeconds: 14, // while it is still driving, so ramming or boxing it in is much quicker
  stoppedSpeed: 10, // m/s, so a badly damaged suspect counts as stopped
  arrestDrain: 0.08, // share of the arrest bar lost each second when further away
  sightDistance: 140,
  closeDistance: 70, // this close, the police can keep track of the suspect round corners
  escapeSeconds: 12, // out of sight for this long and the suspect is gone
  ramSpeed: 3, // slower bumps do no damage
  ramDamage: 0.02, // damage for each m/s of closing speed
};

// Four solid strips just outside the map, so nobody drives off the end of it.
function wallsAround({ minX, minZ, maxX, maxZ }) {
  const deep = 50;
  const strip = (x0, z0, x1, z1) => ({ outer: [[x0, z0], [x1, z0], [x1, z1], [x0, z1]] });
  return [
    strip(minX - deep, minZ - deep, maxX + deep, minZ),
    strip(minX - deep, maxZ, maxX + deep, maxZ + deep),
    strip(minX - deep, minZ, minX, maxZ),
    strip(maxX, minZ, maxX + deep, maxZ),
  ];
}

/** The outline of a round post, or of a box when `half` gives half its width and length. */
function outlineOf({ x, z, radius, turn = 0, half }) {
  if (!half) return Array.from({ length: 6 }, (_, i) => [x + Math.cos((i * Math.PI) / 3) * radius, z + Math.sin((i * Math.PI) / 3) * radius]);
  const [cos, sin] = [Math.cos(turn), Math.sin(turn)];
  return [[-1, -1], [1, -1], [1, 1], [-1, 1]].map(([a, b]) => [x + a * half[0] * cos + b * half[1] * sin, z - a * half[0] * sin + b * half[1] * cos]);
}

export class Chase {
  /** @param {object} map a map in the format described in map/README.md */
  constructor(map, { rules = {}, suspect = {}, random = Math.random } = {}) {
    this.rules = { ...CHASE_DEFAULTS, ...rules };
    this.random = random;
    this.roads = new RoadNetwork(map);
    this.buildings = new Obstacles(map.buildings);
    // Roads are always open, which lets cars use bridges.
    this.water = new Obstacles(map.water, { passable: (x, z) => this.roads.contains(x, z, 1) });
    this.solids = new Obstacles([]);
    this.limits = new Obstacles(wallsAround(map.bounds));
    this.suspect = new Suspect(this.roads, { spec: suspect, random });
    this.phase = 'waiting'; // waiting, chasing, caught or escaped
  }

  /**
   * Adds things that stop a car but do not hide it, such as tree trunks: [{ x, z, radius }] or
   * [{ x, z, turn, half: [across, along] }]. Any that stand in a road are left out.
   */
  addSolids(things) {
    const clear = things.filter(({ x, z }) => !this.roads.contains(x, z, 0.5));
    this.solids = new Obstacles(clear.map((thing) => ({ outer: outlineOf(thing) })));
  }

  /** Starts, or restarts, a chase with the suspect on a road near the player. */
  start(player) {
    const { startDistance } = this.rules;
    const places = [];
    for (const edge of this.roads.edges) {
      if (!edge.forRoute || !this.roads.loops.has(edge.a) || !this.roads.loops.has(edge.b)) continue;
      const a = this.roads.nodes.get(edge.a);
      const b = this.roads.nodes.get(edge.b);
      const x = (a.x + b.x) / 2;
      const z = (a.z + b.z) / 2;
      const distance = Math.hypot(x - player.x, z - player.z);
      const ahead = (player.x - x) * Math.sin(player.heading) + (player.z - z) * Math.cos(player.heading);
      const score =
        Math.abs(distance - startDistance) +
        (this.#canSee(player, { x, z }) ? 0 : 100) +
        (ahead > 0 ? 0 : 50);
      places.push({ score, a, b });
    }
    if (!places.length) throw new Error('The chase needs at least one loop of road');
    // Any of the better places will do, so that chases do not all begin alike.
    const top = Math.min(...places.map((p) => p.score)) + 30;
    const good = places.filter((p) => p.score <= top);
    const best = good[Math.floor(this.random() * good.length)];
    const far = (n) => Math.hypot(n.x - player.x, n.z - player.z);
    const [from, to] = far(best.a) < far(best.b) ? [best.a, best.b] : [best.b, best.a];
    this.suspect.place(from.id, to.id, player);
    this.suspect.speed = this.rules.startSpeed;
    this.phase = 'chasing';
    this.elapsed = 0;
    this.arrest = 0; // 0 to 1
    this.escape = 0; // 0 to 1
    this.rams = 0;
    this.#measure(player);
  }

  #canSee(a, b) {
    return !this.buildings.blocksLine(a.x, a.z, b.x, b.z);
  }

  #measure(player) {
    const { sightDistance, closeDistance } = this.rules;
    this.distance = Math.hypot(this.suspect.x - player.x, this.suspect.z - player.z);
    this.visible =
      this.distance < closeDistance ||
      (this.distance < sightDistance && this.#canSee(player, this.suspect));
  }

  /** Stops a car at walls, water and the end of the map. Returns the impact speed. */
  collide(car) {
    return Math.max(
      collideWithObstacles(car, this.buildings),
      collideWithObstacles(car, this.water),
      collideWithObstacles(car, this.solids),
      collideWithObstacles(car, this.limits),
    );
  }

  /**
   * Call after the player's car has moved. `player` needs x, z, heading, vx and vz,
   * and is changed in place when it hits something.
   */
  update(dt, player) {
    const { rules, suspect } = this;
    this.collide(player);
    if (this.phase === 'waiting') return;
    if (this.phase !== 'chasing') {
      // The suspect stays where it was stopped, still solid.
      suspect.vx = suspect.vz = suspect.speed = 0;
      if (this.phase === 'caught') collideCars(player, suspect);
      return;
    }
    this.elapsed += dt;
    suspect.update(dt, player);
    this.collide(suspect);
    const closing = collideCars(player, suspect);
    suspect.readVelocity();
    if (closing > rules.ramSpeed) {
      this.rams++;
      suspect.damage = Math.min(1, suspect.damage + closing * rules.ramDamage);
    }

    this.#measure(player);
    const stopped = Math.abs(suspect.speed) < rules.stoppedSpeed;
    if (this.distance < rules.catchDistance) {
      this.arrest += dt / (stopped ? rules.catchSeconds : rules.tailSeconds);
    } else {
      this.arrest -= dt * rules.arrestDrain;
    }
    this.arrest = Math.max(0, Math.min(1, this.arrest));
    this.escape = this.visible ? 0 : Math.min(1, this.escape + dt / rules.escapeSeconds);

    if (this.arrest >= 1) this.phase = 'caught';
    else if (this.escape >= 1) this.phase = 'escaped';
  }
}
