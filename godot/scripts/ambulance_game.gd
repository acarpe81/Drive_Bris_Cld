class_name AmbulanceGame
extends GameMode
## The ambulance game. Somebody is taken ill or hurt in an accident a few streets away. The player races there, the
## crew load the patient, and the player races to one of the two hospitals. One bar shows how the patient is: it
## drops with time, and with every knock while they are on board. Who the patients are and what the radio says about
## them is in tools/radio/lines.py. When it runs out, somebody else takes over; nobody comes to harm.

enum Phase { WAITING, RESPONDING, LOADING, RUSHING, HANDOVER, DONE, LOST }

const FIRST_CALL := 1.5 # seconds
const NEXT_CALL := 10.0
const NEAREST := 320.0 # metres from the ambulance to a patient
const FURTHEST := 950.0
const MARGIN := 60.0 # metres from the edge of the map
const FAR_AWAY := 2600.0 # metres; a hospital this far off, or on the other side of town, is asked for less often
const ACROSS_TOWN := 4200.0
const PACE_THERE := 5.9 # m/s: how fast one has to get along to be just in time. A slow driver who also hits a few things manages 8.
const PACE_BACK := 5.9
const SPARE := 40.0 # seconds on top
const REACH := 14.0 # metres from the patient to stop within
const BAY := 12.0
const STOPPED := 1.2 # m/s
const APPEAR := 150.0 # metres: the patient and the cars are put there from this close
const HARM := 0.01 # of the bar for each m/s of a knock
const HARM_MOST := 0.12
const GENTLE := 2.5 # m/s: knocks softer than this do no harm
const BETWEEN_JOLTS := 9.0 # seconds between two remarks on the driving
const LOW := 0.3
const GREEN := Color(0.20, 0.86, 0.42)
const BLUE := Color(0.30, 0.62, 1)

var phase := Phase.WAITING
var clock := 0.0 # seconds since the phase began
var condition := 1.0
var lasts := 100.0 # seconds from full to empty
var took := 0.0 # seconds since the call
var delivered := 0
var case := {}
var place := {} # of the call: {road, at, lie, cars, street}
var goal: Hospital
var hospitals: Dictionary[String, Hospital] = {}
var patient: Walker
var wrecks: Array[TrafficCar] = []
var rescue: Rescue
var marker := MeshInstance3D.new()
var glow := ShaderMaterial.new()
var left := INF # metres still to go
var since_jolt := 0.0
var warned := false
var chance := RandomNumberGenerator.new()
var _untold: Array = []
var _been: Array[String] = [] # the streets of the last few calls


func _init() -> void:
	name = "AmbulanceGame"
	vehicle = Ambulance.new()


func _ready() -> void:
	rescue = Rescue.new(main, vehicle)
	add_child(rescue)
	for which: String in Hospital.ALL:
		hospitals[which] = Hospital.new(which)
		add_child(hospitals[which])
	var column := CylinderMesh.new()
	column.top_radius = 1.5
	column.bottom_radius = 1.5
	column.height = 26
	column.cap_top = false
	column.cap_bottom = false
	glow.shader = load("res://shaders/marker.gdshader")
	column.material = glow
	marker.mesh = column
	marker.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(marker)
	marker.hide()
	vehicle.bumped.connect(_knocked)


func begin() -> void:
	_forget()
	_go(Phase.WAITING)


func again() -> void:
	_forget()
	call_out()


func leave() -> void:
	_forget()
	_go(Phase.WAITING)
	main.radio.silence()


## Takes away what is left of the last call.
func _forget() -> void:
	rescue.stop()
	if patient:
		main.people.walkers.erase(patient)
		patient = null
	for car in wrecks:
		main.traffic.cars.erase(car)
	wrecks.clear()
	main.people.spectacle = Vector2.INF
	marker.hide()
	guide(Vector2.INF, 0)
	place = {}


func _go(to: Phase) -> void:
	phase = to
	clock = 0


# Finding somebody to help.

