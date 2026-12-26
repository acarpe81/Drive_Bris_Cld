class_name Helicopter
extends Node3D
## The police helicopter. It joins a chase that has gone on for a minute, stays above the suspect with a searchlight on the car,
## and flies off once the suspect has got away or the player has left the arrested one behind.

const SETS_OFF_AFTER := 55.0 # seconds into a chase; its light is on the car about five seconds later
const HEIGHT := 78.0 # metres above the suspect's road, clear of the towers
const LOWEST := 62.0 # and above the ground under it, for the hills on the way
const BEHIND := 24.0 # metres back from the suspect, along its street so that the houses do not hide it
const COMES_FROM := 430.0 # metres away, about ten seconds
const TOP_SPEED := 60.0 # m/s
const ACCELERATION := 13.0
const CIRCLING := 0.13 # radians a second, round a car that has stopped
const LIGHT_FROM := 170.0 # metres from the suspect when the light comes on
const POOL := 7.0 # metres from the middle of the light on the ground to its edge
const TRAILING := 4.5 # how quickly the light keeps up; at 20 m/s it is about 4 m behind
const BRIGHT := 18.0
const FILMED := 0.2 # share of that while the arrest is shown from close by, or faces and clothes burn out
const SEARCH_SECONDS := 5.0 # the light looks round for this long once the suspect is gone
const WATCH_SECONDS := 90.0 # over an arrest
const WATCH_WITHIN := 130.0 # metres that the player can go from the arrested suspect before it leaves
const GONE := 900.0 # metres from the player, too far to hear
const LOUD := 0.75
const SOUND_SPEED := 343.0

enum Doing { AWAY, FOLLOWING, LEAVING }

var doing := Doing.AWAY
var velocity := Vector3.ZERO
var bearing := 0.0 # from the suspect to where it hovers
var aim := Vector3.ZERO # where the light points
var time := 0.0
var doing_for := 0.0 # seconds since it began to leave, or since the arrest
var chased_for := 0.0 # to notice a new chase
var brightness := 0.0 # of the light, 0 to 1
var filmed := false # while the arrest is shown
var dim := 1.0 # the share of its light now
var hushed := false # while somebody is on the radio, or the arrest is shown
var body := HelicopterModel.new()
var lamp := Node3D.new()
var light := SpotLight3D.new()
var beam := MeshInstance3D.new()
var sound := AudioStreamPlayer3D.new()


func _ready() -> void:
	name = "Helicopter"
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF # it is moved for every picture
	add_child(body)
	add_child(lamp)
	light.light_color = Color(0.9, 0.95, 1)
	light.light_specular = 0.12 # or the puddles glare
	light.light_volumetric_fog_energy = 0.5
	light.light_bake_mode = Light3D.BAKE_DISABLED # the slower bounced light would leave a trail
	light.light_size = 0 # any larger, and so narrow a light gets a wide dark band across it
	light.spot_range = 190
	light.spot_attenuation = 0
	light.spot_angle_attenuation = 2.2
	light.shadow_enabled = true
	lamp.add_child(light)
	# The beam in the damp air, which can be seen from streets away.
	var cone := CylinderMesh.new()
	cone.top_radius = 0.02
	cone.bottom_radius = 1
	cone.height = 1
	cone.radial_segments = 48
	cone.rings = 1
	cone.cap_top = false
	cone.cap_bottom = false
	var look := ShaderMaterial.new()
	look.shader = load("res://shaders/searchlight.gdshader")
	cone.material = look
	beam.mesh = cone
	beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	beam.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	lamp.add_child(beam)
	sound.stream = load(Sounds.FOLDER + "helicopter.res")
	sound.unit_size = 65
	sound.max_distance = GONE
	sound.volume_linear = LOUD
	sound.attenuation_filter_cutoff_hz = 3500 # far off, only the thump is left
	add_child(sound)
	hide()


## `at` is where the suspect's car is drawn, and `player` where the player's is.
func update(dt: float, chase: Chase, at: Vector3, player: Vector3) -> void:
	time += dt
	if chase.phase == Chase.Phase.WAITING:
		_go_away()
	elif chase.phase == Chase.Phase.CHASING:
		if chase.elapsed < chased_for and doing != Doing.AWAY:
			_leave()
			doing_for = SEARCH_SECONDS # its light goes out at once, as the new suspect is somewhere else
		if chase.elapsed >= SETS_OFF_AFTER and doing != Doing.FOLLOWING:
			_come(at)
	chased_for = chase.elapsed
	if doing == Doing.AWAY:
		return
	if doing == Doing.FOLLOWING:
		if chase.phase == Chase.Phase.CAUGHT:
			doing_for += dt
			if doing_for > WATCH_SECONDS or _flat(player - at).length() > WATCH_WITHIN:
				_leave()
		elif chase.phase == Chase.Phase.ESCAPED:
			_leave()
	else:
		doing_for += dt
		if _flat(position - player).length() > GONE:
			_go_away()
			return
	_fly(dt, chase.suspect, at)
	_shine(dt, at)
	_hear(dt)


