extends Node3D
## Joins the streets, the cars, the chase, the evening light and the camera together.

## Best looking first. The trial steps down by itself if it runs slowly.
const DETAIL := [
	{"name": "Best", "scale": 1.0, "gi": true, "fog": true, "ssr": 96, "people": 72},
	{"name": "High", "scale": 0.77, "gi": true, "fog": true, "ssr": 64, "people": 72},
	{"name": "Medium", "scale": 0.67, "gi": false, "fog": true, "ssr": 48, "people": 56},
	{"name": "Fast", "scale": 0.5, "gi": false, "fog": false, "ssr": 24, "people": 36},
]

var street: Dictionary
var car := PoliceCar.new()
var chase: Chase
var suspect_car := SuspectCar.new()
var arrest: Arrest
var traffic: Traffic
var traffic_view: TrafficView
var people: People
var people_view: PeopleView
var lawn: Lawn
var trees := Trees.new()
var lamps: Lamps
var look := LookAround.new()
var placed := -1 # the physics step in which the player was last put somewhere
var tilt := 0.0 # how steeply the camera's view climbs
var sounds := Sounds.new()
var music := Music.new()
var radio := Radio.new()
var helicopter := Helicopter.new()
var debris := Debris.new()
var time := 0.0
var yaw := 0.0
var pull := 0.0
var detail := 0
var slow_for := 0.0
var settling := 4.0
var automatic := true
var area := 0 # where to start, in Areas.ALL

@onready var environment: Environment = $World.environment
@onready var camera: Camera3D = $Camera
@onready var hud: Hud = $Screen
@onready var menu: StartMenu = $StartMenu


func _ready() -> void:
	street = JSON.parse_string(FileAccess.get_file_as_string("res://assets/street.json"))
	Terrain.read(street)
	Walls.build(street, self)
	add_child(trees)
	lamps = Lamps.new(street)
	add_child(lamps)
	lawn = Lawn.new(street)
	add_child(lawn)
	chase = Chase.new(RoadNetwork.new(street), clear_view)
	traffic = Traffic.new(street, clear_view)
	traffic_view = TrafficView.new(traffic, street.paints)
	add_child(traffic_view)
	var book: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://people/people.json"))
	people = People.new(street, book.cast, clear_view, func() -> PhysicsDirectSpaceState3D: return get_world_3d().direct_space_state)
	people_view = PeopleView.new(people, book)
	add_child(people_view)
	car.name = "PoliceCar"
	add_child(car)
	suspect_car.name = "Suspect"
	suspect_car.suspect = chase.suspect
	add_child(suspect_car)
	arrest = Arrest.new(chase, car, suspect_car, traffic, people, book)
	add_child(arrest)
	add_child(sounds)
	add_child(music)
	add_child(radio) # after the music, which it quietens
	add_child(look)
	add_child(helicopter)
	add_child(debris)
	Crumple.spill = debris.spill
	car.scraped.connect(func(at: Vector2) -> void: debris.scrape(at, car.handling.y))
	for source: Object in [car, suspect_car, chase, traffic]:
		source.bumped.connect(sounds.crash)
	car.bumped.connect(radio.crash)
	people.hit.connect(func(speed: float, at: Vector2) -> void: sounds.crash(speed * 0.35, at))
	hud.set_up(street, chase)
	reset()
	set_detail(0)
	# Let the street behind the start menu come to life.
	_physics_process(1.0 / 120)
	_process(1.0 / 60)
	music.process_mode = Node.PROCESS_MODE_ALWAYS
	menu.set_up(street)
	menu.chosen.connect(_start_as_asked)
	menu.closed.connect(_go_on)
	ask_where(false)


## Stops the game to ask where to start, and in which car. `closable` is true when there is a game to go back to.
func ask_where(closable := true) -> void:
	get_tree().paused = true
	hud.hide()
	menu.open(area, int(car.unmarked), closable)


func _go_on() -> void:
	menu.hide()
	hud.show()
	get_tree().paused = false


func _start_as_asked(which: int) -> void:
	car.use_car(menu.car == 1)
	start_in(which)


## Puts the player in one of Areas.ALL, with no chase going on.
func start_in(which: int) -> void:
	area = which
	chase.phase = Chase.Phase.WAITING
	_go_on()
	reset()
	settling = 4.0


## Whether no building stands between two places.
func clear_view(from: Vector2, to: Vector2) -> bool:
	if from.is_equal_approx(to):
		return true
	return _look(from, to).is_empty()


func _look(from: Vector2, to: Vector2, layers := Walls.HOUSES) -> Dictionary:
	return get_world_3d().direct_space_state.intersect_ray(
		PhysicsRayQueryParameters3D.create(Vector3(from.x, 2, from.y), Vector3(to.x, 2, to.y), layers))


