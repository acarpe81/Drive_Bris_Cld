extends Node3D
## Joins the streets, the cars, the chase, the evening light and the camera together.

var street: Dictionary
var car := PoliceCar.new()
var chase: Chase
var suspect_car := SuspectCar.new()
var arrest: Arrest
var stop: TrafficStop
var stopping := false # whether each chase begins with a wanted car to tail (traffic_stop.gd)
var pursuit: Pursuit # for a game as the getaway driver
var mode: GameMode # what is played instead of the two police games, or null
var modes: Dictionary[String, GameMode] = {} # those played so far, by their script
var streets: Routes
var stations: Array[FireStation] = []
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
var pad := Pad.new()
var speed_test := SpeedTest.new(self)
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
	add_child(pad)
	if Deck.here():
		get_window().content_scale_factor = Deck.TEXT
	street = JSON.parse_string(FileAccess.get_file_as_string("res://assets/street.json"))
	Terrain.read(street)
	Walls.build(street, self)
	add_child(trees)
	lamps = Lamps.new(street)
	add_child(lamps)
	lawn = Lawn.new(street)
	add_child(lawn)
	chase = Chase.new(RoadNetwork.new(street), clear_view)
	stations = FireStation.raise(street, chase.roads, self)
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
	pursuit = Pursuit.new(chase, suspect_car, car, arrest, traffic, open_way)
	add_child(pursuit)
	stop = TrafficStop.new(self)
	add_child(sounds)
	add_child(music)
	add_child(radio) # after the music, which it quietens
	add_child(look)
	add_child(helicopter)
	add_child(debris)
	Crumple.spill = debris.spill
	car.scraped.connect(func(at: Vector2) -> void: debris.scrape(at, car.handling.y))
	suspect_car.scraped.connect(func(at: Vector2) -> void: debris.scrape(at, chase.suspect.y))
	pursuit.scraped.connect(func(at: Vector2, police: PoliceCar) -> void: debris.scrape(at, police.handling.y))
	for source: Object in [car, suspect_car, chase, traffic, pursuit]:
		source.bumped.connect(sounds.crash)
	car.bumped.connect(radio.crash)
	people.hit.connect(func(speed: float, at: Vector2) -> void: sounds.crash(speed * 0.35, at))
	hud.set_up(street, chase, pursuit, stop)
	pad.changed.connect(hud.show_keys)
	reset()
	automatic = Graphics.remembered() < 0
	set_detail(first_detail())
	# Let the street behind the start menu come to life.
	_physics_process(1.0 / 120)
	_process(1.0 / 60)
	music.process_mode = Node.PROCESS_MODE_ALWAYS
	menu.set_up(street)
	menu.chosen.connect(_start_as_asked)
	menu.closed.connect(_go_on)
	pad.changed.connect(menu._show_hint)
	menu.detail_asked.connect(_choose_detail)
	menu.keys_asked.connect(_switch_keys)
	menu.test_asked.connect(_test_speed)
	add_child(speed_test)
	speed_test.done.connect(func() -> void: ask_where(false))
	ask_where(false)


## Stops the game to ask where to start, and in which car. `closable` is true when there is a game to go back to.
func ask_where(closable := true) -> void:
	get_tree().paused = true
	hud.hide()
	menu.show_detail(Graphics.levels()[detail].name)
	menu.open(area, _choice(), closable)


## What is being played, as a place in StartMenu.CARS.
func _choice() -> int:
	if mode:
		return StartMenu.CARS.find_custom(func(c: Dictionary) -> bool: return c.get("script", "") == modes.find_key(mode))
	return StartMenu.GETAWAY if chase.getaway else StartMenu.STOP if stopping else int(car.unmarked)


func _go_on() -> void:
	menu.hide()
	hud.show()
	get_tree().paused = false


