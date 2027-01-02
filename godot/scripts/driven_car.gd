class_name DrivenCar
extends CharacterBody3D
## What every vehicle that the player can drive as one of the emergency services has in common: it moves by
## Handling, stops at walls, crumples and stands on the slope. Those that extend it add the model as `look` and the
## lights. Call `size_up` in _init, and `super()` in _ready.

## The car hit something solid, losing this much speed in m/s.
signal bumped(speed: float, at: Vector2)
## It is sliding along something solid.
signal scraped(at: Vector2)

var long := 2.35 # half its length, and half its width
var wide := 0.95
var weight := 2050.0 # kg, with everybody and everything in it
var axle := 1.4325 # metres from the middle to each axle
var track := 0.815 # and to each wheel
## The bodywork as crashes have left it. It lasts until `mend`.
var crumple: Crumple
var handling := Handling.new()
var lights_on := false
## Turned off while something else, such as a test, is steering.
var player_drives := true
## While its driver is out of it, it brakes to a halt and stays there.
var held := false
## Whether it is rubbing along something solid.
var scraping := false
var engine := "police" # which of Sounds.ENGINES it has
## The sirens to choose from, each a sound and its name, and the sound of the horn button.
var sirens: Array = Sounds.SIRENS
var horn := "horn"
## Metres that the camera stays further back and higher than behind a car.
var view_back := 0.0
var view_up := 0.0
var pedals := {"throttle": 0.0, "brake": 0.0, "steer": 0.0, "handbrake": false}
var shape: CollisionShape3D
var look: CarLook


func size_up(half_length: float, half_width: float, kilos: float, to_axle: float, to_wheel: float, bodywork: Crumple) -> void:
	long = half_length
	wide = half_width
	weight = kilos
	axle = to_axle
	track = to_wheel
	crumple = bodywork


func _ready() -> void:
	motion_mode = CharacterBody3D.MOTION_MODE_FLOATING
	collision_layer = 0
	shape = CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(wide * 2, 1.2, long * 2)
	shape.shape = box
	add_child(shape)
	crumple.claim(true)
	crumple.changed.connect(_reshape)
	_equip()


## `y` is a height near the surface it should stand on.
func put_at(x: float, z: float, heading: float, y := 1000.0) -> void:
	handling = Handling.new()
	_equip()
	handling.heading = heading
	handling.pos = Vector2(x, z)
	handling.y = y
	Terrain.settle(handling)
	_stand()
	reset_physics_interpolation()


## Tells the handling what it is driving. A heavier vehicle adds `handling.carry` here.
func _equip() -> void:
	handling.half = long
	handling.wide = wide
	handling.mass = weight
	handling.crumple = crumple
	_reshape()


## Good as new.
func mend() -> void:
	crumple.mend()


## What stops at walls is as long as what is left of the car.
func _reshape() -> void:
	var box: BoxShape3D = shape.shape
	box.size.z = handling.nose() + handling.tail()
	handling.feel()


## What the player is doing with the keys or the gamepad.
static func ask_player() -> Dictionary:
	var key := func(a: Key, b: Key) -> float: return 1.0 if Input.is_physical_key_pressed(a) or Input.is_physical_key_pressed(b) else 0.0
	var stick := Pad.axis(JOY_AXIS_LEFT_X)
	if absf(stick) < 0.12:
		stick = 0
	var asked := {}
	asked.throttle = maxf(key.call(KEY_W, KEY_UP), Pad.axis(JOY_AXIS_TRIGGER_RIGHT))
	asked.brake = maxf(key.call(KEY_S, KEY_DOWN), Pad.axis(JOY_AXIS_TRIGGER_LEFT))
	asked.steer = key.call(KEY_A, KEY_LEFT) - key.call(KEY_D, KEY_RIGHT) - stick
	asked.handbrake = Input.is_physical_key_pressed(KEY_SPACE) or Pad.pressed(JOY_BUTTON_A)
	return asked


