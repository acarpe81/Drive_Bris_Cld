# Drive Bristol

A GTA-inspired browser game about driving a police car around Bristol, UK.

The engine is [three.js](https://threejs.org), built with [Vite](https://vite.dev).

So far there is one police car and one repeating chase. The browser version has a BMW X5 and covers Bristol's
Harbourside, starting in Prince Street, with everyday traffic and landmarks; the Godot version has a Volvo XC60 and
adds Clifton and Redland.

The game is moving to the Godot engine: see [godot/README.md](godot/README.md) for the Windows version, where new
work goes. The browser version described below is still the source of its map, buildings and other cars.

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
| New chase | N | B |
| Show the frame rate | F | |
| Back to the start | R | Menu |

To look at one part of the map, add `#at=x,z,degrees` to the address, such as `#at=313,-15,-7`.

### The chase

Press N and a red car sets off nearby. It picks streets that lead away from you.

- **Catch it** by filling the Arrest bar. The bar fills slowly while you stay within 11 m, and
  much faster once the suspect has nearly stopped. Ramming does damage that lowers its top speed.
- **Lose it** by letting it stay out of sight and over 70 m away for 12 seconds. Buildings block
  your view. The orange marker on the minimap shows where it was last seen.

Buildings, water and the end of the map stop both cars. These numbers are guesses to tune by
playing: they are in `CHASE_DEFAULTS` in `src/chase/chase.js` and `SUSPECT_DEFAULTS` in
`src/chase/suspect.js`.

### Traffic

Cars, taxis, vans and buses keep left, queue, slow for bends and stop at red lights. With your blue
lights or siren on, those nearby pull over to the kerb and stop. A hard knock leaves a car stopped
with its hazard lights on. The numbers are in `TRAFFIC_DEFAULTS` in `src/traffic/traffic.js`. The
timing of the traffic lights is made up, and they change together across the city.

Cars leave the traffic when they are far away and new ones join out of sight, so the same
number is always near you. Traffic is not shown on the minimap.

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
| `src/scene.js` | Renderer, evening light, picture quality levels |
| `src/look/` | Surface textures, wet reflections, sky and camera effects |
| `src/chaseCamera.js` | The camera that follows the car |
| `src/controls.js` | Keyboard and gamepad |
| `src/vehicle/` | Both cars: driving physics, bodywork, siren and lights |
| `src/chase/` | The chase: rules, fleeing car, collisions, on-screen display and minimap |
| `src/world/` | Buildings, landmarks, roads, trees, street furniture, car parks and map loading |
| `src/traffic/` | Everyday traffic, traffic lights and the car models they share with the car parks |
| `map/` | OpenStreetMap converter, map files and a map view, see [map/README.md](map/README.md) |
| `test/` | Tests, run with `npm test` |

`src/vehicle/physics.js`, everything in `src/chase/` except `view.js`, and `traffic.js` and
`lights.js` in `src/traffic/` do not use three.js, so tests can run them.

### Look

Every texture is painted by the graphics card when the game starts, from the GLSL in
`src/look/surfaces.js`, so there are no image files. OpenStreetMap does not say what most buildings
are made of, so brick, stone, render, concrete or glass is picked by size and at random. Roof
shapes, some lamp posts and small changes in height are made up too. Landmarks are simplified likenesses
made in code, and the cars in the car parks are placed at random.

The game drops through four detail levels if it runs slowly. To hold one, add `?quality=0` (best)
to `?quality=3` (fastest) to the address.

Use only original or freely licensed assets. The car, scenery and siren are all made in code, and
the police force named on the car is invented.
