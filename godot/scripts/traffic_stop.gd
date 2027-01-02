class_name TrafficStop
extends RefCounted
## A game that begins quietly. A camera reads the number plate of a wanted car (ANPR) somewhere near. The player is
## shown the way, with lights and siren off, follows the car until the plate is checked, and only then turns the blue
## lights on. Some drivers pull over and are arrested, and others make a run for it, at once or when it is least
## expected. Which it will be is drawn only when the lights go on, and nothing on the screen or the radio gives it away.
##
## Until then the wanted car is one of the everyday cars, so it queues and stops at red lights like the others. When it
## makes off or its driver gives up, it becomes the Suspect of a Chase, and the rest goes as in the other police games.

enum Stage { OFF, FINDING, TAILING, LIT, HALTED }
## What the driver will do. LATE and LATE_BOLT drive on for a while first. FAKE stops, and goes once the police have
## stopped too. WALK goes while the officer is on foot.
enum Plan { STOP, LATE, BOLT, LATE_BOLT, FAKE, WALK }

const ODDS := {Plan.STOP: 0.30, Plan.LATE: 0.15, Plan.BOLT: 0.20, Plan.LATE_BOLT: 0.11, Plan.FAKE: 0.12, Plan.WALK: 0.12}
const TOO_SOON := 0.5 # the share of those who would have stopped that run, if the lights go on before the plate is checked
const NEAREST := 280.0 # metres from the player to the wanted car at first
const FURTHEST := 620.0
const CAMERA_EVERY := 9.0 # seconds between two cameras that see it
const SIGHT := 90.0 # metres
const SPOT := 65.0 # this near, the player has found it
const LOST_FOR := 4.0 # seconds out of sight before the cameras have to help again
const CHECK_WITHIN := 42.0 # metres, to read the plate
const CHECK_SECONDS := 12.0
const LIGHT_WITHIN := 45.0 # from further off, the driver has too long to think about it
const SEES_BLUES := 150.0 # metres
const TOO_CLOSE := 4.5 # metres from bumper to bumper, on the move
const PARK_WITHIN := 17.0 # metres from middle to middle
const PARKED := 0.6 # m/s
const LOOK_FOR_A_PLACE := 6.0 # seconds for somewhere right by the kerb; then further out will do too
const GIVE_UP_LOOKING := 14.0 # seconds, and then also by a junction or on a bend

var main: Node3D
var stage := Stage.OFF
var clock := 0.0 # seconds in this stage
var elapsed := 0.0 # since the first camera
var wanted: TrafficCar
var guide: Guide
var left := INF # metres of street to where it was last seen
var seen_at := Vector2.ZERO
var distance := INF
var visible := false
var checked := 0.0 # of the plate, 0 to 1
var nerves := 0.0 # of the driver; at 1 they have noticed, and run
var plan := Plan.STOP
var acts_at := 0.0 # seconds into the stage
var parked_for := 0.0
var chance := RandomNumberGenerator.new()
var _camera_in := 0.0
var _street := "" # the last one that a camera reported
var _hidden_for := 0.0
var _look_in := 0.0
var _place_in := 0.0
var _said := {} # what the radio has said, and when
var _alarm_for := 0.0


func _init(the_main: Node3D) -> void:
	main = the_main
	guide = Guide.new(main)
	main.arrest.fled.connect(func() -> void: _run("bolted_on_foot"))


## Whether there is a wanted car that has not yet made off or given up.
func active() -> bool:
	return stage != Stage.OFF


## Starts, or restarts, with a wanted car somewhere near the player.
func start() -> void:
	clear()
	main.chase.phase = Chase.Phase.WAITING
	main.arrest.update(0) # puts everything back, if it was playing
	main.suspect_car.mend()
	var lane := _find_lane()
	if lane.is_empty():
		return
	var traffic: Traffic = main.traffic
	wanted = traffic.make(Traffic.KINDS[0], lane.lane, lane.start, true)
	wanted.manner = 0.9
	wanted.deaf = true
	wanted.crumple = main.chase.suspect.crumple
	traffic.cars.append(wanted)
	traffic.wanted = wanted
	_copy()
	seen_at = wanted.pos
	elapsed = 0
	checked = 0
	nerves = 0
	distance = wanted.pos.distance_to(main.car.handling.pos)
	visible = false
	_said.clear()
	_street = ""
	_alarm_for = 0
	_camera_in = CAMERA_EVERY
	left = INF
	_go(Stage.FINDING)
	var radio: Radio = main.radio
	radio.silence()
	radio.busy = true
	radio.pick_story()
	radio.report("anpr", true)
	radio.say(radio.story.who)
	radio.report("quiet")
	_name_street()