## Moves the car for one step and stops it at walls.
func drive(dt: float) -> void:
	if player_drives:
		pedals = ask_player()
	if held:
		var rolling := handling.forward_speed()
		pedals = {"throttle": 1.0 if rolling < -0.4 else 0.0, "brake": 1.0 if rolling > 0.4 else 0.0, "steer": 0.0, "handbrake": absf(rolling) <= 0.4}
	var ahead := CarState.facing(handling.heading) * 1.5
	handling.climb = (Terrain.surface(handling.pos + ahead, handling.y) - Terrain.surface(handling.pos - ahead, handling.y)) / 3
	handling.step(pedals.throttle, pedals.brake, pedals.steer, pedals.handbrake, dt)
	position = Vector3(handling.pos.x, handling.y, handling.pos.y)
	rotation.y = handling.heading
	# Walls stand on the flat plan of the map, so what hits them stays down there.
	shape.position = Vector3(0, 0.9 - handling.y, (handling.tail() - handling.nose()) / 2)
	collision_mask = Walls.facing(handling, Walls.HOUSES | Walls.RAILS | Walls.THINGS | Walls.LAMPS)
	velocity = Vector3(handling.velocity.x, 0, handling.velocity.y)
	move_and_slide()
	scraping = get_slide_collision_count() > 0
	if scraping:
		handling.pos = Vector2(position.x, position.z)
		bumped.emit(hit_walls(handling, self, dt, scraped.emit), handling.pos)
		position = Vector3(handling.pos.x, position.y, handling.pos.y)
	handling.pos = Vector2(position.x, position.z)
	Terrain.settle(handling)


## What becomes of a car whose body has just slid into something solid. `sparks` is called with where it scrapes
## along. Returns how hard it hit, in m/s.
static func hit_walls(it: CarState, moved: CharacterBody3D, dt: float, sparks: Callable) -> float:
	var hardest := 0.0
	for i in moved.get_slide_collision_count():
		hardest = maxf(hardest, _hit(it, moved.get_slide_collision(i), dt, sparks))
	# Scraping along a wall costs speed and stops the car spinning.
	it.velocity *= 1.0 - 0.8 * dt
	if hardest < 1:
		it.yaw_rate *= exp(-8 * dt)
	return hardest


static func _hit(it: CarState, touch: KinematicCollision3D, dt: float, sparks: Callable) -> float:
	var out := Vector2(touch.get_normal().x, touch.get_normal().z).normalized()
	if out == Vector2.ZERO:
		return 0
	var at := Vector2.ZERO
	for i in touch.get_collision_count():
		var p := touch.get_position(i)
		at += Vector2(p.x, p.z) / touch.get_collision_count()
	var sharp := 1.0
	var solid := touch.get_collider() as Walls
	if solid:
		var thing := solid.shape_owner_get_shape(solid.shape_find_owner(touch.get_collider_shape_index()), 0) as CylinderShape3D
		if thing == null and absf(it.inside(at).x) > it.wide * 0.8:
			at = it.pressed_by(out)
		elif thing == null: # the corner of a house, between the car's own corners
			sharp = 1.4
		if thing:
			sharp = sqrt(it.wide * 2 / clampf(thing.radius * 2 + 0.3, 0.4, it.wide * 2))
	var hard := it.hit_wall(at, out, sharp)
	var along := absf(it.velocity.dot(Vector2(-out.y, out.x)))
	if along > 3:
		it.rubbed += dt
		sparks.call(at)
		if it.rubbed > 0.12: # not at every step, as it takes a while
			it.rubbed = 0
			var place := it.inside(at)
			it.crumple.scrape(Vector2(place.x, -place.y), 0.05 + along * 0.012)
	return hard


## Shows the car where it ended up, once other cars have pushed it about.
func show_state(dt: float) -> void:
	Terrain.settle(handling)
	_stand()
	look.pose(handling.left_accel, handling.forward_accel, handling.wheel_angle, handling.forward_speed(), dt)
	var spray: GPUParticles3D = look.model.get_node("Spray")
	spray.amount_ratio = CarLook.spray_strength(handling.velocity.length())
	spray.emitting = spray.amount_ratio > 0
	look.show_steam(handling.velocity.length())


## Places the model on the slope.
func _stand() -> void:
	var stance := Terrain.stance(handling.pos, handling.heading, handling.y, axle, track)
	position = stance.origin
	rotation = Vector3(0, handling.heading, 0)
	look.model.basis = basis.inverse() * stance.basis
