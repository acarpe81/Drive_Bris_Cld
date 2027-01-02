class_name SuspectCar
extends CharacterBody3D
## The red hatchback that the suspect drives, or the player in a game as the getaway driver.

## The car hit something solid, losing this much speed in m/s.
signal bumped(speed: float, at: Vector2)
## It is sliding along something solid.
signal scraped(at: Vector2)

# The front doors, as metres ahead of the middle and up, and the hinge as metres out and ahead.
const DOOR := [Vector2(0.90, 0.29), Vector2(0.92, 0.60), Vector2(0.86, 0.95), Vector2(0.80, 0.995), Vector2(0.55, 1.145), Vector2(0.10, 1.415), Vector2(-0.29, 1.435), Vector2(-0.30, 0.97), Vector2(-0.28, 0.29)]
const WINDOW := [Vector2(0.735, 0.985), Vector2(0.54, 1.098), Vector2(0.09, 1.366), Vector2(-0.215, 1.385), Vector2(-0.225, 0.985)]
const HINGE := Vector2(0.86, 0.90)

var suspect: Suspect
## Whether the player has it, and is not chasing it.
var getaway := false
## Turned off while something else, such as a test, is steering.
var player_drives := true
var pedals := {"throttle": 0.0, "brake": 0.0, "steer": 0.0, "handbrake": false}
## Whether it is rubbing along something solid.
var scraping := false
var handling: Handling:
	get: return suspect.handling
var shape: CollisionShape3D
var look: CarLook
var last_speed := 0.0
var doors: Array[CarDoor] = [] # the driver's, on the right, and then the passenger's
var beams: Array[SpotLight3D] = [] # left and right
var lamp := OmniLight3D.new() # inside, lit while a door is open


func _ready() -> void:
	motion_mode = CharacterBody3D.MOTION_MODE_FLOATING
	collision_layer = 0
	shape = CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(1.8, 1.2, 4)
	shape.shape = box
	add_child(shape)
	look = CarLook.new("res://assets/suspect.glb", {"axle": 1.27, "wheel": 0.32, "arch": 0.388, "dirt": 1.15}, "", Color.TRANSPARENT, suspect.crumple)
	suspect.crumple.changed.connect(_reshape)
	add_child(look.model)
	look.model.add_child(CarLook.spray(0.74, 1.27))
	look.model.add_child(CarLook.ground_shade(Vector2(0.86, 1.98), 0.74, 1.27))
	for side in [-1, 1]:
		var beam := SpotLight3D.new()
		beam.position = Vector3(side * 0.58, 0.7, -2.05)
		beam.rotation.x = -0.075
		beam.light_color = Color(1, 0.9, 0.74)
		beam.light_energy = 5
		beam.light_volumetric_fog_energy = 0.3
		beam.spot_range = 42
		beam.spot_angle = 32
		beam.spot_attenuation = 0.9
		beam.spot_angle_attenuation = 1.6
		look.body.add_child(beam)
		beams.append(beam)
	for side in [1, -1]:
		doors.append(CarDoor.new(look.body, side, DOOR, WINDOW, HINGE, 0.95))
	look.dent_doors()
	throw_shadow()
	_furnish()
	hide()


func throw_shadow() -> void:
	look.throw_shadow(suspect.half, suspect.wide, 1.42)


## The seats and the rest that can be seen once a window is broken. The model is a shell with a block inside.
func _furnish() -> void:
	for mesh: MeshInstance3D in look.body.find_children("*", "MeshInstance3D", false, false):
		var size := mesh.mesh.get_aabb().size
		if size.z > 3 and size.x > 1 and size.y < 0.6 and mesh.position.y > 0.4:
			mesh.hide()
	var cloth := StandardMaterial3D.new()
	cloth.albedo_color = Color(0.10, 0.10, 0.115)
	cloth.roughness = 0.95
	var plastic := StandardMaterial3D.new()
	plastic.albedo_color = Color(0.05, 0.05, 0.053)
	plastic.roughness = 0.7
	# Size, place and tilt.
	var blocks := [
		[plastic, Vector3(1.44, 0.04, 2.6), Vector3(0, 0.25, 0.05), 0.0], [plastic, Vector3(1.4, 0.5, 0.05), Vector3(0, 0.5, -1.02), 0.0],
		[plastic, Vector3(1.36, 0.24, 0.34), Vector3(0, 0.80, -0.82), 0.0], [plastic, Vector3(0.20, 0.16, 0.9), Vector3(0, 0.36, -0.2), 0.0],
		[cloth, Vector3(1.24, 0.22, 0.5), Vector3(0, 0.40, 0.85), 0.0], [cloth, Vector3(1.24, 0.60, 0.14), Vector3(0, 0.74, 1.12), 0.35],
	]
	for x in [-0.36, 0.36]:
		blocks.append([cloth, Vector3(0.47, 0.13, 0.50), Vector3(x, 0.335, -0.22), -0.08])
		blocks.append([cloth, Vector3(0.45, 0.60, 0.12), Vector3(x, 0.68, 0.23), 0.36])
		blocks.append([cloth, Vector3(0.24, 0.16, 0.09), Vector3(x, 1.07, 0.37), 0.36])
	for block: Array in blocks:
		var shape := BoxMesh.new()
		shape.size = block[1]
		_fit(shape, block[0], block[2], Vector3(block[3], 0, 0))
	var wheel := TorusMesh.new()
	wheel.inner_radius = 0.165
	wheel.outer_radius = 0.190
	_fit(wheel, plastic, Vector3(0.36, 0.86, -0.50), Vector3(1.15, 0, 0))
	var column := CylinderMesh.new()
	column.top_radius = 0.03
	column.bottom_radius = 0.05
	column.height = 0.26
	_fit(column, plastic, Vector3(0.36, 0.81, -0.62), Vector3(1.15, 0, 0))
	lamp.position = Vector3(0, 1.36, 0.02)
	lamp.light_color = Color(1, 0.86, 0.66)
	lamp.light_energy = 0
	lamp.omni_range = 1.7
	lamp.light_specular = 0.1
	look.body.add_child(lamp)


