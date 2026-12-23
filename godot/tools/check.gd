extends SceneTree
## Drives the car without a screen and checks that it behaves:
##   godot --headless --path godot --script res://tools/check.gd

var failures := 0


func _init() -> void:
	run.call_deferred()


func expect(what: String, fine: bool, found: Variant) -> void:
	print("ok    " if fine else "WRONG ", what, ": ", found)
	if not fine:
		failures += 1


func drive(car: PoliceCar, seconds: float, throttle: float, brake := 0.0, steer := 0.0) -> void:
	car.pedals = {"throttle": throttle, "brake": brake, "steer": steer, "handbrake": false}
	for i in int(seconds * 120):
		await physics_frame


func run() -> void:
	var main: Node3D = (load("res://main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	var car: PoliceCar = main.car
	car.player_drives = false
	await physics_frame

	var from := car.position
	await drive(car, 4, 1)
	var speed := car.handling.forward_speed()
	expect("speed after 4 s of throttle, m/s", speed > 14 and speed < 26, speed)
	expect("distance covered, m", car.position.distance_to(from) > 25, car.position.distance_to(from))
	await drive(car, 4, 0, 1)
	expect("speed after braking then reversing, m/s", car.handling.forward_speed() < 0.5, car.handling.forward_speed())

	# Straight at the houses on the north side.
	car.put_at(430, -78, 0)
	await drive(car, 5, 1)
	var inside: bool = main.street.walls.any(func(wall: Dictionary) -> bool: return car._inside(Vector2(car.position.x, car.position.z), wall.outer))
	expect("a wall stops the car, position", not inside and car.position.z > -125, car.position)

	# Every way out from the statue ends inside the trial area and out of the water.
	for degrees in range(0, 360, 45):
		car.put_at(438, 20, deg_to_rad(degrees))
		await drive(car, 12, 1, 0, 0.05)
		var at := Vector2(car.position.x, car.position.z)
		expect("heading %d ends somewhere allowed" % degrees, car.can_stand(at.x, at.y), at)

	# Round the corners of the square with the wheel hard over.
	car.put_at(480, -73, -PI / 2)
	await drive(car, 2, 1)
	await drive(car, 1.2, 0.3, 0, -1)
	expect("turning right changes the heading, degrees", rad_to_deg(car.handling.heading) < -130, rad_to_deg(car.handling.heading))
	print("%d wrong" % failures)
	quit(1 if failures else 0)
