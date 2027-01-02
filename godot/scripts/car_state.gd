class_name CarState
## Where a car is and how it is moving, on the ground plan: x and y here are the world's x and z.
## Heading 0 faces -Z and positive turns left. Everything on wheels is one of these.
## Crashes are worked out here too. Cars are boxes with a weight, hit each other at a point, and are turned by
## it as well as pushed.

const SPRINGY := 0.3 # share of the closing speed that a gentle bump gives back
const SPRINGY_UNTIL := 5.0 # m/s: faster than about this, the metal folds instead
const METAL_GRIP := 0.3 # friction between two cars, or a car and a wall
const LEAST_WIDTH := 0.35 # metres: a corner sinks in at least this wide

var pos := Vector2.ZERO
var velocity := Vector2.ZERO
var heading := 0.0
var yaw_rate := 0.0 # radians a second
## How high it is, and whether that is on a bridge well above the ground (terrain.gd).
var y := 0.0
var high := false
var half := 2.3 # half its length
var wide := 0.95 # half its width
var mass := 1500.0
## The shape its bodywork has been knocked into, or null for a car that cannot be damaged, or has not been yet.
var crumple: Crumple
var rubbed := 0.0 # seconds of scraping along something since the paint last suffered
## Where another car last ran into it, and which way that pushed it: both as metres to its right and ahead.
var touched := Vector2.ZERO
var shoved := Vector2.ZERO


static func facing(angle: float) -> Vector2:
	return Vector2(-sin(angle), -cos(angle))


static func heading_to(from: Vector2, to: Vector2) -> float:
	return atan2(from.x - to.x, from.y - to.y)


## How a point at `arm` from the middle moves for each radian the car turns.
static func turned(arm: Vector2) -> Vector2:
	return Vector2(arm.y, -arm.x)


## How far its bodywork now reaches ahead of the middle, and behind it.
func nose() -> float:
	return half - (crumple.nose if crumple else 0.0)


func tail() -> float:
	return half - (crumple.tail if crumple else 0.0)


## How hard it is to spin.
func inertia() -> float:
	return mass * (half * half + wide * wide) / 3


func corners() -> PackedVector2Array:
	var ahead := facing(heading)
	var right := Vector2(-ahead.y, ahead.x) * wide
	var front := pos + ahead * nose()
	var back := pos - ahead * tail()
	return PackedVector2Array([front - right, front + right, back + right, back - right])


## A place on the map as metres to the car's right and ahead of its middle.
func inside(at: Vector2) -> Vector2:
	var ahead := facing(heading)
	return Vector2((at - pos).dot(Vector2(-ahead.y, ahead.x)), (at - pos).dot(ahead))


## The speed that a crash gives back, as a share of the closing speed.
static func bounce(closing: float) -> float:
	return 0.03 + SPRINGY * exp(-closing / SPRINGY_UNTIL)


## The bodywork takes a blow: where on the map, which way it pushes, how much speed the car loses to it in m/s, and
## how concentrated it is, 1 for a whole side. Returns how much shorter the car became, in metres.
func struck(at: Vector2, way: Vector2, lost: float, sharp := 1.0) -> float:
	if crumple == null or lost < Crumple.LEAST:
		return 0
	var was := half * 2 - crumple.nose - crumple.tail
	var place := inside(at)
	var ahead := facing(heading)
	crumple.press(Vector2(place.x, -place.y), Vector2(way.dot(Vector2(-ahead.y, ahead.x)), -way.dot(ahead)), lost, sharp, pos, heading, y)
	return maxf(0, was - (half * 2 - crumple.nose - crumple.tail))