## Brings it in from Filton, north of the city, unless it is still about.
func _come(at: Vector3) -> void:
	if doing == Doing.AWAY or _flat(position - at).length() > COMES_FROM:
		position = at + Vector3(randf_range(-150, 150), 0, -COMES_FROM)
		position.y = _height(at)
		velocity = _flat(at - position).normalized() * TOP_SPEED * 0.8
		body.rotation = Vector3(0, atan2(-velocity.x, -velocity.z), 0)
		bearing = 0
		aim = at + Vector3(0, 0, -40)
		sound.play()
		show()
	doing = Doing.FOLLOWING
	doing_for = 0


func _leave() -> void:
	doing = Doing.LEAVING
	doing_for = 0


func _go_away() -> void:
	doing = Doing.AWAY
	brightness = 0
	sound.stop()
	hide()


## How high it should fly now.
func _height(at: Vector3) -> float:
	return maxf(at.y + HEIGHT, Terrain.ground(Vector2(position.x, position.z)) + LOWEST)


static func _flat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0, v.z)


func _fly(dt: float, suspect: Suspect, at: Vector3) -> void:
	var wanted: Vector3
	var height := _height(at)
	if doing == Doing.FOLLOWING:
		var pace := Vector3(suspect.velocity.x, 0, suspect.velocity.y)
		if pace.length() > 4:
			bearing = lerp_angle(bearing, atan2(-pace.x, -pace.z), 1 - exp(-1.2 * dt))
		else:
			bearing += CIRCLING * dt
		var way := _flat(at + Vector3(sin(bearing), 0, cos(bearing)) * BEHIND - position)
		# No faster than it can stop again before it gets there.
		var most := minf(TOP_SPEED, sqrt(1.3 * ACCELERATION * way.length()))
		wanted = (pace + (way * 0.8).limit_length(most)).limit_length(TOP_SPEED)
	elif doing_for < SEARCH_SECONDS:
		wanted = Vector3.ZERO
	else:
		wanted = Vector3(0, 0, -TOP_SPEED)
		height += 40
	var change := (wanted - _flat(velocity)).limit_length(ACCELERATION * dt)
	velocity += change
	velocity.y = clampf((height - position.y) * 0.4, -9, 9)
	position += velocity * dt

	# It leans the way it is pushing, and nose down against the wind of its own speed.
	var turn := body.rotation.y
	var facing := _flat(velocity) if _flat(velocity).length() > 7 else _flat(aim - position)
	if facing.length() > 3:
		turn += clampf(angle_difference(turn, atan2(-facing.x, -facing.z)), -1, 1) * (1 - exp(-1.5 * dt))
	var push := (change / dt + _flat(velocity) * 0.06).rotated(Vector3.UP, -turn) * 0.045
	var ease_by := 1 - exp(-2.5 * dt)
	body.rotation = Vector3(lerpf(body.rotation.x, clampf(push.z, -0.35, 0.35), ease_by), turn, lerpf(body.rotation.z, clampf(-push.x, -0.4, 0.4), ease_by))
	body.turn(dt, time)


func _shine(dt: float, at: Vector3) -> void:
	var near := _flat(position - at).length() < LIGHT_FROM
	var on := near if doing == Doing.FOLLOWING else doing_for < SEARCH_SECONDS
	brightness = move_toward(brightness, 1.0 if on else 0.0, dt / 0.35)
	lamp.visible = brightness > 0
	# A hand holds the light: it lags behind the car a little and is never quite still.
	var goal := at + Vector3(sin(time * 1.1) + 0.5 * sin(time * 2.7), 0, sin(time * 1.4 + 1) + 0.5 * sin(time * 3.1)) * 0.6
	if doing == Doing.LEAVING:
		goal += Vector3(sin(doing_for * 1.3), 0, sin(doing_for * 1.9)) * minf(doing_for * 9, 24)
	aim = aim.lerp(goal, 1 - exp(-TRAILING * dt))
	lamp.position = body.basis * HelicopterModel.SEARCHLIGHT
	var way := aim - position - lamp.position
	lamp.basis = Basis.looking_at(way, -body.basis.z)
	var angle := atan(POOL / way.length())
	light.spot_angle = rad_to_deg(angle)
	dim = move_toward(dim, FILMED if filmed else 1.0, dt / 0.5)
	light.light_energy = BRIGHT * brightness * dim
	# It ends under the ground, which hides the rim.
	var long := way.length() + 4
	beam.position = Vector3(0, 0, -long / 2)
	beam.basis = Basis(Vector3.RIGHT, PI / 2) * Basis.from_scale(Vector3(long * tan(angle), long, long * tan(angle)))
	(beam.mesh.surface_get_material(0) as ShaderMaterial).set_shader_parameter("strength", brightness)


## The pitch rises as it comes nearer and falls as it goes.
func _hear(dt: float) -> void:
	sound.volume_linear = lerpf(sound.volume_linear, LOUD * (0.6 if hushed else 1.0), 1 - exp(-6 * dt))
	var camera := get_viewport().get_camera_3d()
	if not camera:
		return
	var closing := velocity.dot((camera.global_position - position).normalized())
	sound.pitch_scale = lerpf(sound.pitch_scale, SOUND_SPEED / (SOUND_SPEED - closing), 1 - exp(-3 * dt))
