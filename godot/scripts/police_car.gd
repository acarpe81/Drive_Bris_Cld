class_name PoliceCar
extends CharacterBody3D
## The BMW X5 from the browser game, with real headlights and blue lights.

const WHEEL_RADIUS := 0.385
const ASSETS := "res://assets/"

var handling := Handling.new()
var lights_on := false
var street: Dictionary
## Turned off while something else, such as a test, is steering.
var player_drives := true
var pedals := {"throttle": 0.0, "brake": 0.0, "steer": 0.0, "handbrake": false}

var body: Node3D
var hubs: Array[Node3D] = []
var tyres: Array[Node3D] = []
var lamps := {} # name to material
var beacons: Array[OmniLight3D] = []
var brake_glow: OmniLight3D
var roll := 0.0
var pitch := 0.0


func _ready() -> void:
	motion_mode = CharacterBody3D.MOTION_MODE_FLOATING
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(1.94, 1.2, 4.8)
	shape.shape = box
	shape.position = Vector3(0, 0.9, 0.07)
	add_child(shape)

	var model: Node3D = (load(ASSETS + "police.glb") as PackedScene).instantiate()
	add_child(model)
	body = model.find_child("Body")
	for i in 4:
		hubs.append(model.find_child("Hub%d" % i))
		tyres.append(model.find_child("Tyre%d" % i))
	var done := {}
	for mesh: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		mesh.gi_mode = GeometryInstance3D.GI_MODE_DYNAMIC
		var from := mesh.mesh.surface_get_material(0) as BaseMaterial3D
		if not done.has(from.resource_name):
			done[from.resource_name] = _finish(from)
		mesh.material_override = done[from.resource_name]
		if from.resource_name.contains("@"):
			mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_add_lights()


## Swaps the exported look for one that uses this engine's paint, glass and lamps.
func _finish(from: BaseMaterial3D) -> Material:
	var name := from.resource_name
	if name == "shell":
		var shell := ShaderMaterial.new()
		shell.shader = load("res://shaders/car_shell.gdshader")
		shell.set_shader_parameter("colour", from.albedo_color)
		shell.set_shader_parameter("roughness", from.roughness)
		for side in ["side", "top", "rear"]:
			var b: Array = street.windowBoxes[side]
			shell.set_shader_parameter(side + "_window", load(ASSETS + "window_%s.png" % side))
			shell.set_shader_parameter(side + "_box", Vector4(b[0], b[1], b[2], b[3]))
		return shell
	if name.contains("@"):
		var skin := ShaderMaterial.new()
		skin.shader = load("res://shaders/car_skin.gdshader")
		skin.render_priority = int(name.get_slice("@", 1))
		skin.set_shader_parameter("picture", from.albedo_texture)
		skin.set_shader_parameter("roughness", from.roughness)
		skin.set_shader_parameter("metallic", from.metallic)
		skin.set_shader_parameter("dirt", 0.36 if from.roughness < 0.2 else 0.8)
		skin.set_shader_parameter("is_glass", from.roughness < 0.1)
		if name.begins_with("brake"):
			lamps["brake"] = skin
			skin.set_shader_parameter("colour", Color(1, 1, 1, 0))
		elif from.emission_enabled:
			skin.set_shader_parameter("glow", from.emission_energy_multiplier)
		return skin
	if from.emission_enabled and name.get_slice("_", 0) in ["lamp", "strobe", "red", "head"]:
		lamps[name] = from
		from.emission_energy_multiplier = 0
	if from.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED:
		from.render_priority = 60
	return from


func _add_lights() -> void:
	for side in [-1, 1]:
		var beam := SpotLight3D.new()
		beam.position = Vector3(side * 0.68, 0.9, -2.42)
		beam.rotation = Vector3(-0.075, side * -0.03, 0)
		beam.light_color = Color(0.9, 0.94, 1)
		beam.light_energy = 9
		beam.light_size = 0.04
		beam.light_volumetric_fog_energy = 0.35
		beam.spot_range = 55
		beam.spot_angle = 33
		beam.spot_attenuation = 0.9
		beam.spot_angle_attenuation = 1.6
		beam.shadow_enabled = true
		body.add_child(beam)

		var blue := OmniLight3D.new()
		blue.position = Vector3(side * 0.85, 2.15, 0.28)
		blue.light_color = Color(0.06, 0.2, 1)
		blue.light_energy = 0
		blue.omni_range = 40
		blue.omni_attenuation = 1.0
		blue.light_volumetric_fog_energy = 0.5
		blue.shadow_enabled = true
		body.add_child(blue)
		beacons.append(blue)
	brake_glow = OmniLight3D.new()
	brake_glow.position = Vector3(0, 0.95, 2.85)
	brake_glow.light_color = Color(1, 0.07, 0.03)
	brake_glow.omni_range = 9
	brake_glow.light_energy = 0.25
	body.add_child(brake_glow)


func put_at(x: float, z: float, heading: float) -> void:
	handling = Handling.new()
	handling.heading = heading
	position = Vector3(x, 0, z)
	rotation = Vector3(0, heading, 0)
	reset_physics_interpolation()


