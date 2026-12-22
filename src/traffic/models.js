// Light car models for traffic and car parks. Each is one body with a painted picture wrapped round
// it, plus wheels and lamps, so that dozens can be drawn at once.
import * as THREE from 'three';
import { mergeGeometries } from 'three/addons/utils/BufferGeometryUtils.js';
import { curve } from '../vehicle/bodywork.js';

// Lengths are metres ahead of the middle of the car, and metres up. `glass` is the outline of the side
// windows, `pillars` the places where bodywork crosses them, and `screen` and `back` where the
// windscreen and rear window start and end.
const SHAPES = {
  hatch: {
    nose: 2.05, tail: -2.0, wheel: 0.315, axles: [1.28, -1.25],
    top: curve([[-2, 0.98], [-1.9, 1.12], [-1.62, 1.4], [-1.3, 1.47], [-0.4, 1.49], [0.1, 1.44], [0.7, 1.12], [1.05, 0.98], [1.7, 0.86], [2.05, 0.68]]),
    half: curve([[-2, 0.8], [-1.8, 0.86], [-1.2, 0.88], [1.2, 0.88], [1.7, 0.85], [2.05, 0.76]]),
    roof: curve([[-2, 0.62], [-1.4, 0.56], [0.1, 0.57], [1, 0.72], [2.05, 0.5]]),
    belt: 0.93, sill: 0.22,
    glass: [[0.85, 0.96], [0.15, 1.38], [-1.05, 1.42], [-1.55, 1.24], [-1.5, 0.98]], pillars: [-0.25, -1.12], doors: [0.86, -0.28, -1.15],
    screen: [0.95, 0.12], back: [-1.95, -1.55], rearGlass: [1.08, 1.38, 0.56],
    head: [0.64, 0.56, 0.15, 0.065], tailLamp: [0.84, 0.68, 0.09, 0.14],
  },
  suv: {
    nose: 2.28, tail: -2.25, wheel: 0.36, axles: [1.4, -1.36],
    top: curve([[-2.25, 1.05], [-2.15, 1.3], [-1.9, 1.6], [-1.4, 1.67], [-0.2, 1.68], [0.2, 1.62], [0.85, 1.22], [1.15, 1.1], [1.9, 1.0], [2.28, 0.8]]),
    half: curve([[-2.25, 0.86], [-2, 0.92], [-1.2, 0.94], [1.3, 0.94], [1.9, 0.91], [2.28, 0.82]]),
    roof: curve([[-2.25, 0.68], [-1.6, 0.62], [0.2, 0.63], [1.1, 0.78], [2.28, 0.55]]),
    belt: 1.05, sill: 0.3,
    glass: [[0.98, 1.08], [0.25, 1.55], [-1.5, 1.58], [-1.9, 1.38], [-1.85, 1.1]], pillars: [-0.2, -1.2], doors: [0.98, -0.22, -1.25],
    screen: [1.1, 0.22], back: [-2.2, -1.85], rearGlass: [1.2, 1.55, 0.6],
    head: [0.76, 0.61, 0.16, 0.06], tailLamp: [1.0, 0.74, 0.09, 0.15],
  },
  van: {
    nose: 2.62, tail: -2.62, wheel: 0.34, axles: [1.62, -1.6],
    top: curve([[-2.62, 1.98], [-2.5, 2.08], [1, 2.08], [1.35, 1.98], [1.95, 1.25], [2.2, 1.12], [2.5, 0.98], [2.62, 0.75]]),
    half: curve([[-2.62, 0.95], [-2.45, 0.98], [1.9, 0.98], [2.4, 0.94], [2.62, 0.84]]),
    roof: curve([[-2.62, 0.86], [1, 0.86], [1.9, 0.85], [2.62, 0.6]]),
    belt: 1.15, sill: 0.28,
    glass: [[1.95, 1.18], [1.4, 1.82], [0.75, 1.82], [0.75, 1.16]], pillars: [], doors: [1.9, 0.7, -0.6],
    screen: [2.0, 1.35], back: [-2.62, -2.62], rearGlass: [1.25, 1.75, 0.7],
    head: [0.72, 0.64, 0.13, 0.08], tailLamp: [1.1, 0.86, 0.06, 0.24],
  },
  bus: {
    nose: 5.4, tail: -5.4, wheel: 0.48, axles: [2.95, -3.0],
    top: curve([[-5.4, 4.2], [-5.25, 4.32], [4.9, 4.32], [5.2, 4.2], [5.4, 3.4]]),
    half: curve([[-5.4, 1.2], [-5.25, 1.25], [5.1, 1.25], [5.4, 1.16]]),
    roof: curve([[-5.4, 1.12], [5.4, 1.08]]),
    belt: 2.2, sill: 0.3,
    decks: true, doors: [],
    head: [0.85, 0.92, 0.14, 0.12], tailLamp: [1.2, 1.05, 0.08, 0.2],
  },
};
SHAPES.taxi = { ...SHAPES.suv, sign: true };

