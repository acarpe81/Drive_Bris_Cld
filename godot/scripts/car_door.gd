class_name CarDoor
extends Node3D
## A front door cut out of a finished car model, so that it can swing open, with a lining and a window that can
## break. The models are made as closed shells; this cuts their triangles along an outline seen from the side.
## The door turns about its front edge.

const DEEP := 0.06 # metres: how thick a door is
const SHARDS := 110
const FALLING := 9.8

var side := 1.0 # 1 on the car's right, -1 on its left
var pane := Node3D.new() # the window
var teeth: MeshInstance3D # bits of glass left in the frame
var shards := MultiMeshInstance3D.new()
var angle := 0.0 # radians it is open by
var bits: Array[Dictionary] = [] # the falling pieces: at, speed, turn, spin, size
var fallen_for := INF
var ground := 0.0 # the height of the road under the car, in the car's own measure

var _outline: PackedVector2Array # z and y
var _window: PackedVector2Array
var _spots := PackedVector3Array() # on the outside of the door, to find how far out it is


## Triangles that share corners, being put together.
class Heap:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var c := PackedColorArray()
	var uv := PackedVector2Array()
	var index := PackedInt32Array()
	var known: Dictionary[int, int] = {}

	func take(from: Heap, i: int) -> void:
		var at: int = known.get(i, -1)
		if at < 0:
			at = v.size()
			known[i] = at
			v.append(from.v[i])
			n.append(from.n[i])
			if from.c:
				c.append(from.c[i])
			if from.uv:
				uv.append(from.uv[i])
		index.append(at)

	## A point inside a triangle of another heap, by its shares of the three corners.
	func put(from: Heap, a: int, b: int, d: int, share: Vector3) -> void:
		index.append(v.size())
		v.append(from.v[a] * share.x + from.v[b] * share.y + from.v[d] * share.z)
		n.append((from.n[a] * share.x + from.n[b] * share.y + from.n[d] * share.z).normalized())
		if from.c:
			c.append(from.c[a] * share.x + from.c[b] * share.y + from.c[d] * share.z)
		if from.uv:
			uv.append(from.uv[a] * share.x + from.uv[b] * share.y + from.uv[d] * share.z)

	func mesh() -> ArrayMesh:
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = v
		arrays[Mesh.ARRAY_NORMAL] = n
		if c:
			arrays[Mesh.ARRAY_COLOR] = c
		if uv:
			arrays[Mesh.ARRAY_TEX_UV] = uv
		arrays[Mesh.ARRAY_INDEX] = index
		var made := ArrayMesh.new()
		made.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		return made


## `outline` and `window` hold how far ahead of the car's middle and how high each corner is. `window` may be
## empty, and the glass is then whatever clear parts lie in the door. `parts` are the materials to cut, or none for
## all. What stands out from the door further than `outside`, such as its mirror, goes with it whole.
func _init(body: Node3D, on_side: float, outline: Array, window: Array, hinge: Vector2, outside: float, parts: Array = []) -> void:
	name = "DoorRight" if on_side > 0 else "DoorLeft"
	side = on_side
	_outline = _flat(outline)
	_window = _flat(window)
	position = Vector3(hinge.x * side, 0, -hinge.y)
	pane.name = "Pane"
	pane.position = -position
	var box := Rect2(_outline[0], Vector2.ZERO)
	for p in _outline:
		box = box.expand(p)
	for mesh: MeshInstance3D in body.find_children("*", "MeshInstance3D", true, false):
		var from := mesh.mesh.surface_get_material(0)
		if mesh.get_parent() is CarDoor or (parts and (from == null or from.resource_name not in parts)):
			continue
		if not mesh.transform.is_equal_approx(Transform3D.IDENTITY):
			# Handles and mirrors that are models of their own.
			var at := mesh.position
			if at.x * side > 0.6 and Geometry2D.is_point_in_polygon(Vector2(at.z, at.y), _outline):
				var was := mesh.transform
				mesh.get_parent().remove_child(mesh)
				mesh.owner = null
				add_child(mesh)
				mesh.transform = Transform3D(was.basis, was.origin - position)
			continue
		var bounds := mesh.mesh.get_aabb()
		var reach := bounds.end.x if side > 0 else -bounds.position.x
		if reach > 0.5 and Rect2(bounds.position.z, bounds.position.y, bounds.size.z, bounds.size.y).intersects(box):
			_cut(mesh, box, outside)
	body.add_child(self)
	add_child(pane)
	_line_it(body)
	_make_glass()


