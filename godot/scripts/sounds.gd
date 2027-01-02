class_name Sounds
extends Node
## Everything heard: engines, tyres, the wet road, crashes, sirens and the horn. The sounds
## themselves are made by tools/build_sounds.gd.

const FOLDER := "res://assets/built/"
## Those of the police cars. Other vehicles bring their own, in DrivenCar.sirens.
const SIRENS := [["siren_wail", "Wail"], ["siren_yelp", "Yelp"], ["siren_twotone", "Two-tone"], ["siren_pulsar", "Pulsar"]]
## The engines, all in turns a minute. `loops` are the speeds of their three pairs of loops, as in tools/build_sounds.gd;
## `idle` and `top` the slowest and fastest they turn; `rise` how far they rev up before the clutch or gearbox has taken
## hold; `up` and `down` when they change gear with the pedal released and floored; `gears` how fast they turn for each
## m/s. `loud` is beside the police car, and `whistle` how loud the turbocharger is.
const ENGINES := {
	"police": {"loops": [800.0, 1700.0, 3200.0], "idle": 750.0, "top": 4400.0, "rise": 1100.0, "up": [2000.0, 4100.0], "down": [1150.0, 1850.0],
		"gears": [348.0, 223.0, 149.0, 120.0, 92.0, 70.0, 57.0, 45.0], "loud": 1.0, "whistle": 0.05},
	"hatchback": {"loops": [1000.0, 2600.0, 4800.0], "idle": 850.0, "top": 6300.0, "rise": 1600.0, "up": [2700.0, 5900.0], "down": [1450.0, 2750.0],
		"gears": [400.0, 230.0, 155.0, 117.0, 92.0], "loud": 1.0, "whistle": 0.0},
	"van": {"loops": [700.0, 1500.0, 2800.0], "idle": 650.0, "top": 3600.0, "rise": 900.0, "up": [1500.0, 3200.0], "down": [900.0, 1450.0],
		"gears": [270.0, 172.0, 118.0, 88.0, 68.0, 54.0, 44.0], "loud": 1.1, "whistle": 0.06},
	"lorry": {"loops": [600.0, 1150.0, 2000.0], "idle": 600.0, "top": 2400.0, "rise": 600.0, "up": [1150.0, 2150.0], "down": [650.0, 1150.0],
		"gears": [190.0, 118.0, 80.0, 57.0, 43.0], "loud": 1.2, "whistle": 0.1},
}
const SHIFT_SECONDS := 0.45
const IDLING := 0.32 # how loud the engine is with the pedal released
const PULLING := 0.38 # and how much louder with it floored
const PASSING := 4 # how many everyday cars can be heard at once
const HEARD_FROM := 60.0 # metres
const POLICE_SIRENS := ["siren_wail", "siren_yelp", "siren_twotone"] # one for each police car after the player
const SOUND_SPEED := 343.0
const SOFTEST_CRASH := 1.3 # m/s

var sirens: Array = SIRENS
var siren := 0
var siren_on := false
var hushed := false # while somebody is on the radio, the siren steps back
var siren_player: AudioStreamPlayer
var horn: AudioStreamPlayer
var honking := false
var blown := false # whether it is an air horn, which dies away as the pressure drops
var engine := AudioStreamPlayer.new()
var engine_kind := "" # one of ENGINES
## The six loops of the engine in step with each other: for each speed one rolling along and one pulling.
var engine_loops: AudioStreamSynchronized
var turbo: AudioStreamPlayer
var tyres: AudioStreamPlayer
var road: AudioStreamPlayer
var scrape: AudioStreamPlayer
var suspect_engine: AudioStreamPlayer3D
var suspect_tyres: AudioStreamPlayer3D
var passing: Array[AudioStreamPlayer3D] = []
var heard: Array[TrafficCar] = [] # the car each of those belongs to, or null
var crashes: Array[AudioStreamPlayer3D] = []
var police_sirens: Array[AudioStreamPlayer3D] = []
var next_crash := 0
var quiet_for := 0.0 # seconds until another crash may be heard
var gear := 0
var since_shift := 0.0
var rpm := 750.0
var load_now := 0.0
var pull := 0.0 # like the load, but let go of while it changes gear
var spin := 0.0 # of the turbocharger, 0 to 1
var height := 0.0 # of the player


