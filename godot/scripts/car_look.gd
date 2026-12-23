class_name CarLook
## The detailed car models: finishes the exported model with this engine's paint, glass and lamps,
## and leans, steers and rolls it.

const ASSETS := "res://assets/"

var model: Node3D
var body: Node3D
var hubs: Array[Node3D] = []
var tyres: Array[Node3D] = []
var lamps := {} # name to material
var wheel := 0.385
var roll := 0.0
var pitch := 0.0


## `shape` has the shader's sizes: axle, wheel, arch and dirt. `boxes` place the pictures of the
## window openings, for a car with an inside.
func _init(file: String, shape: Dictionary, boxes := {}) -> void:
	wheel = shape.wheel
	model = (load(ASSETS + file + ".glb") as PackedScene).instantiate()
	model.name = "Model"
	body = model.find_child("Body")
	for i in 4:
		hubs.append(model.find_child("Hub%d" % i))
		tyres.append(model.find_child("Tyre%d" % i))
	var done := {}
	for mesh: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		mesh.gi_mode = GeometryInstance3D.GI_MODE_DYNAMIC
		var from := mesh.mesh.surface_get_material(0) as BaseMaterial3D
		if not done.has(from.resource_name):
			done[from.resource_name] = _finish(from, shape, boxes)
		mesh.material_override = done[from.resource_name]
		if from.resource_name.contains("@"):
			mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _finish(from: BaseMaterial3D, shape: Dictionary, boxes: Dictionary) -> Material:
	var name := from.resource_name
	if name != "shell" and not name.contains("@"):
		if from.emission_enabled and name.get_slice("_", 0) in ["lamp", "strobe", "red", "head"]:
			lamps[name] = from
			from.emission_energy_multiplier = 0
		if from.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED:
			from.render_priority = 60
		return from

	var look := ShaderMaterial.new()
	look.shader = load("res://shaders/%s.gdshader" % ("car_shell" if name == "shell" else "car_skin"))
	for key: String in shape:
		look.set_shader_parameter(key, shape[key])
	look.set_shader_parameter("roughness", from.roughness)
	if name == "shell":
		look.set_shader_parameter("colour", from.albedo_color)
		look.set_shader_parameter("has_windows", not boxes.is_empty())
		for side: String in boxes:
			var b: Array = boxes[side]
			look.set_shader_parameter(side + "_window", load(ASSETS + "window_%s.png" % side))
			look.set_shader_parameter(side + "_box", Vector4(b[0], b[1], b[2], b[3]))
		return look
	look.render_priority = int(name.get_slice("@", 1))
	look.set_shader_parameter("picture", from.albedo_texture)
	look.set_shader_parameter("metallic", from.metallic)
	look.set_shader_parameter("dirt", shape.dirt * (0.45 if from.roughness < 0.2 else 1.0))
	look.set_shader_parameter("is_glass", from.roughness < 0.1)
	if name.begins_with("brake"):
		lamps["brake"] = look
	if from.emission_enabled:
		look.set_shader_parameter("glow", from.emission_energy_multiplier)
	return look


## Leans out of bends, dips under braking, steers the front wheels and rolls them all.
func pose(left_accel: float, forward_accel: float, wheel_angle: float, speed: float, dt: float) -> void:
	var ease_by := 1 - exp(-8 * dt)
	roll += (-left_accel * 0.005 - roll) * ease_by
	pitch += (forward_accel * 0.0045 - pitch) * ease_by
	body.rotation = Vector3(pitch, 0, roll)
	for i in 4:
		if i < 2:
			hubs[i].rotation.y = wheel_angle
		tyres[i].rotation.x = fposmod(tyres[i].rotation.x - speed * dt / wheel, TAU)


static func spray_strength(speed: float) -> float:
	return clampf((speed - 6) / 18, 0, 1)


## Water thrown up behind the wheels on the wet road.
static func spray(track: float, axle: float) -> GPUParticles3D:
	var fly := ParticleProcessMaterial.new()
	fly.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	fly.emission_box_extents = Vector3(track + 0.12, 0.08, 0.2)
	fly.direction = Vector3(0, 1, 0)
	fly.spread = 40
	fly.initial_velocity_min = 0.8
	fly.initial_velocity_max = 2.4
	fly.inherit_velocity_ratio = 0.4
	fly.gravity = Vector3(0, -2.4, 0)
	fly.damping_min = 1.5
	fly.damping_max = 3.0
	var grow := Curve.new()
	grow.add_point(Vector2(0, 0.25))
	grow.add_point(Vector2(1, 1))
	fly.scale_curve = CurveTexture.new()
	fly.scale_curve.curve = grow
	var fade := Gradient.new()
	fade.offsets = PackedFloat32Array([0, 0.12, 1])
	fade.colors = PackedColorArray([Color(1, 1, 1, 0), Color(1, 1, 1, 1), Color(1, 1, 1, 0)])
	fly.color_ramp = GradientTexture1D.new()
	fly.color_ramp.gradient = fade

	var soft := GradientTexture2D.new()
	soft.fill = GradientTexture2D.FILL_RADIAL
	soft.fill_from = Vector2(0.5, 0.5)
	soft.fill_to = Vector2(1, 0.5)
	soft.gradient = Gradient.new()
	soft.gradient.colors = PackedColorArray([Color(1, 1, 1, 0.13), Color(1, 1, 1, 0)])
	var drop := QuadMesh.new()
	drop.size = Vector2(1.7, 1.7)
	var mist := StandardMaterial3D.new()
	mist.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mist.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mist.vertex_color_use_as_albedo = true
	mist.albedo_color = Color(0.62, 0.66, 0.7)
	mist.albedo_texture = soft
	mist.roughness = 1
	mist.proximity_fade_enabled = true
	mist.proximity_fade_distance = 0.4
	drop.material = mist

	var made := GPUParticles3D.new()
	made.name = "Spray"
	made.position = Vector3(0, 0.2, axle + 0.3)
	made.amount = 110
	made.lifetime = 0.85
	made.process_material = fly
	made.draw_pass_1 = drop
	made.emitting = false
	made.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	made.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	made.visibility_aabb = AABB(Vector3(-15, -2, -15), Vector3(30, 8, 40))
	return made
