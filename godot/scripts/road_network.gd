class_name RoadNetwork
## The roads as straights between points, for the fleeing car to choose from (src/chase/roads.js).
## Pedestrian streets and service roads are kept as surfaces but never linked into a route.

var nodes := PackedVector2Array()
var links: Array[PackedInt32Array] = []
## The heights of those nodes that are on a bridge.
var heights: Dictionary[int, float] = {}
var starts := PackedInt32Array() # each straight goes from starts[i] to ends[i]
var ends := PackedInt32Array()
var widths := PackedFloat32Array()
var for_route: Array[bool] = []
var oneway: Array[bool] = [] # only from starts[i] to ends[i]
var yards: Array[bool] = [] # drives and yards that cars may use, but that no route goes through
## Whether a node can always be driven through, because it is not on a dead end.
var on_loop: Array[bool] = []
## Straights that go through a house, by an arch or a passage that the game does not have, as [node, node] both ways.
var shut: Dictionary[Vector2i, bool] = {}
var _looked := false


func _init(street: Dictionary) -> void:
	for at: Array in street.nodes:
		if at.size() > 2:
			heights[nodes.size()] = at[2]
		nodes.append(Vector2(at[0], at[1]))
	for road: Dictionary in street.roads:
		var a := int(road.from)
		for i in range(1, road.points.size()):
			var b := int(road.to)
			if i < road.points.size() - 1:
				b = nodes.size()
				if road.get("heights"):
					heights[b] = road.heights[i]
				nodes.append(Vector2(road.points[i][0], road.points[i][1]))
			starts.append(a)
			ends.append(b)
			widths.append(road.width)
			for_route.append(road.cars != "none" and road.class != "service")
			oneway.append(road.oneway)
			yards.append(road.cars == "open" and road.class == "service")
			a = b
	links.resize(nodes.size())
	for i in starts.size():
		if for_route[i]:
			links[starts[i]].append(ends[i])
			links[ends[i]].append(starts[i])
	_find_loops(largest_network())


func height_at(node: int) -> float:
	return heights[node] if heights.has(node) else Terrain.ground(nodes[node])


# Cutting a map out of a city leaves some roads joined to nothing else.
func largest_network() -> PackedInt32Array:
	var seen: Dictionary[int, bool] = {}
	var largest := PackedInt32Array()
	for start in nodes.size():
		if seen.has(start):
			continue
		seen[start] = true
		var group := PackedInt32Array([start])
		var i := 0
		while i < group.size():
			for next in links[group[i]]:
				if not seen.has(next):
					seen[next] = true
					group.append(next)
			i += 1
		if group.size() > largest.size():
			largest = group
	return largest


# Strips dead ends one node at a time.
func _find_loops(network: PackedInt32Array) -> void:
	on_loop.resize(nodes.size())
	var count := PackedInt32Array()
	count.resize(nodes.size())
	var queue := PackedInt32Array()
	for id in network:
		count[id] = links[id].size()
		on_loop[id] = count[id] > 1
		if not on_loop[id]:
			queue.append(id)
	while not queue.is_empty():
		var id := queue[-1]
		queue.resize(queue.size() - 1)
		for next in links[id]:
			if not on_loop[next]:
				continue
			count[next] -= 1
			if count[next] <= 1:
				on_loop[next] = false
				queue.append(next)


## Follows a road from one node through bends to the next junction or dead end.
func follow_to_junction(from: int, to: int) -> int:
	var start := from
	for guard in nodes.size():
		if links[to].size() != 2 or to == start:
			break
		var next := links[to][0] if links[to][0] != from else links[to][1]
		if next == from:
			break
		from = to
		to = next
	return to


## How far a point is outside the nearest road surface, below zero when it is on one. Slow: for tests.
func distance_off(at: Vector2) -> float:
	var best := INF
	for i in starts.size():
		best = minf(best, Geometry2D.get_closest_point_to_segment(at, nodes[starts[i]], nodes[ends[i]]).distance_to(at) - widths[i] / 2)
	return best


## Finds out which straights are shut, once. `clear_view` says whether no house stands between two places.
func find_shut(clear_view: Callable) -> void:
	if _looked:
		return
	_looked = true
	for i in starts.size():
		if for_route[i] and not clear_view.call(nodes[starts[i]], nodes[ends[i]]):
			shut[Vector2i(starts[i], ends[i])] = true
			shut[Vector2i(ends[i], starts[i])] = true


## Whether the way from one node over the next is shut before its next junction.
func leads_nowhere(from: int, to: int) -> bool:
	for i in 40:
		if shut.has(Vector2i(from, to)):
			return true
		if links[to].size() != 2:
			return false
		var next := links[to][0] if links[to][0] != from else links[to][1]
		from = to
		to = next
	return false