## Sends the player to the next patient.
func call_out() -> void:
	var talks: Array = main.radio.book.cases
	for attempt in talks.size() * 2:
		if _untold.is_empty():
			_untold = range(talks.size())
			_untold.shuffle()
		case = talks[_untold.pop_back()]
		var far: float = hospital_for(case, vehicle.handling.pos).place.bay.distance_to(vehicle.handling.pos)
		if chance.randf() < (0.85 if far > ACROSS_TOWN else 0.6 if far > FAR_AWAY else 0.0):
			continue
		place = find_place(case.scene)
		if place:
			break
	if place.is_empty():
		_go(Phase.WAITING)
		return
	_been.append(place.street)
	if _been.size() > 5:
		_been.pop_front()
	_go(Phase.RESPONDING)
	took = 0
	condition = 1
	warned = false
	left = guide(place.at, 100)
	lasts = left / PACE_THERE + SPARE
	vehicle.lights_on = true
	_mark(place.at, GREEN)
	var radio: Radio = main.radio
	radio.report("job", true)
	radio.say(case.call)
	if radio.book.streets.desk.has(place.street):
		radio.say([radio.book.streets.desk[place.street]])
	radio.report("running")


## The hospital for a patient: the one that can treat them, or else the nearest.
func hospital_for(who: Dictionary, from: Vector2) -> Hospital:
	match who.needs:
		"heart": return hospitals.bri
		"trauma": return hospitals.southmead
	var best: Hospital = hospitals.bri
	for one: Hospital in hospitals.values():
		if one.place.bay.distance_to(from) < best.place.bay.distance_to(from):
			best = one
	return best


## Somewhere for a call, not far away by road: "ill" on a pavement, "hit" or "crash" in the street. Empty if there
## is no such place.
func find_place(scene: String) -> Dictionary:
	var here := vehicle.handling.pos
	var roads: Array = main.street.roads
	var routes: Routes = main.routes()
	var start := routes.near(here, vehicle.handling.y)
	for attempt in 4000:
		var road: Dictionary = roads[chance.randi() % roads.size()]
		if not road.name or road.name in _been or road.cars != "open" or road.class == "service" or road.get("heights") or road.width < 5.4:
			continue
		var i := chance.randi_range(1, road.points.size() - 1)
		var a := Vector2(road.points[i - 1][0], road.points[i - 1][1])
		var b := Vector2(road.points[i][0], road.points[i][1])
		var at := a.lerp(b, chance.randf())
		var off := at.distance_to(here)
		if off < NEAREST or off > FURTHEST or not _inside(at) or a.distance_to(b) < (9.0 if scene != "ill" else 1.0):
			continue
		var found := _lay_out(scene, at, (b - a).normalized(), road.width)
		if found.is_empty():
			continue
		var id := routes.near(at, Terrain.ground(at))
		if routes.place(id).distance_to(at) > 8 or absf(routes.height(id) - Terrain.ground(at)) > 1:
			continue
		var way := routes.between(start, id)
		var far := 0.0
		for n in range(1, way.size()):
			far += way[n].distance_to(way[n - 1])
		if way.size() < 2 or far > off * 2 + 300:
			continue
		found.street = road.name
		found.road = at
		return found
	return {}


## Whether a place is well inside the map, and not in the gorge or another part that cannot be reached.
func _inside(at: Vector2) -> bool:
	for turn in 8:
		var border: Array = main.street.outline
		var line := PackedVector2Array()
		for p: Array in border:
			line.append(Vector2(p[0], p[1]))
		if not Geometry2D.is_point_in_polygon(at + Vector2.from_angle(turn * TAU / 8) * MARGIN, line):
			return false
	return true


