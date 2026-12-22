import * as THREE from 'three';
import { createScene } from './scene.js';

const { renderer, scene, camera } = createScene(document.getElementById('game'));

const ground = new THREE.Mesh(
  new THREE.PlaneGeometry(1000, 1000),
  new THREE.MeshStandardMaterial({ color: 0x66735a }),
);
ground.rotation.x = -Math.PI / 2;
scene.add(ground);
camera.lookAt(0, 1, 0);

renderer.setAnimationLoop(() => renderer.render(scene, camera));
