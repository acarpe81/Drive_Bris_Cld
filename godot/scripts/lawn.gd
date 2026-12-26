class_name Lawn
extends Node3D
## Tufts of real blades wherever the plan shows lawn, grown in squares near the player as they drive.

const CELL := 10.0
const TUFTS := 1400

var reach := 60.0 # metres
var plan: PackedByteArray # one bit for each place
var size: Vector2i
var detail: float
var corner: Vector2
var tuft: Mesh
var grown: Dictionary[Vector2i, MultiMeshInstance3D] = {} # null where nothing grows


func _init(street: Dictionary) -> void:
	name = "Lawn"
	plan = FileAccess.get_file_as_bytes("res://assets/lawn.bin")
	size = Vector2i(street.lawn.width, street.lawn.height)
	detail = street.lawn.detail
	corner = Vector2(street.bounds.minX, street.bounds.minZ)
	tuft = _tuft()


## Grows at most `squares` more squares round a place and clears those left behind.
func grow(at: Vector2, squares := 1) -> void:
	var here := Vector2i(((at - corner) / CELL).floor())
	var far := int((reach + 2) / CELL) + 1
	for cell: Vector2i in grown.keys():
		if maxi(absi(cell.x - here.x), absi(cell.y - here.y)) > far + 2:
			if grown[cell]:
				grown[cell].queue_free()
			grown.erase(cell)
	for ring in far + 1:
		for y in range(-ring, ring + 1):
			for x in range(-ring, ring + 1):
				if maxi(absi(x), absi(y)) != ring or grown.has(here + Vector2i(x, y)):
					continue
				if _grow_square(here + Vector2i(x, y)):
					squares -= 1
					if squares == 0:
						return


func see(metres: float) -> void:
	reach = metres
	for node in grown.values():
		if node:
			node.visibility_range_end = reach


# Returns whether there was any work in it.
func _grow_square(cell: Vector2i) -> bool:
	grown[cell] = null
	var wide := int(CELL * detail)
	var from := cell * wide
	if not Rect2i(Vector2i.ZERO, size).encloses(Rect2i(from, Vector2i(wide, wide))):
		return false
	var some := false
	for y in wide:
		var first := (from.y + y) * size.x + from.x
		for i in range(first >> 3, ((first + wide) >> 3) + 1):
			some = some or plan[i] != 0
	if not some:
		return false
	var place := corner + Vector2(cell) * CELL
	var middle := Terrain.ground(place + Vector2(CELL, CELL) / 2)
	var chance := RandomNumberGenerator.new()
	chance.seed = hash(cell)
	var values := PackedFloat32Array()
	for n in TUFTS:
		var x := chance.randf() * CELL
		var z := chance.randf() * CELL
		var i := (from.y + int(z * detail)) * size.x + from.x + int(x * detail)
		if not plan[i >> 3] & 1 << (i & 7):
			continue
		var angle := chance.randf() * TAU
		var tall := chance.randf_range(0.7, 1.5)
		var c := cos(angle) * tall
		var s := sin(angle) * tall
		values.append_array([c, 0, s, x, 0, tall, 0, Terrain.ground(place + Vector2(x, z)) - middle, -s, 0, c, z])
	if values.is_empty():
		return true
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.mesh = tuft
	many.instance_count = values.size() / 12
	many.buffer = values
	var node := MultiMeshInstance3D.new()
	node.multimesh = many
	node.position = Vector3(place.x, middle, place.y)
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	node.visibility_range_end = reach
	add_child(node)
	grown[cell] = node
	return true


func _tuft() -> Mesh:
	var chance := RandomNumberGenerator.new()
	chance.seed = 3
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	tool.set_normal(Vector3.UP)
	for i in 7:
		var root := Vector3(chance.randf_range(-0.15, 0.15), 0, chance.randf_range(-0.15, 0.15))
		var side := Vector3(0.005, 0, 0).rotated(Vector3.UP, chance.randf() * TAU)
		var tip := root + Vector3(chance.randf_range(-0.04, 0.04), chance.randf_range(0.05, 0.11), chance.randf_range(-0.04, 0.04))
		tool.set_color(Color(0.35, 0.35, 0.35))
		tool.add_vertex(root - side)
		tool.add_vertex(root + side)
		tool.set_color(Color(1, 1, 0.85))
		tool.add_vertex(tip)
	var material := ShaderMaterial.new()
	material.shader = load("res://shaders/grass.gdshader")
	tool.set_material(material)
	return tool.commit()
