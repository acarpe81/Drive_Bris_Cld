import * as THREE from 'three';
import { curve, path, write } from './bodywork.js';
import { createCar, numberPlate } from './car.js';
import { createSpray } from './spray.js';

// A tired dark red hatchback of no real make.

const HATCH = {
  nose: 1.98,
  tail: -1.92,
  top: curve([[-1.92, 1.02], [-1.84, 1.14], [-1.66, 1.36], [-1.5, 1.44], [-0.9, 1.485], [-0.3, 1.49], [0, 1.465], [0.25, 1.4], [0.6, 1.2], [0.92, 1.02], [1.05, 0.98], [1.4, 0.93], [1.75, 0.84], [1.98, 0.72]]),
  belt: curve([[-1.92, 0.95], [-1.2, 0.97], [0, 0.945], [0.9, 0.915], [1.5, 0.85], [1.98, 0.66]]),
  half: curve([[-1.92, 0.73], [-1.8, 0.82], [-1.55, 0.87], [-1.3, 0.885], [0, 0.875], [1.3, 0.885], [1.6, 0.85], [1.85, 0.74], [1.98, 0.6]]),
  roofHalf: curve([[-1.92, 0.66], [-1.6, 0.59], [-1.3, 0.57], [0, 0.57], [0.25, 0.59], [0.92, 0.72], [1.1, 0.77], [1.98, 0.5]]),
  sill: curve([[-1.92, 0.33], [-1.7, 0.24], [1.6, 0.2], [1.98, 0.24]]),
  lean: (s, y, x) => {
    const near = (d) => Math.max(0, 1 - d / 0.35) ** 2;
    const round = 0.08 * (1 - (x / 0.75) ** 2);
    return near(1.98 - s) * (round + 0.06 * (1 - ((y - 0.42) / 0.3) ** 2)) - near(s + 1.92) * (round * 0.7 + 0.05 * (1 - ((y - 0.5) / 0.4) ** 2));
  },
};

const GAP = '#080203';
const both = (points) => [points, points.map(([x, y]) => [-x, y])];
const SIDE_GLASS = [[0.78, 0.97], [0.55, 1.1], [0.1, 1.38], [-0.5, 1.41], [-1.05, 1.4], [-1.45, 1.27], [-1.52, 1.12], [-1.3, 0.99]];
const WINDSCREEN = [[-0.67, -0.95], [0.67, -0.95], [0.52, -0.2], [-0.52, -0.2]];
const REAR_GLASS = [[-0.58, 1.08], [0.58, 1.08], [0.5, 1.38], [-0.5, 1.38]];
const HEADLAMP = [[0.42, 0.6], [0.66, 0.585], [0.78, 0.64], [0.79, 0.76], [0.6, 0.74], [0.42, 0.68]];
const TAIL_LAMP = [[0.6, 0.76], [0.84, 0.76], [0.84, 1.03], [0.66, 1.03]];

