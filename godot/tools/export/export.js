// Turns the map, as the browser game draws it, into files that Godot can open, and lays it over the hills.
// Run by run.mjs, which saves what this page sends to it.
import * as THREE from 'three';
import { GLTFExporter } from 'three/addons/exporters/GLTFExporter.js';
import { mergeGeometries, mergeVertices } from 'three/addons/utils/BufferGeometryUtils.js';
import { FullScreenQuad } from 'three/addons/postprocessing/Pass.js';
import { Obstacles, insideShape } from '@game/chase/collision.js';
import { RoadNetwork } from '@game/chase/roads.js';
import { bakeSurface } from '@game/look/bake.js';
import { ASPHALT, FACADES, GRASS, GRAVEL, PAVING, SETTS, SLATE } from '@game/look/surfaces.js';
import { createBuildings } from '@game/world/buildings.js';
import { shipsIn } from '@game/world/dressing.js';
import { createLamps } from '@game/world/lamps.js';
import { createLandmarks } from '@game/world/landmarks.js';
import { loadMap } from '@game/world/loadMap.js';
import { treePlaces } from '@game/world/mapView.js';
import { random } from '@game/world/plan.js';
import { createProps } from '@game/world/props.js';
import { createSigns } from '@game/world/signs.js';
import { carParkBays, parkedCars, solidPlaces } from '@game/world/solids.js';
import { shapeFinder } from '@game/world/plan.js';
import { RoadIndex } from './roadIndex.js';
import { createTrees } from '@game/world/trees.js';
import { findLights } from '@game/traffic/lights.js';
import { createModel, paintFor } from '@game/traffic/models.js';
import { createPoliceCar } from '@game/vehicle/model.js';
import { createSuspectCar } from '@game/vehicle/suspectModel.js';
import groundFile from '../../../map/data/bristol-ground.bin?url';
import oldTown from '../../../map/data/harbourside.json';
import { SUSPENSION, buildBridges, findDecks } from './bridges.js';
import { buildClifton } from './clifton.js';
import { frontGardens } from './gardens.js';
import { isLined, layGround, packSheets } from './ground.js';
import { Land } from './land.js';
import { streetParking } from './parking.js';
import { recorded } from './recordScatter.js';
import { findWalks } from './walks.js';

const PART = 2 ** 24; // bytes sent at once
const TILE = 160; // metres: big meshes are cut into squares, so that those out of sight cost nothing
const LAWN_DETAIL = 2.5; // pixels for each metre
const PLAN_DETAIL = 1.5;
const START = [310, 0]; // Prince Street, as in the browser game
const SHOPPING = new Set([
  'Park Street', 'Queens Road', 'Whiteladies Road', 'Triangle West', 'Triangle South', 'Park Row', 'Corn Street', 'Clare Street', 'Baldwin Street', 'High Street', 'Wine Street',
  'Broad Street', 'Colston Street', 'Christmas Steps', "St Augustine's Parade", 'Broad Quay', 'Victoria Street', "Saint Stephen's Street", 'King Street',
  'The Mall', 'Princess Victoria Street', 'Regent Street', 'Boyces Avenue', 'Kings Road', 'Waterloo Street', 'Portland Street', 'Cotham Hill', 'Chandos Road', 'Gloucester Road', 'North View', 'Hotwell Road',
]);
const KINDS = ['hatch', 'suv', 'taxi', 'van', 'bus'];

const renderer = new THREE.WebGLRenderer({ antialias: false });

/** Reads a painted surface back from the graphics card as plain bytes, top row first. */
function readBack(texture, colour) {
  const { width, height } = texture.image;
  const target = new THREE.WebGLRenderTarget(width, height, { depthBuffer: false });
  const quad = new FullScreenQuad(new THREE.ShaderMaterial({
    uniforms: { map: { value: texture } },
    vertexShader: 'varying vec2 vUv; void main() { vUv = uv; gl_Position = vec4(position.xy, 0.0, 1.0); }',
    fragmentShader: `uniform sampler2D map; varying vec2 vUv; void main() {
      vec4 c = textureLod(map, vUv, 0.0);
      ${colour ? 'c.rgb = mix(12.92 * c.rgb, 1.055 * pow(max(c.rgb, 1e-5), vec3(1.0 / 2.4)) - 0.055, step(0.0031308, c.rgb));' : ''}
      gl_FragColor = c; }`,
    blending: THREE.NoBlending,
  }));
  renderer.setRenderTarget(target);
  quad.render(renderer);
  const raw = new Uint8Array(width * height * 4);
  renderer.readRenderTargetPixels(target, 0, 0, width, height, raw);
  renderer.setRenderTarget(null);
  const flipped = new Uint8Array(raw.length);
  for (let y = 0; y < height; y++) flipped.set(raw.subarray(y * width * 4, (y + 1) * width * 4), (height - 1 - y) * width * 4);
  target.dispose();
  return { width, height, bytes: flipped };
}