## Takes the wanted car off the road.
func clear() -> void:
	if wanted:
		main.traffic.cars.erase(wanted)
	main.traffic.wanted = null
	wanted = null
	main.radio.busy = false
	main.arrest.flees_at = INF
	guide.lead(null, Vector2.INF, 0)
	_go(Stage.OFF)


func _go(to: Stage) -> void:
	stage = to
	clock = 0


## A lane at the right distance, with a point of it to start from.
func _find_lane() -> Dictionary:
	var here: Vector2 = main.car.handling.pos
	var traffic: Traffic = main.traffic
	var routes: Routes = main.routes()
	traffic.find_shut()
	var spare := {}
	for attempt in 3000:
		var lane: Dictionary = traffic.lanes[chance.randi() % traffic.lanes.size()]
		var start: int = chance.randi() % (lane.points.size() - 1)
		var at: Vector2 = lane.points[start]
		var off := at.distance_to(here)
		if off < NEAREST or off > FURTHEST or lane.shut or lane.width < 5 or lane.rise.is_finite():
			continue
		var id := routes.near(at, Terrain.ground(at))
		if routes.place(id).distance_to(at) > 12 or main.clear_view(here, at):
			continue
		spare = {"lane": lane, "start": start}
		if routes.between(routes.near(here, main.car.handling.y), id).size() * Routes.APART < off * 3 + 200:
			return spare
	return spare


## Call after the traffic has moved.
func update(dt: float) -> void:
	if not active():
		return
	clock += dt
	elapsed += dt
	_copy()
	var me: CarState = main.car.handling
	_look(dt, me)
	var alarm: bool = main.car.lights_on or main.sounds.siren_on
	_alarm_for = _alarm_for + dt if alarm else 0.0
	if wanted.loose != 0: # knocked out of its lane
		_run("bolted" if stage >= Stage.LIT else "spooked")
		return
	match stage:
		Stage.FINDING: _find(dt, me)
		Stage.TAILING: _tail(dt, me, alarm)
		Stage.LIT: _wait_and_see(dt)
		Stage.HALTED: _stand_by(dt, me)


## The suspect's car is drawn where the everyday car is.
func _copy() -> void:
	var it: Suspect = main.chase.suspect
	it.pos = wanted.pos
	it.y = wanted.y
	it.high = wanted.high
	it.heading = wanted.heading
	it.velocity = wanted.velocity
	it.speed = wanted.speed
	it.turning = wanted.yaw_rate
	it.yaw_rate = 0.0
	it.braking = wanted.braking


func _look(dt: float, me: CarState) -> void:
	distance = Vector2(me.pos.distance_to(wanted.pos), me.y - wanted.y).length()
	_look_in -= dt
	if _look_in <= 0:
		_look_in = 0.1
		visible = distance < SIGHT and main.clear_view(me.pos, wanted.pos)
	_hidden_for = 0.0 if visible else _hidden_for + dt
	if visible:
		seen_at = wanted.pos


## Says something on the radio, unless it was said not long ago.
func _say(event: String, again_after := INF, at_once := false) -> void:
	if elapsed - _said.get(event, -INF) < again_after:
		return
	if not at_once and main.radio.talking():
		return
	_said[event] = elapsed
	main.radio.report(event, at_once)


func _name_street() -> void:
	var names: Dictionary = main.radio.book.streets.control
	var street: String = main.hud.street_at(wanted.pos, wanted.high)
	if street != _street and names.has(street):
		_street = street
		main.radio.say([names[street]])


# One stage after the other.

func _find(dt: float, me: CarState) -> void:
	_camera_in -= dt
	if _camera_in <= 0:
		_camera_in = CAMERA_EVERY
		seen_at = wanted.pos
		if not main.radio.talking():
			_name_street()
	left = guide.lead(me, seen_at, dt)
	if _alarm_for > 1:
		_say("blues_off", 20)
	_worry(dt * 0.16 if _alarm_for > 0 and distance < SEES_BLUES else -dt * 0.03)
	if stage == Stage.FINDING and visible and distance < SPOT:
		guide.lead(me, Vector2.INF, dt)
		_go(Stage.TAILING)
		_say("sighted", 30, true)


