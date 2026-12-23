// Turns Harbourside, as the browser game draws it, into files that Godot can open.
// Run by run.mjs, which saves what this page returns.
import * as THREE from 'three';
import { GLTFExporter } from 'three/addons/exporters/GLTFExporter.js';
import { mergeGeometries, mergeVertices } from 'three/addons/utils/BufferGeometryUtils.js';
import { FullScreenQuad } from 'three/addons/postprocessing/Pass.js';
import { Chase } from '@game/chase/chase.js';
import { closestOnSegment } from '@game/chase/collision.js';
import { bakeSurface } from '@game/look/bake.js';
import { ASPHALT, FACADES, GRASS, GRAVEL, PAVING, SETTS, SLATE } from '@game/look/surfaces.js';
import { createBuildings } from '@game/world/buildings.js';
import { shipsIn } from '@game/world/dressing.js';
import { createGround } from '@game/world/ground.js';
import { createLamps } from '@game/world/lamps.js';
import { createLandmarks } from '@game/world/landmarks.js';
import { loadMap } from '@game/world/loadMap.js';
import { treePlaces } from '@game/world/mapView.js';
import { createProps } from '@game/world/props.js';
import { createSigns } from '@game/world/signs.js';
import { carParkBays, parkedCars, solidPlaces } from '@game/world/solids.js';
import { shapeFinder } from '@game/world/plan.js';
import { createTrees } from '@game/world/trees.js';
import { findLights } from '@game/traffic/lights.js';
import { createModel, paintFor } from '@game/traffic/models.js';
import { createPoliceCar } from '@game/vehicle/model.js';
import { createSuspectCar } from '@game/vehicle/suspectModel.js';
import { recorded } from './recordScatter.js';
import { findWalks } from './walks.js';

const TILE = 160; // metres: big meshes are cut into squares, so that those out of sight cost nothing
const LAWN_DETAIL = 2.5; // pixels for each metre
const PLAN_DETAIL = 2;
const START = [310, 0]; // Prince Street, as in the browser game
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
  return { width, height, bytes: base64(flipped) };
}

function base64(bytes) {
  let text = '';
  for (let i = 0; i < bytes.length; i += 32768) text += String.fromCharCode(...bytes.subarray(i, i + 32768));
  return btoa(text);
}