/** Sends a file to run.mjs. With a size, the bytes are pixels to be made into a PNG. */
async function save(name, body, { width, height, channels } = {}) {
  const size = width ? `&width=${width}&height=${height}&channels=${channels}` : '';
  const whole = new Blob([body]);
  // In parts, because the browser's controller cannot take a very large message.
  for (let from = 0; from === 0 || from < whole.size; from += PART) {
    const last = from + PART >= whole.size;
    const answer = await fetch(`/save?name=${encodeURIComponent(name)}${size}&last=${last ? 1 : 0}`, { method: 'POST', body: whole.slice(from, from + PART) });
    if (!answer.ok) throw new Error(`${name} was not saved`);
  }
}
const toBytes = (canvas) => new Promise((done) => canvas.toBlob(done, 'image/png'));

/** Cuts a mesh into squares of the map, and packs the extra values where glTF has room. */
function* cut(geometry, matrix) {
  const flat = (geometry.index ? geometry.toNonIndexed() : geometry.clone()).applyMatrix4(matrix);
  const { position } = flat.attributes;
  const tiles = new Map();
  for (let i = 0; i < position.count; i += 3) {
    const x = (position.getX(i) + position.getX(i + 1) + position.getX(i + 2)) / 3;
    const z = (position.getZ(i) + position.getZ(i + 1) + position.getZ(i + 2)) / 3;
    const tile = `${Math.floor(x / TILE) + 40}_${Math.floor(z / TILE) + 40}`;
    if (!tiles.has(tile)) tiles.set(tile, []);
    tiles.get(tile).push(i, i + 1, i + 2);
  }
  for (const [tile, keep] of tiles) yield [tile, pack(flat, keep)];
}

function pack(flat, keep) {
  const out = new THREE.BufferGeometry();
  const take = (from, to, change = (v) => v) => {
    const source = flat.attributes[from];
    if (!source) return;
    const values = new Float32Array(keep.length * source.itemSize);
    keep.forEach((i, n) => {
      for (let k = 0; k < source.itemSize; k++) values[n * source.itemSize + k] = change(source.array[i * source.itemSize + k]);
    });
    out.setAttribute(to, new THREE.BufferAttribute(values, source.itemSize));
  };
  take('position', 'position');
  take('normal', 'normal');
  take('uv', 'uv');
  take('metres', 'uv');
  if (!flat.attributes.tint) take('color', 'color');
  else {
    // How far each corner is above the ground floor and below the eaves; and the building's own number with its colour.
    const { position, tint, wall, base } = flat.attributes;
    const [up, colour] = [new Float32Array(keep.length * 2), new Float32Array(keep.length * 4)];
    keep.forEach((i, n) => {
      up.set([position.getY(i) - base.getX(i), wall.getX(i) - position.getY(i)], n * 2);
      for (let k = 0; k < 3; k++) colour[n * 4 + k] = Math.sqrt(tint.array[i * 3 + k] / 4); // Godot keeps vertex colours between 0 and 1
      colour[n * 4 + 3] = (wall.getY(i) % 256) / 255;
    });
    out.setAttribute('uv1', new THREE.BufferAttribute(up, 2));
    out.setAttribute('color', new THREE.BufferAttribute(colour, 4));
  }
  return mergeVertices(out, 1e-4);
}

/** A material glTF can describe. Lamps brighter than white become glowing ones. */
function plain(material, name) {
  if (material.isShaderMaterial) return new THREE.MeshStandardMaterial({ name });
  if (material.isMeshBasicMaterial) {
    const { r, g, b } = material.color;
    const most = Math.max(r, g, b);
    return new THREE.MeshStandardMaterial({ name, color: 0x000000, emissive: new THREE.Color(r / most, g / most, b / most), emissiveIntensity: most, map: null });
  }
  const copy = material.isMeshPhysicalMaterial ? new THREE.MeshPhysicalMaterial() : new THREE.MeshStandardMaterial();
  copy.copy(material);
  copy.onBeforeCompile = () => {};
  copy.name = name;
  return copy;
}

const glb = async (object) => {
  object.updateMatrixWorld(true);
  return new Uint8Array(await new GLTFExporter().parseAsync(object, { binary: true, onlyVisible: false }));
};

/** Collects every mesh in a group into one for each name and square, called name~square. */
function gather(group, nameOf) {
  group.updateMatrixWorld(true);
  const sets = new Map();
  group.traverse((mesh) => {
    if (!mesh.isMesh || mesh.isInstancedMesh) return;
    const name = nameOf(mesh);
    if (!name) return;
    if (!sets.has(name)) sets.set(name, { material: plain(mesh.material, name), tiles: new Map() });
    const { tiles } = sets.get(name);
    for (const [tile, part] of cut(mesh.geometry, mesh.matrixWorld)) {
      if (!tiles.has(tile)) tiles.set(tile, []);
      tiles.get(tile).push(part);
    }
  });
  const out = new THREE.Group();
  for (const [name, { material, tiles }] of sets) {
    for (const [tile, parts] of tiles) {
      const mesh = new THREE.Mesh(parts.length > 1 ? mergeGeometries(parts) : parts[0], material);
      mesh.name = `${name}~${tile}`;
      out.add(mesh);
    }
  }
  return out;
}

