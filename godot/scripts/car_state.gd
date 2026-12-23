class_name CarState
## Where a car is and how it is moving, on the ground plan: x and y here are the world's x and z.
## Heading 0 faces -Z and positive turns left. Everything on wheels is one of these.

const RADIUS := 1.05
const BOUNCE := 0.2

var pos := Vector2.ZERO
var velocity := Vector2.ZERO
var heading := 0.0
## How high it is, and whether that is on a bridge well above the ground (terrain.gd).
var y := 0.0
var high := false
## A car is treated as circles along its length, when cars hit each other.
var circles := PackedFloat32Array([1.3, 0, -1.3])
var half := 2.3 # half its length


static func facing(angle: float) -> Vector2:
	return Vector2(-sin(angle), -cos(angle))


static func heading_to(from: Vector2, to: Vector2) -> float:
	return atan2(from.x - to.x, from.y - to.y)


## Separates two touching cars and shares their momentum. Returns the closing speed, 0 for no hit.
static func collide(a: CarState, b: CarState) -> float:
	if a.pos.distance_squared_to(b.pos) > 100 or absf(a.y - b.y) > Terrain.APART:
		return 0
	var fa := facing(a.heading)
	var fb := facing(b.heading)
	var depth := 0.0
	var way := Vector2.ZERO
	for oa in a.circles:
		for ob in b.circles:
			var between := b.pos + fb * ob - a.pos - fa * oa
			var d := maxf(between.length(), 1e-6)
			if RADIUS * 2 - d > depth:
				depth = RADIUS * 2 - d
				way = between / d
	if depth <= 0:
		return 0
	a.pos -= way * depth / 2
	b.pos += way * depth / 2
	var closing := (a.velocity - b.velocity).dot(way)
	if closing <= 0:
		return 0
	var impulse := closing * (1 + BOUNCE) / 2
	a.velocity -= way * impulse
	b.velocity += way * impulse
	return closing
