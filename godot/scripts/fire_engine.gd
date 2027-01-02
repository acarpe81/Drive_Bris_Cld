class_name FireEngine
extends DrivenCar
## The fire engine, made by tools/fire_engine: a Volvo FL of Avon Fire & Rescue Service, as at Temple fire station. It is
## long and weighs thirteen and a half tonnes: slow to get going, slow to stop, and it needs room to turn.

const FRONT_AXLE := 2.70 # metres ahead of the middle
const REAR_AXLE := 1.70 # and behind it
const WHEEL_RADIUS := 0.45
const BEAM := 11.0
const PUMP := Vector3(0.30, 1.0, 4.06) # where the hose joins it, at the back

var beacons: Array[OmniLight3D] = []
var beams: Array[SpotLight3D] = []
var brake_glow: SpotLight3D
var scene_light: SpotLight3D # lights the ground beside it while the crew work
var hiss: AudioStreamPlayer3D
var was_moving := false


func _init() -> void:
	name = "FireEngine"
	size_up(4.0, 1.25, 13500, (FRONT_AXLE + REAR_AXLE) / 2, 1.03, Crumple.new(4.0, 1.25, 3.0, Vector2(0.55, 0.5)))
	crumple.paint = Color(0.5, 0.02, 0.015)
	engine_pitch = 0.56
	sirens = [["fire_wail", "Wail"], ["fire_yelp", "Yelp"], ["fire_twotone", "Two-tone"]]
	horn = "air_horn"
	view_back = 5.0
	view_up = 1.9


func _ready() -> void:
	super()
	# Little of the sky shows in the lacquer, or the tall red sides look grey between houses.
	look = CarLook.new("res://fire_engine/engine.glb", {"axle": axle, "wheel": WHEEL_RADIUS, "arch": 0.555, "dirt": 0.45, "mirrored": 0.25}, "", Color.TRANSPARENT, crumple)
	add_child(look.model)
	var spray := CarLook.spray(track, REAR_AXLE)
	spray.scale = Vector3.ONE * 1.35
	look.model.add_child(spray)
	look.model.add_child(CarLook.ground_shade(Vector2(1.22, 3.96), track, axle))
	throw_shadow()
	_add_lights()
	hiss = AudioStreamPlayer3D.new()
	hiss.stream = load(Sounds.FOLDER + "air_brake.res")
	hiss.unit_size = 9
	hiss.volume_linear = 0.5
	add_child(hiss)


func throw_shadow() -> void:
	look.throw_shadow(long, wide, 3.1)


func _equip() -> void:
	super()
	# Against the police car: more power for far more weight, and tyres that let go sooner.
	handling.carry(0.56, 0.42, 0.70, axle, 2.2)
	handling.most_steer = 0.66
	handling.brakes = 1.15
	handling.fastest = 30.0


func _add_lights() -> void:
	for side: int in [-1, 1]:
		var beam := SpotLight3D.new()
		beam.position = Vector3(side * 0.95, 0.69, -4.10)
		beam.rotation = Vector3(-0.055, side * -0.03, 0)
		beam.light_color = Color(0.95, 0.95, 1)
		beam.light_energy = BEAM
		beam.light_size = 0.04
		beam.light_specular = 0.08
		beam.light_volumetric_fog_energy = 0.35
		beam.spot_range = 55
		beam.spot_angle = 35
		beam.spot_attenuation = 0.9
		beam.spot_angle_attenuation = 1.6
		beam.shadow_enabled = true
		look.body.add_child(beam)
		beams.append(beam)
		var blue := OmniLight3D.new()
		blue.position = Vector3(side * 0.8, 3.35, -3.36)
		blue.light_color = Color(0.06, 0.2, 1)
		blue.omni_range = 42
		blue.light_energy = 0
		blue.light_volumetric_fog_energy = 0.5
		blue.shadow_enabled = true
		look.body.add_child(blue)
		beacons.append(blue)
	brake_glow = SpotLight3D.new()
	brake_glow.position = Vector3(0, 0.95, 4.08)
	brake_glow.rotation = Vector3(-0.35, PI, 0)
	brake_glow.light_color = Color(1, 0.07, 0.03)
	brake_glow.spot_range = 9
	brake_glow.spot_angle = 68
	brake_glow.spot_angle_attenuation = 0.8
	look.body.add_child(brake_glow)
	scene_light = SpotLight3D.new()
	scene_light.position = Vector3(0, 2.75, 4.05)
	scene_light.rotation = Vector3(-0.8, PI, 0)
	scene_light.light_color = Color(1, 0.96, 0.88)
	scene_light.light_energy = 5
	scene_light.light_specular = 0.1
	scene_light.spot_range = 14
	scene_light.spot_angle = 60
	scene_light.visible = false
	look.body.add_child(scene_light)


## Where the hose joins the pump.
func pump() -> Vector3:
	return look.model.global_transform * PUMP


func show_state(dt: float) -> void:
	super(dt)
	var moving := handling.velocity.length() > 2
	if was_moving and handling.velocity.length() < 0.15:
		was_moving = false
		hiss.play()
	was_moving = was_moving or moving


func _process(_dt: float) -> void:
	if visible:
		flash(Time.get_ticks_msec() / 1000.0)


## Sets every lamp for a time in seconds, in the police car's pattern.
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
		beams[side].light_energy = BEAM * (1.0 - smoothstep(0.1, 0.2, crumple.corners[side]))
		beacons[side].visible = lights_on # even a dark lamp draws its shadows, six times over
		beacons[side].light_energy = 10.0 * sin(PI * half) if mine else 0.0
	_shine("brake", 6.0 if handling.braking else 0.0)
	brake_glow.light_energy = 1.6 if handling.braking else 0.25


func _shine(lamp: String, energy: float) -> void:
	if look.lamps.has(lamp):
		look.lamps[lamp].emission_energy_multiplier = energy