func _ready() -> void:
	name = "Sounds"
	if AudioServer.get_bus_effect_count(0) == 0:
		AudioServer.add_bus_effect(0, AudioEffectHardLimiter.new()) # a crash must not crackle
	siren_player = _loop(SIRENS[0][0])
	horn = _loop("horn")
	engine.volume_linear = 0
	add_child(engine)
	_fit_engine("police")
	turbo = _loop("turbo")
	tyres = _loop("tyres")
	road = _loop("road")
	scrape = _loop("scrape")
	suspect_engine = _loop_at("engine_hatchback_2_pull", 9)
	suspect_tyres = _loop_at("tyres", 9)
	for i in PASSING:
		passing.append(_loop_at("engine_hatchback_1_roll", 5))
	for file: String in POLICE_SIRENS:
		var player := _loop_at(file, 13)
		player.max_distance = 420
		police_sirens.append(player)
	heard.resize(PASSING)
	for i in 4:
		var player := AudioStreamPlayer3D.new()
		player.unit_size = 14
		player.max_distance = 180
		add_child(player)
		crashes.append(player)


func _loop(sound: String) -> AudioStreamPlayer:
	var player := AudioStreamPlayer.new()
	player.stream = load(FOLDER + sound + ".res")
	player.volume_linear = 0
	player.autoplay = true
	add_child(player)
	return player


func _loop_at(sound: String, loud_within: float) -> AudioStreamPlayer3D:
	var player := AudioStreamPlayer3D.new()
	player.stream = load(FOLDER + sound + ".res")
	player.volume_linear = 0
	player.unit_size = loud_within
	player.max_distance = 160
	player.autoplay = true
	add_child(player)
	return player


## Takes on the engine, the sirens and the horn of a vehicle, silent to begin with.
func fit(car: CharacterBody3D) -> void:
	siren_on = false
	siren = 0
	sirens = car.sirens if car is DrivenCar else SIRENS
	_swap(siren_player, sirens[0][0])
	_swap(horn, car.horn if car is DrivenCar else "horn")
	blown = car is DrivenCar and car.horn == "air_horn"
	_fit_engine(car.engine if car is DrivenCar else "hatchback")


func _fit_engine(kind: String) -> void:
	if kind == engine_kind:
		return
	engine_kind = kind
	gear = 0
	rpm = ENGINES[kind].idle
	engine_loops = AudioStreamSynchronized.new()
	engine_loops.stream_count = 6
	for i in 6:
		engine_loops.set_sync_stream(i, load(FOLDER + "engine_%s_%d_%s.res" % [kind, i / 2, "pull" if i % 2 else "roll"]))
		engine_loops.set_sync_stream_volume(i, -80)
	engine.stream = engine_loops
	engine.volume_linear = 0
	engine.play()


func _swap(player: AudioStreamPlayer, sound: String) -> void:
	player.stream = load(FOLDER + sound + ".res")
	player.volume_linear = 0
	player.play()


func set_siren(on: bool) -> void:
	siren_on = on


## Switches to one of the sirens and sounds it. Choosing the one that is sounding stops it.
func choose(which: int) -> void:
	if which >= sirens.size():
		return
	siren_on = not (siren_on and siren == which)
	if siren != which:
		siren = which
		siren_player.stream = load(FOLDER + sirens[which][0] + ".res")
		siren_player.play()


func siren_name() -> String:
	return "Siren: " + sirens[siren][1] if siren_on else ""


func mute() -> void:
	AudioServer.set_bus_mute(0, not AudioServer.is_bus_mute(0))


## `speed` is the closing speed in m/s. Called for every touch, however light.
func crash(speed: float, at: Vector2) -> void:
	if speed < SOFTEST_CRASH or quiet_for > 0:
		return
	quiet_for = 0.14
	var player := crashes[next_crash]
	next_crash = (next_crash + 1) % crashes.size()
	player.stream = load(FOLDER + "crash_%d.res" % (randi() % 3))
	player.position = Terrain.at(at, height) + Vector3(0, 0.7, 0)
	player.volume_linear = clampf(speed / 14, 0.07, 1)
	player.pitch_scale = randf_range(0.88, 1.12) * (1.15 - 0.3 * clampf(speed / 20, 0, 1))
	player.play()