func _lay_out(scene: String, at: Vector2, way: Vector2, width: float) -> Dictionary:
	var kerb := Vector2(way.y, -way.x) # the left, where they drive
	if scene == "ill":
		var people: People = main.people
		var best := 11.0
		var found := {}
		for x in [-1, 0, 1]:
			for y in [-1, 0, 1]:
				for id: int in people.cells.get(People._cell(at) + Vector2i(x, y), PackedInt32Array()):
					var spot := people.points[id]
					if spot.distance_to(at) < best and people.room[id] >= 0.7 and not people.heights.has(id) and not _blocked(at, spot):
						best = spot.distance_to(at)
						found = {"at": spot, "lie": way, "cars": []}
		return found
	var nose := at + kerb * width / 4
	var first: Dictionary = Traffic.KINDS[chance.randi() % 2]
	var heading := CarState.heading_to(Vector2.ZERO, way)
	var spots := [[nose, heading + chance.randf_range(-0.12, 0.12), first]]
	var lies: Vector2 = nose + way * (first.half + 2.4) + kerb * 0.3
	var lie := (kerb + way * 0.4).normalized()
	if scene == "crash":
		var second: Dictionary = Traffic.KINDS[chance.randi() % 4]
		spots.append([nose + way * (first.half + second.half - 0.25) - kerb * 1.0, heading + PI + 0.35, second])
		lies = nose - way * 0.4 + kerb * (first.wide + 1.0)
		lie = way
	for spot in spots:
		if _built_on(spot[0], spot[1], spot[2]):
			return {}
	if _blocked(at, lies) or main.traffic.lanes.is_empty():
		return {}
	return {"at": lies, "lie": lie, "cars": spots}


func _blocked(a: Vector2, b: Vector2) -> bool:
	return not get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(
		Vector3(a.x, 1.2, a.y), Vector3(b.x, 1.2, b.y), Rescue.SOLID)).is_empty()


func _built_on(at: Vector2, heading: float, kind: Dictionary) -> bool:
	var shape := BoxShape3D.new()
	shape.size = Vector3(kind.wide * 2 + 0.3, 0.8, kind.half * 2 + 0.3)
	var ask := PhysicsShapeQueryParameters3D.new()
	ask.shape = shape
	ask.transform = Transform3D(Basis(Vector3.UP, heading), Vector3(at.x, 1.3, at.y))
	ask.collision_mask = Rescue.SOLID
	return not get_world_3d().direct_space_state.intersect_shape(ask, 1).is_empty()


## Puts the patient and the crashed cars there. Both forget what is far from the player, so this keeps them there.
func _set_out() -> void:
	var people: People = main.people
	var traffic: Traffic = main.traffic
	if not patient:
		patient = Walker.new()
		patient.who = people.cast.find_custom(func(who: Dictionary) -> bool: return who.name == case.look)
		patient.seed = chance.randi() % 100000
		patient.pos = place.at
		patient.heading = CarState.heading_to(place.lie, Vector2.ZERO) # they lie with their head behind them
		patient.y = Terrain.ground(place.at)
		patient.begin(Walker.Doing.LYING)
		for spot: Array in place.cars:
			wrecks.append(_wreck(spot))
		if wrecks.size() == 2:
			_dent(wrecks[0], wrecks[1], 10)
			_dent(wrecks[1], wrecks[0], 10)
		elif wrecks:
			wrecks[0].struck(wrecks[0].pos + CarState.facing(wrecks[0].heading) * wrecks[0].half, -CarState.facing(wrecks[0].heading), 4.5, 1.4)
		var clear := func(c: TrafficCar) -> bool: return c.pos.distance_to(place.road) > 13
		traffic.cars.assign(traffic.cars.filter(clear))
		people.spectacle = place.at
	if patient not in people.walkers:
		people.walkers.append(patient)
	for car in wrecks:
		if car not in traffic.cars:
			traffic.cars.append(car)


func _wreck(spot: Array) -> TrafficCar:
	var car := TrafficCar.new()
	car.kind = spot[2]
	car.half = car.kind.half
	car.wide = car.kind.wide
	car.mass = car.kind.mass
	car.id = chance.randi() % 1000000
	car.pos = spot[0]
	car.heading = spot[1]
	car.y = Terrain.ground(car.pos)
	car.lane = main.traffic.lanes[0]
	car.loose = -1
	return car


static func _dent(car: TrafficCar, other: TrafficCar, speed: float) -> void:
	var at := (car.pos + CarState.facing(car.heading) * car.half + other.pos + CarState.facing(other.heading) * other.half) / 2
	car.struck(at, (car.pos - other.pos).normalized(), speed, 1.3)