func _read_player() -> void:
	var key := func(a: Key, b: Key) -> float: return 1.0 if Input.is_physical_key_pressed(a) or Input.is_physical_key_pressed(b) else 0.0
	var stick := Input.get_joy_axis(0, JOY_AXIS_LEFT_X)
	if absf(stick) < 0.12:
		stick = 0
	pedals.throttle = maxf(key.call(KEY_W, KEY_UP), Input.get_joy_axis(0, JOY_AXIS_TRIGGER_RIGHT))
	pedals.brake = maxf(key.call(KEY_S, KEY_DOWN), Input.get_joy_axis(0, JOY_AXIS_TRIGGER_LEFT))
	pedals.steer = key.call(KEY_A, KEY_LEFT) - key.call(KEY_D, KEY_RIGHT) - stick
	pedals.handbrake = Input.is_physical_key_pressed(KEY_SPACE) or Input.is_joy_button_pressed(0, JOY_BUTTON_A)


func _physics_process(dt: float) -> void:
	if player_drives:
		_read_player()
	var before := position
	handling.step(pedals.throttle, pedals.brake, pedals.steer, pedals.handbrake, dt)
	rotation.y = handling.heading
	velocity = Vector3(handling.velocity.x, 0, handling.velocity.y)
	move_and_slide()
	position.y = 0
	if get_slide_collision_count() > 0:
		# Scraping along a wall costs speed and stops the car spinning.
		var after := Vector2(velocity.x, velocity.z)
		handling.velocity = after * (1.0 - 0.8 * dt)
		handling.yaw_rate *= exp(-8 * dt)
	if not can_stand(position.x, position.z) and can_stand(before.x, before.z):
		position = before
		handling.velocity *= -0.2
	_pose(dt)


## Whether a place is inside the trial area and not in the river.
func can_stand(x: float, z: float) -> bool:
	var at := Vector2(x, z)
	if at.distance_to(Vector2(street.centre[0], street.centre[1])) > 190:
		return false
	for pool: Dictionary in street.water:
		if _inside(at, pool.outer) and not pool.holes.any(func(hole: Array) -> bool: return _inside(at, hole)):
			return street.roads.any(func(road: Dictionary) -> bool: return _on_road(at, road))
	return true


func _inside(at: Vector2, ring: Array) -> bool:
	var inside := false
	var j := ring.size() - 1
	for i in ring.size():
		var a: Array = ring[i]
		var b: Array = ring[j]
		if (a[1] > at.y) != (b[1] > at.y) and at.x < (b[0] - a[0]) * (at.y - a[1]) / (b[1] - a[1]) + a[0]:
			inside = not inside
		j = i
	return inside


func _on_road(at: Vector2, road: Dictionary) -> bool:
	for i in range(1, road.points.size()):
		var a := Vector2(road.points[i - 1][0], road.points[i - 1][1])
		var b := Vector2(road.points[i][0], road.points[i][1])
		if Geometry2D.get_closest_point_to_segment(at, a, b).distance_to(at) < road.width / 2:
			return true
	return false


func _pose(dt: float) -> void:
	var ease_by := 1 - exp(-8 * dt)
	roll += (-handling.left_accel * 0.005 - roll) * ease_by
	pitch += (handling.forward_accel * 0.0045 - pitch) * ease_by
	body.rotation = Vector3(pitch, 0, roll)
	for i in 4:
		if i < 2:
			hubs[i].rotation.y = handling.wheel_angle
		tyres[i].rotation.x -= handling.forward_speed() * dt / WHEEL_RADIUS


func _process(_dt: float) -> void:
	flash(Time.get_ticks_msec() / 1000.0)


## Sets every lamp for a time in seconds, with the browser game's pattern (src/vehicle/beacons.js).
func flash(time: float) -> void:
	var turn := fposmod(time, 0.8) / 0.8
	var half := fposmod(turn * 2, 1)
	var lamp := 1.0 if half < 0.3 or (half > 0.45 and half < 0.75) else 0.0
	var beat := fposmod(time, 0.56) / 0.56
	var t := fposmod(beat * 2, 1)
	var strobe := 1.0 if t < 0.18 or (t > 0.28 and t < 0.46) or (t > 0.56 and t < 0.74) else 0.0
	for side in 2:
		var mine := lights_on and (turn < 0.5) == (side == 0)
		var quick := strobe if lights_on and (beat < 0.5) == (side == 0) else 0.0
		_shine(["lamp_left", "lamp_right"][side], lamp * 26 if mine else 0.0)
		_shine("strobe_%d" % side, quick * 20)
		_shine("red_%d" % side, quick * 12)
		_shine("head_%d" % side, 12.0 if mine else 0.0)
		beacons[side].light_energy = 9.0 * sin(PI * half) if mine else 0.0
	lamps.brake.set_shader_parameter("glow", 9.0 if handling.braking else 0.0)
	lamps.brake.set_shader_parameter("colour", Color(1, 1, 1, 1 if handling.braking else 0))
	brake_glow.light_energy = 1.6 if handling.braking else 0.25


func _shine(name: String, energy: float) -> void:
	if lamps.has(name):
		lamps[name].emission_energy_multiplier = energy