const still = { x: 0, z: 0, heading: 0, steer: 0, wheelAngle: 0, braking: false, leftAccel: 0, forwardAccel: 0, vx: 0, vz: 0 };
const glowOf = (object) => {
  const found = new Map();
  object.traverse((o) => o.isMesh && found.set(o.material, o.material.emissiveIntensity));
  return found;
};

function policeCar() {
  const police = createPoliceCar();
  const off = { strobes: [0, 0], heads: [0, 0], left: 0, right: 0, leftGlow: 0, rightGlow: 0 };
  const names = new Map();
  police.update(still, 0, off, 0.001);
  const before = glowOf(police.object);
  // Switch each set of lamps on in turn to find out which material it is.
  for (const [name, on] of Object.entries({
    lamp_left: { left: 1 }, lamp_right: { right: 1 }, strobe_0: { strobes: [1, 0] }, strobe_1: { strobes: [0, 1] }, head_0: { heads: [1, 0] }, head_1: { heads: [0, 1] },
  })) {
    police.update(still, 0, { ...off, ...on }, 0.001);
    for (const [material, value] of glowOf(police.object)) {
      if (value > (before.get(material) ?? 0)) names.set(material, material.emissive.r > 0.8 && material.emissive.g < 0.3 ? name.replace('strobe', 'red') : name);
    }
  }
  police.update({ ...still, braking: true }, 0, off, 0.001);
  for (const [material, value] of glowOf(police.object)) if (value > (before.get(material) ?? 0)) names.set(material, 'brake');
  police.update(still, 0, off, 0.001);
  return { object: police.object, names };
}

function suspectCar() {
  const suspect = createSuspectCar();
  suspect.update({ ...still, vz: -10 }, 0.001);
  const before = glowOf(suspect.object);
  suspect.update(still, 0.001); // stopping dead lights the brake lamps
  const names = new Map([...glowOf(suspect.object)].filter(([material, value]) => value > before.get(material)).map(([material]) => [material, 'brake']));
  suspect.update(still, 1);
  suspect.object.position.set(0, 0, 0);
  return { object: suspect.object, names };
}

/** Saves a car as file.glb, with the pictures of its window openings if it has any. */
const exportCar = async (file, { object, names }) => {
  const root = new THREE.Group();
  root.name = 'Car';
  const shell = object.children[0].children.find((o) => o.isMesh);
  let count = 0;
  const windows = {};
  const copies = new Map();
  const convert = (from, to) => {
    for (const child of from.children) {
      if (child.isPoints || child.isSprite || child.isLight) continue;
      if (child.isMesh && child.material.isShaderMaterial) continue;
      let made = new THREE.Group();
      if (child.isMesh) {
        const { material } = child;
        if (!copies.has(material)) {
          let name = names.get(material);
          const skinned = material.map && child.renderOrder > 0 && child.renderOrder < 60;
          if (skinned) name = `${name ?? 'skin'}@${child.renderOrder}`;
          else if (child === shell) name = 'shell';
          else if (material.isMeshPhysicalMaterial) name = 'panel';
          copies.set(material, plain(material, name ?? `part_${count++}`));
          if (name === 'shell') {
            const shader = { uniforms: {}, vertexShader: '', fragmentShader: '' };
            material.onBeforeCompile(shader);
            for (const [key, { value }] of Object.entries(shader.uniforms)) {
              if (value?.isTexture) windows[key] = value.image;
              else windows[key] = value.toArray();
            }
          }
        }
        made = new THREE.Mesh(child.geometry, copies.get(material));
      }
      made.name = child.name;
      made.position.copy(child.position);
      made.quaternion.copy(child.quaternion);
      made.scale.copy(child.scale);
      to.add(made);
      convert(child, made);
    }
  };
  convert(object, root);
  // Name the parts that move: the body leans, and each hub steers while its tyre rolls.
  const [body, ...hubs] = root.children;
  body.name = 'Body';
  hubs.forEach((hub, i) => {
    hub.name = `Hub${i}`;
    hub.children[0].name = `Tyre${i}`;
  });
  await save(`${file}.glb`, await glb(root));
  if (!windows.sideWindow) return null;
  for (const key of ['side', 'top', 'rear']) await save(`window_${key}.png`, await toBytes(windows[`${key}Window`]));
  return Object.fromEntries(['side', 'top', 'rear'].map((key) => [key, windows[`${key}Box`]]));
};

/** The everyday cars: one body, wheels and lamps for each kind. */
function trafficCars() {
  const group = new THREE.Group();
  for (const kind of KINDS) {
    const { body, wheels, head, tail, sign } = createModel(kind);
    for (const [name, geometry, material] of [['body', body.geometry, body.material], ['wheels', wheels.geometry, wheels.material], ['head', head], ['tail', tail], ['sign', sign]]) {
      if (!geometry) continue;
      const mesh = new THREE.Mesh(geometry, plain(material ?? new THREE.MeshStandardMaterial(), name));
      mesh.name = `${kind}_${name}`;
      group.add(mesh);
    }
  }
  return group;
}

