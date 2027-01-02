class_name FireGame
extends GameMode
## The fire engine game. The bells go down at the station and the doors roll up; the player races to the fire, stops
## near it, gets out with the hose and puts it out before the place is lost.

enum Stage { TURNOUT, RACING, WORKING, SAVED, LOST }

const TURNOUT := 4.6 # seconds that the doors are watched, unless the player goes sooner
const NEAREST := 420.0 # metres from the station to a fire, as the crow flies
const FURTHEST := 1050.0
const PACE := 10.6 # m/s that a good drive keeps up through the streets
const HEAD_START := 12.0 # seconds on top of that
const NEAR := 32.0 # metres from the fire that the hose is sure to reach from
const STILL := 0.7 # m/s
const TANK := 1800.0 # litres, as Avon's newest engines carry
const JET_USES := 15.0 # litres a second
const HYDRANT_AFTER := 35.0 # seconds until the crew has joined one
const HYDRANT_GIVES := 11.0 # litres a second
const EVERY := 3 # physics steps between working out where the water goes
const ORANGE := Color(1, 0.5, 0.12)
const HELMET := Color(0.95, 0.85, 0.2)

var stage := Stage.TURNOUT
var clock := 0.0 # seconds since this stage began
var since := 0.0 # seconds since the call
var arrived := 0.0 # when the hose came out
var par := 0.0 # seconds that a good drive takes
var left := INF # metres still to go
var place: FirePlace
var blaze := Blaze.new()
var jet: Jet
var hose := Hose.new()
var man: Firefighter
var mate: Arrest.Actor # who works the pump
var station: FireStation
var tank := TANK
var used := 0.0
var saved := 0 # fires put out since the game began
var chance := RandomNumberGenerator.new()
var steps := 0
var aim := Vector3.ZERO # where the player looks
var hiss := 0.0
var water_voice := AudioStreamPlayer.new()
var steam_voice := AudioStreamPlayer3D.new()
var sights := CanvasLayer.new()
var cross := Control.new()
var in_reach := true


func _init() -> void:
	name = "FireGame"
	vehicle = FireEngine.new()
	chance.randomize()


func _ready() -> void:
	add_child(hose)
	add_child(blaze)
	blaze.find_walls(main.get_node("Street/Buildings"))
	jet = Jet.new(main, blaze)
	add_child(jet)
	var book: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://people/people.json"))
	man = Firefighter.new(main, book)
	add_child(man)
	mate = Firefighter.make(book.scene.filter(func(p: Dictionary) -> bool: return p.name == "firefighter")[0])
	mate.node.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	mate.act("idle")
	mate.node.hide()
	add_child(mate.node)
	water_voice.stream = load(Sounds.FOLDER + "hose.res")
	water_voice.volume_linear = 0
	water_voice.autoplay = true
	add_child(water_voice)
	steam_voice.stream = load(Sounds.FOLDER + "steam.res")
	steam_voice.unit_size = 14
	add_child(steam_voice)
	sights.layer = 0
	add_child(sights)
	cross.set_anchors_preset(Control.PRESET_FULL_RECT)
	cross.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cross.draw.connect(_draw_cross)
	sights.add_child(cross)
	sights.hide()


## Always in the fire station, the one nearest to the area that the player chose.
func spot(area: int) -> Dictionary:
	var chosen := Areas.spot(main.street, area)
	station = null
	for one: FireStation in main.stations:
		if station == null or one.berth().at.distance_to(chosen.at) < station.berth().at.distance_to(chosen.at):
			station = one
	return station.berth() if station else chosen


func begin() -> void:
	_put_away()
	place = null
	var at := vehicle.handling.pos
	var routes: Routes = main.routes()
	var line := PackedVector2Array()
	for reach: float in [1.0, 1.0, 1.0, 1.0, 1.6, 2.5]:
		place = FirePlace.find(main, routes, at, NEAREST / reach, FURTHEST * reach, chance)
		if place:
			line = routes.between(routes.near(at, vehicle.handling.y), place.from)
			if line.size() > 1: # one-way streets leave a few places that nobody can get to
				break
			place = null
	if place == null: # nothing on this map would burn
		return
	var long := 0.0
	for i in range(1, line.size()):
		long += line[i].distance_to(line[i - 1])
	left = long
	par = long / PACE + HEAD_START
	blaze.share = [1.0, 1.0, 0.8, 0.6][mini(main.detail, 3)] * (0.7 if Deck.here() else 1.0)
	blaze.begin(place, par + 140.0)
	since = 0
	tank = TANK
	used = 0
	vehicle.lights_on = true
	main.sounds.set_siren(false)
	_go(Stage.TURNOUT if station else Stage.RACING)
	if station:
		station.close()
		station.ring()