# Playing.

func before_step(dt: float) -> void:
	rescue.update(dt)


func step(dt: float) -> void:
	clock += dt
	since_jolt += dt
	match phase:
		Phase.WAITING:
			if clock > FIRST_CALL:
				call_out()
		Phase.RESPONDING:
			took += dt
			condition -= dt / lasts
			left = guide(place.at, dt)
			var off := vehicle.handling.pos.distance_to(place.at)
			if off < APPEAR:
				_set_out()
				_spare_patient()
			if off < REACH and vehicle.handling.velocity.length() < STOPPED and not _blocked(vehicle.handling.pos, place.at):
				_load()
			elif condition <= 0:
				_lose("too_slow")
		Phase.LOADING, Phase.HANDOVER:
			took += dt
			if patient and patient not in main.people.walkers and phase == Phase.LOADING and rescue.stage < Rescue.Scene.LOAD:
				main.people.walkers.append(patient)
		Phase.RUSHING:
			took += dt
			condition -= dt / lasts
			left = guide(goal.place.bay, dt)
			if condition < LOW and not warned:
				warned = true
				main.radio.report("fading")
			if vehicle.handling.pos.distance_to(goal.place.bay) < BAY and vehicle.handling.velocity.length() < STOPPED:
				_arrive()
			elif condition <= 0:
				_lose("pulled_over")
		Phase.DONE, Phase.LOST:
			if clock > NEXT_CALL and not main.radio.talking():
				_forget()
				call_out()


## The ambulance never runs over the patient: it stops against them.
func _spare_patient() -> void:
	patient.pos = place.at
	patient.velocity = Vector2.ZERO
	var it := vehicle.handling
	var to := it.inside(place.at)
	var long := it.half + 0.9 - absf(to.y)
	var wide := it.wide + 0.7 - absf(to.x)
	if long <= 0 or wide <= 0:
		return
	var ahead := CarState.facing(it.heading)
	var out := -ahead * signf(to.y) * long if long < wide + 1 else -Vector2(-ahead.y, ahead.x) * signf(to.x) * wide
	it.pos += out
	it.velocity = Vector2.ZERO
	it.yaw_rate = 0


func _load() -> void:
	_go(Phase.LOADING)
	marker.hide()
	guide(Vector2.INF, 0)
	goal = hospital_for(case, vehicle.handling.pos)
	main.sounds.set_siren(false)
	main.traffic.closed = place.at
	main.radio.report("on_scene")
	var view: PeopleView = main.people_view
	var colours := {}
	if view.shown.has(patient):
		for part in ["skin", "top", "bottom", "hair", "hat", "shoe", "bag"]:
			colours[part] = view.shown[patient].meshes[0].get_instance_shader_parameter(part)
	rescue.pick_up(place.at, place.lie, main.people.cast[patient.who], colours, _lifted, _set_off)


## They are on the stretcher now.
func _lifted() -> void:
	main.people.walkers.erase(patient)


func _set_off() -> void:
	_lifted()
	main.people.spectacle = Vector2.INF
	patient = null
	_go(Phase.RUSHING)
	left = guide(goal.place.bay, 100)
	lasts = left / PACE_BACK + SPARE
	condition = clampf(condition + 0.5, 0.85, 1.0) # they are in good hands
	warned = false
	since_jolt = 0
	vehicle.lights_on = true
	_mark(goal.place.bay, BLUE)
	var near: bool = case.needs == ""
	var bri := goal == hospitals.bri
	main.radio.report(("to_infirmary" if bri else "to_southmead") if near else "to_heart" if bri else "to_trauma")
	main.radio.say(case.aboard)


func _arrive() -> void:
	_go(Phase.HANDOVER)
	marker.hide()
	guide(Vector2.INF, 0)
	main.sounds.set_siren(false)
	delivered += 1
	rescue.hand_over({"at": goal.place.bay, "heading": goal.place.heading}, goal.entrance(), _finish)


