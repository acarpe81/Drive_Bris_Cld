extends SceneTree
## Puts the exported pieces together as street.tscn, with every tree, lamp and bench as its own node,
## so that the street can be opened and changed in the Godot editor. Run it after importing:
##   godot --headless --path godot --script res://tools/build_street.gd

const ASSETS := "res://assets/"
const SODIUM := Color(1, 0.56, 0.22)
const GROUND := {
	# name in the export: [shader kind, texture, puddles, damp]
	"paving": [0, "paving", 0.605, 0.42], "edging": [11, "paving", 0.6, 0.4], "grass": [1, "grass", 0.6, 0.4],
	"gravel": [2, "gravel", 0.6, 0.35], "bed": [3, "grass", 0.6, 0.4], "road": [4, "asphalt", 0.552, 0.62],
	"paint": [5, "asphalt", 0.6, 0.55], "paintyellow": [5, "asphalt", 0.6, 0.55], "water": [6, "paving", 0.6, 0.4],
	"quay": [7, "setts", 0.62, 0.4], "setts": [8, "setts", 0.6, 0.6], "kerb": [9, "paving", 0.7, 0.35],
	"gutter": [10, "asphalt", 0.47, 0.75],
}

var street: Dictionary
var root_node: Node3D
var saved := {}


func _init() -> void:
	street = JSON.parse_string(FileAccess.get_file_as_string(ASSETS + "street.json"))
	DirAccess.make_dir_recursive_absolute(ASSETS + "built")
	root_node = Node3D.new()
	root_node.name = "Street"
	add_ground()
	add_buildings()
	add_plain("landmarks", "Landmarks")
	add_plain("signs", "Signs")
	add_lamps()
	add_models()
	add_traffic()
	keep(siren(), "siren")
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
		ResourceSaver.save(resource, path, ResourceSaver.FLAG_COMPRESS)
		saved[name] = load(path)
	return saved[name]


func meshes_in(file: String) -> Array[Node]:
	var scene: Node = (load(ASSETS + file + ".glb") as PackedScene).instantiate()
	return scene.find_children("*", "MeshInstance3D", true, false)


func shader_material(shader: String, surface: String, values := {}) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = load("res://shaders/%s.gdshader" % shader)
	if surface:
		material.set_shader_parameter("surface_colour", load(ASSETS + "surfaces/%s_colour.png" % surface))
		material.set_shader_parameter("surface_detail", load(ASSETS + "surfaces/%s_detail.png" % surface))
		var size: Array = street.sizes[surface.trim_suffix("")]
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
	for source: MeshInstance3D in meshes_in("ground"):
		var name := String(source.name)
		var kind := name.get_slice("~", 0).get_slice("_", 2)
		var mesh := source.mesh
		if kind == "contact":
			mesh.surface_set_material(0, keep(shader_material("contact", ""), "contact"))
		else:
			var settings: Array = GROUND[kind]
			var values := {"kind": settings[0], "puddles": settings[2], "damp": settings[3]}
			# Shader colours are given as they look on screen; these are the browser game's linear ones.
			if settings[0] == 5:
				values["paint"] = (Color(0.50, 0.31, 0.035) if kind == "paintyellow" else Color(0.50, 0.50, 0.47)).linear_to_srgb()
			mesh.surface_set_material(0, keep(shader_material("ground", settings[1], values), "ground_" + kind))
		var node := place(keep(mesh, name), name, "Ground")
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		# Only the lowest layer throws light about; the rest lie on it.
		node.gi_mode = GeometryInstance3D.GI_MODE_STATIC if kind in ["paving", "grass"] or name.contains("17_road") else GeometryInstance3D.GI_MODE_DISABLED
		if kind == "contact":
			node.sorting_offset = -100


func add_buildings() -> void:
	for source: MeshInstance3D in meshes_in("buildings"):
		var name := String(source.name).get_slice("~", 0)
		var mesh := source.mesh
		if name == "slate":
			mesh.surface_set_material(0, keep(shader_material("roof", "slate"), "roof"))
		else:
			var lit := 0.4 if name.ends_with("ground") else 0.3 if name.begins_with("facade_5") else 0.2
			mesh.surface_set_material(0, keep(shader_material("facade", name, {"lit_share": lit}), "wall_" + name))
		place(keep(mesh, String(source.name)), String(source.name), "Buildings")


func add_plain(file: String, folder: String) -> void:
	for source: MeshInstance3D in meshes_in(file):
		place(keep(source.mesh, String(source.name)), String(source.name), folder)