func _start_as_asked(which: int) -> void:
	var script: String = StartMenu.CARS[menu.car].get("script", "")
	stopping = menu.car == StartMenu.STOP
	stop.clear()
	if script:
		take_on(script)
	else:
		play_as(menu.car == StartMenu.GETAWAY)
		if not chase.getaway:
			car.use_car(menu.car != 0) # the unmarked one to follow somebody in
		hud.show_keys()
	start_in(which)


## Changes between driving the police car and driving the getaway car.
func play_as(getaway: bool) -> void:
	take_on("")
	if chase.getaway == getaway:
		return
	chase.phase = Chase.Phase.WAITING
	arrest.update(0) # puts everything back, if it was playing
	arrest.car = car
	arrest.colleagues.clear()
	chase.getaway = getaway
	pursuit.gather()
	pursuit.clear()
	car.visible = not getaway
	car.player_drives = not getaway
	suspect_car.getaway = getaway
	suspect_car.visible = getaway
	for beam in suspect_car.beams:
		beam.shadow_enabled = getaway
	sounds.fit(my_car())
	hud.show_keys()


## Changes to a game with a mode of its own, by its script, or with "" back to the police car.
func take_on(script: String) -> void:
	if script == (modes.find_key(mode) if mode else ""):
		return
	if mode:
		mode.leave()
		mode.vehicle.hide()
		mode.vehicle.lights_on = false
		mode.vehicle.player_drives = false
		mode = null
	if script:
		play_as(false)
		if not modes.has(script):
			var made: GameMode = load(script).new()
			modes[script] = made
			made.main = self
			made.vehicle.scraped.connect(func(at: Vector2) -> void: debris.scrape(at, made.vehicle.handling.y))
			made.vehicle.bumped.connect(sounds.crash)
			add_child(made)
			add_child(made.vehicle)
			made.vehicle.throw_shadow()
		mode = modes[script]
		mode.vehicle.player_drives = true
		mode.vehicle.show()
		chase.phase = Chase.Phase.WAITING
		arrest.update(0)
		car.lights_on = false
		radio.silence()
	car.visible = mode == null
	car.player_drives = mode == null
	sounds.fit(my_car())
	hud.mode = mode
	hud.show_keys()


## What the player drives.
func my_car() -> CharacterBody3D:
	return mode.vehicle if mode else suspect_car if chase.getaway else car


## The ways through the streets, made when first asked for.
func routes() -> Routes:
	if not streets:
		streets = Routes.new(chase.roads, clear_view, true)
		streets.mind_the_signs()
	return streets


## Puts the player in one of Areas.ALL, with no chase going on, unless the player is the one to be chased.
func start_in(which: int) -> void:
	area = which
	chase.phase = Chase.Phase.WAITING
	_go_on()
	reset()
	if chase.getaway or stopping:
		new_chase()
	settling = 4.0


## Whether no building stands between two places.
func clear_view(from: Vector2, to: Vector2) -> bool:
	if from.is_equal_approx(to):
		return true
	return _look(from, to).is_empty()


## Whether a car could drive straight from where it is to another place.
func open_way(from: CarState, to: Vector2) -> bool:
	var way := (to - from.pos).normalized()
	for side: float in [0.0, 1.1, -1.1]: # the car's middle, and either side of it
		var off := Vector2(-way.y, way.x) * side
		if get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(
				Vector3(from.pos.x + off.x, 1, from.pos.y + off.y), Vector3(to.x + off.x, 1, to.y + off.y),
				Walls.facing(from, Walls.HOUSES | Walls.RAILS | Walls.THINGS | Walls.LAMPS))):
			return false
	return true


func _look(from: Vector2, to: Vector2, layers := Walls.HOUSES) -> Dictionary:
	return get_world_3d().direct_space_state.intersect_ray(
		PhysicsRayQueryParameters3D.create(Vector3(from.x, 2, from.y), Vector3(to.x, 2, to.y), layers))