/** Lines [ax, az, bx, bz] that keep cars out of the water and off the cliffs. */
function railsFor({ water }, land, roads) {
  // Where a road crosses low over the water, its own parapets take over.
  const low = (x, z) => land.decksAt(x, z).some(({ deck, y, off }) => !deck.footbridge && off < 1 && y - land.at(x, z) <= 3);
  // Where a bridge sets off from the top of a cliff, cars must be able to drive on to it.
  const setsOff = (x, z) => land.decksAt(x, z).some(({ deck, off }) => !deck.footbridge && off < 1 && [0, -1].some((end) => Math.hypot(deck.points.at(end)[0] - x, deck.points.at(end)[1] - z) < 28));
  const open = (x, z) => roads.near(x, z, 1).some(({ road }) => !road.heights) || low(x, z);
  const rails = [];
  /** Keeps the stretches of a line that are not open. */
  const along = ([ax, az], [bx, bz]) => {
    const steps = Math.max(1, Math.ceil(Math.hypot(bx - ax, bz - az)));
    const at = (i) => [ax + ((bx - ax) * i) / steps, az + ((bz - az) * i) / steps];
    let from = null;
    for (let i = 0; i <= steps; i++) {
      const good = i < steps && !open(...at(i + 0.5));
      if (good && from === null) from = i;
      if (!good && from !== null) {
        rails.push([...at(from), ...at(i)]);
        from = null;
      }
    }
  };
  for (const { outer, holes = [] } of water) {
    for (const ring of [outer, ...holes]) ring.forEach((p, i) => along(p, ring[(i + 1) % ring.length]));
  }
  // Squares of ground too steep to drive on, in patches big enough to matter.
  const { across, down, step } = land;
  const steep = new Uint8Array(across * down);
  for (let j = 0; j < down - 1; j++) {
    for (let i = 0; i < across - 1; i++) {
      const [x, z] = [land.x + (i + 0.5) * step, land.z + (j + 0.5) * step];
      if (land.slope(x, z) > 0.55 && !low(x, z) && !setsOff(x, z) && !roads.near(x, z, step * 0.8).some(({ road }) => !road.heights)) steep[j * across + i] = 1;
    }
  }
  const seen = new Uint8Array(across * down);
  for (let n = 0; n < steep.length; n++) {
    if (!steep[n] || seen[n]) continue;
    const patch = [n];
    seen[n] = 1;
    for (const m of patch) for (const o of [m - 1, m + 1, m - across, m + across]) if (steep[o] && !seen[o]) {
      seen[o] = 1;
      patch.push(o);
    }
    if (patch.length < 6) for (const m of patch) steep[m] = 0;
  }
  // One rail for each run of edges between steep ground and the rest.
  for (const [outer, inner, side, next] of [[down, across, across, 1], [across, down, 1, across]]) {
    for (let a = 1; a < outer; a++) {
      let from = null;
      for (let b = 0; b < inner; b++) {
        const n = a * side + b * next;
        const edge = steep[n] !== steep[n - side];
        if (edge && from === null) from = b;
        if ((!edge || b === inner - 1) && from !== null) {
          const line = side === across ? [from, a, b, a] : [a, from, a, b];
          rails.push(line.map((v, k) => (k % 2 ? land.z : land.x) + v * step));
          from = null;
        }
      }
    }
  }
  return rails.map((rail) => rail.map((v) => Math.round(v * 100) / 100));
}

/** Trees nobody has mapped: close together in the woods, and here and there in back gardens. */
function wildTrees({ detail, bounds }, isClear) {
  const out = [];
  const scatter = (shapes, spacing, share, from, to, margin, seed) => {
    const inside = shapeFinder(shapes);
    let n = seed;
    for (let x = bounds.minX + 6; x < bounds.maxX - 6; x += spacing) {
      for (let z = bounds.minZ + 6; z < bounds.maxZ - 6; z += spacing) {
        n++;
        if (random(n) > share) continue;
        const [px, pz] = [x + (random(n + 0.3) - 0.5) * spacing, z + (random(n + 0.6) - 0.5) * spacing];
        if (inside(px, pz) && isClear(px, pz, margin)) out.push({ x: px, z: pz, size: from + (to - from) * random(n + 0.9) });
      }
    }
  };
  scatter(detail.woods, 9, 0.9, 0.5, 0.95, 2.6, 1000);
  scatter(detail.gardens, 19, 0.5, 0.26, 0.5, 3.2, 500000);
  return out;
}

/** Leaves for the far distance: a third as many, and larger. */
function thinned(geometry) {
  const { position } = geometry.attributes;
  const keep = [];
  for (let i = 0; i < position.count; i += 18) for (let k = 0; k < 6; k++) keep.push(i + k);
  const out = new THREE.BufferGeometry();
  for (const [name, { array, itemSize }] of Object.entries(geometry.attributes)) {
    out.setAttribute(name, new THREE.BufferAttribute(new Float32Array(keep.flatMap((i) => [...array.subarray(i * itemSize, (i + 1) * itemSize)])), itemSize));
  }
  const p = out.attributes.position;
  for (let i = 0; i < p.count; i += 6) {
    const middle = [0, 1, 2].map((k) => (p.array[i * 3 + k] + p.array[(i + 2) * 3 + k]) / 2);
    for (let c = i; c < i + 6; c++) for (let k = 0; k < 3; k++) p.array[c * 3 + k] = middle[k] + (p.array[c * 3 + k] - middle[k]) * 1.7;
  }
  return out;
}

