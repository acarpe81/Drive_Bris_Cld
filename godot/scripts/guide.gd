class_name Guide
## The way through the streets to a place, for the small map. It keeps to one-way signs.

const PLAN_EVERY := 1.5 # seconds between working out the way again
const ON_THE_WAY := 25.0 # metres: this near to a point of the way, it counts as passed

var main: Node3D
var way := PackedVector2Array()
var _to := Vector2.INF
var _plan_in := 0.0


func _init(the_main: Node3D) -> void:
	main = the_main


## Works out the way for a car. Call it at each step for as long as it is wanted; Vector2.INF takes it away.
## Returns how many metres it still is, or INF.
func lead(car: CarState, to: Vector2, dt: float) -> float:
	_plan_in -= dt
	if to == Vector2.INF:
		way.clear()
		_to = to
		return INF
	var at := car.pos
	if to != _to or _plan_in <= 0:
		_plan_in = PLAN_EVERY
		_to = to
		var routes: Routes = main.routes()
		way = routes.between(routes.near(at, car.y), routes.near(to, Terrain.ground(to)))
		way.append(to)
		# The nearest point may lie behind.
		while way.size() > 1 and (at.distance_to(way[0]) < 3 or (way[0] - at).dot(way[1] - way[0]) < 0 and at.distance_to(way[0]) < ON_THE_WAY):
			way.remove_at(0)
	var left := at.distance_to(way[0])
	for i in range(1, way.size()):
		left += way[i].distance_to(way[i - 1])
	return left
