# Queen Square in Godot (trial)

A trial of the [Godot](https://godotengine.org) 4.8 engine against the three.js browser game in the
rest of this repository. It is the streets round Queen Square with the police car to drive. There is no
chase, traffic or siren. The browser game does not use anything in this folder.

The buildings, road, trees, painted surfaces and car are copied from the browser game by
`tools/export`, so a comparison shows the engine and not the artwork. What is new here is the light:
every street lamp is a real light, the nearest ones with shadows, daylight bounces between the
walls (SDFGI), mist catches the lamps and headlights, and the wet road uses screen-space reflections.

## Build it

You need Node.js 22.12 or newer, Playwright with Chromium, and Godot 4.8 as `godot`.

```sh
npm install
node godot/tools/export/run.mjs                                    # copies the pieces into assets/
godot --headless --path godot --import                             # errors about street.tscn are expected here
godot --headless --path godot --script res://tools/build_street.gd # makes street.tscn
godot --path godot                                                 # play
godot --headless --fixed-fps 120 --path godot --script res://tools/check.gd      # drives the car as a test
godot --headless --path godot --export-release Windows build/QueenSquareGodot.exe
```

The last step needs Godot's export templates. `assets/` and `street.tscn` are made by these steps, so
they are not in the repository.

To move things by hand, open the project in Godot and then `street.tscn`: every tree, lamp and bench is
its own node. Running `build_street.gd` again overwrites those changes.

## Layout

| Path | Holds |
| --- | --- |
| `main.tscn`, `scripts/main.gd` | Evening light, camera, walls, lawn, detail levels |
| `scripts/handling.gd` | The driving physics, carried over from `src/vehicle/physics.js` |
| `scripts/police_car.gd` | The car model, its lights and what stops it |
| `shaders/` | Wet ground, walls with rooms behind the glass, sky, leaves, car paint |
| `tools/` | Export from the browser game, scene builder, driving check, pictures |

Map data © OpenStreetMap contributors, Overture Maps Foundation; see [map/README.md](../map/README.md).