## `car` is the one that the player drives, a DrivenCar or the SuspectCar. `police` are those after the player.
func update(dt: float, car: CharacterBody3D, chase: Chase, traffic: Traffic, police: Array[PoliceCar] = []) -> void:
	quiet_for -= dt
	height = car.handling.y
	_ease(siren_player, (0.35 if hushed else 0.6) if siren_on else 0.0, dt)
	_honk(Input.is_physical_key_pressed(KEY_B) or Pad.pressed(JOY_BUTTON_LEFT_STICK) or Pad.pressed(JOY_BUTTON_LEFT_SHOULDER), dt)
	_drive_engine(dt, car)
	var pace: float = car.handling.velocity.length()
	_ease(tyres, 0.34 * slip(car), dt)
	tyres.pitch_scale = 0.88 + 0.2 * clampf(pace / 30, 0, 1)
	_ease(road, 0.3 * clampf(pace / 32, 0, 1) ** 1.3, dt)
	road.pitch_scale = 0.75 + 0.5 * clampf(pace / 32, 0, 1)
	_ease(scrape, 0.35 * clampf((pace - 1) / 12, 0, 1) if car.scraping else 0.0, dt)

	var suspect := chase.suspect
	var running := chase.phase == Chase.Phase.CHASING and not chase.getaway
	suspect_engine.position = Vector3(suspect.pos.x, suspect.y + 0.6, suspect.pos.y)
	suspect_tyres.position = suspect_engine.position
	_ease(suspect_engine, 0.8 if running else 0.0, dt)
	# A small petrol engine: higher, and held on to in each gear.
	suspect_engine.pitch_scale = lerpf(suspect_engine.pitch_scale, (2700 + fposmod(absf(suspect.speed), 8.5) / 8.5 * 2300) / ENGINES.hatchback.loops[1], 1 - exp(-10 * dt))
	_ease(suspect_tyres, 0.8 * clampf(absf(suspect.turning * suspect.speed) / 9 - 0.55, 0, 1) if running else 0.0, dt)
	_hear_police(dt, car.handling, police)
	_hear_traffic(dt, car.handling.pos, traffic)


## How much the tyres are sliding, 0 to 1.
static func slip(car: CharacterBody3D) -> float:
	var pace: float = car.handling.velocity.length()
	if pace < 3:
		return 0
	var sideways := clampf((absf(car.handling.left_speed()) - 1.2) / 5, 0, 1)
	var locked := 0.7 if car.pedals.handbrake else 0.45 if car.pedals.brake > 0.9 and car.handling.braking and pace > 8 else 0.0
	return maxf(sideways, locked)


## Works out the gear and the engine speed, and blends the loops either side of it.
func _drive_engine(dt: float, car: CharacterBody3D) -> void:
	var make: Dictionary = ENGINES[engine_kind]
	var speed := absf(car.handling.forward_speed())
	var reversing: bool = car.handling.forward_speed() < -0.3
	var pedal: float = car.pedals.brake if reversing else car.pedals.throttle
	load_now = move_toward(load_now, pedal, 5 * dt)
	since_shift += dt
	if reversing:
		gear = 0
	elif since_shift > SHIFT_SECONDS:
		var turning: float = speed * make.gears[gear]
		if turning > lerpf(make.up[0], make.up[1], pedal) and gear < make.gears.size() - 1:
			gear += 1
			since_shift = 0
		elif turning < lerpf(make.down[0], make.down[1], pedal) and gear > 0:
			gear -= 1
			since_shift = 0
	var wanted := clampf(maxf(speed * make.gears[gear], make.idle + make.rise * load_now), make.idle, make.top)
	rpm = lerpf(rpm, wanted, 1 - exp(-9 * dt))
	pull = move_toward(pull, load_now if since_shift > 0.16 else 0.0, 7 * dt)
	# Which loops: 0 is the slowest, 2 the fastest, and halfway between is an even blend. They are in step, so their
	# strengths are added up, not their powers.
	var loops: Array = make.loops
	var place := clampf(remap(rpm, loops[0], loops[1], 0, 1), 0, 1) + clampf(remap(rpm, loops[1], loops[2], 0, 1), 0, 1)
	for i in 6:
		var share := maxf(0, 1 - absf(place - i / 2)) * (pull if i % 2 else 1 - pull)
		engine_loops.set_sync_stream_volume(i, linear_to_db(maxf(share, 0.0001)))
	engine.pitch_scale = rpm / loops[1]
	var effort := clampf(inverse_lerp(make.idle, make.top, rpm), 0, 1)
	_ease(engine, make.loud * (IDLING + PULLING * pull) * (0.85 + 0.3 * effort) * (0.75 if hushed else 1.0), dt)
	# The turbocharger takes a moment to spin up, and longer to run down.
	spin = lerpf(spin, load_now * (0.35 + 0.65 * effort), 1 - exp(-(3.5 if load_now > spin else 1.8) * dt))
	turbo.pitch_scale = 0.45 + 0.75 * spin
	_ease(turbo, make.whistle * spin, dt)