## Another call, from the station again.
func again() -> void:
	vehicle.mend()
	var start := spot(main.area)
	main.put_player(start.at.x, start.at.y, start.heading)
	begin()


func leave() -> void:
	_put_away()
	guide(Vector2.INF, 0)


func _put_away() -> void:
	blaze.clear()
	jet.on = false
	jet.show_water(Vector3.ZERO)
	hose.hide()
	man.leave()
	mate.node.hide()
	sights.hide()
	(vehicle as FireEngine).scene_light.visible = false
	vehicle.held = false
	water_voice.volume_linear = 0
	main.traffic.closed = Vector2.INF
	main.people.spectacle = Vector2.INF


func _go(to: Stage) -> void:
	stage = to
	clock = 0
	vehicle.held = to == Stage.TURNOUT or on_foot()
	main.hud.show_keys()


## Whether the player is out of the engine.
func on_foot() -> bool:
	return man.visible


# The rules.

func before_step(dt: float) -> void:
	if place == null:
		return
	clock += dt
	since += dt
	if stage == Stage.TURNOUT:
		if clock > 0.9 and not station.opening:
			station.open()
		var asked := DrivenCar.ask_player()
		if station.opened > 0.93 and (clock > TURNOUT or (vehicle.player_drives and asked.throttle > 0.3)):
			_go(Stage.RACING)
	if stage < Stage.SAVED:
		if blaze.damage >= 1:
			_go_on_foot_or_not(Stage.LOST)
		elif blaze.is_out():
			saved += 1
			_go_on_foot_or_not(Stage.SAVED)


## It is over, wherever the player is.
func _go_on_foot_or_not(end: Stage) -> void:
	_go(end)
	main.sounds.set_siren(false)


func step(dt: float) -> void:
	if place == null:
		return
	steps += 1
	left = guide(place.stop if not on_foot() and stage <= Stage.RACING else Vector2.INF, dt)
	if stage != Stage.LOST or blaze.damage < 1:
		blaze.update(dt)
	if on_foot():
		_work(dt)


## Whether the engine stands where the hose reaches the fire.
func close_enough() -> bool:
	return Vector2(place.middle.x, place.middle.z).distance_to(vehicle.handling.pos) < NEAR


func can_get_out() -> bool:
	return stage == Stage.RACING and close_enough() and vehicle.handling.velocity.length() < STILL


func get_out() -> void:
	var engine := vehicle as FireEngine
	var at := vehicle.handling.pos
	var ahead := CarState.facing(vehicle.handling.heading)
	var right := Vector2(-ahead.y, ahead.x)
	var fire := Vector2(place.middle.x, place.middle.z)
	var side := 1.0 if (fire - at).dot(right) > 0 else -1.0
	var best := at + right * side * 2.4
	for spot_: Vector2 in [right * side * 2.4 - ahead * 2.5, right * side * 2.4, right * side * 2.4 + ahead * 3, -ahead * 5.6, -right * side * 2.4]:
		if _free(at, at + spot_):
			best = at + spot_
			break
	arrived = since
	man.engine = vehicle.handling
	man.stand(best, CarState.heading_to(best, fire), vehicle.handling.y)
	_go(Stage.WORKING)
	hose.begin(engine.pump(), man.branch_at(man.foot()))
	engine.scene_light.visible = true
	main.sounds.set_siren(false)
	main.traffic.closed = place.stop
	main.people.spectacle = place.stop
	mate.node.transform = engine.look.model.global_transform * Transform3D(Basis(Vector3.UP, 0.25), Vector3(-0.35, 0, 5.05))
	mate.node.position.y = Terrain.surface(Vector2(mate.node.position.x, mate.node.position.z), vehicle.handling.y)
	mate.node.show()
	sights.show()