/** Cuts a mesh into squares of the map, and packs the extra values where glTF has room. */
function* cut(geometry, matrix) {
  const flat = (geometry.index ? geometry.toNonIndexed() : geometry.clone()).applyMatrix4(matrix);
  const { position } = flat.attributes;
  const tiles = new Map();
  for (let i = 0; i < position.count; i += 3) {
    const x = (position.getX(i) + position.getX(i + 1) + position.getX(i + 2)) / 3;
    const z = (position.getZ(i) + position.getZ(i + 1) + position.getZ(i + 2)) / 3;
    const tile = `${Math.floor(x / TILE) + 9}_${Math.floor(z / TILE) + 9}`;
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
  take('wall', 'uv1');
  if (!flat.attributes.tint) take('color', 'color');
  take('tint', 'color', (v) => Math.sqrt(v / 4)); // Godot keeps vertex colours between 0 and 1
  if (flat.attributes.fade) {
    const { array } = flat.attributes.fade;
    out.setAttribute('uv', new THREE.BufferAttribute(new Float32Array(keep.flatMap((i) => [array[i], 0])), 2));
    out.setAttribute('normal', new THREE.BufferAttribute(new Float32Array(keep.flatMap(() => [0, 1, 0])), 3));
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
  return base64(new Uint8Array(await new GLTFExporter().parseAsync(object, { binary: true, onlyVisible: false })));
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
const exportCar = async (files, file, { object, names }) => {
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
              if (value?.isTexture) windows[key] = value.image.toDataURL('image/png').split(',')[1];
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
  files[`${file}.glb`] = await glb(root);
  if (!windows.sideWindow) return null;
  for (const key of ['side', 'top', 'rear']) files[`window_${key}.png`] = windows[`${key}Window`];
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

/** Lines [ax, az, bx, bz] that keep cars out of the water, along the quays and the sides of bridges. */
function railsFor({ water, roads }) {
  const onRoad = (x, z, margin) => roads.some(({ points, width }) => points.some(([bx, bz], i) => {
    if (!i) return false;
    const [ax, az] = points[i - 1];
    const reach = width / 2 + margin;
    if (Math.min(ax, bx) - x > reach || x - Math.max(ax, bx) > reach || Math.min(az, bz) - z > reach || z - Math.max(az, bz) > reach) return false;
    return closestOnSegment(x, z, ax, az, bx, bz).distance <= reach;
  }));
  const inWater = shapeFinder(water);
  const rails = [];
  /** Keeps the stretches of a line where wanted(x, z) is true. */
  const along = ([ax, az], [bx, bz], wanted) => {
    const steps = Math.max(1, Math.ceil(Math.hypot(bx - ax, bz - az)));
    const at = (i) => [ax + ((bx - ax) * i) / steps, az + ((bz - az) * i) / steps];
    let from = null;
    for (let i = 0; i <= steps; i++) {
      const good = i < steps && wanted(...at(i + 0.5));
      if (good && from === null) from = i;
      if (!good && from !== null) {
        rails.push([...at(from), ...at(i)].map((v) => Math.round(v * 100) / 100));
        from = null;
      }
    }
  };
  for (const { outer, holes = [] } of water) {
    for (const ring of [outer, ...holes]) ring.forEach((p, i) => along(p, ring[(i + 1) % ring.length], (x, z) => !onRoad(x, z, 1)));
  }
  for (const { points, width } of roads) {
    points.slice(1).forEach(([bx, bz], i) => {
      const [ax, az] = points[i];
      const long = Math.hypot(bx - ax, bz - az) || 1;
      for (const side of [-1, 1]) {
        const [ox, oz] = [((bz - az) / long) * side * (width / 2 + 1), (-(bx - ax) / long) * side * (width / 2 + 1)];
        along([ax + ox, az + oz], [bx + ox, bz + oz], (x, z) => inWater(x, z) && !onRoad(x, z, 0.9));
      }
    });
  }
  return rails;
}

/** The whole map as a flat picture. `paint(ctx, line, fill)` draws it in metres. */
function planOf({ minX, minZ, maxX, maxZ }, detail, paint) {
  const canvas = document.createElement('canvas');
  canvas.width = Math.ceil((maxX - minX) * detail);
  canvas.height = Math.ceil((maxZ - minZ) * detail);
  const ctx = canvas.getContext('2d');
  ctx.scale(detail, detail);
  ctx.translate(-minX, -minZ);
  const line = (points) => points.forEach(([x, z], i) => (i ? ctx.lineTo(x, z) : ctx.moveTo(x, z)));
  const fill = (shapes, colour) => {
    ctx.fillStyle = colour;
    for (const { outer, holes = [] } of shapes) {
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
    for (const { points, width } of lines) {
      ctx.beginPath();
      line(points);
      ctx.lineWidth = width + extra;
      ctx.stroke();
    }
  };
  ctx.fillStyle = '#000';
  ctx.fillRect(minX, minZ, maxX - minX, maxZ - minZ);
  paint({ ctx, fill, stroke });
  return canvas;
}

const since = performance.now();
const note = (what) => console.info(`${((performance.now() - since) / 1000).toFixed(1)} s: ${what}`);

window.run = async () => {
  const files = {};
  const raw = {};
  const surfaces = { asphalt: ASPHALT, paving: PAVING, setts: SETTS, grass: GRASS, gravel: GRAVEL, slate: SLATE };
  FACADES.forEach(({ upper, ground }, i) => Object.assign(surfaces, { [`facade_${i}_upper`]: upper, [`facade_${i}_ground`]: ground }));
  const sizes = {};
  for (const [name, surface] of Object.entries(surfaces)) {
    const baked = bakeSurface(renderer, surface);
    raw[`${name}_colour`] = readBack(baked.colour, true);
    raw[`${name}_detail`] = readBack(baked.detail, false);
    sizes[name] = surface.metres;
  }

  note('surfaces');
  const map = await loadMap('harbourside');
  for (const building of shipsIn(map)) building.ship = true;
  const chase = new Chase(map);
  const isClear = (x, z) => !chase.buildings.pushCircle(x, z, 0.3) && !chase.water.pushCircle(x, z, 0.3) && !chase.roads.contains(x, z, 0.4);
  const bays = carParkBays(map, isClear);

  let layer = 0;
  const layers = [];
  const ground = createGround(renderer, map, bays);
  const heights = new Map();
  const groundParts = gather(ground, (mesh) => {
    const y = mesh.position.y.toFixed(4);
    if (!heights.has(y)) {
      const key = mesh.material.isShaderMaterial ? 'contact' : mesh.material.customProgramCacheKey().replace(/[^a-z]/g, '') || 'paint';
      heights.set(y, `ground_${String(layer++).padStart(2, '0')}_${key}${key === 'paint' && mesh.material.customProgramCacheKey().includes('0.31') ? 'yellow' : ''}`);
      layers.push(heights.get(y));
    }
    return heights.get(y);
  });

  note('ground');
  // Which texture each wall uses is found by painting a building set and reading its order.
  const facadeNames = [];
  const buildings = createBuildings(renderer, map.buildings);
  const textures = new Map();
  const buildingParts = gather(buildings, (mesh) => {
    const key = mesh.material.customProgramCacheKey();
    if (!textures.has(mesh.material)) textures.set(mesh.material, key === 'facade-ground' ? `facade_${facadeNames.at(-1)}_ground` : key === 'roof' ? 'slate' : `facade_${key.split('-')[1]}_upper`);
    if (/^facade-\d/.test(key)) facadeNames.push(key.split('-')[1]);
    return textures.get(mesh.material);
  });

  note('buildings');
  const lampSet = createLamps(map, isClear);
  const lampModel = new THREE.Group();
  lampSet.group.children.filter((m) => m.isInstancedMesh && !m.material.isShaderMaterial).forEach((m, i) => {
    const mesh = new THREE.Mesh(m.geometry, plain(m.material, ['lamp_post', 'lamp_head'][i]));
    mesh.name = ['lamp_post', 'lamp_head'][i];
    lampModel.add(mesh);
  });

  // Things standing about: record each set of copies.
  recorded.length = 0;
  createTrees(treePlaces(map, isClear));
  const treeCount = recorded.length;
  createProps(map, isClear);
  const landmarks = gather(createLandmarks(map).group, (mesh) => `landmark_${mesh.material.uuid.slice(0, 8)}`);
  const signs = gather(createSigns(renderer, map), () => 'signs');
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
      at: mine.map(({ x, y = 0, z, turn = 0, size = 1, colour }) => ({ x, y, z, turn, size, colour })),
    });
  });

  note('models');
  const { grass, pathAreas, planting, paths } = map.detail;
  // Where grass blades grow: white on black.
  const lawnPlan = planOf(map.bounds, LAWN_DETAIL, ({ fill, stroke }) => {
    fill(grass, '#fff');
    fill([...pathAreas, ...planting, ...map.buildings, ...map.water], '#000');
    stroke(paths, '#000');
    stroke(map.roads, '#000', 0.8);
  });
  const lawn = new Uint8Array(lawnPlan.width * lawnPlan.height);
  const pixels = lawnPlan.getContext('2d').getImageData(0, 0, lawnPlan.width, lawnPlan.height).data;
  for (let i = 0; i < lawn.length; i++) lawn[i] = pixels[i * 4];
  // The small map on the screen.
  const minimap = planOf(map.bounds, PLAN_DETAIL, ({ ctx, fill, stroke }) => {
    ctx.fillStyle = '#2c3530';
    ctx.fillRect(-2000, -2000, 4000, 4000);
    fill(grass, '#34463a');
    fill(map.water, '#3f7f9f');
    fill(map.buildings, '#59645d');
    stroke(map.roads.filter((r) => r.cars === 'none'), '#8d8f86');
    stroke(map.roads.filter((r) => r.cars !== 'none'), '#d9d6c8');
  });
  files['minimap.png'] = minimap.toDataURL('image/png').split(',')[1];

  note('lawn');
  files['ground.glb'] = await glb(groundParts);
  files['buildings.glb'] = await glb(buildingParts);
  files['landmarks.glb'] = await glb(landmarks);
  files['signs.glb'] = await glb(signs);
  files['lamp.glb'] = await glb(lampModel);
  files['models.glb'] = await glb(models);
  files['traffic.glb'] = await glb(trafficCars());
  const windowBoxes = await exportCar(files, 'police', policeCar());
  await exportCar(files, 'suspect', suspectCar());

  note('files');
  const parked = parkedCars(bays);
  const clearOfRoads = ({ x, z }) => !chase.roads.contains(x, z, 0.5);
  const walks = findWalks(map, { lamps: lampSet.lamps, solids: solidPlaces(map), parked, planOf });
  note('walks');
  const street = {
    attribution: map.attribution,
    bounds: map.bounds,
    start: chase.roads.startNear(...START),
    layers,
    sizes,
    lawn: { width: lawnPlan.width, height: lawnPlan.height, detail: LAWN_DETAIL },
    windowBoxes,
    lamps: lampSet.lamps.map(({ x, z, armX, armZ }) => ({ x, z, armX, armZ })),
    places,
    parked: parked.map(({ x, z, turn, kind, id }) => ({ x, z, turn, kind, colour: paintFor(kind, id) })),
    paints: Object.fromEntries(KINDS.map((kind) => [kind, Array.from({ length: 24 }, (_, id) => paintFor(kind, id))])),
    nodes: map.nodes.map(({ x, z }) => [x, z]),
    roads: map.roads.map(({ name, class: kind, from, to, points, width, cars, oneway, speedMph }) => ({ name, class: kind, from, to, points, width, cars, oneway: Boolean(oneway), speedMph: speedMph ?? 20 })),
    signals: findLights(map).map(({ x, z }) => [x, z]),
    water: map.water,
    walls: map.buildings.map(({ outer, holes }) => ({ outer, holes })),
    rails: railsFor(map),
    solids: solidPlaces(map).filter(clearOfRoads).map(({ x, z, radius }) => [x, z, radius]),
    walks,
    parkedSolid: parked.filter(clearOfRoads).map(({ x, z, turn }) => [x, z, turn]),
  };
  return { files, raw, lawn: base64(lawn), street };
};