func _tail(dt: float, me: CarState, alarm: bool) -> void:
	if _hidden_for > LOST_FOR:
		_camera_in = 2.0
		_go(Stage.FINDING)
		_say("tail_lost", 15)
		return
	var behind := (me.pos - wanted.pos).dot(CarState.facing(wanted.heading)) < 0
	if alarm and distance < LIGHT_WITHIN and visible:
		_light_up()
		return
	# From the side will do when it is this near, as on a small roundabout.
	if visible and (behind or distance < 20) and distance < CHECK_WITHIN and checked < 1:
		checked = minf(1, checked + dt / CHECK_SECONDS)
		if checked >= 1:
			_say("ready", INF, true)
	var worry := -0.03
	if alarm:
		worry = 0.4
	elif main.sounds.honking and distance < 40:
		worry = 0.3
	elif wanted.speed > 4 and distance - wanted.half - me.half < TOO_CLOSE:
		worry = 0.13
		if nerves > 0.3:
			_say("too_close", 14)
	_worry(worry * dt)
	if stage == Stage.TAILING and checked < 1 and clock > 5 and main.radio.quiet_for > 3:
		_say("tailing", 14)


func _worry(more: float) -> void:
	nerves = clampf(nerves + more, 0, 1)
	if nerves >= 1:
		_run("spooked")


## The blue lights are on right behind the car, and now its driver makes up their mind.
func _light_up() -> void:
	var pick := chance.randf()
	for one: Plan in ODDS:
		plan = one
		pick -= ODDS[one]
		if pick < 0:
			break
	if checked < 1 and plan in [Plan.STOP, Plan.LATE] and chance.randf() < TOO_SOON:
		plan = Plan.BOLT
	var slow := plan in [Plan.LATE, Plan.LATE_BOLT] or (plan in [Plan.FAKE, Plan.WALK] and chance.randf() < 0.3)
	acts_at = chance.randf_range(4.5, 9.5) if slow else chance.randf_range(0.7, 2.3)
	_place_in = 0
	_go(Stage.LIT)
	_say("lit", INF, true)


func _wait_and_see(dt: float) -> void:
	if _hidden_for > 8:
		_run("bolted")
		return
	if clock > 3.5 and wanted.to_halt == INF:
		_say("ignoring")
	if clock < acts_at:
		return
	if plan in [Plan.BOLT, Plan.LATE_BOLT]:
		_run("bolted")
		return
	if wanted.to_halt == INF:
		wanted.manner = 0.5
		_place_in -= dt
		if _place_in <= 0:
			_place_in = 0.15
			if _pull_in(clock - acts_at):
				_say("pulling_in", INF, true)
	elif wanted.to_halt < 0.3 and wanted.speed < 0.15:
		wanted.speed = 0
		parked_for = 0
		acts_at = chance.randf_range(0.5, 2.0)
		_go(Stage.HALTED)


## Picks a place to stop, a little way ahead. `looked_for` is for how many seconds it has been looking.
func _pull_in(looked_for: float) -> bool:
	var shifts := [1.0] if looked_for < LOOK_FOR_A_PLACE else [1.0, 0.5, 0.0]
	var fussy := looked_for < GIVE_UP_LOOKING
	var box := Vector2(0.95, 3.2) if looked_for < LOOK_FOR_A_PLACE else Vector2(0.9, 2.3)
	for further: float in [0.0, 4.0, 8.0, 12.0]:
		var long := wanted.speed * wanted.speed / 5 + 7 + further
		var at := wanted.done + long
		var middle := wanted._soft(at)
		var heading := CarState.heading_to(wanted._soft(at - 2.5), wanted._soft(at + 2.5))
		var came := CarState.heading_to(wanted._soft(at - 9), wanted._soft(at - 4))
		var ghost := CarState.new()
		ghost.heading = heading
		ghost.y = wanted.y
		var room := _room_to_the_kerb(middle, heading, fussy)
		if room < 0 or (absf(angle_difference(came, heading)) > 0.2 and fussy):
			continue
		for share: float in shifts:
			var shift := room * share
			ghost.pos = middle + Vector2(-cos(heading), sin(heading)) * shift
			if main.arrest._walled(ghost, -box, box):
				continue
			if main.traffic.cars.any(func(c: TrafficCar) -> bool: return c != wanted and c.pos.distance_to(ghost.pos) < 6):
				continue
			wanted.halt_kerb = shift
			wanted.to_halt = long
			return true
	return false


