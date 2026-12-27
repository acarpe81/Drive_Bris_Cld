class_name Trees
extends Node3D
## Draws the trees: whole ones close by, simpler ones further off, and only a few large leaves for the hills
## far away. The first two are gathered again as the player moves; tools/build_street.gd sorts them into squares.

const FAR := 250.0
const MOVED := 8.0 # metres before gathering again

var kinds: Array = [] # for each kind of tree: { near: Array[MultiMesh], middle: Array[MultiMesh] }
var cells: Dictionary = {} # square of the map to [middle, y, one PackedFloat32Array for each kind]
var cell := 32.0
var near := 75.0: # metres to the middle of a square
	set(metres):
		near = metres
		last = Vector2.INF
var tiles: Array = [] # [middle, node] of the far trees
var last := Vector2.INF


func _init() -> void:
	name = "TreesNearby"
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF


func _ready() -> void:
	var file := FileAccess.open("res://assets/trees.bin", FileAccess.READ)
	var sorted: Dictionary = file.get_var()
	cell = sorted.cell
	cells = sorted.cells
	for kind: int in sorted.kinds:
		var levels: Array[Array] = [[], []]
		for level in 2:
			for part in ["bark", "leaves"]:
				var many := MultiMesh.new()
				many.transform_format = MultiMesh.TRANSFORM_3D
				many.use_colors = true
				many.mesh = load("res://assets/built/tree%d_%d_%s.res" % [kind, level, part])
				var node := MultiMeshInstance3D.new()
				node.multimesh = many
				node.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
				if level > 0:
					node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				add_child(node)
				levels[level].append(many)
		kinds.append(levels)
	var far := get_node_or_null("../Street/FarTrees")
	if far:
		for node: Node3D in far.get_children():
			tiles.append([Vector2(node.position.x, node.position.z), node])


## Gathers the trees round a place, if it has moved far enough since the last time.
func gather(here: Vector2) -> void:
	if here.distance_squared_to(last) < MOVED * MOVED:
		return
	last = here
	# A large square far away is drawn whole; the rest are left to the gathered ones.
	var whole := {}
	for tile: Array in tiles:
		var show: bool = here.distance_to(tile[0]) > FAR + 110
		tile[1].visible = show
		if show:
			whole[Vector2i((tile[0] / 160.0).floor())] = true
	var found: Array[Array] = []
	for kind in kinds:
		found.append([PackedFloat32Array(), PackedFloat32Array()])
	var reach := int((FAR + 230) / cell) + 1
	var middle := Vector2i((here / cell).floor())
	for x in range(middle.x - reach, middle.x + reach + 1):
		for y in range(middle.y - reach, middle.y + reach + 1):
			var place := Vector2i(x, y)
			if not cells.has(place):
				continue
			var at := (Vector2(place) + Vector2(0.5, 0.5)) * cell
			if whole.has(Vector2i((at / 160.0).floor())):
				continue
			var level := 0 if at.distance_to(here) < near else 1
			var here_: Array = cells[place]
			for kind in kinds.size():
				if here_[kind]:
					found[kind][level].append_array(here_[kind])
	for kind in kinds.size():
		for level in 2:
			var values: PackedFloat32Array = found[kind][level]
			for many: MultiMesh in kinds[kind][level]:
				many.instance_count = values.size() / 16
				if values:
					many.buffer = values