## The sirens of the police cars after the player, which rise as they come nearer and fall as they go.
func _hear_police(dt: float, me: CarState, police: Array[PoliceCar]) -> void:
	for i in police_sirens.size():
		var there := i < police.size() and police[i].lights_on
		_ease(police_sirens[i], (0.55 if hushed else 1.0) if there else 0.0, dt)
		if there:
			var it := police[i].handling
			police_sirens[i].position = Vector3(it.pos.x, it.y + 1, it.pos.y)
			var away := (it.pos - me.pos).normalized().dot(it.velocity - me.velocity)
			police_sirens[i].pitch_scale = clampf(SOUND_SPEED / (SOUND_SPEED + away), 0.85, 1.18)


## Gives the nearest everyday cars an engine each.
func _hear_traffic(dt: float, here: Vector2, traffic: Traffic) -> void:
	var near: Array[TrafficCar] = traffic.cars.filter(func(car: TrafficCar) -> bool:
		return car.loose == 0 and car.pos.distance_squared_to(here) < HEARD_FROM * HEARD_FROM)
	near.sort_custom(func(a: TrafficCar, b: TrafficCar) -> bool:
		return a.pos.distance_squared_to(here) < b.pos.distance_squared_to(here))
	near.resize(mini(near.size(), PASSING))
	for i in PASSING:
		if heard[i] and heard[i] not in near:
			_ease(passing[i], 0, dt)
			if passing[i].volume_linear < 0.01:
				heard[i] = null
	for car in near:
		if car not in heard and null in heard:
			var free := heard.find(null)
			heard[free] = car
			passing[free].stream = load(FOLDER + "engine_%s_1_roll.res" % _engine_of(car))
			passing[free].play(randf()) # not in step with the others
	for i in PASSING:
		var car := heard[i]
		if car and car in near:
			passing[i].position = Vector3(car.pos.x, car.y + 0.6, car.pos.y)
			var make: Dictionary = ENGINES[_engine_of(car)]
			passing[i].pitch_scale = lerpf(make.idle, make.loops[1] * 1.3, minf(car.speed, 14) / 14) / make.loops[1]
			_ease(passing[i], (0.7 if car.kind.big else 0.45) * clampf((HEARD_FROM - car.pos.distance_to(here)) / 15, 0, 1), dt)


static func _engine_of(car: TrafficCar) -> String:
	return "lorry" if car.kind.big else "van" if car.kind.name in ["van", "taxi"] else "hatchback"


func _honk(on: bool, dt: float) -> void:
	if on and not honking:
		horn.play() # from its beginning
		horn.pitch_scale = 1
	honking = on
	if blown and not on:
		horn.pitch_scale = lerpf(horn.pitch_scale, 0.96, 1 - exp(-12 * dt))
	_ease(horn, 0.5 if on else 0.0, dt, 16.0 if blown and not on else 45.0)


## Changes a sound's loudness quickly but without a click.
func _ease(player: Node, wanted: float, dt: float, quickness := 14.0) -> void:
	player.volume_linear = lerpf(player.volume_linear, wanted, 1 - exp(-quickness * dt))
