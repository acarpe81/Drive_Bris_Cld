// Draws the chase: the fleeing car, the on-screen display and the minimap.
import * as THREE from 'three';
import './chase.css';

/** A plain red hatchback built from boxes. Origin on the ground, nose along local −Z. */
export function createSuspectModel() {
  const car = new THREE.Group();
  const paint = new THREE.MeshStandardMaterial({ color: 0xb3202a, roughness: 0.4, metalness: 0.3 });
  const glass = new THREE.MeshStandardMaterial({ color: 0x18222b, roughness: 0.2 });
  const rubber = new THREE.MeshStandardMaterial({ color: 0x151515, roughness: 0.9 });
  const add = (geometry, material, x, y, z) => {
    const mesh = new THREE.Mesh(geometry, material);
    mesh.position.set(x, y, z);
    mesh.castShadow = true;
    car.add(mesh);
    return mesh;
  };
  add(new THREE.BoxGeometry(1.8, 0.6, 4.2), paint, 0, 0.65, 0);
  add(new THREE.BoxGeometry(1.55, 0.5, 2.1), glass, 0, 1.2, 0.35);
  add(new THREE.BoxGeometry(1.5, 0.06, 1.9), paint, 0, 1.48, 0.35);
  const wheel = new THREE.CylinderGeometry(0.33, 0.33, 0.24, 16).rotateZ(Math.PI / 2);
  for (const x of [-0.85, 0.85]) for (const z of [-1.3, 1.3]) add(wheel, rubber, x, 0.33, z);
  const head = new THREE.MeshBasicMaterial({ color: 0xfff6d8 });
  const tail = new THREE.MeshBasicMaterial({ color: 0xff3020 });
  for (const x of [-0.65, 0.65]) {
    add(new THREE.BoxGeometry(0.35, 0.15, 0.05), head, x, 0.75, -2.11);
    add(new THREE.BoxGeometry(0.35, 0.15, 0.05), tail, x, 0.75, 2.11);
  }
  return car;
}

const MAP_METRES = 130; // distance from the middle of the minimap to its edge

function drawMinimap(canvas, chase, player, lastSeen) {
  const ctx = canvas.getContext('2d');
  const half = canvas.width / 2;
  const scale = half / MAP_METRES;
  ctx.setTransform(1, 0, 0, 1, 0, 0);
  ctx.fillStyle = '#2c3530';
  ctx.fillRect(0, 0, canvas.width, canvas.height);
  // Turn the map so that the way the player faces is up.
  ctx.translate(half, half);
  ctx.rotate(player.heading);
  ctx.scale(scale, scale);
  ctx.translate(-player.x, -player.z);

  const reach = MAP_METRES * 1.5;
  const box = [player.x - reach, player.z - reach, player.x + reach, player.z + reach];
  const fill = (obstacles, colour) => {
    ctx.fillStyle = colour;
    ctx.beginPath();
    for (const { outer, holes = [] } of obstacles.near(...box)) {
      for (const ring of [outer, ...holes]) {
        ring.forEach(([x, z], i) => (i ? ctx.lineTo(x, z) : ctx.moveTo(x, z)));
        ctx.closePath();
      }
    }
    ctx.fill('evenodd');
  };
  fill(chase.water, '#3f7f9f');
  fill(chase.buildings, '#59645d');
  ctx.strokeStyle = '#d9d6c8';
  ctx.lineCap = 'round';
  for (const { a, b, width } of chase.roads.edges) {
    const from = chase.roads.nodes.get(a);
    const to = chase.roads.nodes.get(b);
    if (Math.max(from.x, to.x) < box[0] || Math.min(from.x, to.x) > box[2]) continue;
    if (Math.max(from.z, to.z) < box[1] || Math.min(from.z, to.z) > box[3]) continue;
    ctx.lineWidth = width;
    ctx.beginPath();
    ctx.moveTo(from.x, from.z);
    ctx.lineTo(to.x, to.z);
    ctx.stroke();
  }

  const spot = (x, z, colour) => {
    // Hold a far-off marker at the edge of the map.
    const dx = x - player.x;
    const dz = z - player.z;
    const limit = Math.min(1, (MAP_METRES - 8) / Math.max(1, Math.hypot(dx, dz)));
    ctx.fillStyle = colour;
    ctx.beginPath();
    ctx.arc(player.x + dx * limit, player.z + dz * limit, 7, 0, Math.PI * 2);
    ctx.fill();
  };
  if (chase.phase !== 'waiting') {
    if (chase.visible) spot(chase.suspect.x, chase.suspect.z, '#e0303a');
    else spot(lastSeen.x, lastSeen.z, '#e8a33d');
  }
  ctx.translate(player.x, player.z);
  ctx.rotate(-player.heading);
  ctx.fillStyle = '#2b6cff';
  ctx.beginPath();
  ctx.moveTo(0, -10);
  ctx.lineTo(7, 8);
  ctx.lineTo(-7, 8);
  ctx.fill();
}

/** Adds the suspect to the scene and the display to the page. Call update() once per frame. */
export function createChaseView({ chase, scene, parent = document.body }) {
  const model = createSuspectModel();
  model.visible = false;
  scene.add(model);

  const hud = document.createElement('div');
  hud.className = 'chase-hud';
  hud.innerHTML = `
    <div class="chase-status" role="status"></div>
    <div class="chase-bars">
      <label>Arrest <progress class="chase-arrest" max="1" value="0"></progress></label>
      <label>Losing them <progress class="chase-escape" max="1" value="0"></progress></label>
    </div>
    <canvas class="chase-map" width="360" height="360" aria-label="Minimap"></canvas>`;
  parent.append(hud);
  const status = hud.querySelector('.chase-status');
  const arrest = hud.querySelector('.chase-arrest');
  const escape = hud.querySelector('.chase-escape');
  const map = hud.querySelector('.chase-map');
  const lastSeen = { x: 0, z: 0 };

  function message() {
    const metres = `${Math.round(chase.distance)} m`;
    switch (chase.phase) {
      case 'caught':
        return `Suspect arrested in ${Math.round(chase.elapsed)} seconds. Press N for another chase.`;
      case 'escaped':
        return 'The suspect got away. Press N to try again.';
      case 'chasing':
        if (!chase.visible) return 'Out of sight! Head for the orange marker.';
        if (chase.distance < chase.rules.catchDistance) return `Stay close, or ram them off the road! ${metres}`;
        return `Catch the red car. ${metres}`;
      default:
        return 'Press N to start a chase.';
    }
  }

  return {
    update(player) {
      const { suspect } = chase;
      const running = chase.phase !== 'waiting';
      if (running && chase.visible) Object.assign(lastSeen, { x: suspect.x, z: suspect.z });
      model.visible = running && chase.phase !== 'escaped';
      if (running) {
        model.position.set(suspect.x, 0, suspect.z);
        model.rotation.y = suspect.heading;
      }
      const text = message();
      if (status.textContent !== text) status.textContent = text;
      hud.dataset.phase = chase.phase;
      arrest.value = chase.arrest ?? 0;
      escape.value = chase.escape ?? 0;
      drawMinimap(map, chase, player, lastSeen);
    },
  };
}
