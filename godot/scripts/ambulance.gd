class_name Ambulance
extends DrivenCar
## The ambulance, made by tools/ambulance: a Mercedes-Benz Sprinter with a box body by WAS, as the South Western
## Ambulance Service drives in Bristol. Its back doors open, and a lift behind them carries the stretcher.

const LONG := 3.15 # half its length, and half its width
const WIDE := 1.12
const HIGH := 2.90
const WEIGHT := 5000.0 # kg, the most it may weigh
const FRONT_AXLE := 2.12 # metres ahead of the middle
const REAR_AXLE := 1.545 # and behind it
const TRACK := 0.87
const WHEEL_RADIUS := 0.357
const YELLOW := Color(0.79, 0.71, 0.034)
const LIFTS := 0.72 # metres from the road to the floor inside
const BEAM := 9.0

var body: Node3D
var lamps := {} # name to material
var beacons: Array[OmniLight3D] = [] # over the cab and over the back doors
var beams: Array[SpotLight3D] = []
var brake_glow: SpotLight3D
var inner: OmniLight3D # over the patient, seen when the doors are open


func _init() -> void:
	size_up(LONG, WIDE, WEIGHT, (FRONT_AXLE + REAR_AXLE) / 2, TRACK, Crumple.new(LONG, WIDE, HIGH, Vector2(0.95, 0.5)))
	crumple.paint = YELLOW
	engine_pitch = 0.78
	sirens = [["ambulance_wail", "Wail"], ["ambulance_yelp", "Yelp"], ["siren_twotone", "Two-tone"]]
	horn = "bullhorn"
	view_back = 2.8
	view_up = 1.15


func _ready() -> void:
	look = CarLook.new("res://ambulance/car.glb", {"axle": axle, "ahead": FRONT_AXLE - axle, "wheel": WHEEL_RADIUS, "arch": 0.45, "dirt": 0.45, "mirrored": 0.25}, "", Color.TRANSPARENT, crumple)
	add_child(look.model)
	body = look.body
	lamps = look.lamps
	look.model.add_child(CarLook.spray(TRACK, REAR_AXLE))
	look.model.add_child(CarLook.ground_shade(Vector2(WIDE - 0.02, LONG - 0.02), TRACK, axle, FRONT_AXLE - axle))
	super()
	throw_shadow()
	_add_lights()
	open_doors(false)


## A van pulls away more slowly than the police car, and leans on its tyres sooner in bends.
func _equip() -> void:
	super()
	handling.carry(0.92, 0.88, 0.86, axle, 1.9)


func throw_shadow() -> void:
	look.throw_shadow(LONG, WIDE, HIGH)


## Opens or shuts the back doors. With them open, the lift is unfolded and the light is on.
func open_doors(wide_open: bool) -> void:
	(body.get_node("DoorsOpen") as Node3D).visible = wide_open
	(body.get_node("DoorsShut") as Node3D).visible = not wide_open
	(body.get_node("Lift") as Node3D).visible = wide_open
	inner.visible = wide_open


## Puts the lift anywhere from the road, 0, to the floor inside, 1.
func raise_lift(by: float) -> void:
	(body.get_node("Lift") as Node3D).position.y = LIFTS * by


## Whether the driver can be seen at the wheel.
func seat_driver(there: bool) -> void:
	for part in ["skin", "hair", "uniform", "vest"]:
		var mesh := body.find_child(part, false, false) as Node3D
		if mesh:
			mesh.visible = there


func _add_lights() -> void:
	for side: int in [-1, 1]:
		var beam := SpotLight3D.new()
		beam.position = Vector3(side * 0.76, 0.94, -3.0)
		beam.rotation = Vector3(-0.08, side * -0.03, 0)
		beam.light_color = Color(0.92, 0.95, 1)
		beam.light_energy = BEAM
		beam.light_size = 0.04
		beam.light_specular = 0.08 # or it glares back from every window
		beam.light_volumetric_fog_energy = 0.35
		beam.spot_range = 55
		beam.spot_angle = 33
		beam.spot_attenuation = 0.9
		beam.spot_angle_attenuation = 1.6
		beam.shadow_enabled = true
		body.add_child(beam)
		beams.append(beam)

		var blue := OmniLight3D.new()
		blue.position = Vector3(side * 0.6, 3.08, -0.85 if side < 0 else 3.25)
		blue.light_color = Color(0.06, 0.2, 1)
		blue.light_energy = 0
		blue.omni_range = 40 # without shadows it shines through houses
		blue.omni_attenuation = 1.0
		blue.light_volumetric_fog_energy = 0.5
		blue.shadow_enabled = true
		body.add_child(blue)
		beacons.append(blue)
	brake_glow = SpotLight3D.new() # backwards and down, on the road
	brake_glow.position = Vector3(0, 1.0, 3.25)
	brake_glow.rotation = Vector3(-0.35, PI, 0)
	brake_glow.light_color = Color(1, 0.07, 0.03)
	brake_glow.spot_range = 9
	brake_glow.spot_angle = 68
	brake_glow.spot_angle_attenuation = 0.8
	body.add_child(brake_glow)
	inner = OmniLight3D.new()
	inner.position = Vector3(-0.2, 2.35, 1.4)
	inner.light_color = Color(0.93, 0.97, 1)
	inner.light_energy = 1.6
	inner.omni_range = 5.5
	inner.light_specular = 0.2
	body.add_child(inner)


func _process(_dt: float) -> void:
	if visible:
		flash(Time.get_ticks_msec() / 1000.0)


## Sets every lamp for a time in seconds. The two sides take turns, with two flashes each.
func flash(time: float) -> void:
	var turn := fposmod(time, 0.84) / 0.84
	var half := fposmod(turn * 2, 1)
	var lamp := 1.0 if half < 0.3 or (half > 0.45 and half < 0.75) else 0.0
	var beat := fposmod(time, 0.6) / 0.6
	var t := fposmod(beat * 2, 1)
	var strobe := 1.0 if t < 0.18 or (t > 0.28 and t < 0.46) or (t > 0.56 and t < 0.74) else 0.0
	for side in 2:
		var mine := lights_on and (turn < 0.5) == (side == 0)
		var quick := strobe if lights_on and (beat < 0.5) == (side == 0) else 0.0
		_shine(["lamp_left", "lamp_right"][side], lamp * 20 if mine else 0.0)
		_shine("strobe_%d" % side, quick * 14)
		_shine("red_%d" % side, quick * 9)
		_shine("head_%d" % side, 12.0 if mine else 0.0)
		beams[side].light_energy = BEAM * (1.0 - smoothstep(0.1, 0.2, crumple.corners[side]))
		beacons[side].visible = lights_on # even a dark lamp draws its shadows, six times over
		beacons[side].light_energy = 8.0 * sin(PI * half) if mine else 0.0
	_shine("brake", 6.0 if handling.braking else 0.0)
	brake_glow.light_energy = 1.6 if handling.braking else 0.25


func _shine(lamp: String, energy: float) -> void:
	if lamps.has(lamp):
		lamps[lamp].emission_energy_multiplier = energy