/** Returns { object, update }. Origin on the ground, nose along local −Z. */
export function createSuspectCar() {
  const car = createCar(HATCH, {
    paint: { color: 0x7a0d12, metalness: 0.25, roughness: 0.38 },
    dirt: 1.15,
    axle: 1.27,
    wheelRadius: 0.32,
    wheelTrack: 0.74,
    spokes: 7,
  });
  const { addSkin, addSides, trim, GLASS } = car;

  addSides([-2.1, 0.15, 2.1, 1.5], 700, (ctx) => {
    path(ctx, [[-2.1, 0.15], [2.1, 0.15], [2.1, 0.27], [-2.1, 0.27]], { fill: '#0c0c0d' });
    path(ctx, [[-2.1, 0.2], [-1.5, 0.2], [-1.5, 0.4], [-2.1, 0.4]], { fill: '#0c0c0d' });
    for (const line of [
      [[0.9, 0.29], [0.92, 0.6], [0.86, 0.95]],
      [[-0.28, 0.29], [-0.3, 0.97]],
      [[-0.8, 0.29], [-0.85, 0.45], [-1.03, 0.7], [-1.12, 0.97]],
      [[-0.8, 0.29], [0.9, 0.29]],
      [[1.63, 0.45], [1.7, 0.62]],
      [[-1.64, 0.45], [-1.9, 0.58]],
    ]) path(ctx, line, { stroke: GAP, width: 0.007, close: false });
    path(ctx, SIDE_GLASS, { stroke: '#070707', width: 0.034, radius: 0.03 });
    // A long key scratch and a scraped rear wing.
    path(ctx, [[0.8, 0.7], [0.3, 0.69], [-0.7, 0.72]], { stroke: 'rgba(210,190,185,0.5)', width: 0.002, close: false });
    for (let i = 0; i < 16; i++) path(ctx, [[-1.75 + (i % 5) * 0.03, 0.55 + i * 0.012], [-1.35 + (i % 7) * 0.03, 0.56 + i * 0.012]], { stroke: 'rgba(170,160,155,0.3)', width: 0.004, close: false });
  }, { roughness: 0.5 });
  addSides([-1.7, 0.92, 0.95, 1.45], 450, (ctx) => {
    path(ctx, SIDE_GLASS, { fill: '#090c0e', radius: 0.03 });
    ctx.save();
    ctx.clip();
    for (const [x, w] of [[-0.3, 0.07], [-1.13, 0.05]]) path(ctx, [[x - w, 0.9], [x + w, 0.9], [x + w - 0.03, 1.5], [x - w - 0.03, 1.5]], { fill: '#020202' });
    ctx.restore();
  }, GLASS);
  addSkin('top', [-0.9, -1.95, 0.9, 1.9], 380, (ctx) => {
    path(ctx, WINDSCREEN, { stroke: '#060606', width: 0.05, radius: 0.05 });
    for (const line of both([[0.66, -1.05], [0.7, -1.4], [0.55, -1.86]])) path(ctx, line, { stroke: GAP, width: 0.008, close: false });
  }, { roughness: 0.5 });
  addSkin('top', [-0.9, -1.05, 0.9, -0.1], 400, (ctx) => path(ctx, WINDSCREEN, { fill: '#0b0f12', radius: 0.05 }), GLASS);
  addSkin('front', [-0.9, 0.15, 0.9, 0.9], 700, (ctx) => {
    path(ctx, [[-0.36, 0.67], [0.36, 0.67], [0.34, 0.6], [-0.34, 0.6]], { fill: '#040404', radius: 0.015 });
    path(ctx, [[-0.56, 0.4], [0.56, 0.4], [0.48, 0.25], [-0.48, 0.25]], { fill: '#050505', radius: 0.02 });
    for (const lamp of both(HEADLAMP)) path(ctx, lamp, { stroke: '#050505', width: 0.018, radius: 0.02 });
    numberPlate(ctx, 0, 0.49, '#cfcfc8', 'QI58 BRZ', write);
  }, { roughness: 0.55 });
  addSkin('front', [-0.9, 0.5, 0.9, 0.85], 600, (ctx) => {
    for (const lamp of both(HEADLAMP)) path(ctx, lamp, { fill: '#6d757a', radius: 0.02 });
  }, GLASS);
  addSkin('front', [-0.9, 0.5, 0.9, 0.85], 600, (ctx) => {
    for (const side of [-1, 1]) {
      ctx.beginPath();
      ctx.arc(side * 0.58, 0.66, 0.045, 0, Math.PI * 2);
      ctx.fillStyle = '#ffe9bf';
      ctx.fill();
    }
  }, { glow: 7 });
  addSkin('rear', [-0.9, 0.25, 0.9, 1.45], 700, (ctx) => {
    path(ctx, REAR_GLASS, { stroke: '#060606', width: 0.045, radius: 0.04 });
    for (const lamp of both(TAIL_LAMP)) path(ctx, lamp, { fill: '#3a0507', stroke: '#080202', width: 0.014, radius: 0.02 });
    path(ctx, [[-0.6, 1.02], [-0.57, 0.64], [0.57, 0.64], [0.6, 1.02]], { stroke: GAP, width: 0.008, close: false });
    path(ctx, [[-0.85, 0.6], [0.85, 0.6]], { stroke: GAP, width: 0.007, close: false });
    path(ctx, [[-0.9, 0.25], [0.9, 0.25], [0.9, 0.4], [-0.9, 0.4]], { fill: '#0c0c0d' });
    numberPlate(ctx, 0, 0.8, '#cf9f00', 'QI58 BRZ', write);
  }, { roughness: 0.5 });
  addSkin('rear', [-0.9, 1.0, 0.9, 1.45], 450, (ctx) => path(ctx, REAR_GLASS, { fill: '#090c0e', radius: 0.035 }), GLASS);
  const tail = addSkin('rear', [-0.9, 0.6, 0.9, 1.1], 600, (ctx) => {
    for (const lamp of both([[0.65, 0.88], [0.8, 0.88], [0.8, 0.99], [0.69, 0.99]])) path(ctx, lamp, { fill: '#ff1a10', radius: 0.015 });
  }, { glow: 2.5 });

  car.addMirrors(0.66, 0.985, trim);
  car.addHandles([[-0.13, 0.84], [-0.93, 0.85]], new THREE.MeshStandardMaterial({ color: 0x3a0608, roughness: 0.4 }));

  const spray = createSpray({ track: 0.74, axle: 1.27 });
  let last = null;
  return {
    object: car.object,
    spray: spray.object,
    /** `state` needs x, z and heading; wheel turn and lean are used when it has them. */
    update(state, dt) {
      const speed = -(state.vx ?? 0) * Math.sin(state.heading) - (state.vz ?? 0) * Math.cos(state.heading);
      const slowing = last !== null && dt > 0 && (last - speed) / dt > 2;
      last = speed;
      tail.emissiveIntensity = slowing ? 10 : 2.5;
      car.pose(state, speed, dt);
      spray.update({ vx: 0, vz: 0, ...state }, speed, dt);
    },
  };
}