func reset() -> void:
	car.mend()
	debris.clear()
	var spot := Areas.spot(street, area)
	put_player(spot.at.x, spot.at.y, spot.heading)
	if chase.phase != Chase.Phase.WAITING:
		chase.start(car.handling)


## `y` is a height near the road to stand on, where one passes over another. Otherwise it is the upper one.
func put_player(x: float, z: float, heading: float, y := 1000.0) -> void:
	car.put_at(x, z, heading, y)
	placed = Engine.get_physics_frames()
	yaw = heading
	pull = 0
	tilt = 0
	look.clear()
	traffic.cars.clear()
	people.clear()
	lawn.grow(Vector2(x, z), 1000)
	trees.gather(Vector2(x, z))
	lamps.follow(Vector2(x, z))


func set_detail(level: int) -> void:
	detail = level
	var d: Dictionary = DETAIL[level]
	get_viewport().scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR2
	get_viewport().scaling_3d_scale = d.scale
	environment.sdfgi_enabled = d.gi
	environment.volumetric_fog_enabled = d.fog
	environment.ssr_max_steps = d.ssr
	people.count = d.people
	settling = 2.0
	slow_for = 0.0


func _unhandled_key_input(event: InputEvent) -> void:
	if not event.pressed or event.echo:
		return
	match event.physical_keycode:
		KEY_E: car.lights_on = not car.lights_on
		KEY_Q: sounds.set_siren(not sounds.siren_on)
		KEY_1, KEY_2, KEY_3, KEY_4: sounds.choose(event.physical_keycode - KEY_1)
		KEY_M: sounds.mute()
		KEY_T: music.next()
		KEY_O: music.switch()
		KEY_P: radio.switch()
		KEY_MINUS, KEY_KP_SUBTRACT: music.turn(-1)
		KEY_EQUAL, KEY_KP_ADD: music.turn(1)
		KEY_N: chase.start(car.handling)
		KEY_R: reset()
		KEY_L:
			get_viewport().set_input_as_handled() # or the menu would close again at once
			ask_where()
		KEY_F: $Screen/Rate.visible = not $Screen/Rate.visible
		KEY_H: $Screen/Keys.visible = not $Screen/Keys.visible
		KEY_G:
			automatic = false
			set_detail((detail + 1) % DETAIL.size())
			$Screen/Rate.visible = true
		KEY_F11:
			var full := DisplayServer.window_get_mode() != DisplayServer.WINDOW_MODE_WINDOWED
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED if full else DisplayServer.WINDOW_MODE_FULLSCREEN)
		KEY_ESCAPE: get_tree().quit()


func _unhandled_input(event: InputEvent) -> void:
	if event is not InputEventJoypadButton or not event.pressed:
		return
	match event.button_index:
		JOY_BUTTON_B: chase.start(car.handling)
		JOY_BUTTON_X: sounds.set_siren(not sounds.siren_on)
		JOY_BUTTON_DPAD_RIGHT: sounds.choose((sounds.siren + 1) % Sounds.SIRENS.size())
		JOY_BUTTON_DPAD_LEFT: sounds.choose(posmod(sounds.siren - 1, Sounds.SIRENS.size()))
		JOY_BUTTON_DPAD_UP: music.next()
		JOY_BUTTON_DPAD_DOWN: music.switch()
		JOY_BUTTON_Y: car.lights_on = not car.lights_on
		JOY_BUTTON_START: reset()
		JOY_BUTTON_BACK:
			get_viewport().set_input_as_handled()
			ask_where()


func _physics_process(dt: float) -> void:
	arrest.update(dt)
	car.drive(dt)
	chase.update(dt, car.handling, suspect_car.move)
	var chasing := chase.phase == Chase.Phase.CHASING
	var suspect: Suspect = chase.suspect if chasing else null
	var alarm := car.lights_on or sounds.siren_on
	var caught := chase.phase == Chase.Phase.CAUGHT
	var in_the_way := people.in_the_road()
	if caught:
		in_the_way.append(chase.suspect)
	traffic.update(dt, car.handling, suspect, alarm, slide, in_the_way)
	people.update(dt, car.handling, chase.suspect if caught else suspect, traffic.cars, alarm)
	car.show_state(dt)
	if chasing or caught:
		suspect_car.show_state(dt)
	else:
		suspect_car.hide()


## Moves a car that is sliding out of control, and turns it back at walls.
func slide(other: CarState, dt: float) -> void:
	var way := other.velocity * dt
	if way.is_zero_approx():
		return
	var hit := _look(other.pos, other.pos + way + way.normalized() * 1.3, Walls.facing(other, Walls.HOUSES | Walls.RAILS))
	if hit:
		var out := Vector2(hit.normal.x, hit.normal.z)
		if out.dot(way) > 0:
			out = -out
		other.velocity = other.velocity.slide(out) * 0.7 + out * 0.4
		way = other.velocity * dt
	other.pos += way