func _fit(shape: Mesh, material: Material, at: Vector3, tilt: Vector3) -> void:
	var part := MeshInstance3D.new()
	part.mesh = shape
	part.material_override = material
	part.position = at
	part.rotation = tilt
	part.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	look.body.add_child(part)


## Whole and shut, for another chase.
func mend() -> void:
	suspect.crumple.mend()
	suspect.damage = 0
	for door in doors:
		door.mend()
	lamp.light_energy = 0


## Puts it somewhere for the player to drive off from. `y` is a height near the surface it should stand on.
func put_at(x: float, z: float, heading: float, y := 1000.0) -> void:
	suspect.pos = Vector2(x, z)
	suspect.heading = heading
	suspect.y = y
	suspect.velocity = Vector2.ZERO
	suspect.speed = 0
	suspect.turning = 0
	suspect.yaw_rate = 0
	suspect.adrift = 0
	suspect.equip()
	Terrain.settle(suspect)
	suspect.tell_handling()
	position = Terrain.stance(suspect.pos, heading, suspect.y, 1.27, 0.74).origin
	rotation.y = heading
	reset_physics_interpolation()


## Reads the player's keys or gamepad.
func read_player() -> void:
	if player_drives:
		pedals = PoliceCar.ask_player()


func _reshape() -> void:
	(shape.shape as BoxShape3D).size.z = suspect.nose() + suspect.tail()
	for i in 2:
		beams[i].light_energy = 5 * (1.0 - smoothstep(0.1, 0.2, suspect.crumple.corners[i]))


## Rolls the suspect on for one step and stops it at walls.
func move(dt: float) -> void:
	position = Vector3(suspect.pos.x, suspect.y, suspect.pos.y)
	rotation.y = suspect.heading
	shape.position = Vector3(0, 0.9 - suspect.y, (suspect.tail() - suspect.nose()) / 2)
	collision_mask = Walls.facing(suspect, Walls.HOUSES | Walls.RAILS | Walls.THINGS)
	velocity = Vector3(suspect.velocity.x, 0, suspect.velocity.y)
	move_and_slide()
	scraping = get_slide_collision_count() > 0
	if getaway:
		suspect.pos = Vector2(position.x, position.z)
		if scraping:
			bumped.emit(PoliceCar.hit_walls(suspect, self, dt, scraped.emit), suspect.pos)
		Terrain.settle(suspect)
		return
	var left := Vector2(velocity.x, velocity.z)
	for i in get_slide_collision_count(): # Godot stops a car that meets a wall squarely, but lets it keep its speed
		var out := Vector2(get_slide_collision(i).get_normal().x, get_slide_collision(i).get_normal().z).normalized()
		left -= out * minf(0, left.dot(out))
	var lost := suspect.velocity - left
	bumped.emit(lost.length(), suspect.pos)
	suspect.pos = Vector2(position.x, position.z)
	if get_slide_collision_count() > 0 and lost.length() > Crumple.LEAST:
		var out := -lost.normalized()
		suspect.pos -= out * suspect.struck(suspect.pressed_by(out), out, lost.length())
	suspect.velocity = left
	Terrain.settle(suspect)


func show_state(dt: float) -> void:
	Terrain.settle(suspect)
	var stance := Terrain.stance(suspect.pos, suspect.heading, suspect.y, 1.27, 0.74)
	var jumped := position.distance_to(stance.origin) > 5
	position = stance.origin
	rotation.y = suspect.heading
	look.model.basis = Basis(Vector3.UP, suspect.heading).inverse() * stance.basis
	if jumped or not visible:
		reset_physics_interpolation()
	show()
	var accel := (suspect.speed - last_speed) / dt
	last_speed = suspect.speed
	var bend := atan(2.54 * suspect.turning / maxf(absf(suspect.speed), 3)) if suspect.speed else 0.0
	look.pose(suspect.turning * suspect.speed, clampf(accel, -13, 7), clampf(bend, -0.6, 0.6), suspect.speed, dt)
	look.lamps.brake.set_shader_parameter("glow", 10.0 if suspect.braking else 2.5)
	var spray: GPUParticles3D = look.model.get_node("Spray")
	spray.amount_ratio = CarLook.spray_strength(absf(suspect.speed))
	spray.emitting = spray.amount_ratio > 0
	look.show_steam(absf(suspect.speed))
