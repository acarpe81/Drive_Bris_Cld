extends SceneTree
## Puts the exported pieces together as street.tscn. Run it after importing:
##   godot --headless --path godot --script res://tools/build_street.gd

const ASSETS := "res://assets/"
const PHOTOS := "res://photos/"
const TILE := 160.0 # metres, as in the export
const GROUND := {
	# name in the export: [shader kind, texture, puddles, damp]
	"paving": [0, "paving", 0.65, 0.34], "edging": [11, "paving", 0.63, 0.34], "grass": [1, "grass", 0.6, 0.4],
	"gravel": [2, "gravel", 0.6, 0.35], "bed": [3, "grass", 0.6, 0.4], "road": [4, "asphalt", 0.552, 0.62],
	"paint": [5, "asphalt", 0.6, 0.55], "paintyellow": [5, "asphalt", 0.6, 0.55], "water": [6, "paving", 0.6, 0.4],
	"quay": [7, "setts", 0.62, 0.4], "setts": [8, "setts", 0.6, 0.6], "kerb": [9, "paving", 0.7, 0.35],
	"gutter": [10, "asphalt", 0.47, 0.75], "wood": [12, "leaves", 0.6, 0.4], "land": [13, "paving", 0.68, 0.34],
}
## Metres to the edge of a tile beyond which it is too thin to see.
const SEEN := {"contact": 90, "paint": 200, "paintyellow": 170, "kerb": 330, "gutter": 330, "edging": 200, "bed": 400, "quay": 700, "setts": 500}
## The photograph on the bare parts of each kind of wall, in the order of FACADES in src/look/surfaces.js.
const WALLS := ["brick", "ashlar", "render", "oldbrick", "concrete", "render", "ashlar", "render", "pennant", "ashlar"]

var street: Dictionary
var photos: Dictionary
var root_node: Node3D
var saved := {}


func _init() -> void:
	street = JSON.parse_string(FileAccess.get_file_as_string(ASSETS + "build.json"))
	photos = JSON.parse_string(FileAccess.get_file_as_string(PHOTOS + "photos.json"))
	DirAccess.make_dir_recursive_absolute(ASSETS + "built")
	root_node = Node3D.new()
	root_node.name = "Street"
	add_ground()
	add_buildings()
	add_occluders()
	add_plain("landmarks", "Landmarks")
	add_plain("signs", "Signs")
	add_lamps()
	add_trees()
	add_models()
	add_traffic()
	var packed := PackedScene.new()
	packed.pack(root_node)
	var problem := ResourceSaver.save(packed, "res://street.tscn")
	print("street.tscn: ", error_string(problem), ", ", root_node.find_children("*", "", true, false).size(), " nodes")
	root_node.free()
	quit(problem)


## Adds a node to the scene under a named folder.
func put(node: Node, folder: String) -> void:
	var parent := root_node.get_node_or_null(folder)
	if not parent:
		parent = Node3D.new()
		parent.name = folder
		root_node.add_child(parent)
		parent.owner = root_node
	parent.add_child(node, true)
	node.owner = root_node


## Saves a resource to its own file, so that the scene refers to it instead of holding a copy.
func keep(resource: Resource, name: String) -> Resource:
	if not saved.has(name):
		var path := ASSETS + "built/%s.res" % name
		# Not compressed for shapes: Godot does that in small blocks, which spoils it for the download's own packing.
		ResourceSaver.save(resource, path, ResourceSaver.FLAG_NONE if resource is Mesh else ResourceSaver.FLAG_COMPRESS)
		saved[name] = load(path)
	return saved[name]


func meshes_in(file: String) -> Array[Node]:
	var scene: Node = (load(ASSETS + file + ".glb") as PackedScene).instantiate()
	return scene.find_children("*", "MeshInstance3D", true, false)


func shader_material(shader: String, surface: String, values := {}) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = load("res://shaders/%s.gdshader" % shader)
	if photos.has(surface):
		material.set_shader_parameter("surface_colour", load(PHOTOS + surface + "_colour.webp"))
		material.set_shader_parameter("surface_detail", load(PHOTOS + surface + "_detail.webp"))
		material.set_shader_parameter("surface_size", Vector2.ONE * float(photos[surface].metres))
		material.set_shader_parameter("surface_gain", float(photos[surface].gain))
	elif surface:
		material.set_shader_parameter("surface_colour", load(ASSETS + "surfaces/%s_colour.png" % surface))
		material.set_shader_parameter("surface_detail", load(ASSETS + "surfaces/%s_detail.png" % surface))
		var size: Array = street.sizes[surface]
		material.set_shader_parameter("surface_size", Vector2(size[0], size[1]))
	for key in values:
		material.set_shader_parameter(key, values[key])
	return material


