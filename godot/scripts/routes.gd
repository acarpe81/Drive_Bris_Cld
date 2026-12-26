class_name Routes
## Finds the way along the streets from one place to another, for the police cars that drive themselves.

const APART := 12.0 # metres at most between two points of a route

var graph := AStar3D.new()
var against: Array[PackedInt32Array] = [] # pairs of points that the signs allow only the other way round


## `clear_view` says whether no house stands between two places. Some lanes on the map go through one, by an arch that
## the game does not have. With `yards`, the way may end in a drive or a yard, such as a hospital's.
func _init(roads: RoadNetwork, clear_view: Callable, yards := false) -> void:
	var joined: Dictionary[int, bool] = {}
	for id in roads.largest_network():
		joined[id] = true
	var grew := yards
	while grew: # drives that hang on to a street, and those that hang on to them
		grew = false
		for i in roads.starts.size():
			if (roads.yards[i] or roads.for_route[i]) and joined.has(roads.starts[i]) != joined.has(roads.ends[i]):
				joined[roads.starts[i]] = true
				joined[roads.ends[i]] = true
				grew = true
	for id in joined:
		graph.add_point(id, Vector3(roads.nodes[id].x, roads.height_at(id), roads.nodes[id].y))
	var made := roads.nodes.size()
	for i in roads.starts.size():
		var a := roads.starts[i]
		var b := roads.ends[i]
		if not (roads.for_route[i] or (yards and roads.yards[i])) or not joined.has(a) or not joined.has(b) or a == b:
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
			graph.add_point(made, at, 3.0 if roads.yards[i] else 1.0) # yards are for getting to a door, not for cutting corners
			_join(last, made, clear_view)
			if roads.oneway[i]:
				against.append(PackedInt32Array([made, last]))
			last = made
			made += 1
		_join(last, b, clear_view)
		if roads.oneway[i]:
			against.append(PackedInt32Array([b, last]))
	_keep_largest()


## Keeps to one-way streets from now on, for showing the player the way. The police in a chase do not.
func mind_the_signs() -> void:
	for pair in against:
		if graph.has_point(pair[0]) and graph.has_point(pair[1]):
			graph.disconnect_points(pair[0], pair[1], false)


func _join(a: int, b: int, clear_view: Callable) -> void:
	if a != b and clear_view.call(place(a), place(b)):
		graph.connect_points(a, b)


## Leaves out whatever cannot be reached from the rest.
func _keep_largest() -> void:
	var seen: Dictionary[int, bool] = {}
	var largest: Dictionary[int, bool] = {}
	for start in graph.get_point_ids():
		if seen.has(start):
			continue
		var group: Dictionary[int, bool] = {start: true}
		var queue := [start]
		while queue:
			for next in graph.get_point_connections(queue.pop_back()):
				if not group.has(next):
					group[next] = true
					queue.append(next)
		seen.merge(group)
		if group.size() > largest.size():
			largest = group
	for id in graph.get_point_ids():
		if not largest.has(id):
			graph.remove_point(id)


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