const STATIONS = 26;

function loft(shape) {
  const position = [];
  const index = [];
  let across = 0;
  for (let i = 0; i <= STATIONS; i++) {
    const t = i / STATIONS;
    const eased = t + 0.7 * (0.5 - 0.5 * Math.cos(Math.PI * t) - t); // closer together at the ends
    const s = shape.tail + (shape.nose - shape.tail) * eased;
    const [w, top, sill] = [shape.half(s), shape.top(s), shape.sill];
    const belt = Math.min(shape.belt, top - 0.05);
    const r = Math.min(shape.roof(s), w - 0.03);
    const right = [
      [0, sill], [w - 0.12, sill], [w - 0.02, sill + 0.08], [w, sill + 0.28], [w, belt * 0.72 + sill * 0.28], [w - 0.035, belt],
      [r + (w - r) * 0.45, belt + (top - belt) * 0.52], [r, belt + (top - belt) * 0.9], [r - 0.09, top - 0.02], [r * 0.5, top], [0, top + 0.006],
    ];
    const ring = [...right, ...right.slice(1, -1).reverse().map(([x, y]) => [-x, y])];
    across = ring.length;
    for (const [x, y] of ring) {
      // Round the nose and tail off when seen from above.
      const end = Math.max(0, 1 - Math.min(shape.nose - s, s - shape.tail) / 0.3);
      position.push(x, y, -(s - Math.sign(s) * end * 0.14 * (x / w) ** 2));
    }
  }
  const quad = (a, b, c, d) => index.push(a, b, c, a, c, d);
  for (let i = 0; i < STATIONS; i++) for (let j = 0; j < across; j++) {
    const [a, b] = [i * across + j, i * across + ((j + 1) % across)];
    quad(a, a + across, b + across, b);
  }
  const half = Math.floor(across / 2);
  for (const ring of [0, STATIONS * across]) for (let j = 0; j < half; j++) {
    const [r0, r1] = [ring + j, ring + j + 1];
    const [l0, l1] = [ring + ((across - j) % across), ring + ((across - j - 1) % across)];
    if (ring) quad(r0, l0, l1, r1);
    else quad(r0, r1, l1, l0);
  }
  const geometry = new THREE.BufferGeometry();
  geometry.setAttribute('position', new THREE.Float32BufferAttribute(position, 3));
  geometry.setIndex(index);
  geometry.computeVertexNormals();
  return geometry;
}

const SIZE = 1024;

/** Where each view sits in the picture, in metres to pixels. */
function layout(shape) {
  const long = shape.nose - shape.tail + 0.1;
  const high = shape.top(0) + 0.1;
  const wide = 2 * shape.half(0) + 0.1;
  const scale = Math.min(SIZE / long, SIZE / (high * 2 + wide));
  return {
    scale,
    side: ([, y, z]) => [(shape.nose + 0.05 + z) * scale, (high - y) * scale],
    top: ([x, , z]) => [(shape.nose + 0.05 + z) * scale, (high + wide / 2 + x) * scale],
    front: ([x, y]) => [(wide / 2 - x) * scale, (high * 2 + wide - y) * scale],
    rear: ([x, y]) => [(wide * 1.5 + x) * scale, (high * 2 + wide - y) * scale],
  };
}