static func _flat(points: Array) -> PackedVector2Array:
	var made := PackedVector2Array()
	for p: Vector2 in points:
		made.append(Vector2(-p.x, p.y))
	return made


func _cut(mesh: MeshInstance3D, box: Rect2, outside: float) -> void:
	var arrays := mesh.mesh.surface_get_arrays(0)
	var all := Heap.new()
	all.v = arrays[Mesh.ARRAY_VERTEX]
	all.n = arrays[Mesh.ARRAY_NORMAL]
	if arrays[Mesh.ARRAY_COLOR]:
		all.c = arrays[Mesh.ARRAY_COLOR]
	if arrays[Mesh.ARRAY_TEX_UV]:
		all.uv = arrays[Mesh.ARRAY_TEX_UV]
	var order := PackedInt32Array(range(all.v.size()))
	if arrays[Mesh.ARRAY_INDEX]:
		order = arrays[Mesh.ARRAY_INDEX]
	var stays := Heap.new()
	stays.v = all.v.duplicate()
	stays.n = all.n.duplicate()
	stays.c = all.c.duplicate()
	stays.uv = all.uv.duplicate()
	var door := Heap.new()
	var glass := Heap.new()
	var v := all.v
	for t in range(0, order.size(), 3):
		var a := order[t]
		var b := order[t + 1]
		var d := order[t + 2]
		if v[a].x * side < 0.5 or v[b].x * side < 0.5 or v[d].x * side < 0.5:
			stays.index.append_array([a, b, d])
			continue
		var pa := Vector2(v[a].z, v[a].y)
		var pb := Vector2(v[b].z, v[b].y)
		var pd := Vector2(v[d].z, v[d].y)
		if v[a].x * side > outside and box.grow(0.05).has_point(pa) and pa.y > 0.9:
			for i: int in [a, b, d]:
				door.take(all, i)
			continue
		var low := pa.min(pb).min(pd)
		var high := pa.max(pb).max(pd)
		if high.x < box.position.x or low.x > box.end.x or high.y < box.position.y or low.y > box.end.y:
			stays.index.append_array([a, b, d])
			continue
		_share_out(all, [a, b, d], [pa, pb, pd], stays, door, glass)
	if door.index.is_empty() and glass.index.is_empty():
		return
	# The foot and shell of the mirror stand off the door, and would pull its lining out through the window.
	var from := mesh.mesh.surface_get_material(0)
	var sticks_out := from != null and from.resource_name in ["plain", "trim", "mirror", "projector"]
	for i in range(0, 0 if sticks_out else door.v.size(), maxi(1, door.v.size() / 500)):
		if door.v[i].x * side < outside:
			_spots.append(door.v[i])
	mesh.mesh = _with_material(stays, mesh.mesh)
	for heap: Heap in [door, glass]:
		if heap.index.is_empty():
			continue
		var part := MeshInstance3D.new()
		part.mesh = _with_material(heap, mesh.mesh)
		part.material_override = mesh.material_override
		part.cast_shadow = mesh.cast_shadow
		part.gi_mode = mesh.gi_mode
		if heap == door:
			part.position = -position
			add_child(part)
		else:
			pane.add_child(part)


func _with_material(heap: Heap, was: Mesh) -> ArrayMesh:
	var made := heap.mesh()
	made.surface_set_material(0, was.surface_get_material(0))
	return made


