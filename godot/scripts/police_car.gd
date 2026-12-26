class_name PoliceCar
extends CharacterBody3D
## The player's car, a police Volvo XC60 made by tools/police_car, with real headlights and blue lights. It is
## either marked or, with its lights hidden, unmarked.

## The car hit something solid, losing this much speed in m/s.
signal bumped(speed: float, at: Vector2)
## It is sliding along something solid.
signal scraped(at: Vector2)

const AXLE := 1.4325 # metres from the middle to each axle
const TRACK := 0.815 # and to each wheel
const WHEEL_RADIUS := 0.37
# The driver's door, as metres ahead of the middle and up, its hinge as metres out and ahead, and what it is made of.
const DOOR := [Vector2(0.785, 0.335), Vector2(0.806, 0.43), Vector2(0.828, 0.56), Vector2(0.838, 0.72), Vector2(0.836, 0.86), Vector2(0.822, 0.98), Vector2(0.800, 1.05), Vector2(0.765, 1.112), Vector2(0.68, 1.175), Vector2(0.42, 1.330), Vector2(0.10, 1.494), Vector2(-0.12, 1.562), Vector2(-0.30, 1.580),
	Vector2(-0.405, 1.580), Vector2(-0.383, 1.165), Vector2(-0.340, 1.08), Vector2(-0.307, 0.99), Vector2(-0.283, 0.80), Vector2(-0.264, 0.62), Vector2(-0.258, 0.45), Vector2(-0.260, 0.335)]
const HINGE := Vector2(0.90, 0.80)
const DOOR_PARTS := ["body", "letters", "glass", "gloss", "chrome", "plain", "seam", "shade", "mirror", "trim", "projector"]
const MIDNIGHT := Color(0.042, 0.085, 0.25)
const LONG := 2.35 # half its length, and half its width
const WIDE := 0.95
const WEIGHT := 2050.0 # kg, with the officers and their kit
const BEAM := 9.0 # brightness of a headlight

## The bodywork as crashes have left it. It lasts until `mend`.
var crumple := Crumple.new(LONG, WIDE, 1.75, Vector2(1.35, 0.85))
var handling := Handling.new()
var lights_on := false
var unmarked := false # changed with `use_car`
## Others, which help it in a game as the getaway driver, have lamps that cost less to draw.
var main_car := true
var beat := 0.0 # seconds that its lights flash ahead of the other cars'
## Turned off while something else, such as a test, is steering.
var player_drives := true
## While the officer is out of it, the car brakes to a halt and stays there.
var held := false
## Whether it is rubbing along something solid.
var scraping := false
var pedals := {"throttle": 0.0, "brake": 0.0, "steer": 0.0, "handbrake": false}

var shape: CollisionShape3D
var body: Node3D
var door: CarDoor
var look: CarLook
var lamps := {} # name to material
var beacons: Array[OmniLight3D] = [] # left and right on the marked car, front and back on the unmarked one
var beams: Array[SpotLight3D] = []
var brake_glow: SpotLight3D


func _ready() -> void:
	motion_mode = CharacterBody3D.MOTION_MODE_FLOATING
	collision_layer = 0
	shape = CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(1.9, 1.2, 4.7)
	shape.shape = box
	add_child(shape)
	crumple.claim(true)
	crumple.changed.connect(_reshape)
	_equip()
	use_car(unmarked)


## Makes the model of the marked or the unmarked car, in place of the one there was.
func use_car(without_markings: bool) -> void:
	if look:
		if unmarked == without_markings:
			return
		look.model.free()
		look = null # or it would still hear about dents
	unmarked = without_markings
	crumple.mend()
	crumple.paint = MIDNIGHT if unmarked else Color(0.45, 0.46, 0.47)
	var sizes := {"axle": AXLE, "wheel": WHEEL_RADIUS, "arch": 0.43, "dirt": 0.55}
	if unmarked:
		look = CarLook.new("res://police_car/car.glb", sizes, "Marked", MIDNIGHT, crumple)
	else:
		look = CarLook.new("res://police_car/car.glb", sizes, "Unmarked", Color.TRANSPARENT, crumple)
	add_child(look.model)
	body = look.body
	lamps = look.lamps
	look.model.add_child(CarLook.spray(TRACK, AXLE))
	look.model.add_child(CarLook.ground_shade(Vector2(0.93, 2.33), TRACK, AXLE))
	door = CarDoor.new(body, 1, DOOR, [], HINGE, 0.965, DOOR_PARTS)
	look.dent_doors()
	throw_shadow()
	_add_lights()