func get_in() -> void:
	man.leave()
	hose.hide()
	mate.node.hide()
	sights.hide()
	jet.on = false
	jet.show_water(Vector3.ZERO)
	(vehicle as FireEngine).scene_light.visible = false
	if stage == Stage.WORKING:
		_go(Stage.RACING)
	vehicle.held = false
	main.traffic.closed = Vector2.INF
	main.hud.show_keys()


func _near_engine() -> bool:
	var it := vehicle.handling.inside(man.pos)
	return absf(it.x) < vehicle.wide + 1.9 and absf(it.y) < vehicle.long + 1.9


func _free(from: Vector2, to: Vector2) -> bool:
	return main._look(from, to + (to - from).normalized() * 0.5, Walls.HOUSES | Walls.RAILS | Walls.THINGS).is_empty()


## The firefighter walks, looks and sprays.
func _work(dt: float) -> void:
	var tied := (vehicle as FireEngine).pump()
	man.update(dt, Vector2(tied.x, tied.z), Hose.LONGEST - Hose.SLACK)
	if clock > HYDRANT_AFTER and stage != Stage.LOST:
		tank = minf(TANK, tank + HYDRANT_GIVES * dt)
	jet.on = man.spraying and tank > 0
	if jet.on:
		tank = maxf(0, tank - JET_USES * dt)
		used += JET_USES * dt
	if steps % EVERY:
		return
	var hand := man.branch_at(man.foot())
	var eye := man.view(man.foot())
	aim = _look_along(eye.origin - eye.basis.z * 2.6, -eye.basis.z)
	var velocity := Jet.throw(hand, aim)
	var put_down := jet.update(dt * EVERY, hand, velocity)
	if jet.on and jet.landed != Vector3.INF:
		in_reach = jet.landed.distance_to(aim) < 2.5
	elif not jet.on:
		in_reach = Vector2(aim.x - hand.x, aim.z - hand.z).length() < 27
	if put_down > 0.05 and hiss <= 0:
		hiss = 1.5
		steam_voice.position = jet.landed
		steam_voice.pitch_scale = randf_range(0.85, 1.15)
		steam_voice.volume_linear = 0.25 + 0.6 * put_down
		steam_voice.play()


## What the player looks at.
func _look_along(from: Vector3, way: Vector3) -> Vector3:
	var at := from
	for i in 30:
		var next := at + way * 2.0
		if jet.meets(at, next):
			return jet.landed
		at = next
	return at


# What is seen and heard.

func frame(dt: float) -> void:
	hiss -= dt
	water_voice.volume_linear = lerpf(water_voice.volume_linear, 0.45 if jet.on else 0.0, 1 - exp(-14 * dt))
	if on_foot():
		mate.player.advance(dt)
		cross.queue_redraw()
		man.look_round(dt)
		# The right button's own use of the mouse may have let it go.
		if get_window().has_focus():
			if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
				man.held = false
			man.hold_mouse()


func film(camera: Camera3D, dt: float, ahead: float) -> bool:
	if place == null:
		return false
	if stage == Stage.TURNOUT:
		station.film(camera, clampf(clock / TURNOUT, 0, 1))
		return true
	if not on_foot():
		return false
	var where := man.foot() + Vector3(man.velocity.x, 0, man.velocity.z) * ahead
	man.show_state(dt, where)
	var hand := man.branch_at(where)
	hose.drag(hand)
	hose.show_hose()
	jet.show_water(hand)
	var eye := man.view(where)
	camera.transform = eye
	camera.fov = 62
	return true


func filming() -> bool:
	return stage == Stage.TURNOUT and place != null


func _draw_cross() -> void:
	var middle := cross.size / 2
	var colour := Color(1, 1, 1, 0.85) if in_reach else Color(1, 0.45, 0.15, 0.9)
	cross.draw_circle(middle, 9, Color(0, 0, 0, 0.35), false, 4, true)
	cross.draw_circle(middle, 9, colour, false, 1.8, true)
	cross.draw_circle(middle, 1.8, colour, true, -1, true)