## Divides one triangle between the parts that it lies in.
func _share_out(all: Heap, corners: Array, flat: Array, stays: Heap, door: Heap, glass: Heap) -> void:
	var area := (flat[1] - flat[0] as Vector2).cross(flat[2] - flat[0])
	var middle: Vector2 = (flat[0] + flat[1] + flat[2]) / 3
	var lone := absf(area) < 1e-9 # seen edge on
	var one := PackedVector2Array(flat)
	var jobs := [] # flat shapes, and where they go
	if lone or not _crosses(one, _outline):
		if not Geometry2D.is_point_in_polygon(middle, _outline):
			stays.index.append_array(corners)
			return
		jobs = [one]
	else:
		for shape in Geometry2D.clip_polygons(one, _outline):
			_fill(all, corners, flat, area, shape, stays)
		jobs = Geometry2D.intersect_polygons(one, _outline)
	for shape: PackedVector2Array in jobs:
		if _window.is_empty() or lone or not _crosses(shape, _window):
			var whole := shape == one
			var at := Vector2.ZERO
			for p in shape:
				at += p / shape.size()
			var into := glass if _window and Geometry2D.is_point_in_polygon(at, _window) else door
			if whole:
				for i: int in corners:
					into.take(all, i)
			else:
				_fill(all, corners, flat, area, shape, into)
		else:
			for piece in Geometry2D.clip_polygons(shape, _window):
				_fill(all, corners, flat, area, piece, door)
			for piece in Geometry2D.intersect_polygons(shape, _window):
				_fill(all, corners, flat, area, piece, glass)


static func _crosses(shape: PackedVector2Array, ring: PackedVector2Array) -> bool:
	for i in ring.size():
		if Geometry2D.is_point_in_polygon(ring[i], shape):
			return true
		for j in shape.size():
			if Geometry2D.segment_intersects_segment(shape[j], shape[(j + 1) % shape.size()], ring[i], ring[(i + 1) % ring.size()]) != null:
				return true
	return false


func _fill(all: Heap, corners: Array, flat: Array, area: float, shape: PackedVector2Array, into: Heap) -> void:
	var order := Geometry2D.triangulate_polygon(shape)
	for t in range(0, order.size(), 3):
		var p := [shape[order[t]], shape[order[t + 1]], shape[order[t + 2]]]
		var turned := (p[1] - p[0] as Vector2).cross(p[2] - p[0])
		if absf(turned) < 1e-10:
			continue
		if signf(turned) != signf(area):
			p.reverse()
		for q: Vector2 in p:
			var second := (q - flat[0] as Vector2).cross(flat[2] - flat[0]) / area
			var third := (flat[1] - flat[0] as Vector2).cross(q - flat[0]) / area
			into.put(all, corners[0], corners[1], corners[2], Vector3(1 - second - third, second, third))


## How far out from the middle of the car the door is at a place on it.
func out_at(p: Vector2) -> float:
	var best := INF
	var out := 0.8
	for spot in _spots:
		var d := Vector2(spot.z, spot.y).distance_squared_to(p)
		if d < best:
			best = d
			out = spot.x * side
	return out