func throw_shadow() -> void:
	look.throw_shadow(LONG, WIDE, 1.65)


## Whether the officer can be seen at the wheel.
func seat_officer(there: bool) -> void:
	for part in ["skin", "hair", "uniform", "vest"]:
		var mesh := body.find_child(part, false, false) as Node3D
		if mesh:
			mesh.visible = there


func _add_lights() -> void:
	beacons.clear()
	beams.clear()
	for side: int in [-1, 1]:
		var beam := SpotLight3D.new()
		beam.position = Vector3(side * 0.66, 0.82, -2.3)
		beam.rotation = Vector3(-0.075, side * -0.03, 0)
		beam.light_color = Color(0.9, 0.94, 1)
		beam.light_energy = BEAM
		beam.light_size = 0.04
		beam.light_specular = 0.08 # or it glares back from every window
		beam.light_volumetric_fog_energy = 0.35
		beam.spot_range = 55
		beam.spot_angle = 33
		beam.spot_attenuation = 0.9
		beam.spot_angle_attenuation = 1.6
		beam.shadow_enabled = main_car
		body.add_child(beam)
		beams.append(beam)

		var blue := OmniLight3D.new()
		blue.position = Vector3(0, 1.5, side * 3.0) if unmarked else Vector3(side * 0.7, 2.05, 0.335)
		blue.light_color = Color(0.06, 0.2, 1)
		blue.light_energy = 0
		blue.omni_range = 40 if main_car else 22 # without shadows it shines through houses
		blue.omni_attenuation = 1.0
		blue.light_volumetric_fog_energy = 0.5
		blue.shadow_enabled = main_car
		body.add_child(blue)
		beacons.append(blue)
	# Shines backwards and down, so that it colours the road behind and not the car itself.
	brake_glow = SpotLight3D.new()
	brake_glow.position = Vector3(0, 0.95, 2.4)
	brake_glow.rotation = Vector3(-0.35, PI, 0)
	brake_glow.light_color = Color(1, 0.07, 0.03)
	brake_glow.spot_range = 9
	brake_glow.spot_angle = 68
	brake_glow.spot_angle_attenuation = 0.8
	body.add_child(brake_glow)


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


func _equip() -> void:
	handling.half = LONG
	handling.wide = WIDE
	handling.mass = WEIGHT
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
	var stance := Terrain.stance(handling.pos, handling.heading, handling.y, AXLE, TRACK)
	position = stance.origin
	rotation = Vector3(0, handling.heading, 0)
	look.model.basis = basis.inverse() * stance.basis


func _process(_dt: float) -> void:
	if visible:
		flash(Time.get_ticks_msec() / 1000.0 + beat)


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
		_shine(["lamp_left", "lamp_right"][side], lamp * 20 if mine else 0.0)
		_shine("strobe_%d" % side, quick * 14)
		_shine("red_%d" % side, quick * 9)
		_shine("head_%d" % side, 12.0 if mine else 0.0)
		# The unmarked car's own: behind the glass, behind the grille, and in its ordinary lamps.
		_shine("visor_%d" % side, lamp * 40 if mine else 0.0)
		_shine("covert_%d" % side, quick * 24)
		_shine("rear_%d" % side, quick * 16)
		_shine("cluster_%d" % side, lamp * 2.5 if mine else 0.0)
		_shine("main_%d" % side, 16.0 if mine else 0.0)
		beams[side].light_energy = BEAM * (1.8 if mine and unmarked else 1.0) * (1.0 - smoothstep(0.1, 0.2, crumple.corners[side]))
		# Hidden lamps throw less light on the street than a light bar, but at both ends at once.
		var glow := 5.0 if unmarked else 9.0
		beacons[side].visible = lights_on # even a dark lamp draws its shadows, six times over
		beacons[side].light_energy = glow * sin(PI * half) if mine or (lights_on and unmarked) else 0.0
	_shine("sign", 11.0 if lights_on else 0.0)
	_shine("brake", 6.0 if handling.braking else 0.0)
	brake_glow.light_energy = 1.6 if handling.braking else 0.25


func _shine(name: String, energy: float) -> void:
	if lamps.has(name):
		lamps[name].emission_energy_multiplier = energy