func take_input(event: InputEvent) -> bool:
	if place == null:
		return false
	var enter: bool = event is InputEventKey and event.pressed and not event.echo and event.physical_keycode in [KEY_ENTER, KEY_KP_ENTER]
	var button: int = event.button_index if event is InputEventJoypadButton and event.pressed else -1
	if stage == Stage.TURNOUT and (enter or button == JOY_BUTTON_A):
		clock = maxf(clock, TURNOUT)
		return true
	if enter or button == JOY_BUTTON_A:
		if on_foot():
			if _near_engine():
				get_in()
			return true
		if can_get_out():
			get_out()
			return true
	return false


func obstacles() -> Array[CarState]:
	var there: Array[CarState] = []
	if place and place.car:
		there.append(place.car)
	if on_foot():
		var me := CarState.new()
		me.pos = man.pos
		me.half = 0.4
		me.wide = 0.4
		me.y = man.y
		there.append(me)
	return there


func urgent() -> bool:
	return place != null and stage in [Stage.RACING, Stage.WORKING]


func tone() -> Tone:
	return Tone.GOOD if stage == Stage.SAVED else Tone.BAD if stage == Stage.LOST else Tone.PLAIN


static func minutes(seconds: float) -> String:
	return "%d:%02d" % [int(seconds) / 60, int(seconds) % 60]


func message() -> String:
	if place == null:
		return "All quiet. Press %s for a call." % Pad.name_of("N", "B")
	var again_ := "Press %s for the next call." % Pad.name_of("N", "B")
	var enter := Pad.name_of("Enter", "A")
	match stage:
		Stage.TURNOUT:
			return "Fire call: %s on %s!" % [place.what, place.road]
		Stage.RACING:
			if can_get_out():
				return "You're there. Press %s to get out with the hose." % enter
			if close_enough():
				return "Stop here! The hose will reach."
			var late := since - par
			return "Fire on %s: %d m to go.   %s" % [place.road, roundi(left), "%s left to beat" % minutes(-late) if late < 0 else "%s late, hurry!" % minutes(late)]
		Stage.WORKING:
			if tank <= 0:
				return "The tank is empty! Wait for the crew to join a hydrant." if clock < HYDRANT_AFTER else "The hydrant is filling the tank."
			var many := blaze.burning()
			var words := "%d places still burn." % many if many > 1 else "Nearly there: one more!"
			if not jet.on and clock < 12:
				return "Aim at the flames and hold %s to spray. %s" % [Pad.name_of("Space or the left mouse button", "R2" if Deck.here() else "RT"), words]
			if not in_reach:
				return "Too far for the water: walk closer. " + words
			return words + ("   Hydrant joined." if clock > HYDRANT_AFTER and clock < HYDRANT_AFTER + 5 else "")
		Stage.SAVED:
			var share := roundi((1 - blaze.damage) * 100)
			var praise := "Brilliant work!" if share >= 80 else "Good work!" if share >= 55 else "It's out."
			return "%s %d%% of it saved. There in %s (to beat: %s), %d litres used. %s" % [praise, share, minutes(arrived), minutes(par), roundi(used), again_]
	return "Too late: %s on %s is lost. %s" % [place.what.trim_prefix("a ").trim_prefix("an ").insert(0, "the "), place.road, again_]


func bars() -> Array[Array]:
	if place == null or stage == Stage.TURNOUT:
		return []
	var shown: Array[Array] = [["Still standing" if place.car == null else "Still a car", 1 - blaze.damage]]
	if on_foot():
		shown.append(["Water", tank / TANK])
	return shown


func marks() -> Array[Array]:
	var shown: Array[Array] = []
	if place and stage <= Stage.WORKING:
		shown.append([Vector2(place.middle.x, place.middle.z), ORANGE])
	if on_foot():
		shown.append([man.pos, HELMET])
	return shown


func keys(words: String) -> String:
	if man and on_foot():
		if Pad.used:
			return "Left stick: walk    Right stick: aim    %s: spray    A by the engine: get back in\nB: next call    Menu: back to the station    View: pause" % ("R2" if Deck.here() else "RT")
		return "W A S D: walk    Mouse: aim    Space or left mouse button: spray    Enter by the engine: get back in\nN: next call    R: back to the station    L: pause, or play something else    H: hide this    Esc: quit"
	return words.replace("start a chase", "next call").replace("back to the start, with the car mended", "back to the station")
