class_name FirePlace
## Somewhere that burns: the windows of a house, shop or block of flats that faces a street, or a car left at the
## roadside. The windows are read from the walls as they are drawn, so that the flames come out of them.

const BAY := 3.0 # metres of wall for each window, before the wall is stretched to fit (src/look/surfaces.js)
const HIGHEST := 14.0 # metres up that the hose is still sure to reach
const MOST := 7 # windows, at most
const FEWEST := 4
const CAR_KINDS := ["hatch", "suv", "van"]
const GOTHIC := "6" # church walls have other windows
const NAMES := {"0": "a house", "1": "a town house", "2": "a house", "3": "a warehouse", "4": "an office block", "5": "an office block", "7": "an old inn", "8": "a house", "9": "a house"}

## Somewhere that can catch fire.
class Seat:
	var at: Vector3
	var out: Vector3 # the way that the flames come out
	var size := 1.0


var what := "" # as the call-out says it: "a house"
var road := "" # the name of the street
var stop := Vector2.ZERO # on the street, in front of it
var stop_heading := 0.0
var middle := Vector3.ZERO # of what burns
var out := Vector2.ZERO # from the wall towards the street
var top := 0.0 # height of the roof
var wall := PackedVector2Array() # the two ends of the wall
var seats: Array[Seat] = []
var car: TrafficCar # if it is a car that burns
var from := 0 # the point on `routes` nearest to it


## Looks for a fire that is some way along the streets from `at`. `names` gives a street's name for a place on it.
static func find(main: Node3D, routes: Routes, at: Vector2, least: float, most: float, chance: RandomNumberGenerator, cars := true) -> FirePlace:
	var burns_car := cars and chance.randf() < 0.22
	for id in routes.around(at, least, most, chance, 60):
		var found := _car_at(main, routes, id, chance) if burns_car else _house_at(main, routes, id, chance)
		if found:
			found.from = id
			return found
	return null


static func _along(routes: Routes, id: int) -> Vector2:
	var next := routes.graph.get_point_connections(id)
	return (routes.place(next[0]) - routes.place(id)).normalized() if next else Vector2.ZERO


static func _car_at(main: Node3D, routes: Routes, id: int, chance: RandomNumberGenerator) -> FirePlace:
	var name: String = main.hud.street_at(routes.place(id))
	var way := _along(routes, id)
	if name == "" or way == Vector2.ZERO or routes.graph.get_point_connections(id).size() != 2:
		return null
	var ground := Terrain.ground(routes.place(id))
	if absf(routes.height(id) - ground) > 0.5: # not on a bridge
		return null
	var it := FirePlace.new()
	it.what = "a car"
	it.road = name
	it.stop = routes.place(id)
	it.stop_heading = CarState.heading_to(Vector2.ZERO, way)
	var left := Vector2(way.y, -way.x)
	it.car = TrafficCar.new()
	var sort: String = CAR_KINDS[chance.randi() % CAR_KINDS.size()]
	it.car.kind = Traffic.KINDS.filter(func(k: Dictionary) -> bool: return k.name == sort)[0]
	it.car.half = it.car.kind.half
	it.car.wide = it.car.kind.wide
	it.car.mass = it.car.kind.mass
	it.car.pos = it.stop + left * 1.9
	it.car.heading = it.stop_heading + chance.randf_range(-0.25, 0.25)
	if not _has_room(main, it.stop, it.car):
		return null
	Terrain.settle(it.car)
	it.out = -left
	it.middle = Vector3(it.car.pos.x, it.car.y + 0.9, it.car.pos.y)
	it.top = it.car.y + it.car.kind.high
	var half: float = it.car.kind.half
	var high: float = it.car.kind.high
	var stance := Terrain.stance(it.car.pos, it.car.heading, it.car.y, half * 0.62, 0.8)
	for place: Array in [[Vector3(0, high * 0.6, -half * 0.72), Vector3.UP, 1.1], [Vector3(-0.45, high * 0.8, -0.1), Vector3(-0.5, 1, 0), 0.9],
			[Vector3(0.45, high * 0.8, 0.3), Vector3(0.5, 1, 0), 0.9], [Vector3(0, high * 0.72, half * 0.75), Vector3(0, 1, 0.5), 0.9]]:
		var seat := Seat.new()
		seat.at = stance * place[0]
		seat.out = (stance.basis * place[1]).normalized()
		seat.size = place[2]
		it.seats.append(seat)
	return it


