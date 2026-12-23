class_name Terrain
## How high the ground is, from street.json and the measured heights in ground.bin, and how high the bridges
## over it are. Everything drives and walks on a flat plan, as on a map, and asks here how high that is.

const CELL := 20.0
const EDGE := 1.9 # metres past the side of a bridge's road that still count as on it
const HIGH := 1.2 # on a bridge this far above the ground, only its own sides stop a car
const STEP_UP := 1.0 # metres up or down that still count as the same place to stand
const APART := 3.0 # two things this far apart in height cannot touch

static var step := 5.0
static var across := 2
static var down := 2
static var corner := Vector2.ZERO
static var heights := PackedFloat32Array([0, 0, 0, 0])
# Each piece of a bridge: where it starts and ends, the height there, and half its width.
static var starts := PackedVector2Array()
static var ends := PackedVector2Array()
static var rises := PackedVector2Array()
static var halves := PackedFloat32Array()
static var cells: Dictionary[Vector2i, PackedInt32Array] = {}


static func read(street: Dictionary) -> void:
	step = street.ground.step
	across = int(street.ground.across)
	down = int(street.ground.down)
	corner = Vector2(street.bounds.minX, street.bounds.minZ)
	var bytes := FileAccess.get_file_as_bytes("res://assets/ground.bin")
	heights.resize(across * down)
	for i in heights.size():
		heights[i] = bytes.decode_s16(i * 2) * street.ground.metres
	for list: Variant in [starts, ends, rises, halves, cells]:
		list.clear()
	for deck: Dictionary in street.decks:
		for i in range(1, deck.points.size()):
			var a := Vector2(deck.points[i - 1][0], deck.points[i - 1][1])
			var b := Vector2(deck.points[i][0], deck.points[i][1])
			starts.append(a)
			ends.append(b)
			rises.append(Vector2(deck.heights[i - 1], deck.heights[i]))
			halves.append(deck.width / 2 + EDGE)
			var reach := Vector2.ONE * halves[-1]
			var from := Vector2i(((a.min(b) - reach) / CELL).floor())
			var to := Vector2i(((a.max(b) + reach) / CELL).floor())
			for x in range(from.x, to.x + 1):
				for y in range(from.y, to.y + 1):
					var cell := Vector2i(x, y)
					if not cells.has(cell):
						cells[cell] = PackedInt32Array()
					cells[cell].append(starts.size() - 1)


## The height of the ground itself. Each square of the grid is two flat triangles.
static func ground(at: Vector2) -> float:
	var u := clampf((at.x - corner.x) / step, 0, across - 1.001)
	var v := clampf((at.y - corner.y) / step, 0, down - 1.001)
	var i := int(u)
	var j := int(v)
	var s := u - i
	var t := v - j
	var n := j * across + i
	var a := heights[n]
	var d := heights[n + across + 1]
	if s > t:
		var b := heights[n + 1]
		return a + (b - a) * s + (d - b) * t
	var c := heights[n + across]
	return a + (d - c) * s + (c - a) * t


## The height of whatever there is to stand on nearest to a height: the ground, or a bridge.
static func surface(at: Vector2, near: float) -> float:
	var best := ground(at)
	var pieces: PackedInt32Array = cells.get(Vector2i((at / CELL).floor()), PackedInt32Array())
	for i in pieces:
		var way := ends[i] - starts[i]
		var along := (at - starts[i]).dot(way) / way.length_squared()
		if along < -0.02 or along > 1.02 or at.distance_to(starts[i] + way * along) > halves[i]:
			continue
		var y := lerpf(rises[i].x, rises[i].y, along)
		# Where a bridge leaves the hill, stay on the upper of the two.
		var both := absf(y - near) < STEP_UP and absf(best - near) < STEP_UP
		if y > best if both else absf(y - near) < absf(best - near):
			best = y
	return best


## Puts a car or a person on the surface nearest to where they were.
static func settle(state: CarState) -> void:
	state.y = surface(state.pos, state.y)
	state.high = state.y - ground(state.pos) > HIGH


static func at(place: Vector2, near: float) -> Vector3:
	return Vector3(place.x, surface(place, near), place.y)


## How something with wheels stands on the slope, facing a heading: x to its right and -z ahead.
static func stance(place: Vector2, heading: float, y: float, long: float, wide: float) -> Transform3D:
	var ahead := Vector2(-sin(heading), -cos(heading))
	var right := Vector2(cos(heading), -sin(heading))
	var front := surface(place + ahead * long, y)
	var back := surface(place - ahead * long, y)
	var forward := Vector3(ahead.x * long * 2, front - back, ahead.y * long * 2).normalized()
	var side := Vector3(right.x * wide * 2, surface(place + right * wide, y) - surface(place - right * wide, y), right.y * wide * 2)
	var up := side.cross(forward).normalized()
	return Transform3D(Basis(forward.cross(up), up, -forward), Vector3(place.x, (front + back) / 2, place.y))