## The inside of the door, its edge all round, and the edge of the hole it leaves.
func _line_it(body: Node3D) -> void:
	var dark := StandardMaterial3D.new()
	dark.albedo_color = Color(0.085, 0.085, 0.09)
	dark.roughness = 0.85
	dark.metallic_specular = 0.2
	dark.cull_mode = BaseMaterial3D.CULL_DISABLED
	var rim := PackedVector2Array()
	for i in _outline.size():
		var a := _outline[i]
		var b := _outline[(i + 1) % _outline.size()]
		var steps := maxi(1, ceili(a.distance_to(b) / 0.06))
		for s in steps:
			rim.append(a.lerp(b, float(s) / steps))
	var edge := SurfaceTool.new()
	edge.begin(Mesh.PRIMITIVE_TRIANGLES)
	var jamb := SurfaceTool.new()
	jamb.begin(Mesh.PRIMITIVE_TRIANGLES)
	var at := func(p: Vector2, into: float) -> Vector3: return Vector3((out_at(p) - into) * side, p.y, p.x)
	for i in rim.size():
		var a := rim[i]
		var b := rim[(i + 1) % rim.size()]
		_quad(edge, at.call(a, 0.002), at.call(b, 0.002), at.call(b, DEEP), at.call(a, DEEP))
		_quad(jamb, at.call(a, 0.002), at.call(b, 0.002), at.call(b, 0.10), at.call(a, 0.10))
	# The lining, in strips, below the window and round it.
	var solid: Array = [_outline]
	var hole := _window
	if hole.is_empty(): # all that is above the waist is glass, inside a thin frame
		hole = Geometry2D.offset_polygon(Geometry2D.clip_polygons(_outline, PackedVector2Array([Vector2(-9, -9), Vector2(9, -9), Vector2(9, 1.16), Vector2(-9, 1.16)]))[0], -0.045)[0]
	var low := INF
	var high := -INF
	for p in _outline:
		low = minf(low, p.y)
		high = maxf(high, p.y)
	var y := low
	while y < high:
		var strip := PackedVector2Array([Vector2(-9, y), Vector2(9, y), Vector2(9, y + 0.05), Vector2(-9, y + 0.05)])
		for shape in Geometry2D.intersect_polygons(solid[0], strip):
			for piece in Geometry2D.clip_polygons(shape, hole):
				var order := Geometry2D.triangulate_polygon(piece)
				for n in order:
					edge.add_vertex(at.call(piece[n], DEEP))
		y += 0.05
	# An armrest and a pocket.
	var waist := (low + _window_foot()) / 2
	var middle := (_outline[0].x + _outline[_outline.size() / 2].x) / 2
	for shape: Array in [[Vector3(0.07, 0.05, 0.5), waist + 0.12, 0.05], [Vector3(0.05, 0.12, 0.6), low + 0.12, 0.0]]:
		var block := BoxMesh.new()
		block.size = shape[0]
		var part := MeshInstance3D.new()
		part.mesh = block
		part.material_override = dark
		part.position = Vector3((out_at(Vector2(middle, shape[1])) - DEEP - 0.02) * side, shape[1], middle + shape[2]) - position
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(part)
	for made: Array in [[edge, self, -position], [jamb, body, Vector3.ZERO]]:
		made[0].generate_normals()
		var part := MeshInstance3D.new()
		part.mesh = made[0].commit()
		part.material_override = dark
		part.position = made[2]
		part.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		part.name = "Lining" if made[1] == self else "Jamb" + name
		made[1].add_child(part)


func _window_foot() -> float:
	var y := INF
	for p in _window:
		y = minf(y, p.y)
	return y if _window else 1.1