func add_lamps() -> void:
	var parts := meshes_in("lamp")
	var number := 0
	for lamp: Dictionary in street.lamps:
		number += 1
		var post := Node3D.new()
		post.name = "Lamp%d" % number
		post.position = Vector3(lamp.x, 0, lamp.z)
		post.rotation.y = atan2(-lamp.armZ, lamp.armX)
		put(post, "Lamps")
		for part: MeshInstance3D in parts:
			var node := MeshInstance3D.new()
			node.name = String(part.name)
			node.mesh = keep(part.mesh, String(part.name))
			node.visibility_range_end = 450
			if part.name == "lamp_head":
				node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			post.add_child(node)
			node.owner = root_node
		var light := SpotLight3D.new()
		light.name = "Light"
		light.position = Vector3(1.36, 6.5, 0)
		light.rotation.x = -PI / 2
		light.light_color = SODIUM
		light.light_energy = 9.0
		light.light_volumetric_fog_energy = 0.7
		light.spot_range = 22
		light.spot_angle = 74
		light.spot_attenuation = 1.1
		light.spot_angle_attenuation = 0.7
		light.shadow_enabled = true
		light.shadow_blur = 1.4
		light.distance_fade_enabled = true
		light.distance_fade_begin = 130
		light.distance_fade_length = 30
		light.distance_fade_shadow = 45
		post.add_child(light)
		light.owner = root_node


func add_models() -> void:
	var models := {}
	for source: MeshInstance3D in meshes_in("models"):
		var bits := String(source.name).split("_") # set, level, part
		var key := bits[0] + "_" + bits[1]
		if not models.has(key):
			models[key] = []
		models[key].append(source)
	for entry: Dictionary in street.places:
		var number := 0
		# Traffic lights are switched a folder at a time.
		var folder := "Trees" if entry.tree else "Props"
		if entry.signal:
			folder = "Signal%d%s" % [entry.signal.streets, entry.signal.light]
		for at: Dictionary in entry.at:
			number += 1
			var thing := Node3D.new()
			thing.name = "%s%d_%d" % ["Tree" if entry.tree else "Prop", entry.set, number]
			thing.position = Vector3(at.x, at.y, at.z)
			thing.rotation.y = at.turn
			thing.scale = Vector3.ONE * at.size
			put(thing, folder)
			for level in entry.levels.size():
				for source: MeshInstance3D in models["set%d_%d" % [entry.set, level]]:
					var mesh := source.mesh
					var looks := mesh.surface_get_material(0)
					var leafy := looks.resource_name == "leaves"
					if looks.resource_name == "bark":
						mesh.surface_set_material(0, keep(shader_material("bark", ""), "bark"))
					elif entry.signal and looks is BaseMaterial3D and looks.emission_energy_multiplier > 2:
						looks.emission_energy_multiplier = 1.6 # any brighter and red looks white
					elif leafy:
						mesh.surface_set_material(0, keep(shader_material("leaves", "", {"picture": looks.albedo_texture}), "leaves"))
					var node := MeshInstance3D.new()
					node.name = String(source.name)
					node.mesh = keep(mesh, String(source.name))
					if entry.levels[level]:
						node.visibility_range_end = entry.levels[level]
					if level > 0:
						node.visibility_range_begin = entry.levels[level - 1]
					if entry.signal:
						node.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
					if leafy:
						node.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
						if at.get("colour"):
							node.set_instance_shader_parameter("tint", Vector3(at.colour[0], at.colour[1], at.colour[2]))
					thing.add_child(node)
					node.owner = root_node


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
	var number := 0
	for parked: Dictionary in street.parked:
		number += 1
		var car := Node3D.new()
		car.name = "Parked%d" % number
		car.position = Vector3(parked.x, 0, parked.z)
		car.rotation.y = parked.turn
		put(car, "Parked")
		for part in ["body", "wheels"]:
			var node := MeshInstance3D.new()
			node.name = part
			node.mesh = meshes["%s_%s" % [parked.kind, part]]
			node.visibility_range_end = 210 if part == "body" else 90
			node.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
			if part == "body":
				node.set_instance_shader_parameter("paint", Vector3(parked.colour[0], parked.colour[1], parked.colour[2]))
			else:
				node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			car.add_child(node)
			node.owner = root_node


## The wail of src/vehicle/siren.js, worked out here so that there is no recording to license: a
## buzzing tone that sweeps up and down, once round for each repeat.
func siren() -> AudioStreamWAV:
	const RATE := 44100
	const SWEEP := 3.6 # seconds
	const MIDDLE := 950.0
	const RANGE := 380.0
	var count := int(RATE * SWEEP)
	var sound := PackedFloat32Array()
	sound.resize(count)
	var phase := 0.0 # MIDDLE * SWEEP is a whole number, so that the ends meet
	var most := 0.0
	for i in count:
		var pitch := MIDDLE + RANGE * (1 - 4 * absf(fposmod(float(i) / count + 0.25, 1) - 0.5))
		phase = fposmod(phase + pitch / RATE, 1)
		var value := 0.0
		for n in range(1, 13):
			# How much of each overtone gets through the horn, which is loudest near 1200 Hz.
			var off := 0.8 * (pitch * n / 1200 - 1200 / (pitch * n))
			value += sin(TAU * n * phase) / n / sqrt(1 + off * off)
		sound[i] = value
		most = maxf(most, absf(value))
	var bytes := PackedByteArray()
	bytes.resize(count * 2)
	for i in count:
		bytes.encode_s16(i * 2, int(sound[i] / most * 26000))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = RATE
	wav.data = bytes
	wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
	wav.loop_end = count
	return wav