/**
 * Draws the whole map as flat pictures, a strip at a time because it is too large for one. `paint` draws it in
 * metres; `visit(pixels, y, width, height)` gets each strip as it is done. Returns the size.
 */
function planOf({ minX, minZ, maxX, maxZ }, detail, paint, visit) {
  const [width, height] = [Math.ceil((maxX - minX) * detail), Math.ceil((maxZ - minZ) * detail)];
  const canvas = document.createElement('canvas');
  canvas.width = width;
  canvas.height = 1024;
  const ctx = canvas.getContext('2d', { willReadFrequently: true });
  const line = (points) => points.forEach(([x, z], i) => (i ? ctx.lineTo(x, z) : ctx.moveTo(x, z)));
  for (let y = 0; y < height; y += canvas.height) {
    ctx.setTransform(1, 0, 0, 1, 0, 0);
    ctx.globalCompositeOperation = 'source-over';
    ctx.fillStyle = '#000';
    ctx.fillRect(0, 0, width, canvas.height);
    ctx.setTransform(detail, 0, 0, detail, -minX * detail, -minZ * detail - y);
    const [top, bottom] = [minZ + y / detail, minZ + (y + canvas.height) / detail];
    const seen = (points, more) => points.some((p) => p[1] > top - more) && points.some((p) => p[1] < bottom + more);
    const fill = (shapes, colour) => {
      ctx.fillStyle = colour;
      for (const { outer, holes = [] } of shapes) {
        if (!seen(outer, 1)) continue;
        ctx.beginPath();
        for (const ring of [outer, ...holes]) {
          line(ring);
          ctx.closePath();
        }
        ctx.fill('evenodd');
      }
    };
    const stroke = (lines, colour, extra = 0) => {
      ctx.strokeStyle = colour;
      ctx.lineCap = ctx.lineJoin = 'round';
      for (const { points, width: wide } of lines) {
        if (wide + extra <= 0 || !seen(points, wide + extra)) continue;
        ctx.beginPath();
        line(points);
        ctx.lineWidth = wide + extra;
        ctx.stroke();
      }
    };
    paint({ ctx, fill, stroke });
    const rows = Math.min(canvas.height, height - y);
    visit(ctx.getImageData(0, 0, width, rows).data, y, width, rows, canvas);
  }
  return { width, height };
}

const since = performance.now();
const note = (what) => console.info(`${((performance.now() - since) / 1000).toFixed(1)} s: ${what}`);