func _process(dt: float) -> void:
	time += dt
	_follow(minf(dt, 0.1))
	lawn.grow(car.handling.pos)
	trees.gather(car.handling.pos)
	lamps.follow(car.handling.pos)
	# The other cars are drawn as far behind the last step as the player's car is.
	var ahead := (Engine.get_physics_interpolation_fraction() - 1) / Engine.physics_ticks_per_second
	traffic_view.show_cars(car.handling.pos, time, ahead)
	people_view.show_people(car.handling.pos, dt, ahead)
	for streets in 2:
		var on := Traffic.light_at(streets, traffic.time)
		for light in ["red", "amber", "green"]:
			get_node("Street/Signal%d%s" % [streets, light]).visible = light == on
	hud.update(car.handling, time)
	$Screen/Siren.text = sounds.siren_name()
	radio.update(minf(dt, 0.1), chase, hud.street_at)
	$Screen/Chase/Radio.text = radio.words
	$Screen/Chase/Radio.visible = radio.words != ""
	sounds.hushed = radio.talking() or arrest.filming()
	sounds.update(minf(dt, 0.1), car, chase, traffic)
	helicopter.hushed = sounds.hushed
	helicopter.filmed = arrest.filming()
	helicopter.update(minf(dt, 0.1), chase, suspect_car.get_global_transform_interpolated().origin, car.position)
	music.update(minf(dt, 0.1), chase)
	$Screen/Music.text = music.words
	$Screen/Music.modulate.a = clampf(music.words_for, 0, 1)
	$Screen/Rate.text = "%d frames a second, detail: %s" % [Engine.get_frames_per_second(), DETAIL[detail].name]
	_watch_speed(dt)


## Steps the detail down after three slow seconds, ignoring stalls such as loading.
func _watch_speed(dt: float) -> void:
	settling -= dt
	if not automatic or settling > 0 or dt > 0.25 or detail == DETAIL.size() - 1:
		return
	slow_for = maxf(0.0, slow_for + (dt if dt > 1.0 / 40 else -dt * 2))
	if slow_for > 3:
		set_detail(detail + 1)


## The browser game's chase camera (src/chaseCamera.js), which the mouse can swing round the car.
func _follow(dt: float) -> void:
	hud.filming = arrest.filming()
	if arrest.filming():
		arrest.film(camera, dt, (Engine.get_physics_interpolation_fraction() - 1) / Engine.physics_ticks_per_second)
		# Afterwards, straight back behind the car.
		yaw = car.handling.heading
		pull = 0
		look.clear()
		return
	yaw += angle_difference(yaw, car.handling.heading) * (1 - exp(-4.5 * dt))
	pull += (clampf(car.handling.forward_speed() / 32, 0, 1) - pull) * (1 - exp(-2 * dt))
	look.update(dt, car.handling.velocity.length())
	# Until the next step, the smoothed place is still the one the car was moved from.
	var at := car.position if placed == Engine.get_physics_frames() else car.get_global_transform_interpolated().origin
	var side := yaw + look.turn
	var back := Vector3(sin(side), 0, cos(side))
	var distance := 6.7 + 2.6 * pull
	# Move in closer instead of looking at the inside of a building. Behind a car on a high bridge is only the
	# bridge, but houses can stand beside it.
	var from := Vector2(at.x, at.z)
	var high := 1.5 + 0.5 * pull
	var sunk := high * sin(look.lift) # raising the camera also brings it nearer on the map
	var flat := cos(look.lift)
	var hit := {} if car.handling.high and absf(look.turn) < 0.3 else _look(from, from + Vector2(back.x, back.z) * (distance * flat - sunk + 0.5))
	if hit:
		distance = (maxf(0.3, Vector2(hit.position.x, hit.position.z).distance_to(from) - 0.5) + sunk) / flat
	# Look along the hill, up or down, instead of into it.
	tilt += (car.handling.climb - tilt) * (1 - exp(-3 * dt))
	var slope := tilt * cos(look.turn)
	# The mouse raises and lowers the view round a point at the height of the car's windows.
	var middle := at + Vector3(0, 1.25, 0)
	var raised := Basis(Vector3(-back.z, 0, back.x), look.lift)
	camera.position = middle + raised * (back * distance + Vector3(0, high - slope * distance * 0.8, 0))
	var under := Terrain.surface(Vector2(camera.position.x, camera.position.z), at.y)
	# Close to a wall, a low view would be inside the car.
	var away := Vector2(camera.position.x, camera.position.z).distance_to(from)
	var over := at.y + 2.2 * clampf(4.2 - away, 0, 1)
	camera.position.y = maxf(camera.position.y, maxf(under + 1.1, over))
	camera.look_at(middle + raised * (back * -3 + Vector3(0, slope * 3, 0)))
	camera.fov = 58 + 14 * pull
