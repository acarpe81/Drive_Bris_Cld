# Drive Bristol in Godot

The game in the [Godot](https://godotengine.org) 4.8 engine: Harbourside, Clifton, the Suspension
Bridge and Redland on their real hills, with the police car, the chase, traffic, traffic lights and sound. New work on the game goes here. The three.js browser
game in the rest of this repository is where the streets, buildings and cars are still made:
`tools/export` copies them out of it, so a change to `map/` or `src/world/` shows up here after a
new export.

The street lamps near the player are real lights, the nearest ones with shadows, daylight bounces between the walls
(SDFGI), mist catches the lamps and headlights, and the wet road uses screen-space reflections.

## Build it

You need Node.js 22.12 or newer, Playwright with Chromium, and Godot 4.8 as `godot`.

```sh
npm install
node godot/tools/export/run.mjs                                    # copies the pieces into assets/
godot --headless --path godot --import                             # errors about street.tscn are expected here
godot --headless --path godot --script res://tools/build_street.gd # makes street.tscn
godot --headless --path godot --script res://tools/build_sounds.gd # makes the sounds
godot --path godot                                                 # play
godot --headless --path godot --script res://tools/check.gd # tests the rules and the driving
godot --headless --path godot --export-release Windows build/DriveBristol.exe
```

The last step needs Godot's export templates. Pack the program with `7z a -mx=5`: Godot keeps the shapes of the city as they
are, so that packs to well under half its size, and a zip does not (a file in the project's folder can have 500 MB at most). `assets/` and `street.tscn` are made by these steps, so
they are not in the repository.

The first import takes about five minutes. Trees, lamps and benches are drawn many at a time, a square of the map
at a time, so they are moved by changing the map and not by hand in `street.tscn`.

## Layout

| Path | Holds |
| --- | --- |
| `main.tscn`, `scripts/main.gd` | Evening light, camera, keys, and the order things happen in |
| `scripts/look_around.gd` | Turning the view round the car: the mouse with the right button held, or the right stick of a gamepad. Clicking that stick, or C, looks behind |
| `start_menu.tscn`, `scripts/start_menu.gd`, `areas.gd` | The question of where to start and in which car, and the places there are. `areas/` has their pictures, from `tools/shot.gd` |
| `scripts/car_state.gd`, `handling.gd` | Where a car is, the forces of a crash, and the driving physics |
| `scripts/crumple.gd`, `debris.gd` | The dents in a car and what they do to it; glass, bits and sparks that fly off |
| `scripts/police_car.gd`, `suspect_car.gd`, `car_look.gd` | The two detailed cars and their lights |
| `scripts/chase.gd`, `suspect.gd`, `road_network.gd` | The rules of the chase and the fleeing driver |
| `scripts/traffic_stop.gd`, `guide.gd` | The ANPR stop: finding a wanted car, tailing it and pulling it over; and the way shown through the streets, which the ambulance and the fire engine use too |
| `scripts/pursuit.gd`, `pursuer.gd`, `routes.gd` | A game as the getaway driver: its rules, the police cars that drive themselves, and how they find their way |
| `scripts/fire_game.gd`, `fire_place.gd`, `blaze.gd`, `jet.gd`, `hose.gd`, `firefighter.gd`, `fire_engine.gd`, `fire_station.gd` | The fire engine game; see below |
| `fire_engine/` | The fire engine, made by `tools/fire_engine` |
| `scripts/arrest.gd`, `car_door.gd` | The film of the arrest once the suspect is caught, and doors that open and windows that break |
| `scripts/traffic.gd`, `traffic_car.gd`, `traffic_view.gd` | Everyday cars and the timing of the traffic lights |
| `scripts/people.gd`, `walker.gd`, `people_view.gd` | People on the pavements: what they do, and drawing them |
| `people/` | Their figures and movements, made by `tools/people`, and `people.json` with the colours they wear |
| `scripts/terrain.gd` | How high the ground and the bridges are. Everything moves on a flat plan and asks this for its height |
| `scripts/trees.gd`, `lamps.gd` | Full trees and real lamp lights near the player, simpler ones further off |
| `scripts/walls.gd` | What stops a car: houses, water, trees, garden walls, parked cars, lamp posts |
| `scripts/graphics.gd`, `speed_test.gd`, `deck.gd` | Graphics levels, the test that chooses one, and whether this is a Steam Deck |
| `scripts/pad.gd` | All gamepads read as one, and the names of their buttons |
| `scripts/hud.gd`, `lawn.gd` | The display with its small map, and grass that grows near the player |
| `scripts/helicopter.gd`, `helicopter_model.gd` | The police helicopter, which joins a chase after about a minute: its flying, searchlight and sound, and its shape |
| `scripts/sounds.gd` | Engines, tyres, road, crashes, sirens and horn, and when each is heard |
| `police_car/` | The police car and the picture of its markings, made by `tools/police_car` |
| `scripts/radio.gd`, `radio/` | The police radio: who says what, and when; and the voices, made by `tools/radio` |
| `scripts/music.gd`, `music/` | Which tune plays when, and the tunes, made by `tools/music` |
| `shaders/` | Wet ground, walls with set-back windows and rooms behind the glass, stone trim, hedges, sky, leaves, car paint |
| `photos/` | Photographed brick, stone, tarmac, paving, grass and sky, fetched by `tools/photos/fetch.py` |
| `tools/` | Export from the browser game, scene and sound builders, driving check, pictures |

## Surfaces and streets

Walls, roofs, roads, pavements, stone and the sky are drawn from photographs. They come from
[Poly Haven](https://polyhaven.com) and are CC0, so they are kept in `photos/`. To change one, edit the list in
`tools/photos/fetch.py` and run it (it needs Python with numpy and Pillow). `photos.json` says how many metres each picture
covers and how much to brighten it; `tools/build_street.gd` puts them on.

The painted fronts from `src/look/surfaces.js` still say where the windows and doors are. A second picture,
the mask, says where the bare wall shows, how far each part is set back, and what the owner of the house paints.

These parts are guesses, because the map does not say:

- `tools/export/parking.js` leaves cars along quiet streets without yellow lines, where there is room.
- `tools/export/gardens.js` puts low walls, gate posts and hedges in front of terraces that stand back from the street.
- `SHOPPING` in `tools/export/export.js` lists the streets that have shops on the ground floor.

For pictures by eye, see the notes at the top of `tools/shot.gd`. `walk` in a shot looks from the pavement.

## The ANPR stop

The third choice on the start screen puts the player in the unmarked car. A camera has read the plate of a wanted car a
few streets away, and the player is shown the way to it with lights and siren off.

- The wanted car drives about as one of `traffic.cars`, so it keeps to its lane and stops at the lights. It stays out of
  streets that go through a house by an arch the game does not have, and does not go round a roundabout twice.
- Following it for about 12 seconds checks the plate. Driving on its bumper, the horn, or lights and siren too early wear
  on the driver's nerves, and a driver who has had enough runs.
- Only when the blue lights go on right behind the car does `TrafficStop` draw what the driver does, so nothing gives it
  away: stop at once or after a while, run at once or after a while, stop and then drive off as the officer gets out, or
  drive off while the officer walks up. A little under half give up. Lights before the plate is checked make more of them run.
- A driver who runs becomes the `Suspect` of an ordinary `Chase`, and one who stays gets a calm arrest.

The numbers are at the top of `scripts/traffic_stop.gd`. `police_car/stop.jpg` was made from a picture of both cars.

## How a fleeing driver drives

Every suspect has a manner, drawn from `MANNERS` in `scripts/suspect.gd`: hothead, jumpy, sly or stubborn. It decides how
they mix the `SPELLS`: flat out, brisk, easing off when they think they have got away, and dabs of the brakes. Police close
behind make them push harder.

## The getaway driver

The fourth choice on the start screen puts the player in the red hatchback, with the police after it at once. It has the
police car's handling, but is lighter, so a ram moves it further.

- One police car starts close behind, an unmarked one joins after 25 seconds, a third after 55, and then the helicopter.
- The player gets away after 18 seconds out of every police car's sight. The helicopter does not count as seeing, but it
  tells them where to look, and the bar fills at half the speed. Standing still for 4 seconds with police near ends in the arrest.
- `Pursuit` moves everybody and writes the outcome into the same `Chase` as the other game, so the display, music, radio,
  helicopter and arrest need to know little about it. `chase.getaway` says which game it is.
- A `Pursuer` works the pedals and the wheel of a `PoliceCar`, so the police slide, crash and get stuck like the player.
  It follows the streets (`Routes`) until it is near and has a clear way, and then steers at the car.
- `main.my_car()` is the car that the player drives, in either game.

The numbers above are at the top of `scripts/pursuit.gd` and `pursuer.gd`. `police_car/getaway.jpg` was made with
`tools/shot.gd` and its `getaway`, `tail` and `by`.

## Games with a vehicle of their own

The ambulance is not a police game with another car. It is a `GameMode`: a script that brings a `DrivenCar` as its
`vehicle` and has its own rules, small-map marks, bars and films. To add one, extend both, and list the script in
`StartMenu.CARS`. `main` moves the traffic and the people and asks the mode for the rest. `guide()` draws the way through
the streets on the small map; it keeps to one-way signs and can end in a yard.

## The ambulance

Somebody is hurt or taken ill a few streets away. The player races there, the crew load the patient, and the player
races to the Bristol Royal Infirmary or Southmead Hospital. One bar shows how the patient is.

- `scripts/ambulance_game.gd` has the rules, with the numbers at the top. The bar drops with time, by a pace worked out
  from the length of the way, and with each knock while the patient is on board. When it runs out, another crew or the
  air ambulance takes over, so nobody comes to harm.
- `CASES` in `tools/radio/lines.py` has the patients: what happened, who plays them, what the radio says, and whether they
  need the heart unit (BRI) or the trauma team (Southmead). The others go to the nearer one. Nobody in it is real.
- `scripts/rescue.gd` plays the films. The crew are the officer's figure in green, with clips of the arrest and of walking.
- `scripts/hospital.gd` has the two ways in. The map does not say where ambulances stop, so both places are guesses, and
  the doors and signs are invented.
- `scripts/ambulance.gd` is the ambulance, with its doors, its tail lift and its lights.

It is the kind that the South Western Ambulance Service runs in Bristol: a Mercedes-Benz Sprinter 519 with a box body by
WAS, 6.55 m long. The outside was measured from three photos of such vehicles (`Mercedes_Benz_Sprinter_-_54726436799.jpg`,
`SouthWesternAmbulance.jpg` and `South_Western_Ambulance_Service.jpg` on Wikimedia Commons) with the maker's length,
width and wheelbase. The siren has the tones of the one they are listed with, a Whelen 295. Its plate, its number and the
call sign are invented, and the inside is only roughly like the real one.

It is built by `tools/ambulance`: `van.py` has its shape, `marks.py` its markings, and `build.py` writes
`ambulance/car.glb`, `markings.png` and `stretcher.glb`, in two or three minutes.

```
pip install numpy scipy scikit-image shapely trimesh embreex skia-python pyfqmr pillow
python3 godot/tools/ambulance/build.py
```

`ambulance/ambulance.jpg`, for the start screen, is cut from a picture made with `tools/shot.gd` and `game:ambulance_game`.

## The fire engine

"Fire engine" on the start screen begins in the fire station nearest to the area chosen: Temple Back or Southmead. The
bells go, the doors roll up, and the player races to a fire some streets away, stops within reach of the hose, gets out
with it and puts the fire out before the place is lost.

- `fire_place.gd` finds somewhere to burn: a house, shop, office or warehouse that faces a street, or a car left at the
  roadside. It reads the windows from the walls as they are drawn, so flames come out of real windows.
- `blaze.gd` is how it burns. Each window has a heat that grows, warms the windows round it until they catch, and drops
  under water. The longer and harder it burns, the more is lost. `facade.gdshader` draws the burning rooms and the soot.
- `jet.gd` throws the water. The player looks at a place; the pitch that lands the water there is worked out, and the
  curve is followed until it meets a wall, the ground or the burning car.
- `hose.gd` is a chain of links dragged along the ground, 45 m long at most. `firefighter.gd` walks, turns and leans, and
  holds the camera.
- `fire_station.gd` builds a station on an outline from `street.json` ("stations"): it picks the wall that a fire engine
  gets out of best, and makes doors, a hall and forecourt lights there. The stations stand in every game.
- `fire_engine.gd` weighs 13.5 tonnes. `Handling.carry` gives it less pull and grip than the police car, and `fastest`
  a governor.

The tank holds 1,800 litres and the jet uses 15 a second; after 35 seconds the crew has joined a hydrant. The time to
beat is the length of the way at 10.6 m/s, and 12 seconds more. These numbers are at the top of `fire_game.gd` and
`blaze.gd`.

The engine is Avon Fire & Rescue Service's own type: a Volvo FL with a body by Emergency One, in service since 2021 and with
1,800 litres of water (Bath Echo, 10 May 2021). Its shape and markings were measured from
photographs of WU21 LYC, the engine of Temple fire station, such as
[this one](https://commons.wikimedia.org/wiki/File:Avon_Fire_%26_Rescue_WU21_LYC_Volvo_Emergency_One_FL_-_DSC_9148.jpg); no photograph is
in the game. The star on its doors is a simple one, not the brigade's crest. Temple fire station follows photographs too, but
has four doors where the real one has five, and Southmead's has the same look without a source.

Its wail and yelp were measured from a recording of a Buckinghamshire fire engine, its two-tone from another British one, and
its air horn from two lorries'; `tools/build_sounds.gd` names them. Which siren Avon's engines carry is
not published anywhere that we found.

```sh
python3 godot/tools/fire_engine/build.py   # makes fire_engine/engine.glb and markings.png
```

The firefighter is one of the people of `tools/people`.

## Steam Deck

On a Deck (`scripts/deck.gd` says how the game knows) the words are larger, name the Deck's buttons, and there are graphics
levels of its own in `scripts/graphics.gd`. L1 and R1 on the start screen change the level. A gamepad's buttons are always read
through `Pad`, because the Deck's own controls take a number too. `SteamDeck=1` in the environment tries all this on another computer.

```sh
godot/tools/deck/pack.sh # makes build/DriveBristol-SteamDeck.tar.xz
```

That download has the Linux and the Windows version, which share one file with the city. Y on the start screen, or V, runs a
speed test (`scripts/speed_test.gd`), to compare the two and to choose a level. `tools/deck/READ-ME.txt` tells the player how to install it.

What costs most is drawing shapes again for shadows. The police car has some 280,000 triangles that cast them, and each blue light
draws them six times, so on the Deck the detailed cars cast the shadows of plain boxes (`CarLook.throw_shadow`).

## The people

`people/*.glb` are kept in the repository, so they only need making again after a change to `tools/people`:

```sh
pip install bpy==5.3.1 scipy
python3 godot/tools/people/build.py path/to/makehuman/makehuman/data path/to/mpfb2/src/mpfb/data/rigs/standard
```

The bodies are shaped from the base figure of [MakeHuman](https://github.com/makehumancommunity/makehuman)
and its bone weights from [MPFB](https://github.com/makehumancommunity/mpfb2), both CC0. Clothes, hair, bags
and every movement are worked out by the scripts there. `cast.py` says who there is and what they wear. The
export (`tools/export/walks.js`) finds the pavements, footpaths and places to cross.

If GitHub is out of reach, the extension MPFB from extensions.blender.org holds the same data in its `data` folder, with
the targets packed by gzip. Give names after the two folders to make only those people again, such as `officer suspect`.

## The arrest

Once the suspect is caught, both cars stop, and an officer gets out, breaks the driver's window, drags the driver out
and handcuffs them. Enter skips it.

- `tools/people/arrest.py` works out the movements of both people on one clock, in the measure of the suspect's car, so that
  hands, door and window meet. `EVENTS` there says when each thing happens, and `people.json` carries that to the game.
- `scripts/arrest.gd` looks for room beside the driver's door. Without any it uses the other door, with everything drawn
  the other way round, or moves the cars a little behind a cut. It also finds the officer's way round the cars, and picks camera
  places that nothing blocks.
- `scripts/car_door.gd` cuts the door out of the finished model when the game loads, along an outline given in
  `suspect_car.gd` and `police_car.gd`. After a change to the shape of either car, look at those outlines again.

## Driving

`scripts/handling.gd` drives every vehicle that the player can have, and the police cars that chase the getaway driver. The
numbers are at its top. They are for the police car; `carry` gives a heavier vehicle its share of them, in `ambulance.gd` and
`fire_engine.gd`.

| | 0 to 60 mph | 50 mph to a stop | Most pull in a bend at 30 mph |
| --- | --- | --- | --- |
| Police and getaway cars | 4.0 s | 11 m | 1.4 g |
| Ambulance | 4.9 s | 12 m | 1.2 g |
| Fire engine | 9.0 s | 26 m | 1.0 g |

- This is livelier than real, on purpose. The brakes stop the car harder than its tyres could (`BRAKE_BITE`), and use only part
  of their grip (`BRAKE_SHARE`), so that it still turns under full braking.
- The weight moves onto the front wheels under braking and onto the back ones when pulling away (`LEAN`), and with it the grip.
- `CarLook.pose` rocks the body on its springs. That is only for the eye.
- A suspect who drives himself has his own numbers, in `suspect.gd`, and so do the officers in `pursuer.gd`. Change them along
  with the police car's, or chases become too easy or too hard. The same goes for `PACE` in `ambulance_game.gd` and `fire_game.gd`.

## Crashes

- `CarState.collide` and `hit_wall` treat a car as a box with a weight. A blow away from its middle turns it, both cars
  feel the same force, so a small car comes off worse than a bus, and gentle bumps bounce while hard ones do not.
- `scripts/crumple.gd` turns the speed that a car loses into dents. The depth grows evenly with that speed, a rule from
  crash investigation (Campbell, 1974); `DEPTH` and `LEAST` say how fast. A lamp post sinks in deeper than a wall,
  the ends of a car fold up, and the cabin holds.
- The dents are kept in a loose grid of points through the car. `shaders/crumple.gdshaderinc` bends every part of the
  model along with it, adds the creases, and shows bare metal and cracked glass. A new part of a car needs one of the
  shaders that include it, or `CarLook` will leave it where it was.
- `Handling.feel` says what the damage does: less power, pulling to the damaged side and less grip. The car can always
  be driven. R mends it.

## The police car

A Volvo XC60 as British forces run them, measured from photographs: marked, or unmarked in midnight blue. It has no
maker's name or badge, and its force and number plates are invented. `car.glb` holds both cars: what only one of them
has is under `Marked` or `Unmarked`, and `use_car` in `scripts/police_car.gd` keeps one of the two. `marked.jpg` and
`unmarked.jpg` are the start screen's pictures, cut from pictures made with `tools/shot.gd`.

The unmarked car's lamps are behind the grille, the vents and the windows, beside the rear plate, and in its ordinary
main beams and tail lamps, with a sign that says POLICE in the back window. Where exactly they sit is a guess.

`police_car/car.glb` and `markings.png` are kept in the repository, so they only need making again
after a change to `tools/police_car`, which takes about half a minute:

```sh
pip install numpy scipy scikit-image shapely trimesh embreex skia-python pyfqmr pillow
python3 godot/tools/police_car/build.py 0.011
godot --headless --path godot --import
```

| File | Makes |
| --- | --- |
| `shape.py` | The bodywork as one solid, described by its outlines from the side, the front and above |
| `body.py` | Cuts that solid into panels, windows, lamps, grille and joints |
| `parts.py`, `officer.py` | Wheels, light bar, lamps shown and hidden, plates and inside; the officer driving, who is one of the people in `people/` |
| `livery.py` | The chequers, stripes, crest and lettering |
| `mesh.py`, `build.py` | Shared shapes; colours, soft shadows in the corners, and the finished files |

`scripts/car_look.gd` gives the model its paint, glass and lamps, which it finds by the names of their materials.

## The music

The tunes in `music/` were written for the game and are worked out from sums by `tools/music`, so there are
no recordings or samples to license. They are kept in the repository, and only need making again after a change there:

```sh
pip install numpy scipy # and ffmpeg with libvorbis
python3 godot/tools/music/build.py              # all of them, about a minute
python3 godot/tools/music/build.py harbour_fog  # or by name
```

`synth.py` has the instruments and effects, and `tunes.py` the notes. A chase's tune plays its opening once and then
goes round; `music/loops.json` says where to, in seconds.

## The police radio

Control and four officers of the invented Harbourside Constabulary talk while you drive, and in a chase the player's
officer (HB47) says which street the suspect is on. Each chase has a suspect with a story of their own, also when the
player is the getaway driver: control says who it is and what they did as the chase is called in, more comes out at 24
and 44 seconds, and there is an ending for an arrest and for an escape. The helicopter's crew (HB99) take over when the
player has lost it. The voices are synthetic, made with
[Kokoro](https://github.com/hexgrad/kokoro) (Apache 2.0), so nobody was recorded. `radio/voices.bin` holds all the
clips and `radio/radio.json` says what is in it. They are kept in the repository, and only need making again after a
change to `tools/radio` or to the names of the streets. It needs `assets/` from the steps above, and `kokoro-v1.0.onnx` and
`voices-v1.0.bin` from the [kokoro-onnx releases](https://github.com/thewh1teagle/kokoro-onnx/releases/tag/model-files-v1.0):

```sh
pip install kokoro-onnx scipy # and ffmpeg with libspeex and libvorbis
python3 godot/tools/radio/build.py path/to/models              # everything, about ten minutes the first time
python3 godot/tools/radio/build.py path/to/models --new         # only lines that have no clip yet
python3 godot/tools/radio/build.py path/to/models "Park Street" # only try out the lines with these words
```

`lines.py` has who speaks and everything they say. To add a suspect, add one to its `STORIES`; all of them are
invented. `accent.py` gives them a Bristol accent, mainly by sounding the r in words like "park" and "harbour".
`build.py` speaks the lines and makes them sound as if they came over a police radio.

Map data © OpenStreetMap contributors, Overture Maps Foundation, Environment Agency; see [map/README.md](../map/README.md).