## Separates two touching cars and shares their momentum and spin. Returns the closing speed, 0 for no hit.
static func collide(a: CarState, b: CarState) -> float:
	if a.pos.distance_squared_to(b.pos) > (a.half + b.half + 2) ** 2 or absf(a.y - b.y) > Terrain.APART:
		return 0
	var one := a.corners()
	var other := b.corners()
	# The way out that is shortest, among the directions of the four pairs of sides.
	var depth := INF
	var way := Vector2.ZERO
	for angle: float in [a.heading, a.heading + PI / 2, b.heading, b.heading + PI / 2]:
		var axis := facing(angle)
		var mine := _span(one, axis)
		var theirs := _span(other, axis)
		var ahead := mine.y - theirs.x # overlap if b is further along the axis
		var behind := theirs.y - mine.x
		if ahead <= 0 or behind <= 0:
			return 0
		if minf(ahead, behind) < depth - 0.001:
			depth = minf(ahead, behind)
			way = axis if ahead < behind else -axis
	var shared := Geometry2D.intersect_polygons(one, other)
	if shared.is_empty():
		return 0
	var at := Vector2.ZERO
	for p in shared[0]:
		at += p / shared[0].size()
	var across := _span(shared[0], Vector2(-way.y, way.x))
	var total := a.mass + b.mass
	a.pos -= way * depth * b.mass / total
	b.pos += way * depth * a.mass / total

	var arm_a := turned(at - a.pos)
	var arm_b := turned(at - b.pos)
	var meeting := a.velocity + arm_a * a.yaw_rate - b.velocity - arm_b * b.yaw_rate
	var closing := meeting.dot(way)
	if closing <= 0:
		return 0
	var give := 1 / a.mass + 1 / b.mass + arm_a.dot(way) ** 2 / a.inertia() + arm_b.dot(way) ** 2 / b.inertia()
	var push := closing * (1 + bounce(closing)) / give
	var rubbing := meeting - way * closing
	var along := rubbing.normalized()
	var give_along := 1 / a.mass + 1 / b.mass + arm_a.dot(along) ** 2 / a.inertia() + arm_b.dot(along) ** 2 / b.inertia()
	var blow := way * push + along * minf(METAL_GRIP * push, rubbing.length() / give_along)
	a.velocity -= blow / a.mass
	b.velocity += blow / b.mass
	a.yaw_rate -= arm_a.dot(blow) / a.inertia()
	b.yaw_rate += arm_b.dot(blow) / b.inertia()

	a.touched = a.inside(at)
	b.touched = b.inside(at)
	a.shoved = a.inside(a.pos - way)
	b.shoved = b.inside(b.pos + way)

	# Both sides feel the same force, so the lighter car is damaged more.
	var plastic := closing / give
	var width := clampf(across.y - across.x, LEAST_WIDTH, a.wide * 2)
	var sharp := sqrt(a.wide * 2 / width)
	# Crushed cars end up closer together.
	a.pos += way * a.struck(at, -way, plastic / a.mass, sharp)
	b.pos -= way * b.struck(at, way, plastic / b.mass, sharp)
	return closing


static func _span(points: PackedVector2Array, axis: Vector2) -> Vector2:
	var low := INF
	var high := -INF
	for p in points:
		var d := p.dot(axis)
		low = minf(low, d)
		high = maxf(high, d)
	return Vector2(low, high)


## Where on the car a long flat wall presses, `out` pointing away from it: a corner, or the middle of a side that
## meets it squarely.
func pressed_by(out: Vector2) -> Vector2:
	var ahead := facing(heading)
	var right := Vector2(-ahead.y, ahead.x)
	var along := -out.dot(ahead)
	var across := -out.dot(right)
	# 0 when square to the wall, 1 from about 12 degrees.
	var x := clampf(across / 0.2, -1, 1) * wide
	var z := clampf(along / 0.2, -1, 1)
	return pos + right * x + ahead * z * (nose() if z > 0 else tail())


## Hits something that does not move, at a point on the map. `out` points away from it. Returns the speed of the
## blow in m/s. `sharp` is above 1 for something narrow, such as a post.
func hit_wall(at: Vector2, out: Vector2, sharp := 1.0) -> float:
	var arm := turned(at - pos)
	var meeting := velocity + arm * yaw_rate
	var closing := -meeting.dot(out)
	if closing <= 0:
		return 0
	var push := closing * (1 + bounce(closing)) / (1 / mass + arm.dot(out) ** 2 / inertia())
	var rubbing := meeting + out * closing
	var along := -rubbing.normalized()
	var blow := out * push + along * minf(METAL_GRIP * push, rubbing.length() / (1 / mass + arm.dot(along) ** 2 / inertia()))
	velocity += blow / mass
	yaw_rate += arm.dot(blow) / inertia()
	var lost := push / (1 + bounce(closing)) / mass
	pos -= out * struck(at, out, lost, sharp)
	return lost