func place(mesh: Mesh, name: String, folder: String) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.name = name
	node.mesh = mesh
	put(node, folder)
	return node


func add_ground() -> void:
	var bytes := FileAccess.open(ASSETS + "ground_meshes.bin", FileAccess.READ)
	for entry: Dictionary in street.meshes:
		var name := String(entry.name)
		var kind := name.get_slice("~", 0).get_slice("_", 2)
		var layer := int(name.get_slice("_", 1))
		var count := int(entry.corners)
		bytes.seek(int(entry.offset))
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = bytes.get_buffer(count * 12).to_vector3_array()
		arrays[Mesh.ARRAY_NORMAL] = bytes.get_buffer(count * 12).to_vector3_array()
		var values := bytes.get_buffer(count * 4).to_float32_array()
		if kind in ["land", "contact", "paving", "setts", "kerb", "gutter", "road"]:
			var uvs := PackedVector2Array()
			uvs.resize(count)
			for i in count:
				uvs[i].x = values[i]
			arrays[Mesh.ARRAY_TEX_UV] = uvs
		arrays[Mesh.ARRAY_INDEX] = bytes.get_buffer(int(entry.indices) * 4).to_int32_array()
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		if kind == "contact":
			mesh.surface_set_material(0, keep(shader_material("contact", ""), "contact"))
		else:
			var settings: Array = GROUND[kind]
			var settings_ := {"kind": settings[0], "puddles": settings[2], "damp": settings[3]}
			# Shader colours are given as they look on screen; these are the browser game's linear ones.
			if settings[0] == 5:
				settings_["paint"] = (Color(0.50, 0.31, 0.035) if kind == "paintyellow" else Color(0.50, 0.50, 0.47)).linear_to_srgb()
			if kind == "land":
				settings_["grass_colour"] = load(PHOTOS + "grass_colour.webp")
				settings_["grass_gain"] = float(photos.grass.gain)
			if kind == "paving":
				for other: Array in [["flags", "flags"], ["tar", "asphalt"]]:
					settings_[other[0] + "_colour"] = load(PHOTOS + other[1] + "_colour.webp")
					settings_[other[0] + "_detail"] = load(PHOTOS + other[1] + "_detail.webp")
					settings_[other[0] + "_gain"] = float(photos[other[1]].gain)
			mesh.surface_set_material(0, keep(shader_material("ground", settings[1], settings_), "ground_" + kind))
		var node := place(keep(mesh, name), name, "Ground")
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if kind == "land" else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		# Only the lowest layer throws light about; the rest lie on it.
		node.gi_mode = GeometryInstance3D.GI_MODE_STATIC if kind in ["land", "grass", "wood"] else GeometryInstance3D.GI_MODE_DISABLED
		if SEEN.has(kind):
			node.visibility_range_end = SEEN[kind] + TILE * 0.7
		elif kind == "road" and layer > 16:
			node.visibility_range_end = 170 + TILE * 0.7 # over yellow lines; further off, the wide road below shows
		if kind == "contact":
			node.sorting_offset = -100


func add_buildings() -> void:
	for source: MeshInstance3D in meshes_in("buildings"):
		var name := String(source.name).get_slice("~", 0)
		var mesh := source.mesh
		if name == "slate":
			mesh.surface_set_material(0, keep(shader_material("roof", "slate"), "roof"))
		elif name == "trim":
			mesh.surface_set_material(0, keep(shader_material("trim", "render"), "trim"))
		else:
			var lit := 0.4 if name.ends_with("ground") else 0.3 if name.begins_with("facade_5") else 0.2
			var style := int(name.get_slice("_", 1))
			var photo: String = WALLS[style]
			mesh.surface_set_material(0, keep(shader_material("facade", name, {
				"lit_share": lit, "surface_mask": load(ASSETS + "surfaces/%s_mask.png" % name),
				"photo_colour": load(PHOTOS + photo + "_colour.webp"), "photo_detail": load(PHOTOS + photo + "_detail.webp"),
				"photo_metres": float(photos[photo].metres), "photo_gain": float(photos[photo].gain) * (0.45 if style == 5 else 1.0), "photo_share": 1.0, "photo_strength": {"concrete": 0.3, "ashlar": 0.8}.get(photo, 1.0),
			}), "wall_" + name))
		var node := place(keep(mesh, String(source.name)), String(source.name), "Buildings")
		if name == "trim":
			node.visibility_range_end = 260 + TILE * 0.7
			node.gi_mode = GeometryInstance3D.GI_MODE_DISABLED