## Whether a car stands clear of walls, railings and lamp posts, and can be seen from the street.
static func _has_room(main: Node3D, from: Vector2, it: TrafficCar) -> bool:
	var ahead := CarState.facing(it.heading) * (it.half + 0.4)
	var side := Vector2(-ahead.y, ahead.x).normalized() * (it.wide + 0.4)
	var corners := [it.pos + ahead + side, it.pos + ahead - side, it.pos - ahead - side, it.pos - ahead + side]
	for i in 4:
		for line: Array in [[from, corners[i]], [corners[i], corners[(i + 1) % 4]], [it.pos, corners[i]]]:
			if not main._look(line[0], line[1], Walls.HOUSES | Walls.RAILS | Walls.THINGS | Walls.LAMPS).is_empty():
				return false
	return true


static func _house_at(main: Node3D, routes: Routes, id: int, chance: RandomNumberGenerator) -> FirePlace:
	var here := routes.place(id)
	var name: String = main.hud.street_at(here)
	if name == "" or absf(routes.height(id) - Terrain.ground(here)) > 0.5:
		return null
	var best := {}
	for house: Dictionary in main.street.walls:
		var ring: Array = house.outer
		if absf(ring[0][0] - here.x) > 45 or absf(ring[0][1] - here.y) > 45:
			continue
		for i in ring.size():
			var a := Vector2(ring[i][0], ring[i][1])
			var b := Vector2(ring[(i + 1) % ring.size()][0], ring[(i + 1) % ring.size()][1])
			var long := a.distance_to(b)
			if long < 5.5 or long > 45:
				continue
			var facing := Vector2(a.y - b.y, b.x - a.x) / long
			var towards := here - (a + b) / 2
			var far := towards.dot(facing)
			# It faces the street from across a pavement or a small garden.
			if far < 4.5 or far > 17 or absf(towards.dot((b - a) / long)) > long / 2:
				continue
			var worth := long + chance.randf() * 14 - far
			if best.is_empty() or worth > best.worth:
				best = {"worth": worth, "a": a, "b": b, "out": facing}
	if best.is_empty():
		return null
	var face: Vector2 = (best.a + best.b) / 2 + best.out * 0.4
	if not main.clear_view(here, face):
		return null
	var it := FirePlace.new()
	it.wall = PackedVector2Array([best.a, best.b])
	it.out = best.out
	if not it._read_windows(main.get_node("Street/Buildings"), chance):
		return null
	it.road = name
	it.stop = here
	var way := _along(routes, id)
	it.stop_heading = CarState.heading_to(Vector2.ZERO, way)
	return it