static func _quad(to: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	for p: Vector3 in [a, b, c, a, c, d]:
		to.add_vertex(p)


func swing(to: float) -> void:
	angle = to
	rotation.y = to * side


# The window breaking.

func _make_glass() -> void:
	if _window.is_empty():
		return
	var glass := StandardMaterial3D.new()
	glass.albedo_color = Color(0.42, 0.55, 0.52, 0.55)
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass.roughness = 0.08
	glass.metallic_specular = 0.8
	glass.cull_mode = BaseMaterial3D.CULL_DISABLED
	var chance := RandomNumberGenerator.new()
	chance.seed = 5
	var left := SurfaceTool.new()
	left.begin(Mesh.PRIMITIVE_TRIANGLES)
	var middle := Vector2.ZERO
	for p in _window:
		middle += p / _window.size()
	for i in _window.size():
		var a := _window[i]
		var b := _window[(i + 1) % _window.size()]
		var steps := maxi(2, ceili(a.distance_to(b) / 0.055))
		for s in steps:
			var p := a.lerp(b, float(s) / steps)
			var q := a.lerp(b, (s + 1.0) / steps)
			var tip := p.lerp(q, chance.randf_range(0.2, 0.8))
			tip = tip.move_toward(middle, chance.randf_range(0.01, 0.07) * (1.7 if chance.randf() < 0.2 else 1.0))
			for corner: Vector2 in [p, q, tip]:
				left.add_vertex(Vector3((out_at(corner) - 0.02) * side, corner.y, corner.x))
	left.generate_normals()
	teeth = MeshInstance3D.new()
	teeth.mesh = left.commit()
	teeth.material_override = glass
	teeth.position = -position
	teeth.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	teeth.hide()
	add_child(teeth)

	var bit := SurfaceTool.new()
	bit.begin(Mesh.PRIMITIVE_TRIANGLES)
	for p: Vector3 in [Vector3(-1, 0, -0.6), Vector3(0.9, 0, -0.8), Vector3(0.1, 0, 1)]:
		bit.add_vertex(p)
	bit.generate_normals()
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.mesh = bit.commit()
	many.instance_count = SHARDS
	shards.multimesh = many
	shards.material_override = glass
	shards.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	shards.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	shards.custom_aabb = AABB(Vector3(-4, -1, -4), Vector3(8, 4, 8))
	shards.hide()


## Breaks the window. The pieces fly in the car's own space, so `shards` belongs beside the door and not in it.
func smash() -> void:
	if not pane.visible:
		return
	pane.hide()
	teeth.show()
	if shards.get_parent() == null:
		get_parent().add_child(shards)
	var low := Vector2.INF
	var high := -Vector2.INF
	for p in _window:
		low = low.min(p)
		high = high.max(p)
	bits.clear()
	while bits.size() < SHARDS:
		var p := Vector2(randf_range(low.x, high.x), randf_range(low.y, high.y))
		if not Geometry2D.is_point_in_polygon(p, _window):
			continue
		# Most of it falls into the car, with the blow, and some of it out on to the road.
		var inwards := randf() < 0.55
		bits.append({
			"at": Vector3(out_at(p) * side, p.y, p.x),
			"speed": Vector3(randf_range(-2.6, -0.3) if inwards else randf_range(0.3, 1.7), randf_range(-0.4, 1.5), randf_range(-0.8, 0.8)) * Vector3(side, 1, 1),
			"turn": Basis.from_euler(Vector3(randf() * TAU, randf() * TAU, randf() * TAU)), "spin": Vector3(randf_range(-14, 14), randf_range(-14, 14), randf_range(-14, 14)),
			"size": randf_range(0.007, 0.022), "in": inwards,
		})
	fallen_for = 0
	shards.show()
	_place_shards(0)


func _process(dt: float) -> void:
	if fallen_for < 2.5:
		fallen_for += dt
		_place_shards(dt)


func _place_shards(dt: float) -> void:
	for i in bits.size():
		var bit := bits[i]
		var floor_at: float = 0.30 if bit["in"] and absf(bit.at.x) < 0.84 else ground + 0.012
		if bit.speed != Vector3.ZERO:
			bit.speed.y -= FALLING * dt
			bit.at += bit.speed * dt
			var spin: Vector3 = bit.spin * dt
			bit.turn = Basis.from_euler(spin) * bit.turn
			if absf(bit.at.x) < 0.1:
				bit.speed.x = 0
			if bit.at.y < floor_at:
				bit.at.y = floor_at
				if absf(bit.speed.y) > 1.2: # it bounces, and skids
					bit.speed = Vector3(bit.speed.x * 0.5, -bit.speed.y * 0.25, bit.speed.z * 0.5)
				else:
					bit.speed = Vector3.ZERO
					bit.turn = Basis(Vector3.UP, i * 1.7)
		shards.multimesh.set_instance_transform(i, Transform3D((bit.turn as Basis).scaled(Vector3.ONE * bit.size), bit.at))


## Whole again, and shut.
func mend() -> void:
	swing(0)
	fallen_for = INF
	pane.show()
	if teeth:
		teeth.hide()
	shards.hide()
