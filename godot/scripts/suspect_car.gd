class_name SuspectCar
extends CharacterBody3D
## The red hatchback that the suspect drives.

## The car hit something solid, losing this much speed in m/s.
signal bumped(speed: float, at: Vector2)

var suspect: Suspect
var shape: CollisionShape3D
var look: CarLook
var last_speed := 0.0


func _ready() -> void:
	motion_mode = CharacterBody3D.MOTION_MODE_FLOATING
	collision_layer = 0
	shape = CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(1.8, 1.2, 4)
	shape.shape = box
	add_child(shape)
	look = CarLook.new("res://assets/suspect.glb", {"axle": 1.27, "wheel": 0.32, "arch": 0.388, "dirt": 1.15})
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
	hide()


## Rolls the suspect on for one step and stops it at walls.
func move(_dt: float) -> void:
	position = Vector3(suspect.pos.x, suspect.y, suspect.pos.y)
	rotation.y = suspect.heading
	shape.position.y = 0.9 - suspect.y
	collision_mask = Walls.facing(suspect, Walls.HOUSES | Walls.RAILS | Walls.THINGS)
	velocity = Vector3(suspect.velocity.x, 0, suspect.velocity.y)
	move_and_slide()
	var left := Vector2(velocity.x, velocity.z)
	bumped.emit((suspect.velocity - left).length(), suspect.pos)
	suspect.velocity = left
	suspect.pos = Vector2(position.x, position.z)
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