## Hides what stands behind houses, so that the graphics card need not draw it. Each is a plain wall, a
## little lower than the real one.
func add_occluders() -> void:
	var tiles := {}
	for house: Array in street.houses: # [ground, top, x, z, x, z, ...]
		var tile := Vector2i((Vector2(house[2], house[3]) / TILE).floor())
		if not tiles.has(tile):
			tiles[tile] = [PackedVector3Array(), PackedInt32Array()]
		var points: PackedVector3Array = tiles[tile][0]
		var index: PackedInt32Array = tiles[tile][1]
		var corners := (house.size() - 2) / 2
		for n in corners:
			var a := Vector2(house[2 + n * 2], house[3 + n * 2])
			var b := Vector2(house[2 + (n + 1) % corners * 2], house[3 + (n + 1) % corners * 2])
			if a.distance_to(b) < 3:
				continue
			var first := points.size()
			points.append_array([Vector3(a.x, house[0], a.y), Vector3(b.x, house[0], b.y), Vector3(b.x, house[1], b.y), Vector3(a.x, house[1], a.y)])
			index.append_array([first, first + 1, first + 2, first, first + 2, first + 3])
		tiles[tile] = [points, index]
	for tile: Vector2i in tiles:
		var shape := ArrayOccluder3D.new()
		shape.set_arrays(tiles[tile][0], tiles[tile][1])
		var node := OccluderInstance3D.new()
		node.name = "Hides%d_%d" % [tile.x + 40, tile.y + 40]
		node.occluder = keep(shape, node.name)
		put(node, "Occluders")


func add_plain(file: String, folder: String) -> void:
	for source: MeshInstance3D in meshes_in(file):
		if source.name.begins_with("masonry"):
			source.mesh.surface_set_material(0, keep(shader_material("masonry", "pennant"), "masonry"))
		elif source.name.begins_with("hedge"):
			source.mesh.surface_set_material(0, keep(shader_material("hedge", "leaves"), "hedge"))
		place(keep(source.mesh, String(source.name)), String(source.name), folder)


## Many copies of a mesh, as one node for each square of the map. `list` is [Transform3D, Color] for each.
func scatter(mesh: Mesh, name: String, folder: String, list: Array, until: float, square := 64.0, colours := false) -> Array[MultiMeshInstance3D]:
	var tiles := {}
	for entry: Array in list:
		var at: Vector3 = entry[0].origin
		var tile := Vector2i((Vector2(at.x, at.z) / square).floor())
		if not tiles.has(tile):
			tiles[tile] = []
		tiles[tile].append(entry)
	var made: Array[MultiMeshInstance3D] = []
	for tile: Vector2i in tiles:
		var mine: Array = tiles[tile]
		var middle := Vector3((tile.x + 0.5) * square, mine[0][0].origin.y, (tile.y + 0.5) * square)
		var many := MultiMesh.new()
		many.transform_format = MultiMesh.TRANSFORM_3D
		many.use_colors = colours
		many.mesh = mesh
		many.instance_count = mine.size()
		# All in one go: places set one at a time are lost on saving when there is no screen.
		var values := PackedFloat32Array()
		for entry: Array in mine:
			var t: Basis = entry[0].basis
			var o: Vector3 = entry[0].origin - middle
			values.append_array([t.x.x, t.y.x, t.z.x, o.x, t.x.y, t.y.y, t.z.y, o.y, t.x.z, t.y.z, t.z.z, o.z])
			if colours:
				var c: Color = entry[1]
				values.append_array([c.r, c.g, c.b, c.a])
		many.buffer = values
		var node := MultiMeshInstance3D.new()
		node.name = "%s~%d_%d" % [name, tile.x + 100, tile.y + 100]
		node.multimesh = many
		node.position = middle
		if until:
			node.visibility_range_end = until + square * 0.5
		put(node, folder)
		made.append(node)
	return made


func add_lamps() -> void:
	var list := []
	for lamp: Array in street.lamps:
		list.append([Transform3D(Basis(Vector3.UP, lamp[3]), Vector3(lamp[0], lamp[1], lamp[2])), Color.WHITE])
	for part: MeshInstance3D in meshes_in("lamp"):
		var name := String(part.name)
		# The heads shine a long way off, over the town.
		for node in scatter(keep(part.mesh, name), name, "Lamps", list, 1100 if name == "lamp_head" else 330):
			if name == "lamp_head":
				node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				node.gi_mode = GeometryInstance3D.GI_MODE_DISABLED


func place_of(at: Dictionary) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, at.turn).scaled(Vector3.ONE * at.size), Vector3(at.x, at.y, at.z))