function wrapPicture(geometry, at) {
  const flat = geometry.toNonIndexed();
  const { position } = flat.attributes;
  const uv = [];
  const point = new THREE.Vector3();
  for (let i = 0; i < position.count; i += 3) {
    const [a, b, c] = [0, 1, 2].map((k) => new THREE.Vector3().fromBufferAttribute(position, i + k));
    const n = b.clone().sub(a).cross(c.clone().sub(a)).normalize();
    const steep = Math.abs(n.x);
    const view = steep > 0.5 ? at.side : n.y > 0.42 ? at.top : n.z < 0 ? at.front : at.rear;
    for (let k = 0; k < 3; k++) {
      point.fromBufferAttribute(position, i + k);
      const [u, v] = view(point.toArray());
      uv.push(u / SIZE, 1 - v / SIZE);
    }
  }
  flat.setAttribute('uv', new THREE.Float32BufferAttribute(uv, 2));
  return flat;
}

function paintPicture(shape, at) {
  const canvas = document.createElement('canvas');
  canvas.width = canvas.height = SIZE;
  const ctx = canvas.getContext('2d');
  const m = at.scale;
  const draw = (view, points, fill, stroke, width = 0.012) => {
    ctx.beginPath();
    points.forEach((p, i) => ctx[i ? 'lineTo' : 'moveTo'](...view(p)));
    if (fill) {
      ctx.closePath();
      ctx.fillStyle = fill;
      ctx.fill();
    }
    if (stroke) {
      ctx.strokeStyle = stroke;
      ctx.lineWidth = width * m;
      ctx.lineJoin = 'round';
      ctx.stroke();
    }
  };
  const side = (s, y) => [0, y, -s];
  const GLASS = 'rgb(6,9,11)';
  const TRIM = 'rgb(20,20,21)';
  const SEAM = 'rgba(4,4,4,0.8)';
  const { sill, belt, nose, tail } = shape;
  const dirt = ctx.createLinearGradient(0, at.side([0, sill + 0.55, 0])[1], 0, at.side([0, sill, 0])[1]);
  dirt.addColorStop(0, 'rgba(48,42,34,0)');
  dirt.addColorStop(1, 'rgba(48,42,34,0.75)');

  // Sides.
  ctx.fillStyle = dirt;
  ctx.fillRect(0, at.side([0, sill + 0.55, 0])[1], SIZE, 0.6 * m);
  draw(at.side, [side(nose, sill + 0.1), side(tail, sill + 0.1), side(tail, sill - 0.1), side(nose, sill - 0.1)], TRIM);
  for (const s of shape.axles) {
    const [x, y] = at.side([0, shape.wheel, -s]);
    ctx.beginPath();
    ctx.arc(x, y, (shape.wheel + 0.075) * m, 0, Math.PI * 2);
    ctx.fillStyle = 'rgb(3,3,3)';
    ctx.fill();
  }
  for (const s of shape.doors) draw(at.side, [side(s, sill + 0.1), side(s - 0.02, belt)], null, SEAM);
  if (shape.glass) {
    draw(at.side, shape.glass.map(([s, y]) => side(s, y)), GLASS, TRIM, 0.05);
    for (const s of shape.pillars) draw(at.side, [side(s, belt), side(s - 0.03, 1.75)], null, 'rgb(12,12,13)', 0.09);
    for (const s of shape.doors.slice(1, 3)) draw(at.side, [side(s + 0.12, belt - 0.12), side(s + 0.3, belt - 0.12)], null, 'rgb(14,14,15)', 0.035);
  }
  // Windscreen and rear window, on both views that their slope can fall on.
  if (shape.screen) {
    const [s0, s1] = shape.screen;
    const [w0, w1] = [shape.half(s0) - 0.17, shape.roof(s1) - 0.07];
    draw(at.top, [[-w0, 0, -s0], [w0, 0, -s0], [w1, 0, -s1], [-w1, 0, -s1]], GLASS, TRIM, 0.04);
    draw(at.front, [[-w0, shape.top(s0), 0], [w0, shape.top(s0), 0], [w1, shape.top(s1) - 0.03, 0], [-w1, shape.top(s1) - 0.03, 0]], GLASS, TRIM, 0.04);
    const [y0, y1, half] = shape.rearGlass;
    draw(at.rear, [[-half - 0.06, y0, 0], [half + 0.06, y0, 0], [half, y1, 0], [-half, y1, 0]], GLASS, TRIM, 0.04);
    if (shape.back[0] !== shape.back[1]) {
      const [b0, b1] = shape.back;
      draw(at.top, [[-half - 0.04, 0, -b0], [half + 0.04, 0, -b0], [half, 0, -b1], [-half, 0, -b1]], GLASS);
    }
    draw(at.top, [[-w0 - 0.05, 0, -s0 - 0.07], [-w0 + 0.1, 0, -nose + 0.12]], null, SEAM);
    draw(at.top, [[w0 + 0.05, 0, -s0 - 0.07], [w0 - 0.1, 0, -nose + 0.12]], null, SEAM);
  }
  const rect = (view, x0, y0, x1, y1, fill) => draw(view, [[x0, y0, 0], [x1, y0, 0], [x1, y1, 0], [x0, y1, 0]], fill);
  if (shape.decks) {
    // A double-decker: two rows of windows, doors, a destination board.
    for (const [y0, y1] of [[1.15, 2.05], [2.75, 3.65]]) {
      draw(at.side, [side(nose - 0.1, y0), side(tail + 0.35, y0), side(tail + 0.35, y1), side(nose - 0.1, y1)], GLASS);
      for (let s = tail + 1.7; s < nose - 0.6; s += 1.35) draw(at.side, [side(s, y0), side(s, y1)], null, 'rgb(26,27,29)', 0.06);
    }
    rect(at.front, -1.05, 1.15, 1.05, 2.45, GLASS);
    rect(at.front, -1.05, 3.0, 1.05, 3.85, GLASS);
    rect(at.front, -0.95, 2.5, 0.95, 2.86, 'rgb(5,5,5)');
    rect(at.rear, -0.9, 2.75, 0.9, 3.6, GLASS);
    rect(at.rear, -1.0, 0.6, 1.0, 1.7, 'rgb(28,29,31)');
    const [x, y] = at.front([0, 2.68, 0]);
    ctx.fillStyle = 'rgb(255,176,40)';
    ctx.font = `700 ${0.25 * m}px Arial, sans-serif`;
    ctx.textAlign = 'center';
    ctx.textBaseline = 'middle';
    ctx.fillText('76 Centre', x, y);
  } else {
    const [, y] = shape.head;
    rect(at.front, -0.42, y - 0.12, 0.42, y + 0.06, 'rgb(7,7,8)');
    rect(at.front, -0.66, sill, 0.66, sill + 0.16, TRIM);
    rect(at.rear, -0.75, sill, 0.75, sill + 0.2, TRIM);
    rect(at.rear, -0.7, y + 0.02, 0.7, y + 0.032, 'rgb(5,5,5)');
  }
  for (const [view, colour] of [[at.front, 'rgb(205,205,198)'], [at.rear, 'rgb(205,158,8)']]) {
    const y = sill + 0.3;
    rect(view, -0.26, y - 0.055, 0.26, y + 0.055, colour);
    const [x, py] = view([0, y, 0]);
    ctx.fillStyle = 'rgb(8,8,8)';
    ctx.font = `700 ${0.085 * m}px Arial, sans-serif`;
    ctx.textAlign = 'center';
    ctx.textBaseline = 'middle';
    ctx.fillText('WQI8 BRS', x, py);
  }
  // Glass in front of the lamps, on or off.
  const lampBox = ([y, x, w, h], view, colour) => {
    for (const s of [-1, 1]) rect(view, s * x - w, y - h, s * x + w, y + h, colour);
  };
  lampBox(shape.head.map((v, i) => (i > 1 ? v + 0.02 : v)), at.front, 'rgb(88,94,98)');
  lampBox(shape.tailLamp, at.rear, 'rgb(74,5,6)');
  const texture = new THREE.CanvasTexture(canvas);
  texture.colorSpace = THREE.SRGBColorSpace;
  texture.anisotropy = 4;
  texture.premultiplyAlpha = false;
  return texture;
}

