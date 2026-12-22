# Drive Bristol

A GTA-inspired browser game about driving a police car around Bristol, UK.

The engine is [three.js](https://threejs.org), built with [Vite](https://vite.dev). This is a
starting suggestion, not a settled decision.

## Run it

You need [Node.js](https://nodejs.org) 22.12 or newer.

```sh
npm install
npm run dev
```

Then open the address it prints, usually <http://localhost:5173>.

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
| `src/vehicle/` | The car: driving physics, model, siren and lights |
| `src/world/` | Roads, ground and map loading |
| `map/` | OpenStreetMap converter, map files and a map view, see [map/README.md](map/README.md) |
| `test/` | Tests, run with `npm test` |

Use only original or freely licensed assets.