func reset() -> void:
	my_car().mend()
	debris.clear()
	var tailing := stop.active()
	stop.clear()
	var spot := mode.spot(area) if mode else Areas.spot(street, area)
	put_player(spot.at.x, spot.at.y, spot.heading)
	if mode:
		mode.begin()
	if chase.phase != Chase.Phase.WAITING or tailing:
		new_chase()


func new_chase() -> void:
	if mode:
		mode.again()
	elif chase.getaway:
		pursuit.start()
	elif stopping:
		car.lights_on = false
		sounds.set_siren(false)
		stop.start()
	else:
		chase.start(car.handling)


## `y` is a height near the road to stand on, where one passes over another. Otherwise it is the upper one.
func put_player(x: float, z: float, heading: float, y := 1000.0) -> void:
	my_car().put_at(x, z, heading, y)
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


## What to begin with: the level chosen before, or a guess.
func first_detail() -> int:
	var chosen := Graphics.remembered()
	return chosen if chosen >= 0 else 1 if Deck.here() else 0


func set_detail(level: int) -> void:
	detail = level
	var d := Graphics.apply(level, get_viewport(), environment, $Sun)
	people.count = d.people
	traffic.count = d.cars
	lamps.see(d.lamp_light, d.lamp_shadows)
	trees.near = d.trees
	lawn.see(d.lawn)
	CarLook.plain = d.plain_cars
	car.throw_shadow()
	suspect_car.throw_shadow()
	for unit in pursuit.units:
		unit.car.throw_shadow()
	for made: GameMode in modes.values():
		made.vehicle.throw_shadow()
	settling = 2.0
	slow_for = 0.0


## From the start screen, by some levels up or down.
func _choose_detail(by: int) -> void:
	automatic = false
	set_detail(posmod(detail + by, Graphics.levels().size()))
	Graphics.remember(detail)
	menu.show_detail(Graphics.levels()[detail].name)


## Shows or hides the list of keys.
func _switch_keys() -> void:
	$Screen/Keys.visible = not $Screen/Keys.visible
	menu.show_keys($Screen/Keys.visible)


func _test_speed() -> void:
	menu.hide()
	speed_test.start()


func _unhandled_key_input(event: InputEvent) -> void:
	if mode and mode.take_input(event):
		get_viewport().set_input_as_handled()
		return
	if not event.pressed or event.echo:
		return
	match event.physical_keycode:
		KEY_E when not chase.getaway: my_car().lights_on = not my_car().lights_on
		KEY_Q when not chase.getaway: sounds.set_siren(not sounds.siren_on)
		KEY_1, KEY_2, KEY_3, KEY_4 when not chase.getaway: sounds.choose(event.physical_keycode - KEY_1)
		KEY_M: sounds.mute()
		KEY_T: music.next()
		KEY_O: music.switch()
		KEY_P: radio.switch()
		KEY_MINUS, KEY_KP_SUBTRACT: music.turn(-1)
		KEY_EQUAL, KEY_KP_ADD: music.turn(1)
		KEY_N: new_chase()
		KEY_R: reset()
		KEY_L:
			get_viewport().set_input_as_handled() # or the menu would close again at once
			ask_where()
		KEY_F: $Screen/Rate.visible = not $Screen/Rate.visible
		KEY_H: _switch_keys()
		KEY_G:
			automatic = false
			set_detail((detail + 1) % Graphics.levels().size())
			$Screen/Rate.visible = true
		KEY_F11:
			var full := DisplayServer.window_get_mode() != DisplayServer.WINDOW_MODE_WINDOWED
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED if full else DisplayServer.WINDOW_MODE_FULLSCREEN)
		KEY_ESCAPE: get_tree().quit()


