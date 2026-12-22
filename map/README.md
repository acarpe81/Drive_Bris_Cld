# Map data

Turns [OpenStreetMap](https://www.openstreetmap.org) data into map files the game loads.

| Path | Holds |
| --- | --- |
| `area.json` | The box of Bristol to use |
| `extract.mjs` | Cuts that box out of an OpenStreetMap download |
| `convert.mjs` | Turns the box into a game map |
| `build.mjs` | Runs both and writes the file in `data/` |
| `data/harbourside.json` | Bristol Harbourside, made by `npm run map` |
| `data/sample.json` | A small **made-up** town for tests. It is not Bristol |
| `sample/` | The script and input that make the sample |
| `view.html` | A plain view of a map, for checking it by eye |

To rebuild Harbourside, download `bristol-latest.osm.pbf` (about 13 MB) from
[Geofabrik](https://download.geofabrik.de/europe/united-kingdom/england/bristol.html), then:

```sh
npm run map -- path/to/bristol-latest.osm.pbf
npm run map:sample  # rebuilds the made-up sample
npm run dev         # then open /map/view.html or /map/view.html?map=sample
```

In the game, use `loadMap('harbourside')` from `src/world/loadMap.js`.

## Format

Distances are metres from the centre of the area. `x` grows east and `z` grows south, matching
the game's axes. Every point is `[x, z]`. The map is flat: there are no ground heights.

| Field | Meaning |
| --- | --- |
| `format`, `version` | `drive-bristol-map`, `1` |
| `madeUp` | `true` when the data is not a real place |
| `attribution` | `text`, `url` and `licence`. **Show the text on screen wherever the map is used** |
| `dataTimestamp` | How recent the OpenStreetMap data is |
| `origin` | Latitude and longitude of `[0, 0]` |
| `bounds` | `minX`, `minZ`, `maxX`, `maxZ`. Everything is cut to fit |
| `nodes` | Where road pieces meet or end: `x`, `z`, and `edge`, true where the area cuts a road |
| `roads` | Road pieces, see below |
| `water`, `buildings` | Shapes: an `outer` ring and `holes`. The last point is not a repeat of the first |

Roads are split at junctions, so `roads` and `nodes` form a graph for route finding:

| Road field | Meaning |
| --- | --- |
| `from`, `to` | Positions in `nodes` |
| `points` | The centre line, from `from` to `to` |
| `width`, `lanes`, `speedMph` | `lanes` is `null` when unknown |
| `oneway` | `true` when traffic runs only from `from` to `to` |
| `cars` | `open`, `restricted` (private or buses only) or `none` (pedestrian street) |
| `bridge`, `tunnel`, `layer` | Bridges cross water, so check roads before stopping a car at a water edge |
| `name`, `ref`, `class`, `osm` | From OpenStreetMap |

Footpaths, cycle paths and steps are left out.

Some roads pass through building outlines, where the real road uses an archway or a covered yard.
A few small lanes and about 40 service roads do this in Harbourside. Buildings are drawn from the
ground up, so a car would hit them there. No street on the Queen Square loop is affected.

## Guesses

`guessed` on each road and building lists the values that OpenStreetMap did not give:

- `width`: lanes × 3.2 m, or else a typical width for the class of road.
- `speedMph`: 20 mph.
- `height`: storeys × 3 m + 1 m, or else 9 m.

## Licence

`data/harbourside.json` is made from OpenStreetMap data, © OpenStreetMap contributors, and is
available under the [Open Database Licence](https://opendatacommons.org/licenses/odbl/1-0/). See
<https://www.openstreetmap.org/copyright>. The game must show “© OpenStreetMap contributors” with
that link. The made-up sample contains no OpenStreetMap data.