window.run = async () => {
  const surfaces = { asphalt: ASPHALT, paving: PAVING, setts: SETTS, grass: GRASS, gravel: GRAVEL, slate: SLATE };
  FACADES.forEach(({ upper, ground }, i) => Object.assign(surfaces, { [`facade_${i}_upper`]: upper, [`facade_${i}_ground`]: ground }));
  const sizes = {};
  for (const [name, surface] of Object.entries(surfaces)) {
    const walls = name.startsWith('facade');
    const baked = bakeSurface(renderer, surface, walls);
    for (const [part, colour] of [['colour', true], ['detail', false], ...(walls ? [['mask', false]] : [])]) {
      const { width, height, bytes } = readBack(baked[part], colour);
      await save(`surfaces/${name}_${part}.png`, bytes, { width, height, channels: 4 });
    }
    sizes[name] = surface.metres;
  }

  note('surfaces');
  const map = await loadMap('bristol');
  map.attribution = { ...map.attribution, text: `${map.attribution.text}, Environment Agency` };
  const heights = await (await fetch(groundFile)).arrayBuffer();
  await save('ground.bin', heights);
  const land = new Land(map, new Int16Array(heights));
  map.decks = findDecks(map, land);
  // The towers of the Suspension Bridge stand over the road; clifton.js makes them.
  map.buildings = map.buildings.filter(({ name }) => !/^(Clifton|Leigh Woods) Tower$/.test(name ?? ''));
  for (const building of shipsIn(map)) building.ship = true;
  const roads = new RoadIndex(map.roads);
  const walls = new Obstacles(map.buildings), wet = new Obstacles(map.water);
  const isClear = (x, z, margin = 0.3) => !walls.pushCircle(x, z, margin) && !wet.pushCircle(x, z, 0.3) && !roads.near(x, z, margin + 0.1).length;
  const pool = shapeFinder(map.water);
  map.heightAt = (x, z) => land.at(x, z);
  map.levelAt = (x, z) => (pool(x, z) ? map.water.find((w) => insideShape(x, z, w)).level : 6.4);
  /** How high a thing stands: on a bridge if that is the road it belongs to, on the water, or on the ground. */
  const standAt = (x, z) => {
    const [road] = roads.near(x, z, 2.2);
    const deck = road?.road.heights && land.decksAt(x, z).sort((a, b) => a.off - b.off)[0];
    if (deck) return deck.y;
    return pool(x, z) ? map.levelAt(x, z) : land.at(x, z);
  };
  // The ground floor is level with the ground on the higher side, and the walls go down to the lowest.
  for (const building of map.buildings) {
    if (building.ship) {
      building.base = map.levelAt(...building.outer[0]);
      continue;
    }
    const around = building.outer.flatMap(([ax, az], i) => {
      const [bx, bz] = building.outer[(i + 1) % building.outer.length];
      const n = Math.ceil(Math.hypot(bx - ax, bz - az) / 4);
      return Array.from({ length: n }, (_, k) => land.at(ax + ((bx - ax) * k) / n, az + ((bz - az) * k) / n));
    }).sort((a, b) => a - b);
    building.base = around[Math.floor(around.length * 0.7)];
    building.footing = Math.max(0.1, building.base - around[0] + 0.3);
  }
  const bays = carParkBays(map, isClear);

  const lampSet = createLamps(map, isClear);
  const trees = [...treePlaces(map, isClear), ...wildTrees(map, isClear)];
  const { benches, bins, bollards, postBoxes, busStops, bikeStands } = map.detail;
  const parking = streetParking(map, {
    land, roads, lined: isLined(oldTown.bounds), isFree: (x, z, margin) => !walls.pushCircle(x, z, margin) && !wet.pushCircle(x, z, margin),
    things: [
      ...lampSet.lamps.map(({ x, z }) => [x, z, 0.3]), ...trees.map(({ x, z }) => [x, z, 0.6]), ...[...benches, ...bins, ...bollards, ...postBoxes].map(([x, z]) => [x, z, 0.8]),
      ...bikeStands.map(([x, z]) => [x, z, 1.6]), ...busStops.map(([x, z]) => [x, z, 7]), ...findLights(map).map(({ x, z }) => [x, z, 7]),
    ],
  });
  note(`${parking.cars.length} cars in ${parking.bays.length} bays`);

  const green = shapeFinder([...map.detail.grass, ...map.detail.woods, ...map.detail.carParks, ...map.detail.pathAreas]);
  const fronts = frontGardens(map, {
    roads, land, lined: isLined(oldTown.bounds), bays: parking.bays,
    hasHouse: (x, z) => walls.pushCircle(x, z, 7),
    isOpen: (x, z) => !walls.pushCircle(x, z, 0.7) && !wet.pushCircle(x, z, 1) && !green(x, z) && land.slope(x, z) < 0.4
      && !trees.some((t) => Math.abs(t.x - x) < 0.8 && Math.abs(t.z - z) < 0.8),
  });
  map.detail.walls.push(...fronts.lines.map(([ax, az, bx, bz]) => [[ax, az], [bx, bz]])); // people walk round them
  note(`${fronts.lines.length} garden walls`);

  const sheets = layGround(map, land, bays, oldTown.bounds, parking.bays, fronts.pavements);
  const ground = packSheets(sheets);
  await save('ground_meshes.bin', ground.bytes);
  note(`ground: ${ground.meshes.length} meshes, ${sheets.map((s) => `${s.name.slice(7)} ${Math.round([...s.tiles.values()].reduce((n, t) => n + t.index.length / 3000, 0))}k`).join(', ')}`);

  // Along the shopping streets there are shops at the foot of every kind of building.
  for (const building of map.buildings) {
    building.shop = !['house', 'garage', 'garages', 'church', 'school'].includes(building.kind) && building.outer.some(([ax, az], i) => {
      const [bx, bz] = building.outer[(i + 1) % building.outer.length];
      return roads.near((ax + bx) / 2, (az + bz) / 2, 7).some(({ road }) => SHOPPING.has(road.name));
    });
  }

  // Which texture each wall uses is found by painting a building set and reading its order.
  const facadeNames = [];
  const buildings = createBuildings(renderer, map.buildings, (x, z, nx, nz) => (
    roads.near(x + nx * 8, z + nz * 8, 12).length > 0 && !walls.pushCircle(x + nx * 0.5, z + nz * 0.5, 0.1)));
  const textures = new Map();
  const buildingParts = gather(buildings, (mesh) => {
    const key = mesh.material.customProgramCacheKey();
    if (!textures.has(mesh.material)) textures.set(mesh.material, key === 'facade-ground' ? `facade_${facadeNames.at(-1)}_ground` : key === 'roof' ? 'slate' : key === 'trim' ? 'trim' : `facade_${key.split('-')[1]}_upper`);
    if (/^facade-\d/.test(key)) facadeNames.push(key.split('-')[1]);
    return textures.get(mesh.material);
  });
  await save('buildings.glb', await glb(buildingParts));

  note('buildings');
  const lampModel = new THREE.Group();
  lampSet.group.children.filter((m) => m.isInstancedMesh && !m.material.isShaderMaterial).forEach((m, i) => {
    const mesh = new THREE.Mesh(m.geometry, plain(m.material, ['lamp_post', 'lamp_head'][i]));
    mesh.name = ['lamp_post', 'lamp_head'][i];
    lampModel.add(mesh);
  });
  const lamps = lampSet.lamps.map(({ x, z, armX, armZ }) => ({ x, y: standAt(x, z), z, armX, armZ, deck: 0 })).concat(deckLamps(map.decks));

  // Things standing about: record each set of copies.
  recorded.length = 0;
  createTrees(trees);
  const treeCount = recorded.length;
  for (const { levels } of recorded) {
    const [, far] = levels;
    levels.push({ until: 1100, parts: [{ ...far.parts[1], geometry: thinned(far.parts[1].geometry) }] });
    far.until = 210;
  }
  note('trees');
  createProps(map, isClear);
  note('props');
  const bridges = buildBridges(map, land, map.decks);
  const sights = createLandmarks(map).group;
  sights.add(fronts.group, bridges.group, buildClifton(map, land, map.decks));
  const landmarks = gather(sights, (mesh) => {
    const { masonry, hedge, flood = 0 } = mesh.material.userData;
    if (hedge) return 'hedge';
    if (masonry) {
      // Rough stone is drawn by a shader of its own, which takes the colour from the corners.
      const { r, g, b } = mesh.material.color;
      const own = mesh.geometry.attributes.color;
      const n = mesh.geometry.attributes.position.count;
      const colours = new Float32Array(n * 4);
      for (let i = 0; i < n; i++) colours.set([...(own ? [own.getX(i), own.getY(i), own.getZ(i)] : [r, g, b]).map(Math.sqrt), flood], i * 4);
      mesh.geometry.setAttribute('color', new THREE.BufferAttribute(colours, 4));
      mesh.geometry.deleteAttribute('uv'); // some have none, and the shader does not use it
      return 'masonry';
    }
    return `landmark_${mesh.material.uuid.slice(0, 8)}`;
  });
  note('landmarks');
  await save('landmarks.glb', await glb(landmarks));
  await save('signs.glb', await glb(gather(createSigns(renderer, map), () => 'signs')));
  note('signs');
  await save('lamp.glb', await glb(lampModel));
  await save('traffic.glb', await glb(trafficCars()));
  const windowBoxes = await exportCar('police', policeCar());
  await exportCar('suspect', suspectCar());

  const models = new THREE.Group();
  const places = [];
  // The traffic lights' own lamps are the six sets seen from 420 m: red, amber and green for two groups of streets.
  const first = recorded.findIndex((r) => r.levels[0].until === 420);
  recorded.forEach(({ levels, places: mine }, i) => {
    if (!mine.length) return;
    const signal = levels[0].until === 420 ? { streets: Math.floor((i - first) / 3), light: ['red', 'amber', 'green'][(i - first) % 3] } : null;
    levels.forEach(({ parts }, l) => {
      const holder = new THREE.Group();
      holder.name = `set${i}_${l}`;
      parts.forEach(({ geometry, material }, p) => {
        const name = i < treeCount ? (material.map ? 'leaves' : 'bark') : `prop_${i}_${p}`;
        const mesh = new THREE.Mesh(geometry, plain(material, name));
        mesh.name = `set${i}_${l}_${p}`;
        holder.add(mesh);
      });
      models.add(holder);
    });
    places.push({
      set: i, tree: i < treeCount, signal, levels: levels.map((l) => l.until),
      at: mine.map(({ x, y = 0, z, turn = 0, size = 1, colour }) => ({ x, y: y + standAt(x, z), z, turn, size, colour })),
    });
  });
  await save('models.glb', await glb(models));

  note('models');
  const { grass, gardens, pathAreas, planting, paths } = map.detail;
  const streets = map.roads.filter((r) => r.cars !== 'none' && r.class !== 'service');
  // Where grass blades grow, one bit for each place.
  const lawnSize = [Math.ceil((map.bounds.maxX - map.bounds.minX) * LAWN_DETAIL), Math.ceil((map.bounds.maxZ - map.bounds.minZ) * LAWN_DETAIL)];
  const lawn = new Uint8Array(Math.ceil((lawnSize[0] * lawnSize[1]) / 8));
  planOf(map.bounds, LAWN_DETAIL, ({ fill, stroke }) => {
    fill(gardens, '#fff');
    stroke(streets, '#000', 4.8);
    fill(grass, '#fff');
    fill([...pathAreas, ...planting, ...map.detail.carParks, ...map.buildings, ...map.water], '#000');
    stroke(paths, '#000');
    stroke(map.roads.filter((r) => !r.heights), '#000', 0.8);
  }, (pixels, y, width, rows) => {
    for (let i = 0; i < width * rows; i++) if (pixels[i * 4] > 152) lawn[(y * width + i) >> 3] |= 1 << ((y * width + i) & 7);
  });
  await save('lawn.bin', lawn);
  // The small map on the screen.
  const small = document.createElement('canvas');
  [small.width, small.height] = [Math.ceil((map.bounds.maxX - map.bounds.minX) * PLAN_DETAIL), Math.ceil((map.bounds.maxZ - map.bounds.minZ) * PLAN_DETAIL)];
  planOf(map.bounds, PLAN_DETAIL, ({ ctx, fill, stroke }) => {
    ctx.fillStyle = '#2c3530';
    ctx.fillRect(-9000, -9000, 18000, 18000);
    fill([...grass, ...gardens], '#34463a');
    fill(map.detail.woods, '#2b4031');
    fill(map.water, '#3f7f9f');
    fill(map.buildings, '#59645d');
    stroke(map.roads.filter((r) => r.cars === 'none'), '#8d8f86');
    stroke(map.roads.filter((r) => r.cars !== 'none'), '#d9d6c8');
  }, (_pixels, y, _width, _rows, canvas) => small.getContext('2d').drawImage(canvas, 0, y));
  await save('minimap.png', await toBytes(small));

  note('plans');
  const parked = [...parkedCars(bays), ...parking.cars];
  const clearOfRoads = ({ x, z }) => !roads.near(x, z, 0.5).length;
  const solids = [...solidPlaces({ detail: { trees: [], guessedTrees: [] } }), ...trees.map(({ x, z, size }) => ({ x, z, radius: 0.2 + 0.2 * size }))];
  const walks = findWalks(map, { land, roads, lamps, solids: solids.concat(solidPlaces(map)), parked, planOf });
  note('walks');
  // Junctions that are on a bridge have a height; the rest are on the ground.
  const nodeHeights = map.nodes.map(() => null);
  for (const { heights: ys, from, to } of map.roads) if (ys) [nodeHeights[from], nodeHeights[to]] = [ys[0], ys.at(-1)];
  const round = (v) => Math.round(v * 100) / 100;
  // What only tools/build_street.gd needs.
  await save('build.json', JSON.stringify({
    sizes, meshes: ground.meshes, places,
    // Plain walls that hide what is behind them: [bottom, top, x, z, x, z, ...].
    houses: map.buildings.filter(({ ship, height, outer }) => !ship && height > 4 && outer.length < 40).map(({ outer, base, footing, height, guessed }) => (
      [base - footing, base + height - (guessed?.includes('height') ? 1.9 : 0.6), ...outer.flat()].map(round))),
    lamps: lamps.map(({ x, y, z, armX, armZ }) => [x, y, z, Math.atan2(-armZ, armX)].map(round)),
    parked: parked.map(({ x, z, turn, kind, id }) => {
      const [nx, ny, nz] = land.normal(x, z);
      return { x, y: land.at(x, z), z, nx, ny, nz, turn, kind, colour: paintFor(kind, id) };
    }),
  }));
  // What the game reads.
  await save('street.json', JSON.stringify({
    attribution: map.attribution,
    bounds: map.bounds,
    start: new RoadNetwork(map).startNear(...START),
    ground: { step: land.step, across: land.across, down: land.down, metres: map.ground.metres },
    decks: map.decks.map(({ points, heights: ys, width }) => ({ points: points.map((p) => p.map(round)), heights: ys.map(round), width })),
    lawn: { width: lawnSize[0], height: lawnSize[1], detail: LAWN_DETAIL },
    windowBoxes,
    lamps: lamps.map(({ x, y, z, armX, armZ, deck }) => [...[x, y, z, armX, armZ].map(round), deck]),
    paints: Object.fromEntries(KINDS.map((kind) => [kind, Array.from({ length: 24 }, (_, id) => paintFor(kind, id))])),
    nodes: map.nodes.map(({ x, z }, id) => (nodeHeights[id] === null ? [x, z] : [x, z, nodeHeights[id]])),
    roads: map.roads.map(({ name, class: kind, from, to, points, heights: ys, width, cars, oneway, speedMph }) => ({ name, class: kind, from, to, points, heights: ys, width, cars, oneway: Boolean(oneway), speedMph: speedMph ?? 20 })),
    signals: findLights(map).map(({ x, z }) => [x, z]),
    water: map.water.map(({ outer, holes, level }) => ({ outer, holes, level })),
    walls: map.buildings.map(({ outer, holes }) => ({ outer, holes })),
    rails: railsFor(map, land, roads).map((r) => [...r, 0]).concat(bridges.rails.map((r) => r.map(round))),
    solids: solids.filter(clearOfRoads).map(({ x, z, radius }) => [x, z, radius].map(round)),
    walks,
    gardenWalls: fronts.lines,
    parkedSolid: parked.filter(clearOfRoads).map(({ x, z, turn }) => [x, z, turn].map(round)),
  }));
  note('done');
};

/** Lamps along the bridges, by turns on each side. */
function deckLamps(decks) {
  const out = [];
  for (const { points, heights, width, footbridge, name } of decks) {
    if (footbridge || name === SUSPENSION) continue;
    let next = 14, side = 1;
    for (let i = 1; i < points.length; i++) {
      const [ax, az] = points[i - 1], [bx, bz] = points[i];
      const long = Math.hypot(bx - ax, bz - az);
      for (; next < long; next += 27, side = -side) {
        const t = next / long, off = width / 2 + 1.2;
        const [ux, uz] = [(bx - ax) / long, (bz - az) / long];
        out.push({ x: ax + ux * next - uz * side * off, y: heights[i - 1] + (heights[i] - heights[i - 1]) * t, z: az + uz * next + ux * side * off, armX: uz * side, armZ: -ux * side, deck: 1 });
      }
      next -= long;
    }
  }
  return out;
}