function bodyMaterial(texture) {
  const material = new THREE.MeshStandardMaterial({ map: texture, roughness: 0.34, metalness: 0.15 });
  material.onBeforeCompile = (shader) => {
    shader.fragmentShader = shader.fragmentShader
      // Where the picture is clear, the car's own paint shows.
      .replace('#include <map_fragment>', 'vec4 art = texture2D(map, vMapUv); float shiny = art.a * step(max(art.r, art.b), 0.006);')
      .replace('#include <color_fragment>', '#include <color_fragment>\ndiffuseColor.rgb = mix(diffuseColor.rgb, art.rgb, art.a);')
      .replace('#include <roughnessmap_fragment>', 'float roughnessFactor = mix(mix(roughness, 0.75, art.a), 0.06, shiny);');
  };
  return material;
}

function wheels({ axles, wheel, half }) {
  const [rubber, alloy] = [[], []];
  for (const s of axles) for (const side of [-1, 1]) {
    const x = side * (half(s) - 0.085);
    rubber.push(new THREE.CylinderGeometry(wheel, wheel, 0.21, 20).rotateZ(Math.PI / 2).translate(x, wheel, -s));
    for (let k = 0; k < 5; k++) alloy.push(new THREE.BoxGeometry(0.02, wheel * 0.66, wheel * 0.2).translate(0, wheel * 0.33, 0).rotateX((k * Math.PI * 2) / 5).translate(x + side * 0.1, wheel, -s));
    alloy.push(new THREE.TorusGeometry(wheel * 0.66, 0.018, 6, 20).rotateY(Math.PI / 2).translate(x + side * 0.1, wheel, -s));
  }
  const tint = (geometry, value) => {
    geometry.setAttribute('color', new THREE.Float32BufferAttribute(new Array(geometry.attributes.position.count * 3).fill(value), 3));
    return geometry;
  };
  return mergeGeometries([tint(mergeGeometries(rubber), 0.012), tint(mergeGeometries(alloy), 0.32)]);
}

