class_name SuspectCar
extends CharacterBody3D
## The red hatchback that the suspect drives.

## The car hit something solid, losing this much speed in m/s.
signal bumped(speed: float, at: Vector2)

var suspect: Suspect
var look: CarLook
var last_speed := 0.0


func _ready() -> void:
	motion_mode = CharacterBody3D.MOTION_MODE_FLOATING
	collision_layer = 0
	collision_mask = Walls.HOUSES | Walls.RAILS | Walls.THINGS
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(1.8, 1.2, 4)
	shape.shape = box
	shape.position.y = 0.9
	add_child(shape)
	look = CarLook.new("suspect", {"axle": 1.27, "wheel": 0.32, "arch": 0.388, "dirt": 1.15})
	add_child(look.model)
	add_child(CarLook.spray(0.74, 1.27))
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
	position = Vector3(suspect.pos.x, 0, suspect.pos.y)
	rotation.y = suspect.heading
	velocity = Vector3(suspect.velocity.x, 0, suspect.velocity.y)
	move_and_slide()
	var left := Vector2(velocity.x, velocity.z)
	bumped.emit((suspect.velocity - left).length(), suspect.pos)
	suspect.velocity = left
	suspect.pos = Vector2(position.x, position.z)


func show_state(dt: float) -> void:
	var at := Vector3(suspect.pos.x, 0, suspect.pos.y)
	var jumped := position.distance_to(at) > 5
	position = at
	rotation.y = suspect.heading
	if jumped or not visible:
		reset_physics_interpolation()
	show()
	var accel := (suspect.speed - last_speed) / dt
	last_speed = suspect.speed
	var bend := atan(2.54 * suspect.turning / maxf(absf(suspect.speed), 3)) if suspect.speed else 0.0
	look.pose(suspect.turning * suspect.speed, clampf(accel, -13, 7), clampf(bend, -0.6, 0.6), suspect.speed, dt)
	look.lamps.brake.set_shader_parameter("glow", 10.0 if suspect.braking else 2.5)
	$Spray.amount_ratio = CarLook.spray_strength(absf(suspect.speed))
	$Spray.emitting = $Spray.amount_ratio > 0
