class_name TrafficCar
extends CarState
## One everyday car.

var kind: Dictionary
var id := 0
var paint := Color(0.4, 0.4, 0.42)
var manner := 1.0 # a little faster or slower than others
var lane: Dictionary
## The way ahead as points, with the length of each stretch that ends there, and the group of traffic
## lights that has a stop line there, or -1.
var path := PackedVector2Array()
var lengths := PackedFloat32Array()
var stops := PackedInt32Array()
var done := 0.0 # metres along the path
var speed := 0.0
var shift := 0.0 # metres to the left of its lane
var held := false # by the car in front
var waited := 0.0
var squeeze := 0.0 # seconds left of pushing through a crossing
var passing := 0.0 # seconds left of going round something
var stuck_for := 0.0
var loose := 0.0 # above zero while knocked out of its lane and sliding, below once it has stopped
var braking := false
# For the car that the police are after, before it makes off (traffic_stop.gd).
var fussy := false # stays out of the lanes that go through a house
var seen: Dictionary[int, int] = {} # how often a fussy car has come to each node, so that it does not circle a roundabout
var deaf := false # takes no notice of the siren
var to_halt := INF # metres until it stops, where it was told to
var halt_kerb := 0.0 # and how far to the left of its lane it will be there


func struck(at: Vector2, way: Vector2, lost: float, sharp := 1.0) -> float:
	if crumple == null and lost > Crumple.LEAST:
		crumple = Crumple.new(half, wide, kind.high, kind.folds)
		crumple.paint = paint
		crumple.claim()
	return super(at, way, lost, sharp)


func point_at(distance: float) -> Vector2:
	var d := maxf(0, distance)
	for i in range(1, path.size()):
		if d <= lengths[i]:
			return path[i - 1].lerp(path[i], d / lengths[i] if lengths[i] > 0 else 0.0)
		d -= lengths[i]
	return path[-1]


# The average of a few points rounds off the corners.
func _soft(d: float) -> Vector2:
	return (point_at(d - 3) + point_at(d - 1.5) + point_at(d) + point_at(d + 1.5) + point_at(d + 3)) / 5


## Each axle follows the path, so a car turns the way a real one does.
func follow_path() -> void:
	var reach := half * 0.62
	var front := _soft(done + reach)
	var back := _soft(done - reach)
	if front.distance_to(back) > 0.2:
		heading = heading_to(back, front)
	pos = (front + back) / 2 + Vector2(-cos(heading), sin(heading)) * shift