/** A pair of lamp glasses, laid flat against the rounded nose (way 1) or tail (way -1). */
function lampQuads([y, x, w, h], end, wide, way) {
  const lean = Math.atan((2 * 0.14 * x) / wide ** 2);
  return mergeGeometries(
    [-1, 1].map((s) =>
      new THREE.PlaneGeometry((w * 2) / Math.cos(lean), h * 2)
        .rotateY((way > 0 ? Math.PI : 0) - way * s * lean)
        .translate(s * x, y, -(end - way * (0.14 * (x / wide) ** 2 - 0.02))),
    ),
  );
}

/** { body, wheels, head, tail, half } for one kind of car. The nose points along −z. */
export function createModel(kind) {
  const shape = SHAPES[kind];
  const at = layout(shape);
  const w = shape.half(0);
  return {
    body: { geometry: wrapPicture(loft(shape), at), material: bodyMaterial(paintPicture(shape, at)) },
    wheels: { geometry: wheels(shape), material: new THREE.MeshStandardMaterial({ vertexColors: true, roughness: 0.6, metalness: 0.2 }) },
    head: lampQuads(shape.head, shape.nose, shape.half(shape.nose), 1),
    tail: lampQuads(shape.tailLamp, shape.tail, shape.half(shape.tail), -1),
    sign: shape.sign ? new THREE.BoxGeometry(0.5, 0.13, 0.14).translate(0, shape.top(0) + 0.045, 0) : null,
    half: (shape.nose - shape.tail) / 2,
    wide: w,
  };
}

// What British drivers mostly buy: grey, black, white and blue, and the odd red one.
const PAINTS = [0x55585b, 0x0c0d0f, 0xc9cac8, 0x8d9194, 0x14233f, 0x0c0d0f, 0xc9cac8, 0x3b4145, 0x5c0d10, 0x1e3a5c, 0x2b3a30, 0x7c7a70].map((c) => new THREE.Color(c).toArray());
export function paintFor(kind, id) {
  if (kind === 'taxi') return new THREE.Color(0x12408f).toArray(); // Bristol's cabs are blue
  if (kind === 'bus') return new THREE.Color(id % 2 ? 0xb9b6ad : 0x4a2463).toArray();
  if (kind === 'van') return new THREE.Color(id % 4 ? 0xcfcfcb : 0x43474a).toArray();
  return PAINTS[id % PAINTS.length];
}
