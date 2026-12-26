class_name Lamps
extends Node3D
## The light from the street lamps. There are thousands of lamps, so the lights go to those near the player.

const GLOW := Color(1, 0.8, 0.58) # warm white, as in the newer lamps
const LIGHTS := 110
const REACH := 158.0 # metres
const CELL := 40.0
const HEAD := 6.5 # metres up
const ARM := 1.36 # metres out over the road

var places := PackedVector3Array() # the light under each lamp
var cells: Dictionary[Vector2i, PackedInt32Array] = {}
var lights: Array[SpotLight3D] = []
var lit := PackedInt32Array() # the lamp each light is at, or -1
var last := Vector2.INF


func _init(street: Dictionary) -> void:
	name = "LampLights"
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	for lamp: Array in street.lamps:
		var at := Vector3(lamp[0] + lamp[3] * ARM, lamp[1] + HEAD, lamp[2] + lamp[4] * ARM)
		var cell := Vector2i((Vector2(at.x, at.z) / CELL).floor())
		if not cells.has(cell):
			cells[cell] = PackedInt32Array()
		cells[cell].append(places.size())
		places.append(at)
	for i in LIGHTS:
		var light := SpotLight3D.new()
		light.rotation.x = -PI / 2
		light.light_color = GLOW
		light.light_energy = 9.0
		light.light_volumetric_fog_energy = 0.7
		light.spot_range = 22
		light.spot_angle = 74
		light.spot_attenuation = 1.1
		light.spot_angle_attenuation = 0.7
		light.shadow_enabled = true
		light.shadow_blur = 1.4
		light.distance_fade_enabled = true
		light.distance_fade_begin = 120
		light.distance_fade_length = 30
		light.distance_fade_shadow = 45
		light.visible = false
		add_child(light)
		lights.append(light)
	lit.resize(LIGHTS)
	lit.fill(-1)


## How far away the light of a lamp still shows, and how far away it casts shadows, in metres.
func see(light_to: float, shadows_to: float) -> void:
	for light in lights:
		light.distance_fade_begin = light_to
		light.shadow_enabled = shadows_to > 0
		light.distance_fade_shadow = shadows_to


## Moves lights from lamps left behind to those coming up. They are too dim to see when they move.
func follow(here: Vector2) -> void:
	if here.distance_squared_to(last) < 36:
		return
	last = here
	var near: Array[Array] = []
	var middle := Vector2i((here / CELL).floor())
	var far := int(REACH / CELL) + 1
	for x in range(middle.x - far, middle.x + far + 1):
		for y in range(middle.y - far, middle.y + far + 1):
			for i: int in cells.get(Vector2i(x, y), PackedInt32Array()):
				var d := here.distance_squared_to(Vector2(places[i].x, places[i].z))
				if d < REACH * REACH:
					near.append([d, i])
	near.sort()
	near.resize(mini(near.size(), LIGHTS))
	var wanted: Dictionary[int, bool] = {}
	for pair in near:
		wanted[pair[1]] = true
	var free := PackedInt32Array()
	for i in LIGHTS:
		if wanted.has(lit[i]):
			wanted.erase(lit[i])
		else:
			lit[i] = -1
			free.append(i)
	for lamp: int in wanted:
		var i := free[-1]
		free.resize(free.size() - 1)
		lit[i] = lamp
		lights[i].position = places[lamp]
		lights[i].visible = true
	for i in free:
		lights[i].visible = false