## Finds this wall among those that are drawn, and the windows in it.
func _read_windows(buildings: Node, chance: RandomNumberGenerator) -> bool:
	var strips: Array[Dictionary] = []
	for mesh: MeshInstance3D in buildings.get_children():
		var kind := String(mesh.name)
		if not kind.begins_with("facade") or not _reaches(mesh.get_aabb(), mesh.position):
			continue
		_find_strips(mesh, kind, strips)
	if strips.is_empty():
		return false
	var windows: Array[Seat] = []
	var bottom := INF
	top = -INF
	for strip in strips:
		top = maxf(top, strip.high)
		if strip.kind.get_slice("_", 2).begins_with("ground"):
			bottom = minf(bottom, strip.low)
	if bottom == INF:
		return false
	var shop := false
	for strip in strips:
		var style: String = strip.kind.get_slice("_", 1)
		if style == GOTHIC:
			return false
		var on_ground: bool = strip.kind.get_slice("_", 2).begins_with("ground")
		if on_ground and style == "1":
			shop = true
		elif not on_ground:
			what = NAMES.get(style, "a house")
		var storeys := roundi((strip.v1 - strip.v0) / BAY)
		var bays := roundi(absf(strip.u1 - strip.u0) / BAY)
		for storey in storeys:
			for bay in bays:
				var seat := Seat.new()
				var y := lerpf(strip.low, strip.high, (storey + (0.55 if on_ground else 0.53)) / storeys)
				if y - bottom > HIGHEST:
					continue
				var flat := wall[0].lerp(wall[1], (bay + 0.5) / bays)
				seat.at = Vector3(flat.x, y, flat.y) + Vector3(out.x, 0, out.y) * 0.05
				seat.out = Vector3(out.x, 0, out.y)
				seat.size = 1.0
				windows.append(seat)
	if windows.size() < FEWEST:
		return false
	if shop:
		what = "a flat over a shop"
	elif top - bottom > 15:
		what = "a block of flats"
	# It began in one room, not at street level if there is another, and spreads to those next to it.
	var upstairs := windows.filter(func(w: Seat) -> bool: return w.at.y - bottom > 3.4)
	if upstairs.is_empty():
		return false
	var first: Seat = upstairs[0]
	var centre := (wall[0] + wall[1]) / 2
	var nearest := INF
	for w: Seat in upstairs:
		var off := Vector2(w.at.x, w.at.z).distance_to(centre) + chance.randf() * 5
		if off < nearest:
			nearest = off
			first = w
	windows.sort_custom(func(a: Seat, b: Seat) -> bool: return a.at.distance_squared_to(first.at) < b.at.distance_squared_to(first.at))
	seats = windows.slice(0, MOST)
	middle = Vector3.ZERO
	for seat in seats:
		middle += seat.at / seats.size()
	return true


func _reaches(box: AABB, moved: Vector3) -> bool:
	for p in wall:
		var x := p.x - moved.x
		var z := p.y - moved.z
		if x < box.position.x - 0.1 or x > box.end.x + 0.1 or z < box.position.z - 0.1 or z > box.end.z + 0.1:
			return false
	return true


## The pieces of the wall, one above the other: how high each goes, and which part of the picture is on it.
func _find_strips(mesh: MeshInstance3D, kind: String, strips: Array[Dictionary]) -> void:
	var arrays := mesh.mesh.surface_get_arrays(0)
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var index: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var moved := Vector2(mesh.position.x, mesh.position.z)
	var ends := PackedVector2Array([wall[0] - moved, wall[1] - moved])
	# Which end of the wall each corner stands at: 1, 2, or 0 for neither.
	var stands := PackedByteArray()
	stands.resize(points.size())
	for i in points.size():
		var flat := Vector2(points[i].x, points[i].z)
		stands[i] = 1 if flat.distance_squared_to(ends[0]) < 0.004 else 2 if flat.distance_squared_to(ends[1]) < 0.004 else 0
	for n in range(0, index.size(), 3):
		var a := index[n]
		var b := index[n + 1]
		var c := index[n + 2]
		if stands[a] == 0 or stands[b] == 0 or stands[c] == 0 or (stands[a] == stands[b] and stands[b] == stands[c]):
			continue
		if normals[a].x * out.x + normals[a].z * out.y < 0.9: # the wall of the house next door
			continue
		var low := minf(points[a].y, minf(points[b].y, points[c].y)) + mesh.position.y
		var strip := {"kind": kind.get_slice("~", 0), "low": low, "high": low, "v0": INF, "v1": -INF, "u0": 0.0, "u1": 0.0}
		for i: int in [a, b, c]:
			strip.high = maxf(strip.high, points[i].y + mesh.position.y)
			strip.v0 = minf(strip.v0, uvs[i].y)
			strip.v1 = maxf(strip.v1, uvs[i].y)
			strip["u%d" % (stands[i] - 1)] = uvs[i].x
		# Not the footing below the ground floor, and each piece only once, as it is two triangles.
		if strip.v1 < 0.5 or strips.any(func(s: Dictionary) -> bool: return absf(s.low - low) < 0.01 and s.kind == strip.kind):
			continue
		strips.append(strip)