func _unhandled_input(event: InputEvent) -> void:
	if mode and event is not InputEventKey and mode.take_input(event):
		get_viewport().set_input_as_handled()
		return
	if event is not InputEventJoypadButton or not event.pressed:
		return
	match event.button_index:
		JOY_BUTTON_B: new_chase()
		JOY_BUTTON_X when not chase.getaway: sounds.set_siren(not sounds.siren_on)
		JOY_BUTTON_DPAD_RIGHT when not chase.getaway: sounds.choose((sounds.siren + 1) % sounds.sirens.size())
		JOY_BUTTON_DPAD_LEFT when not chase.getaway: sounds.choose(posmod(sounds.siren - 1, sounds.sirens.size()))
		JOY_BUTTON_DPAD_UP: music.next()
		JOY_BUTTON_DPAD_DOWN: music.switch()
		JOY_BUTTON_Y when not chase.getaway: my_car().lights_on = not my_car().lights_on
		JOY_BUTTON_START: reset()
		JOY_BUTTON_RIGHT_SHOULDER: radio.switch()
		JOY_BUTTON_BACK:
			get_viewport().set_input_as_handled()
			ask_where()


func _physics_process(dt: float) -> void:
	if mode:
		_serve(dt)
		return
	arrest.update(dt)
	if chase.getaway:
		_flee(dt)
		return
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
	stop.update(dt)
	if chase.phase == Chase.Phase.CHASING or chase.phase == Chase.Phase.CAUGHT or stop.active():
		suspect_car.show_state(dt)
	else:
		suspect_car.hide()


## A step of a game with a mode of its own.
func _serve(dt: float) -> void:
	var mine := mode.vehicle
	mode.before_step(dt)
	mine.drive(dt)
	var alarm := mine.lights_on or sounds.siren_on
	var in_the_way := people.in_the_road()
	in_the_way.append_array(mode.obstacles())
	traffic.update(dt, mine.handling, null, alarm, slide, in_the_way)
	people.update(dt, mine.handling, null, traffic.cars, alarm)
	mode.step(dt)
	mine.show_state(dt)


## A step of the game as the getaway driver.
func _flee(dt: float) -> void:
	suspect_car.read_player()
	pursuit.update(dt, suspect_car.pedals)
	var me := chase.suspect
	var police := pursuit.states()
	traffic.update(dt, me, null, false, slide, people.in_the_road(), police)
	me.read_velocity()
	people.update(dt, me, null, traffic.cars, chase.phase == Chase.Phase.CHASING, police)
	me.tell_handling()
	pursuit.show_state(dt)
	suspect_car.show_state(dt)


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
	var mine := my_car()
	var at: Vector2 = mine.handling.pos
	lawn.grow(at)
	trees.gather(at)
	lamps.follow(at)
	# The other cars are drawn as far behind the last step as the player's car is.
	var ahead := (Engine.get_physics_interpolation_fraction() - 1) / Engine.physics_ticks_per_second
	traffic_view.show_cars(at, time, ahead)
	people_view.show_people(at, dt, ahead)
	for streets in 2:
		var on := Traffic.light_at(streets, traffic.time)
		for light in ["red", "amber", "green"]:
			get_node("Street/Signal%d%s" % [streets, light]).visible = light == on
	hud.update(mine.handling, time)
	$Screen/Siren.text = sounds.siren_name()
	if mode:
		radio.speak(minf(dt, 0.1))
		mode.frame(minf(dt, 0.1))
	else:
		radio.update(minf(dt, 0.1), chase, hud.street_at)
	$Screen/Chase/Radio.text = radio.words
	$Screen/Chase/Radio.visible = radio.words != ""
	sounds.hushed = radio.talking() or arrest.filming()
	sounds.update(minf(dt, 0.1), mine, chase, traffic, pursuit.cars())
	helicopter.hushed = sounds.hushed
	helicopter.filmed = arrest.filming()
	helicopter.update(minf(dt, 0.1), chase, suspect_car.get_global_transform_interpolated().origin, mine.position)
	music.update(minf(dt, 0.1), chase, mode)
	$Screen/Music.text = music.words
	$Screen/Music.modulate.a = clampf(music.words_for, 0, 1)
	$Screen/Rate.text = "%d frames a second, detail: %s\n%s\nRight mouse button: %s" % [
		Engine.get_frames_per_second(), Graphics.levels()[detail].name, Pad.report(), "held" if look.held else "up"]
	_watch_speed(dt)