## How many metres further left a car could be at a place on its way, or -1 where nobody should stop: on a bridge or
## by a junction.
func _room_to_the_kerb(at: Vector2, heading: float, fussy: bool) -> float:
	var roads: RoadNetwork = main.chase.roads
	var best := 8.0
	var found := -1
	for i in roads.starts.size():
		var a := roads.nodes[roads.starts[i]]
		var b := roads.nodes[roads.ends[i]]
		if not roads.for_route[i]:
			continue
		var d := Geometry2D.get_closest_point_to_segment(at, a, b).distance_to(at)
		if d < best and absf(cos(angle_difference(heading, CarState.heading_to(a, b)))) > 0.9:
			best = d
			found = i
	if found < 0:
		return 0.0 if not fussy else -1.0
	if fussy:
		if wanted.high:
			return -1
		for id: int in [roads.starts[found], roads.ends[found]]:
			if roads.links[id].size() > 2 and roads.nodes[id].distance_to(at) < 13:
				return -1
	var off := at - Geometry2D.get_closest_point_to_segment(at, roads.nodes[roads.starts[found]], roads.nodes[roads.ends[found]])
	var left_by := off.dot(Vector2(-cos(heading), sin(heading)))
	return clampf(roads.widths[found] / 2 - 1.05 - left_by, 0, 3)


## It has stopped. Is that it?
func _stand_by(dt: float, me: CarState) -> void:
	var there := distance < PARK_WITHIN and me.velocity.length() < PARKED
	parked_for = parked_for + dt if there else 0.0
	if plan == Plan.FAKE:
		if parked_for > acts_at:
			_run("bolted_stopped")
		elif clock > 14:
			_run("bolted")
	elif parked_for > 0.9:
		_give_up()
	elif distance > 110 and clock > 12: # left alone for too long
		_run("bolted")


# How it ends.

## The everyday car turns into the suspect's.
func _take_over() -> void:
	_copy()
	var it: Suspect = main.chase.suspect
	it.settle()
	it.yaw_rate = wanted.yaw_rate
	it.damage = it.crumple.harm
	it.adrift = 0.001 if wanted.loose != 0 else 0.0
	clear()


## The driver makes off. `event` is what the radio says about it.
func _run(event: String) -> void:
	if wanted:
		_take_over()
	main.radio.calls = event
	var skid: float = main.chase.suspect.adrift
	main.chase.run_for_it(main.car.handling)
	main.chase.suspect.adrift = skid


func _give_up() -> void:
	var flees := plan == Plan.WALK
	_take_over()
	main.arrest.flees_at = chance.randf_range(0.35, 1.3) if flees else INF
	main.chase.give_up(main.car.handling, elapsed)


# What is shown.

func message() -> String:
	var metres := "%d m" % roundi(distance)
	var lights := Pad.name_of("E", "Y")
	match stage:
		Stage.FINDING when _alarm_for > 0.5:
			return "Quietly! Turn your lights and siren off, or the driver will see you coming."
		Stage.FINDING:
			return "ANPR hit: a wanted red hatchback, %s. Lights and siren off." % ("%d m away" % (roundi(left / 10) * 10) if left < INF else "not far away")
		Stage.TAILING when nerves > 0.45:
			return "Drop back, the driver is getting nervous! " + metres
		Stage.TAILING when checked < 1 and distance > CHECK_WITHIN:
			return "There it is. Get near enough to read the plate. " + metres
		Stage.TAILING when checked < 1:
			return "Follow the red hatchback quietly while the plate is checked. " + metres
		Stage.TAILING when distance > LIGHT_WITHIN:
			return "It's the wanted car. Close in, then turn on your blue lights. " + metres
		Stage.TAILING:
			return "It's the wanted car. Press %s for blue lights when you're ready." % lights
		Stage.LIT when wanted.to_halt < INF:
			return "It's pulling in. Get ready to stop behind it."
		Stage.LIT:
			return "Blue lights on. Will they stop?"
		Stage.HALTED when distance < PARK_WITHIN:
			return "Stay behind it and stop."
		Stage.HALTED:
			return "It has stopped. Pull up close behind it. " + metres
	return ""


func bars() -> Array[Array]:
	if stage == Stage.TAILING or (stage == Stage.FINDING and (checked > 0 or nerves > 0)):
		return [["Plate check", checked], ["Driver's nerves", nerves]]
	return []


## Dots on the small map, as GameMode.marks() gives them.
func marks() -> Array[Array]:
	return [[seen_at, Color(0.88, 0.19, 0.23) if visible else Color(0.91, 0.64, 0.24)]]
