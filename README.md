# Drive Bristol

A GTA-inspired browser game about driving a police car around Bristol, UK.

The engine is [three.js](https://threejs.org), built with [Vite](https://vite.dev).

So far there is one police car on a made-up test circuit. Bristol's streets come next.

## Run it

You need [Node.js](https://nodejs.org) 22.12 or newer.

```sh
npm install
npm run dev
```

Then open the address it prints, usually <http://localhost:5173>.

## Play

| Action | Keyboard | Gamepad (Xbox names) |
| --- | --- | --- |
| Accelerate | W or ↑ | Right trigger |
| Brake, then reverse | S or ↓ | Left trigger |
| Steer | A and D, or ← and → | Left stick |
| Handbrake | Space | A |
| Blue lights | E | Y |
| Siren | Q | X |
| Back to the start | R | Menu |

The scenery is not solid yet, so the car passes through trees and posts.

## Conventions

| Thing | Rule |
| --- | --- |
| Distance | 1 unit = 1 metre |
| Speed, angles | metres per second, radians |
| Axes | +X east, +Y up, −Z north (three.js default, right-handed) |
| Ground | road surface at Y = 0 |
| Heading | 0 faces north (−Z); positive turns left (anticlockwise from above), the same as `rotation.y` |
| Vehicles | model origin at ground level, midway between the axles; nose points along local −Z |

## Layout

| Path | Holds |
| --- | --- |
| `src/main.js` | Joins the parts together and runs the game loop |
| `src/scene.js` | Renderer, camera, sky and lights |
| `src/chaseCamera.js` | The camera that follows the car |
| `src/controls.js` | Keyboard and gamepad |
| `src/vehicle/` | The car: driving physics, model, siren and lights |
| `src/world/` | Roads, ground and map loading |
| `map/` | OpenStreetMap converter, map files and a map view, see [map/README.md](map/README.md) |
| `test/` | Tests, run with `npm test` |

`src/vehicle/physics.js` does not use three.js, so tests and computer-driven cars can use it.

Use only original or freely licensed assets. The car, scenery and siren are all made in code, and
the police force named on the car is invented.
