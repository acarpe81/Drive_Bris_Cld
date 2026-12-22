import { createScene } from './scene.js';
import { createChaseCamera } from './chaseCamera.js';
import { createControls } from './controls.js';
import { Chase } from './chase/chase.js';
import { createChaseView } from './chase/view.js';
import { hasMap, loadMap } from './world/loadMap.js';
import { createMapView, showAttribution } from './world/mapView.js';
import { createTestTown } from './world/testTown.js';
import { createVehicle, forwardSpeed, stepVehicle } from './vehicle/physics.js';
import { createPoliceCar } from './vehicle/model.js';
import { beaconPattern } from './vehicle/beacons.js';
import { createSiren } from './vehicle/siren.js';

const PRINCE_STREET = [310, 0]; // on the Queen Square loop, in metres from the middle of the map
const METRES_PER_SECOND_TO_MPH = 2.23694;

const { renderer, scene, camera, sun } = createScene(document.getElementById('game'));

// A made-up town stands in if the real map file has not been built.
const real = hasMap('harbourside');
const map = real ? await loadMap('harbourside') : createTestTown();
scene.add(createMapView(map));
showAttribution(map);

const chase = new Chase(map);
const chaseView = createChaseView({ chase, scene });
const start = chase.roads.startNear(...(real ? PRINCE_STREET : [0, 0]));

const police = createPoliceCar();
scene.add(police.object);

const chaseCamera = createChaseCamera(camera, {
  blocked: (...line) => chase.buildings.blocksLine(...line),
});
const siren = createSiren();
const speedText = document.getElementById('speed');
const lightsButton = document.getElementById('lights');
const sirenButton = document.getElementById('siren');

let car;
let lightsOn = false;
let sirenOn = false;

function reset() {
  car = createVehicle(start);
  chaseCamera.snap(car);
  if (chase.phase !== 'waiting') chase.start(car);
}

function setLights(on) {
  lightsOn = on;
  lightsButton.setAttribute('aria-pressed', on);
}

function setSiren(on) {
  sirenOn = on;
  siren.set(on);
  sirenButton.setAttribute('aria-pressed', on);
}

const toggleLights = () => setLights(!lightsOn);
const toggleSiren = () => setSiren(!sirenOn);
const controls = createControls({ KeyE: toggleLights, KeyQ: toggleSiren, KeyR: reset, KeyN: () => chase.start(car) });
lightsButton.addEventListener('click', toggleLights);
sirenButton.addEventListener('click', toggleSiren);

reset();

let last = performance.now();
renderer.setAnimationLoop((now) => {
  // After a stall, slow down briefly instead of jumping ahead.
  const dt = Math.min(Math.max(now - last, 0) / 1000, 0.1);
  last = now;

  const input = controls.read();
  // Short steps, so that a fast car cannot jump through a wall on a slow computer.
  const steps = Math.ceil(dt * 60);
  for (let i = 0; i < steps; i++) {
    stepVehicle(car, input, dt / steps);
    chase.update(dt / steps, car);
  }
  const speed = forwardSpeed(car);

  police.update(car, speed, lightsOn ? beaconPattern(now / 1000) : null, dt);
  chaseView.update(car);
  chaseCamera.update(car, speed, dt);
  sun.position.set(car.x + 40, 70, car.z + 30);
  sun.target.position.set(car.x, 0, car.z);
  speedText.textContent = Math.round(Math.abs(speed) * METRES_PER_SECOND_TO_MPH);

  renderer.render(scene, camera);
});
