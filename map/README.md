# Map data

Turns [OpenStreetMap](https://www.openstreetmap.org) data into map files the game loads.

| Path | Holds |
| --- | --- |
| `area.json` | The box of Bristol to use |
| `extract.mjs` | Cuts that box out of an OpenStreetMap download |
| `convert.mjs` | Turns the box into a game map |
| `build.mjs` | Runs both and writes the file in `data/` |
| `detail.mjs` | Adds what stands between the buildings |
| `data/harbourside.json` | Bristol Harbourside, made by `npm run map` |
| `data/harbourside-detail.json` | Its trees, grass and street furniture, made by `npm run map:detail` |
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

The detail comes from [Overture Maps](https://overturemaps.org), which republishes OpenStreetMap and
adds building heights from other sources. To rebuild it, install its
[download tool](https://docs.overturemaps.org/getting-data/overturemaps-py/) and run:

```sh
mkdir -p overture
for type in land land_use infrastructure segment building building_part; do
  overturemaps download --bbox=-2.614,51.445,-2.588,51.456 -f geojson --type=$type -o overture/$type.geojson
done
npm run map:detail -- overture
```

The file in the repository uses release 2026-12-16.0.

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

## Detail

`map.detail` holds these, in the same metres. Shapes have `outer` and `holes`, as above.

| Field | Meaning |
| --- | --- |
| `grass`, `planting`, `pathAreas`, `carParks`, `piers` | Shapes on the ground |
| `paths`, `footbridges`, `walls`, `fences` | Lines |
| `trees`, `lamps`, `benches`, `bins`, `bollards`, `postBoxes`, `busStops`, `signals`, `bikeStands` | Places |
| `guessedTrees` | Trees made up by `detail.mjs` to finish the rows in Queen Square, where the map has gaps |
| `buildings` | Better `height`, `kind`, `roof`, `material` and `parts` for a building, by its `osm` id |

## Guesses

`guessed` on each road and building lists the values that OpenStreetMap did not give:

- `width`: lanes × 3.2 m, or else a typical width for the class of road.
- `speedMph`: 20 mph.
- `height`: storeys × 3 m + 1 m, or else 9 m.

## Licence

`data/harbourside.json` and `data/harbourside-detail.json` are made from OpenStreetMap data, © OpenStreetMap contributors, and are
available under the [Open Database Licence](https://opendatacommons.org/licenses/odbl/1-0/). The detail file also uses data from the Overture
Maps Foundation. See
<https://www.openstreetmap.org/copyright>. The game must show “© OpenStreetMap contributors” with
that link. The made-up sample contains no OpenStreetMap data.
