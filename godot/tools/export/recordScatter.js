// Stands in for src/world/scatter.js: notes down what would be drawn and where, and draws nothing.
import * as THREE from 'three';

export const recorded = [];

export function createScatter(levels, places) {
  recorded.push({ levels, places });
  return { group: new THREE.Group(), update() {} };
}
