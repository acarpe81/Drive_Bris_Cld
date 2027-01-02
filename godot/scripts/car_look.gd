class_name CarLook
## The detailed car models: finishes the imported model with this engine's paint, glass and lamps,
## and leans, steers and rolls it.

## Clear parts, in the order they are drawn: each covers the ones before it.
const GLASS := ["clear", "lens", "glass", "privacy", "shade"]
## Parts too small, too flat or too hidden for their shadows to be seen.
const NO_SHADOW := ["letters", "seam", "chrome", "projector", "screen", "drl", "beam", "tail", "red", "bowl", "inside", "groove", "led_case", "grille", "dark"]
## Parts behind the doors, which must not come through them when they are dented.
const INSIDE := ["inside", "cloth", "screen", "uniform", "vest", "skin", "dark"]
## Lamps that the game turns on and off. Names may end in the side they are on.
const SWITCHED := ["lamp", "strobe", "red", "head", "brake", "covert", "visor", "rear", "cluster", "main", "sign"]

const SPRING := 10.5 # how fast the body rocks, in radians a second
const DAMPING := 0.5 # 1 would stop it without any rocking

var model: Node3D
var body: Node3D
var hubs: Array[Node3D] = []
var tyres: Array[Node3D] = []
var lamps := {} # name to material
var wheel := 0.0
var roll := 0.0
var pitch := 0.0
var roll_speed := 0.0
var pitch_speed := 0.0
var crumple: Crumple
var fixed: Array[Array] = [] # parts that move whole when the car is dented: the part, the place on the car it goes along with, and how far it has moved
var steam: GPUParticles3D
static var plain := false # whether cars throw the shadows of boxes; see `throw_shadow`
var boxes: Array[MeshInstance3D] = []


## A plain material that dents with the car. It takes the brightness of a lamp under the same name as Godot's own
## materials do.
class Part:
	extends ShaderMaterial
	var emission_energy_multiplier := 0.0:
		set(value):
			emission_energy_multiplier = value
			set_shader_parameter("glow", value)

	func _init(from: BaseMaterial3D) -> void:
		resource_name = from.resource_name
		shader = load("res://shaders/car_part.gdshader")
		set_shader_parameter("colour", from.albedo_color)
		set_shader_parameter("roughness", from.roughness)
		set_shader_parameter("metallic", from.metallic)
		set_shader_parameter("specular", from.metallic_specular)
		set_shader_parameter("shaded", from.vertex_color_use_as_albedo)
		if from.emission_enabled:
			set_shader_parameter("light", from.emission)
			emission_energy_multiplier = from.emission_energy_multiplier


## `shape` has the shader's sizes: axle, wheel, arch and dirt. `without` is a part of the model to leave out,
## and `paint` a colour to use instead of the model's own and its markings.
func _init(file: String, shape: Dictionary, without := "", paint := Color.TRANSPARENT, dents: Crumple = null) -> void:
	crumple = dents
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
		# Wheels keep their shape, and so do small parts that are models of their own.
		var bends := crumple != null and mesh.get_parent() != null and _is_flat(mesh)
		var kind := name if bends else name + " whole"
		if not done.has(kind):
			done[kind] = _finish(from, shape, file.get_base_dir(), paint, bends)
		mesh.material_override = done[kind]
		if crumple and not bends and mesh.get_parent() == body:
			fixed.append([mesh, mesh.position, Vector3.ZERO])
		if name.contains("@") or name in GLASS or name in NO_SHADOW or lamps.has(name):
			mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


	if crumple:
		for i in 4:
			fixed.append([hubs[i], hubs[i].position, Vector3.ZERO])
		_add_steam()
		crumple.changed.connect(_dent)


## Whether a part of the body is modelled in the measure of the whole car.
func _is_flat(mesh: Node3D) -> bool:
	var node := mesh
	while node != body:
		if node == null or node == model or not node.transform.is_equal_approx(Transform3D.IDENTITY):
			return false
		node = node.get_parent() as Node3D
	return true


## Lets the inside of doors, which are cut out after the model is finished, dent too.
func dent_doors() -> void:
	if crumple == null:
		return
	var done := {}
	for mesh: MeshInstance3D in body.find_children("*", "MeshInstance3D", true, false):
		var from := mesh.material_override as StandardMaterial3D
		if from == null or from.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED:
			continue
		var door := mesh.get_parent() as CarDoor
		if (door and (mesh.position + door.position).length() < 0.001) or (door == null and mesh.get_parent() == body and mesh.name.begins_with("Jamb")):
			if not done.has(from):
				done[from] = Part.new(from)
				done[from].shader = load("res://shaders/car_lining.gdshader")
				crumple.dress(done[from])
				done[from].set_shader_parameter("within", 0.06)
			mesh.material_override = done[from]
		elif door and mesh.mesh is BoxMesh: # the armrest and the pocket
			fixed.append([mesh, Vector3(crumple.wide * door.side, 0.7, door.position.z + mesh.position.z), Vector3.ZERO])


## The car has been hit, or mended.
func _dent() -> void:
	for entry in fixed:
		var part: Node3D = entry[0]
		var by := crumple.shift_at(entry[1])
		if part in hubs:
			by = Vector3(by.x, 0, by.z).limit_length(0.12) # the wheels are held by more than the bodywork
		elif part.get_parent() is CarDoor and part is MeshInstance3D and part.mesh is BoxMesh:
			by *= 1.35 # behind the door's skin, wherever that creases
		part.position += by - entry[2]
		entry[2] = by


