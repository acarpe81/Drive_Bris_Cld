class_name CarLook
## The detailed car models: finishes the imported model with this engine's paint, glass and lamps,
## and leans, steers and rolls it.

## Clear parts, in the order they are drawn: each covers the ones before it.
const GLASS := ["clear", "lens", "glass", "privacy", "shade"]
## Parts too small, too flat or too hidden for their shadows to be seen.
const NO_SHADOW := ["letters", "seam", "chrome", "projector", "screen", "drl", "beam", "tail", "red", "bowl", "inside", "groove", "led_case", "grille", "dark"]
## Lamps that the game turns on and off. Names may end in the side they are on.
const SWITCHED := ["lamp", "strobe", "red", "head", "brake", "covert", "visor", "rear", "cluster", "main", "sign"]

var model: Node3D
var body: Node3D
var hubs: Array[Node3D] = []
var tyres: Array[Node3D] = []
var lamps := {} # name to material
var wheel := 0.0
var roll := 0.0
var pitch := 0.0


## `shape` has the shader's sizes: axle, wheel, arch and dirt. `without` is a part of the model to leave out,
## and `paint` a colour to use instead of the model's own and its markings.
func _init(file: String, shape: Dictionary, without := "", paint := Color.TRANSPARENT) -> void:
	wheel = shape.wheel
	model = (load(file) as PackedScene).instantiate()
	model.name = "Model"
	body = model.find_child("Body")
	if without:
		body.get_node(without).free()
	for i in 4:
		hubs.append(model.find_child("Hub%d" % i))
		tyres.append(model.find_child("Tyre%d" % i))
	var done := {}
	for mesh: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		mesh.gi_mode = GeometryInstance3D.GI_MODE_DYNAMIC
		var from := mesh.mesh.surface_get_material(0) as BaseMaterial3D
		var name := from.resource_name
		if not done.has(name):
			done[name] = _finish(from, shape, file.get_base_dir(), paint)
		mesh.material_override = done[name]
		if name.contains("@") or name in GLASS or name in NO_SHADOW or lamps.has(name):
			mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


## The suspect's car has a painted "shell" under skins called name@order. The police car has a "body" and
## "letters" that share one picture of its markings, which lies next to the model.
func _finish(from: BaseMaterial3D, shape: Dictionary, folder: String, paint: Color) -> Material:
	var name := from.resource_name
	from = from.duplicate() # or a car made later from the same file would get these changes too
	if paint.a > 0 and name in ["body", "plain"]:
		from.albedo_color = paint
	var skinned := name.contains("@")
	if name in GLASS:
		var pane := ShaderMaterial.new()
		pane.shader = load("res://shaders/car_glass.gdshader")
		pane.render_priority = 50 + GLASS.find(name)
		if paint.a > 0 and name == "privacy":
			from.albedo_color.a = 0.70 # clear enough to see the lamps behind it
		pane.set_shader_parameter("colour", from.albedo_color)
		return pane
	if name not in ["shell", "body", "letters"] and not skinned:
		if from.emission_enabled and name.get_slice("_", 0) in SWITCHED:
			lamps[name] = from
			from.emission_energy_multiplier = 0
		if from.roughness > 0.6:
			from.metallic_specular = 0.2 # or rubber and cloth look brown under the street lamps
		if from.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED:
			from.render_priority = 60
		return from

	var look := ShaderMaterial.new()
	look.shader = load("res://shaders/%s.gdshader" % {"shell": "car_shell", "body": "car_wrap"}.get(name, "car_skin"))
	for key: String in shape:
		look.set_shader_parameter(key, shape[key])
	look.set_shader_parameter("roughness", from.roughness)
	if name == "shell" or name == "body":
		look.set_shader_parameter("colour", from.albedo_color)
	if name == "body" and paint.a > 0:
		look.set_shader_parameter("mirrored", 0.25) # or a dark car looks grey, as the sky shows where houses should
	if name == "letters" or (name == "body" and paint.a == 0):
		look.set_shader_parameter("picture", load(folder + "/markings.png"))
	if name == "letters":
		look.render_priority = 1
	if not skinned:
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


## The dark patch that a car makes on the road under it.
static func ground_shade(half_size: Vector2, track: float, axle: float) -> MeshInstance3D:
	var made := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = half_size * 2 + Vector2.ONE
	var look := ShaderMaterial.new()
	look.shader = load("res://shaders/car_ground.gdshader")
	look.set_shader_parameter("half_size", half_size)
	look.set_shader_parameter("wheels", Vector2(track, axle))
	plane.material = look
	made.mesh = plane
	made.position.y = 0.025
	made.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	made.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	return made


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
