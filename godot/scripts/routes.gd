class_name Routes
## Finds the way along the streets from one place to another, for the police cars that drive themselves.

const APART := 12.0 # metres at most between two points of a route

var graph := AStar3D.new()


func _init(roads: RoadNetwork) -> void:
	var joined: Dictionary[int, bool] = {}
	for id in roads.largest_network():
		joined[id] = true
		graph.add_point(id, Vector3(roads.nodes[id].x, roads.height_at(id), roads.nodes[id].y))
	var made := roads.nodes.size()
	for i in roads.starts.size():
		var a := roads.starts[i]
		var b := roads.ends[i]
		if not roads.for_route[i] or not joined.has(a) or a == b:
			continue
		# Points along the way too, so that the nearest point to a car is one on its own street.
		var from := graph.get_point_position(a)
		var to := graph.get_point_position(b)
		var parts := ceili(from.distance_to(to) / APART)
		var last := a
		for part in range(1, parts):
			var at := from.lerp(to, float(part) / parts)
			var flat := Vector2(at.x, at.z)
			if not roads.heights.has(a) and not roads.heights.has(b):
				at.y = Terrain.ground(flat)
			graph.add_point(made, at)
			graph.connect_points(last, made)
			last = made
			made += 1
		graph.connect_points(last, b)


## The nearest point on a street, and how high it is there.
func near(at: Vector2, y: float) -> int:
	return graph.get_closest_point(Vector3(at.x, y, at.y))


func place(id: int) -> Vector2:
	var at := graph.get_point_position(id)
	return Vector2(at.x, at.z)


func height(id: int) -> float:
	return graph.get_point_position(id).y


## The points to pass, one after the other.
func between(from: int, to: int) -> PackedVector2Array:
	var way := PackedVector2Array()
	for at in graph.get_point_path(from, to):
		way.append(Vector2(at.x, at.z))
	return way


## A few of the points that lie between two distances from a place, in no order.
func around(at: Vector2, least: float, most: float, chance: RandomNumberGenerator, count := 24) -> PackedInt32Array:
	var all := graph.get_point_ids()
	var found := PackedInt32Array()
	var start := chance.randi() % all.size()
	# Large steps that share no factor with the number of points, so that every one is passed once.
	var step := 7919 if all.size() % 7919 else 7907
	for i in all.size():
		var id := all[(start + i * step) % all.size()]
		var far := place(id).distance_squared_to(at)
		if far > least * least and far < most * most:
			found.append(id)
			if found.size() == count:
				break
	return found