## Steam from a broken radiator, and smoke once the engine has suffered.
func show_steam(speed: float) -> void:
	var much := clampf((crumple.nose - 0.22) / 0.25, 0, 1)
	steam.emitting = much > 0
	steam.amount_ratio = maxf(0.05, much * (1.0 - 0.6 * clampf(speed / 20, 0, 1)))
	var dark := clampf((crumple.harm - 0.65) / 0.3, 0, 1)
	((steam.draw_pass_1 as QuadMesh).material as StandardMaterial3D).albedo_color = Color(0.62, 0.64, 0.66).lerp(Color(0.09, 0.09, 0.095), dark)


func _add_steam() -> void:
	steam = spray(0.35, 0)
	steam.name = "Steam"
	steam.position = Vector3(0, 0.95, -crumple.half + 0.75)
	steam.amount = 60
	steam.lifetime = 2.4
	steam.local_coords = false
	steam.emitting = false
	var rise: ParticleProcessMaterial = steam.process_material
	rise.emission_box_extents = Vector3(0.45, 0.05, 0.3)
	rise.spread = 22
	rise.initial_velocity_min = 0.5
	rise.initial_velocity_max = 1.5
	rise.inherit_velocity_ratio = 0.15
	rise.gravity = Vector3(0.25, 0.7, 0.1)
	rise.damping_min = 0.4
	rise.damping_max = 0.9
	model.add_child(steam)


## The suspect's car has a painted "shell" under skins called name@order. The police car has a "body" and
## "letters" that share one picture of its markings, which lies next to the model.
func _finish(from: BaseMaterial3D, shape: Dictionary, folder: String, paint: Color, bends := false) -> Material:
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
		if bends:
			crumple.dress(pane)
		return pane
	if name not in ["shell", "body", "letters"] and not skinned:
		if from.roughness > 0.6:
			from.metallic_specular = 0.2 # or rubber and cloth look brown under the street lamps
		var lamp := from.emission_enabled and name.get_slice("_", 0) in SWITCHED
		if bends and from.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED:
			var part := Part.new(from)
			crumple.dress(part)
			if name in INSIDE:
				part.set_shader_parameter("within", 0.12)
			if lamp:
				lamps[name] = part
				part.emission_energy_multiplier = 0
			return part
		if lamp:
			lamps[name] = from
			from.emission_energy_multiplier = 0
		if from.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED:
			from.render_priority = 60
		if name == "tyre":
			from.cull_mode = BaseMaterial3D.CULL_DISABLED # the ribs of the tread are modelled facing inwards
		return from

	var look := ShaderMaterial.new()
	look.shader = load("res://shaders/%s.gdshader" % {"shell": "car_shell", "body": "car_wrap"}.get(name, "car_skin"))
	for key: String in shape:
		look.set_shader_parameter(key, shape[key])
	look.set_shader_parameter("roughness", from.roughness)
	if bends:
		crumple.dress(look)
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
static func ground_shade(half_size: Vector2, track: float, axle: float, ahead := 0.0) -> MeshInstance3D:
	var made := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = half_size * 2 + Vector2.ONE
	var look := ShaderMaterial.new()
	look.shader = load("res://shaders/car_ground.gdshader")
	look.set_shader_parameter("half_size", half_size)
	look.set_shader_parameter("wheels", Vector2(track, axle))
	look.set_shader_parameter("ahead", ahead)
	plane.material = look
	made.mesh = plane
	made.position.y = 0.025
	made.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	made.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	return made


## Leans out of bends, dips under braking, steers the front wheels and rolls them all.
func pose(left_accel: float, forward_accel: float, wheel_angle: float, speed: float, dt: float) -> void:
	# The body leans on its springs, and rocks a little past where it settles.
	var moment := minf(dt, 0.03)
	roll_speed += ((_leaning(-left_accel) - roll) * SPRING * SPRING - 2 * DAMPING * SPRING * roll_speed) * moment
	pitch_speed += ((_leaning(forward_accel) - pitch) * SPRING * SPRING - 2 * DAMPING * SPRING * pitch_speed) * moment
	roll += roll_speed * moment
	pitch += pitch_speed * moment
	body.rotation = Vector3(pitch, 0, roll)
	for i in 4:
		if i < 2:
			hubs[i].rotation.y = wheel_angle
		tyres[i].rotation.x = fposmod(tyres[i].rotation.x - speed * dt / wheel, TAU)


## How far the body leans for a pull in m/s², in radians: less and less for each m/s² more.
static func _leaning(pull: float) -> float:
	return 0.0055 * pull / (1 + absf(pull) / 30)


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


## Lets two plain boxes throw the car's shadow in place of its hundreds of thousands of triangles, which every light
## near it would draw again, or goes back, as `plain` says. They fit inside a car of this half length, half width and height.
func throw_shadow(long: float, wide: float, high: float) -> void:
	if plain == (not boxes.is_empty()):
		return
	for box in boxes:
		box.free()
	boxes.clear()
	for part: GeometryInstance3D in model.find_children("*", "GeometryInstance3D", true, false):
		if plain and part.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_ON:
			part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			part.set_meta("cast", true)
		elif not plain and part.has_meta("cast"):
			part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
			part.remove_meta("cast")
	if not plain:
		return
	# Size and middle: up to the windows, and the cabin above.
	for shape: Array in [[Vector3(wide * 1.86, high * 0.36, long * 1.9), Vector3(0, high * 0.36, 0)],
			[Vector3(wide * 1.5, high * 0.4, long * 1.1), Vector3(0, high * 0.7, long * 0.15)]]:
		var box := MeshInstance3D.new()
		box.mesh = BoxMesh.new()
		box.mesh.size = shape[0]
		box.position = shape[1]
		box.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
		box.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		body.add_child(box)
		boxes.append(box)