## The meshes of everything there are many of, by set and level.
func models() -> Dictionary:
	var found := {}
	for source: MeshInstance3D in meshes_in("models"):
		var bits := String(source.name).split("_") # set, level, part
		var key := bits[0] + "_" + bits[1]
		if not found.has(key):
			found[key] = []
		found[key].append(source)
	return found


## Sorts the trees into squares for scripts/trees.gd, and draws the far ones in large squares.
func add_trees() -> void:
	var all := models()
	var sorted := {"cell": 32.0, "kinds": [], "cells": {}}
	for entry: Dictionary in street.places:
		if not entry.tree:
			continue
		var kind: int = sorted.kinds.size()
		sorted.kinds.append(kind)
		var list := []
		for at: Dictionary in entry.at:
			var stands := place_of(at)
			var tint := Color(at.colour[0], at.colour[1], at.colour[2])
			list.append([stands, tint])
			var cell := Vector2i((Vector2(at.x, at.z) / sorted.cell).floor())
			if not sorted.cells.has(cell):
				sorted.cells[cell] = [PackedFloat32Array(), PackedFloat32Array(), PackedFloat32Array(), PackedFloat32Array()]
			var b := stands.basis
			var o := stands.origin
			sorted.cells[cell][kind].append_array([b.x.x, b.y.x, b.z.x, o.x, b.x.y, b.y.y, b.z.y, o.y, b.x.z, b.y.z, b.z.z, o.z, tint.r, tint.g, tint.b, 1])
		for level in 3:
			for source: MeshInstance3D in all["set%d_%d" % [entry.set, level]]:
				var mesh := source.mesh
				var looks := mesh.surface_get_material(0)
				var part := String(looks.resource_name)
				if part == "bark":
					mesh.surface_set_material(0, keep(shader_material("bark", "bark"), "bark"))
				else:
					mesh.surface_set_material(0, keep(shader_material("leaves", "", {"picture": looks.albedo_texture}), "leaves"))
				var kept: Mesh = keep(mesh, "tree%d_%d_%s" % [kind, level, part])
				if level == 2:
					for node in scatter(kept, "far%d" % kind, "FarTrees", list, 1200, TILE, true):
						node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
						node.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	FileAccess.open(ASSETS + "trees.bin", FileAccess.WRITE).store_var(sorted)


func add_models() -> void:
	var all := models()
	for entry: Dictionary in street.places:
		if entry.tree:
			continue
		# Traffic lights are switched a folder at a time.
		var folder := "Signal%d%s" % [entry.signal.streets, entry.signal.light] if entry.signal else "Props"
		var list := []
		for at: Dictionary in entry.at:
			list.append([place_of(at), Color.WHITE])
		for source: MeshInstance3D in all["set%d_0" % entry.set]:
			var looks := source.mesh.surface_get_material(0)
			if entry.signal and looks is BaseMaterial3D and looks.emission_energy_multiplier > 2:
				looks.emission_energy_multiplier = 1.6 # any brighter and red looks white
			for node in scatter(keep(source.mesh, String(source.name)), String(source.name), folder, list, entry.levels[0]):
				if entry.signal:
					node.gi_mode = GeometryInstance3D.GI_MODE_DISABLED


## Saves the everyday cars for the traffic to use, and stands some in the car parks.
func add_traffic() -> void:
	var meshes := {}
	for source: MeshInstance3D in meshes_in("traffic"):
		var name := String(source.name)
		var mesh := source.mesh
		if name.ends_with("_body"):
			var picture := (mesh.surface_get_material(0) as BaseMaterial3D).albedo_texture
			mesh.surface_set_material(0, keep(shader_material("traffic_body", "", {"picture": picture}), name + "_paint"))
		elif not name.ends_with("_wheels"):
			mesh.surface_set_material(0, keep(shader_material("traffic_lamp", ""), "traffic_lamp"))
		meshes[name] = keep(mesh, name)
	var lists := {}
	for parked: Dictionary in street.parked:
		var up := Vector3(parked.nx, parked.ny, parked.nz)
		var side := Basis(Vector3.UP, parked.turn).x.slide(up).normalized()
		var stands := Transform3D(Basis(side, up, side.cross(up)), Vector3(parked.x, parked.y, parked.z))
		if not lists.has(parked.kind):
			lists[parked.kind] = []
		lists[parked.kind].append([stands, Color(parked.colour[0], parked.colour[1], parked.colour[2])])
	for kind: String in lists:
		for part in ["body", "wheels"]:
			for node in scatter(meshes["%s_%s" % [kind, part]], "%s_%s" % [kind, part], "Parked", lists[kind], 210 if part == "body" else 90, 64.0, part == "body"):
				node.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
				if part == "wheels":
					node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
