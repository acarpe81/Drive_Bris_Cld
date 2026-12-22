import { createScene } from './scene.js';
import { createChaseCamera } from './chaseCamera.js';
import { createControls } from './controls.js';
import { createTestRoad, START } from './world/testRoad.js';
import { createVehicle, forwardSpeed, stepVehicle } from './vehicle/physics.js';
import { createPoliceCar } from './vehicle/model.js';
import { beaconPattern } from './vehicle/beacons.js';
import { createSiren } from './vehicle/siren.js';

const METRES_PER_SECOND_TO_MPH = 2.23694;

const { renderer, scene, camera, sun } = createScene(document.getElementById('game'));
scene.add(createTestRoad());

const police = createPoliceCar();
scene.add(police.object);

const chaseCamera = createChaseCamera(camera);
const siren = createSiren();
const speedText = document.getElementById('speed');
const lightsButton = document.getElementById('lights');
const sirenButton = document.getElementById('siren');

let car;
let lightsOn = false;
let sirenOn = false;

function reset() {
  car = createVehicle(START);
  chaseCamera.snap(car);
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
const controls = createControls({ KeyE: toggleLights, KeyQ: toggleSiren, KeyR: reset });
lightsButton.addEventListener('click', toggleLights);
sirenButton.addEventListener('click', toggleSiren);

reset();

let last = performance.now();
renderer.setAnimationLoop((now) => {
  // After a stall, slow down briefly instead of jumping ahead.
  const dt = Math.min(Math.max(now - last, 0) / 1000, 0.1);
  last = now;

  stepVehicle(car, controls.read(), dt);
  const speed = forwardSpeed(car);

  police.update(car, speed, lightsOn ? beaconPattern(now / 1000) : null, dt);
  chaseCamera.update(car, speed, dt);
  sun.position.set(car.x + 40, 70, car.z + 30);
  sun.target.position.set(car.x, 0, car.z);
  speedText.textContent = Math.round(Math.abs(speed) * METRES_PER_SECOND_TO_MPH);

  renderer.render(scene, camera);
});