func _finish() -> void:
	_go(Phase.DONE)
	vehicle.lights_on = false
	main.radio.say(case.there, true)


func _lose(event: String) -> void:
	_go(Phase.LOST)
	condition = 0
	marker.hide()
	guide(Vector2.INF, 0)
	main.people.spectacle = Vector2.INF
	vehicle.lights_on = false
	main.sounds.set_siren(false)
	main.radio.report(event, true)


## A crash hurts whoever is in the back.
func _knocked(speed: float, _at: Vector2) -> void:
	if phase != Phase.RUSHING or speed < GENTLE:
		return
	condition -= minf(HARM_MOST, speed * HARM)
	if since_jolt > BETWEEN_JOLTS and not main.radio.talking():
		since_jolt = 0
		main.radio.report("jolt")


func _mark(at: Vector2, colour: Color) -> void:
	marker.position = Terrain.at(at, Terrain.ground(at)) + Vector3.UP * 13
	glow.set_shader_parameter("colour", colour)
	marker.show()


func frame(_dt: float) -> void:
	if marker.visible:
		# It fades close by, so that the patient can be seen.
		var off := vehicle.handling.pos.distance_to(Vector2(marker.position.x, marker.position.z))
		glow.set_shader_parameter("strength", clampf((off - 5) / 25, 0.12, 1))


func film(camera: Camera3D, dt: float, ahead: float) -> bool:
	if not rescue.playing():
		return false
	rescue.film(camera, dt, ahead)
	# The picture is black while the game takes over again.
	return rescue.stage != Rescue.Scene.FADE_IN and not (rescue.stage == Rescue.Scene.LEAVING and rescue.clock >= Rescue.FADE)


func filming() -> bool:
	return rescue.playing()


func take_input(event: InputEvent) -> bool:
	if not rescue.playing():
		return false
	var enter: bool = event is InputEventKey and event.pressed and not event.echo and event.physical_keycode in [KEY_ENTER, KEY_KP_ENTER]
	if enter or (event is InputEventJoypadButton and event.pressed and event.button_index == JOY_BUTTON_A):
		rescue.skip()
		return true
	return false


# Telling the player.

func urgent() -> bool:
	return phase in [Phase.RESPONDING, Phase.LOADING, Phase.RUSHING, Phase.HANDOVER]


func tone() -> Tone:
	return Tone.GOOD if phase == Phase.DONE else Tone.BAD if phase == Phase.LOST else Tone.PLAIN


func bars() -> Array[Array]:
	if phase == Phase.RESPONDING or phase == Phase.RUSHING:
		return [["Patient's condition", clampf(condition, 0, 1)]]
	return []


func marks() -> Array[Array]:
	if phase == Phase.RESPONDING:
		return [[place.at, GREEN]]
	if phase == Phase.RUSHING:
		return [[goal.place.bay, BLUE]]
	return []


func message() -> String:
	var again_key := Pad.name_of("N", "B")
	match phase:
		Phase.RESPONDING:
			if vehicle.handling.pos.distance_to(place.at) < REACH * 2.2:
				return "Stop beside the patient."
			return "%s, on %s. %d m" % [case.short, place.street, roundi(left / 10) * 10]
		Phase.RUSHING:
			if vehicle.handling.pos.distance_to(goal.place.bay) < BAY * 3:
				return "Stop in the blue light, by the doors."
			return "Take them to %s, and mind the bumps. %s" % [goal.place.short, "%d m" % (roundi(left / 10) * 10) if left < 1000 else "%.1f km" % (left / 1000)]
		Phase.DONE:
			return "Patient safely at %s in %d:%02d. Condition %d%%, %s today. %s for the next call." % [goal.place.short, int(took) / 60, int(took) % 60,
				roundi(condition * 100), "1 patient" if delivered == 1 else "%d patients" % delivered, again_key]
		Phase.LOST:
			return "Another crew is looking after them. %s for the next call." % again_key
	return "Waiting for a call..."


func keys(words: String) -> String:
	return words.replace("start a chase", "next call").replace("police radio", "radio").replace("the car mended", "the ambulance mended").replace(": horn", ": bullhorn")
