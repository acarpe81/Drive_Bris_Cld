// The road network the fleeing car drives on.
import { closestOnSegment } from './collision.js';

/**
 * Takes `nodes` and `roads` from a map (see map/README.md) and adds a node at every bend, so each
 * edge is one straight. Pedestrian streets and service roads are kept as surfaces but never linked into
 * a route: real service roads often run through archways that the building outlines close off.
 * One-way streets are open both ways: someone fleeing the police ignores the signs.
 */
export class RoadNetwork {
  constructor({ nodes, roads }) {
    this.nodes = new Map(nodes.map(({ x, z }, id) => [id, { id, x, z }]));
    this.edges = [];
    for (const { from, to, points, width, cars, class: kind } of roads) {
      let a = from;
      points.slice(1).forEach(([x, z], i) => {
        const last = i === points.length - 2;
        const b = last ? to : this.nodes.size;
        if (!last) this.nodes.set(b, { id: b, x, z });
        this.edges.push({ a, b, width, forRoute: cars !== 'none' && kind !== 'service' });
        a = b;
      });
    }
    this.links = new Map([...this.nodes.keys()].map((id) => [id, []]));
    for (const e of this.edges) {
      if (!e.forRoute) continue;
      this.links.get(e.a).push(e.b);
      this.links.get(e.b).push(e.a);
    }
    this.loops = this.#nodesOnLoops(this.#largestNetwork());
  }

  // Cutting a map out of a city leaves some roads joined to nothing else.
  #largestNetwork() {
    const seen = new Set();
    let largest = [];
    for (const start of this.nodes.keys()) {
      if (seen.has(start)) continue;
      seen.add(start);
      const group = [start];
      for (const id of group) {
        for (const next of this.links.get(id)) {
          if (seen.has(next)) continue;
          seen.add(next);
          group.push(next);
        }
      }
      if (group.length > largest.length) largest = group;
    }
    return largest;
  }

  // Strips dead ends one node at a time. What is left can always be driven through.
  #nodesOnLoops(network) {
    const count = new Map(network.map((id) => [id, this.links.get(id).length]));
    const queue = [...count].filter(([, n]) => n <= 1).map(([id]) => id);
    const removed = new Set(queue);
    while (queue.length) {
      for (const next of this.links.get(queue.pop())) {
        if (removed.has(next)) continue;
        count.set(next, count.get(next) - 1);
        if (count.get(next) <= 1) {
          removed.add(next);
          queue.push(next);
        }
      }
    }
    return new Set(network.filter((id) => !removed.has(id)));
  }

  nearest(x, z) {
    let best = null;
    for (const edge of this.edges) {
      const a = this.nodes.get(edge.a);
      const b = this.nodes.get(edge.b);
      const c = closestOnSegment(x, z, a.x, a.z, b.x, b.z);
      if (!best || c.distance < best.distance) best = { ...c, edge };
    }
    return best;
  }

  contains(x, z, margin = 0) {
    const hit = this.nearest(x, z);
    return Boolean(hit) && hit.distance <= hit.edge.width / 2 + margin;
  }

  /** Follows a road from one node through bends to the next junction or dead end. */
  followToJunction(from, to) {
    const start = from;
    let guard = this.nodes.size;
    while (this.links.get(to).length === 2 && to !== start && guard--) {
      const next = this.links.get(to).find((id) => id !== from);
      if (next === undefined) break;
      [from, to] = [to, next];
    }
    return to;
  }

  /** A place on a road near a point, facing along it, that a car can start from. */
  startNear(x, z) {
    let best = null;
    for (const edge of this.edges) {
      if (!edge.forRoute || !this.loops.has(edge.a) || !this.loops.has(edge.b)) continue;
      const a = this.nodes.get(edge.a);
      const b = this.nodes.get(edge.b);
      const middle = { x: (a.x + b.x) / 2, z: (a.z + b.z) / 2, heading: Math.atan2(a.x - b.x, a.z - b.z) };
      const distance = Math.hypot(middle.x - x, middle.z - z);
      if (!best || distance < best.distance) best = { ...middle, distance };
    }
    if (!best) throw new Error('The map needs at least one loop of road');
    return { x: best.x, z: best.z, heading: best.heading };
  }
}