## Steps the detail down after three slow seconds, ignoring stalls such as loading.
func _watch_speed(dt: float) -> void:
	settling -= dt
	if not automatic or settling > 0 or dt > 0.25 or detail == Graphics.levels().size() - 1:
		return
	slow_for = maxf(0.0, slow_for + (dt if dt > 1.0 / (Deck.SLOW if Deck.here() else 40.0) else -dt * 2))
	if slow_for > 3:
		set_detail(detail + 1)


## The browser game's chase camera (src/chaseCamera.js), which look_around.gd can swing round the car.
func _follow(dt: float) -> void:
	var mine := my_car()
	var driving: Handling = mine.handling
	hud.filming = mode.filming() if mode else arrest.filming()
	if mode and mode.film(camera, dt, (Engine.get_physics_interpolation_fraction() - 1) / Engine.physics_ticks_per_second):
		yaw = driving.heading
		pull = 0
		look.clear()
		return
	if arrest.filming():
		arrest.film(camera, dt, (Engine.get_physics_interpolation_fraction() - 1) / Engine.physics_ticks_per_second)
		# Afterwards, straight back behind the car.
		yaw = driving.heading
		pull = 0
		look.clear()
		return
	yaw += angle_difference(yaw, driving.heading) * (1 - exp(-4.5 * dt))
	pull += (clampf(driving.forward_speed() / 32, 0, 1) - pull) * (1 - exp(-2 * dt))
	look.update(dt, driving.velocity.length())
	var turn := PI if look.behind else look.turn
	var lift := 0.0 if look.behind else look.lift
	# Until the next step, the smoothed place is still the one the car was moved from.
	var at: Vector3 = mine.position if placed == Engine.get_physics_frames() else mine.get_global_transform_interpolated().origin
	var side := yaw + turn
	var back := Vector3(sin(side), 0, cos(side))
	var distance: float = 6.7 + 2.6 * pull + (mode.vehicle.view_back if mode else 0.0)
	# Move in closer instead of looking at the inside of a building. Behind and ahead of a car on a high bridge
	# is only the bridge, but houses can stand beside it.
	var from := Vector2(at.x, at.z)
	var high: float = 1.5 + 0.5 * pull + (mode.vehicle.view_up if mode else 0.0)
	var sunk := high * sin(lift) # raising the camera also brings it nearer on the map
	var flat := cos(lift)
	var hit := {} if driving.high and absf(sin(turn)) < 0.3 else _look(from, from + Vector2(back.x, back.z) * (distance * flat - sunk + 0.5))
	if hit:
		distance = (maxf(0.3, Vector2(hit.position.x, hit.position.z).distance_to(from) - 0.5) + sunk) / flat
	# Look along the hill, up or down, instead of into it.
	tilt += (driving.climb - tilt) * (1 - exp(-3 * dt))
	var slope := tilt * cos(turn)
	# The mouse raises and lowers the view round a point at the height of the car's windows.
	var middle := at + Vector3(0, 1.25, 0)
	var raised := Basis(Vector3(-back.z, 0, back.x), lift)
	camera.position = middle + raised * (back * distance + Vector3(0, high - slope * distance * 0.8, 0))
	var under := Terrain.surface(Vector2(camera.position.x, camera.position.z), at.y)
	# Close to a wall, a low view would be inside the car.
	var away := Vector2(camera.position.x, camera.position.z).distance_to(from)
	var over := at.y + 2.2 * clampf(4.2 - away, 0, 1)
	camera.position.y = maxf(camera.position.y, maxf(under + 1.1, over))
	camera.look_at(middle + raised * (back * -3 + Vector3(0, slope * 3, 0)))
	camera.fov = 58 + 14 * pull
