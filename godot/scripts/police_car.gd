class_name PoliceCar
extends DrivenCar
## The player's car, a police Volvo XC60 made by tools/police_car, with real headlights and blue lights. It is
## either marked or, with its lights hidden, unmarked.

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

var unmarked := false # changed with `use_car`
## Others, which help it in a game as the getaway driver, have lamps that cost less to draw.
var main_car := true
var beat := 0.0 # seconds that its lights flash ahead of the other cars'

var body: Node3D
var door: CarDoor
var lamps := {} # name to material
var beacons: Array[OmniLight3D] = [] # left and right on the marked car, front and back on the unmarked one
var beams: Array[SpotLight3D] = []
var brake_glow: SpotLight3D


func _init() -> void:
	size_up(LONG, WIDE, WEIGHT, AXLE, TRACK, Crumple.new(LONG, WIDE, 1.75, Vector2(1.35, 0.85)))


func _ready() -> void:
	super()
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
