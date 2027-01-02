class_name Arrest
extends Node3D
## What happens once the suspect is caught. Both cars stop, and then a short film plays: an officer gets out of the
## police car, runs over, breaks the driver's window, opens the door from the inside, drags the driver out and
## handcuffs them. A driver who stopped of their own accord is treated more kindly: the officer walks up and knocks,
## and they get out and are handcuffed standing. Now and then one drives off while the officer walks. Enter skips it. The movements are made by tools/people/arrest.py, in the measure of the car.

## The driver has made off in the middle of the film.
signal fled

enum Stage { IDLE, STOPPING, GETTING_OUT, RUNNING, ARRESTING, FLED, LEAVING, DONE }

const HELD_FOR := 0.35 # seconds that both cars stand still before the film starts
const STOP_WITHIN := 8.0 # seconds, or it starts anyway
const RUN_SPEED := 4.5 # m/s
const WALK_SPEED := 1.55
const LONGEST_WALK := 8.0 # metres, likewise
const LEFT_STANDING := 2.0 # seconds that the film stays with the officer after the driver has made off
const LONGEST_RUN := 13.0 # metres: from further off, the film cuts to the last part
const WIDE_OPEN := 1.05 # radians
const FADE := 0.4 # seconds
const END_BEFORE := 0.6 # seconds before the end of the movements that the picture starts to fade
const SOLID := Walls.HOUSES | Walls.RAILS | Walls.THINGS | Walls.LAMPS
const HALF_POLICE := Vector2(0.98, 2.38)
const HALF_SUSPECT := Vector2(0.92, 2.05)

# Where the film is taken from: seconds, places to try, what to look at, and how wide. Places are metres out on the
# side of the open door, ahead of the car's middle, and up.
const OUT_SHOT := [[Vector3(3.7, -2.7, 1.5), Vector3(4.6, -1.0, 1.5), Vector3(2.4, -4.2, 1.6), Vector3(3.7, 2.9, 1.45), Vector3(-2.2, 3.4, 2.0)], Vector3(1.05, 0.15, 1.05), 42.0]
const RUN_SHOTS := [Vector3(2.7, 3.6, 1.35), Vector3(3.6, 1.6, 1.4), Vector3(-2.4, 3.4, 1.7), Vector3(3.4, -4.2, 1.5), Vector3(-2.6, -3.6, 1.8), Vector3(0.0, 4.6, 2.2)]
const SHOTS := [
	[0.0, [Vector3(3.5, 2.7, 1.65), Vector3(2.6, 3.2, 1.6), Vector3(3.6, -2.0, 1.7), Vector3(-1.8, 2.9, 2.1)], Vector3(0.85, 0.05, 1.1), 38.0],
	[3.35, [Vector3(0.85, -4.5, 1.5), Vector3(1.2, -4.0, 1.7), Vector3(4.6, -1.9, 1.45), Vector3(0.6, -2.9, 2.6)], Vector3(1.3, -0.5, 0.62), 40.0],
	[6.6, [Vector3(2.1, -3.7, 0.55), Vector3(3.6, -1.9, 0.6), Vector3(1.0, -3.4, 0.9), Vector3(0.4, -2.6, 2.5)], Vector3(1.15, -0.75, 0.45), 38.0],
	[10.0, [Vector3(4.1, -3.5, 1.5), Vector3(2.2, -4.4, 1.5), Vector3(4.4, -1.0, 1.6), Vector3(0.6, -3.6, 2.4)], Vector3(1.3, -0.85, 1.1), 38.0],
]
const CALM_SHOTS := [
	[0.0, [Vector3(3.4, 2.5, 1.6), Vector3(2.6, 3.0, 1.6), Vector3(3.6, -2.0, 1.7), Vector3(-1.8, 2.9, 2.1)], Vector3(0.95, 0.15, 1.15), 36.0],
	[2.6, [Vector3(3.9, 1.5, 1.5), Vector3(1.2, -4.0, 1.7), Vector3(4.4, -2.6, 1.5), Vector3(0.6, -3.4, 2.6)], Vector3(1.3, -0.3, 0.95), 42.0],
	[7.0, [Vector3(3.5, -3.2, 1.5), Vector3(1.5, -4.2, 1.5), Vector3(4.2, -0.6, 1.6), Vector3(0.6, -3.8, 2.4)], Vector3(1.5, -1.0, 1.1), 34.0],
]


## Somebody in the film.
class Actor:
	var node: Node3D
	var player: AnimationPlayer
	var mesh: MeshInstance3D
	var clip := ""

	func _init(who: Dictionary, look: ShaderMaterial, kit: int, colours: Dictionary) -> void:
		node = (load("res://people/%s.glb" % who.name) as PackedScene).instantiate()
		player = node.find_children("*", "AnimationPlayer", true, false)[0]
		player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
		for name in ["walk", "run", "idle", "sit"]:
			if player.has_animation(name):
				player.get_animation(name).loop_mode = Animation.LOOP_LINEAR
		for level: MeshInstance3D in node.find_children("Level*", "MeshInstance3D", true, false):
			if level.name.ends_with("0"):
				mesh = level
			else:
				level.hide()
		mesh.material_override = look
		mesh.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		for part: String in colours:
			mesh.set_instance_shader_parameter(part, colours[part])
		mesh.set_instance_shader_parameter("cloth", int(who.cloth))
		mesh.set_instance_shader_parameter("zip", 1.0 if who.zip else 0.0)
		mesh.set_instance_shader_parameter("kit", kit)
		hold(false)

	## The baton, or for the suspect the handcuffs.
	func hold(it: bool) -> void:
		mesh.set_instance_shader_parameter("phone", 1.0 if it else 0.0)

	func act(what: String, blend := 0.0) -> void:
		if what != clip:
			clip = what
			player.play(what, blend)


var stage := Stage.IDLE
var clock := 0.0 # seconds since this stage began
var chase: Chase
var car: PoliceCar
var suspect_car: SuspectCar
var traffic: Traffic
var people: People
var colleagues: Array[PoliceCar] = [] # other police cars that are there
var book: Dictionary
var officer: Actor
var suspect: Actor
var look := ShaderMaterial.new()
var cover := CanvasLayer.new() # the black bars, and the black between scenes
var bars: Array[ColorRect] = []
var black := ColorRect.new()
var hint := Label.new()
var voices: Array[AudioStreamPlayer3D] = []
var next_voice := 0

# How this arrest is laid out.
var side := 1.0 # 1 for the driver's door, or -1 for the other one, where there is no room
var flees_at := INF # how far along the officer's way the driver makes off, as a share; above 1, after the knock
var calm := false # whether the driver stopped of their own accord
var steps_out := true # whether there is room to get out of the police car
var set_place := Transform3D() # of the suspect's car
var police_place := Transform3D()
var way := PackedVector2Array() # that the officer runs
var long := 0.0
var run := 0.0 # metres along it
var pace := 0.0
var stride := 1.0 # metres
var facing := 0.0
var still := 0.0
var parked := Vector2.ZERO
var shown_to := 0.0 # how much of this stage has been put on the screen
var shot := -1
var from := Vector3.ZERO
var drift := 0.0


func _init(of: Chase, police: PoliceCar, theirs: SuspectCar, cars: Traffic, walkers: People, the_book: Dictionary) -> void:
	name = "Arrest"
	chase = of
	car = police
	suspect_car = theirs
	traffic = cars
	people = walkers
	book = the_book
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF


func _ready() -> void:
	look.shader = load("res://shaders/person.gdshader")
	look.set_shader_parameter("badge", load("res://people/police.png"))
	var colour := func(list: Array) -> Vector3: return Vector3(list[0][0], list[0][1], list[0][2])
	for who: Dictionary in book.scene:
		if who.name not in ["officer", "suspect"]:
			continue # from another game
		var police: bool = who.name == "officer"
		var actor := Actor.new(who, look, 1 if police else 2, {
			"skin": colour.call(who.skin), "top": colour.call(who.tops), "bottom": colour.call(who.bottoms), "hair": colour.call(who.hairs),
			"shoe": Vector3(0.012, 0.012, 0.013) if police else Vector3(0.4, 0.4, 0.4), "bag": Vector3(0.012, 0.012, 0.014), "hat": Vector3(0.010, 0.011, 0.015),
		})
		add_child(actor.node)
		actor.node.hide()
		if police:
			officer = actor
			stride = who.speeds.run * actor.player.get_animation("run").length / 2
		else:
			suspect = actor
	for i in 5:
		var voice := AudioStreamPlayer3D.new()
		voice.unit_size = 7
		voice.max_distance = 60
		add_child(voice)
		voices.append(voice)
	_make_cover()


func _make_cover() -> void:
	cover.layer = 0 # under the words
	add_child(cover)
	for top in [true, false]:
		var bar := ColorRect.new()
		bar.color = Color.BLACK
		bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bar.anchor_right = 1
		bar.anchor_top = 0.0 if top else 0.9
		bar.anchor_bottom = 0.1 if top else 1.0
		cover.add_child(bar)
		bars.append(bar)
	black.color = Color.BLACK
	black.mouse_filter = Control.MOUSE_FILTER_IGNORE
	black.set_anchors_preset(Control.PRESET_FULL_RECT)
	cover.add_child(black)
	hint.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	hint.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	hint.grow_vertical = Control.GROW_DIRECTION_BEGIN
	hint.offset_right = -24
	hint.offset_bottom = -20
	hint.modulate.a = 0.7
	cover.add_child(hint)
	cover.hide()


## Whether the film has the camera.
func filming() -> bool:
	return stage >= Stage.GETTING_OUT and stage < Stage.DONE


func skip() -> void:
	if filming() and stage < Stage.FLED:
		_go(Stage.LEAVING)


func _unhandled_input(event: InputEvent) -> void:
	var enter: bool = event is InputEventKey and event.pressed and not event.echo and event.physical_keycode in [KEY_ENTER, KEY_KP_ENTER]
	if enter or (event is InputEventJoypadButton and event.pressed and event.button_index == JOY_BUTTON_A):
		skip()


## Call before the cars move.
func update(dt: float) -> void:
	if stage == Stage.FLED and chase.phase == Chase.Phase.CHASING:
		_watch_it_go(dt)
		return
	if chase.phase != Chase.Phase.CAUGHT:
		if stage != Stage.IDLE:
			_clear()
		return
	if stage == Stage.IDLE:
		still = 0
		calm = chase.calm
		chase.arresting = true
		car.held = true
		_go(Stage.STOPPING)
	if stage == Stage.DONE:
		return
	var before := clock
	clock += dt
	if filming(): # nothing may creep down a hill
		car.handling.pos = parked
		car.handling.velocity = Vector2.ZERO
		car.handling.yaw_rate = 0
	match stage:
		Stage.STOPPING:
			var stopped := car.handling.velocity.length() < 0.25 and chase.suspect.velocity.length() < 0.1
			still = still + dt if stopped else 0.0
			if still > HELD_FOR or clock > STOP_WITHIN:
				_set_the_scene()
		Stage.GETTING_OUT:
			var out: Dictionary = book.arrest.out
			if before < out.door and clock >= out.door:
				_sound("car_door", police_place * Vector3(1, 0.9, 0), 0.8)
			car.door.swing(WIDE_OPEN * smoothstep(0.05, 0.75, clock))
			if clock >= book.arrest.out_length:
				_go(Stage.RUNNING)
		Stage.RUNNING:
			_run(dt)
		Stage.ARRESTING:
			if calm:
				_detain(before)
			else:
				_arrest(before)
			if stage == Stage.ARRESTING and clock >= _plan().length - END_BEFORE:
				_go(Stage.LEAVING)
		Stage.LEAVING:
			if before < FADE and clock >= FADE:
				_put_away()
			if clock >= FADE * 2:
				_go(Stage.DONE)


func _go(to: Stage) -> void:
	stage = to
	clock = 0
	shown_to = 0
	shot = -1
	match to:
		Stage.GETTING_OUT:
			car.seat_officer(false)
			officer.node.show()
			officer.hold(false)
			look.set_shader_parameter("mirrored", false)
			officer.clip = ""
			officer.act("get_out")
			officer.player.seek(0, true)
		Stage.RUNNING:
			officer.node.show()
			officer.hold(not calm)
			look.set_shader_parameter("mirrored", side < 0)
			pace = 1.0 if steps_out and run == 0 else WALK_SPEED if calm else RUN_SPEED
			facing = _heading_at(run)
			car.seat_officer(false)
			car.door.swing(WIDE_OPEN)
		Stage.ARRESTING:
			officer.node.show()
			officer.hold(not calm)
			look.set_shader_parameter("mirrored", side < 0)
			officer.act("detain" if calm else "arrest", 0.22)
			suspect.act("detain" if calm else "arrest")
			suspect.player.seek(0, true)
			car.seat_officer(false)
			car.door.swing(WIDE_OPEN if steps_out else 0.0)
		Stage.DONE:
			cover.hide()


## The measurements of the film that is playing.
func _plan() -> Dictionary:
	return book.arrest.calm if calm else book.arrest


## The driver was only waiting for the officer to get out.
func _flee() -> void:
	flees_at = INF
	chase.arresting = false
	traffic.closed = Vector2.INF
	people.spectacle = Vector2.INF
	suspect.node.hide()
	suspect_car.doors[0].swing(0)
	suspect_car.doors[1].swing(0)
	_go(Stage.FLED)
	officer.act("idle", 0.3)
	fled.emit()


## The officer looks after the car for a moment, and is then back at the wheel.
func _watch_it_go(dt: float) -> void:
	clock += dt
	car.handling.pos = parked
	car.handling.velocity = Vector2.ZERO
	car.handling.yaw_rate = 0
	if clock >= LEFT_STANDING and officer.node.visible:
		officer.node.hide()
		car.seat_officer(true)
		car.door.swing(0)
		car.held = false
	if clock >= LEFT_STANDING + FADE:
		cover.hide()
		stage = Stage.IDLE


## Everything as it was before the arrest.
func _clear() -> void:
	_put_away()
	suspect_car.mend()
	cover.hide()
	stage = Stage.IDLE


## Back to the game: the officer is at the wheel again, and the suspect is in custody.
func _put_away() -> void:
	officer.node.hide()
	suspect.node.hide()
	car.seat_officer(true)
	car.door.swing(0)
	car.held = false
	chase.arresting = false
	traffic.closed = Vector2.INF
	people.spectacle = Vector2.INF
	if filming():
		# However much of the film was seen, this is how it ended.
		var door := _door()
		if not calm:
			door.smash()
		door.swing(WIDE_OPEN)
		suspect_car.lamp.light_energy = 0.6


## The cars that have no part in it.
func _bystanders() -> Array[CarState]:
	var out: Array[CarState] = []
	out.assign(traffic.cars)
	for c in colleagues:
		out.append(c.handling)
	return out


func _door() -> CarDoor:
	return suspect_car.doors[0 if side > 0 else 1]


# Laying it out.

## A place in the measure of a car: metres to its right, and ahead.
static func _spot(of: CarState, right: float, ahead: float) -> Vector2:
	return of.pos + Vector2(cos(of.heading), -sin(of.heading)) * right + CarState.facing(of.heading) * ahead


static func _box(of: CarState, low: Vector2, high: Vector2) -> PackedVector2Array:
	return PackedVector2Array([_spot(of, low.x, low.y), _spot(of, high.x, low.y), _spot(of, high.x, high.y), _spot(of, low.x, high.y)])


static func _meet(a: PackedVector2Array, b: PackedVector2Array) -> bool:
	return not Geometry2D.intersect_polygons(a, b).is_empty()


func _walled(of: CarState, low: Vector2, high: Vector2) -> bool:
	var shape := BoxShape3D.new()
	shape.size = Vector3(high.x - low.x, 0.8, high.y - low.y)
	var ask := PhysicsShapeQueryParameters3D.new()
	ask.shape = shape
	var middle := _spot(of, (low.x + high.x) / 2, (low.y + high.y) / 2)
	ask.transform = Transform3D(Basis(Vector3.UP, of.heading), Vector3(middle.x, 1.3, middle.y))
	ask.collision_mask = Walls.facing(of, SOLID)
	return not get_world_3d().direct_space_state.intersect_shape(ask, 1).is_empty()


## The ground that the arrest needs beside the suspect's car, and that the officer needs to get out.
static func _room(on: float) -> Array[Vector2]:
	return [Vector2(minf(0.95 * on, 2.35 * on), -2.2), Vector2(maxf(0.95 * on, 2.35 * on), 1.0)]


const OUT_ROOM: Array[Vector2] = [Vector2(1.0, -1.1), Vector2(2.1, 0.7)]


## Finds room for the film. Where there is none, the cars are moved a little, which the first cut hides.
func _set_the_scene() -> void:
	var police: CarState = car.handling
	var theirs := chase.suspect
	var tries: Array[Array] = [] # cost, the suspect's car to its right and ahead, the police car ahead, side, whether to get out
	for across: float in [0.0, 0.5, -0.5, 1.0, -1.0, 1.6, -1.6]:
		for along: float in [0.0, 2.0, -2.0, 4.0]:
			for back: float in [0.0, -1.5, -3.0, -5.0, 2.0]:
				for on: float in [1.0, -1.0]:
					for out: bool in [true, false]:
						tries.append([absf(across) + absf(along) * 0.6 + absf(back) * 0.4 + (0.3 if on < 0 else 0.0) + (0.0 if out else 1.4), across, along, back, on, out])
	tries.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	var p := police.pos
	var s := theirs.pos
	for t in tries:
		police.pos = p + CarState.facing(police.heading) * t[3]
		theirs.pos = s
		theirs.pos = _spot(theirs, t[1], t[2])
		if _fits(police, theirs, t[4], t[5], t[3] != 0, t[1] != 0 or t[2] != 0):
			side = t[4]
			steps_out = t[5]
			_begin()
			return
	# Nowhere at all, so it is only reported.
	police.pos = p
	theirs.pos = s
	_go(Stage.DONE)
	_put_away()


func _fits(police: CarState, theirs: CarState, on: float, out: bool, police_moved: bool, theirs_moved: bool) -> bool:
	var room := _room(on)
	var one := _box(police, -HALF_POLICE, HALF_POLICE)
	var other := _box(theirs, -HALF_SUSPECT, HALF_SUSPECT)
	if _meet(one, _box(theirs, room[0], room[1])) or ((police_moved or theirs_moved) and _meet(one, other)):
		return false
	if out and (_meet(other, _box(police, OUT_ROOM[0], OUT_ROOM[1])) or _walled(police, OUT_ROOM[0], OUT_ROOM[1])):
		return false
	if _walled(theirs, room[0], room[1]):
		return false
	return not (police_moved and _walled(police, -HALF_POLICE, HALF_POLICE)) and not (theirs_moved and _walled(theirs, -HALF_SUSPECT, HALF_SUSPECT))


func _begin() -> void:
	var police: CarState = car.handling
	var theirs := chase.suspect
	Terrain.settle(police)
	Terrain.settle(theirs)
	parked = police.pos
	police_place = Terrain.stance(police.pos, police.heading, police.y, PoliceCar.AXLE, PoliceCar.TRACK)
	set_place = Terrain.stance(theirs.pos, theirs.heading, theirs.y, 1.27, 0.74)
	traffic.closed = theirs.pos
	people.spectacle = theirs.pos
	# Nobody else may be where it happens.
	var ground := _box(theirs, Vector2(minf(-1.0, side * 4), -4), Vector2(maxf(1.0, side * 4), 3.2))
	var beside := _box(police, Vector2(-1, -2.5), Vector2(3, 3))
	traffic.cars.assign(traffic.cars.filter(func(c: TrafficCar) -> bool:
		var box := _box(c, Vector2(-1, -c.half), Vector2(1, c.half))
		return not _meet(box, ground) and not (steps_out and _meet(box, beside))))
	people.walkers.assign(people.walkers.filter(func(w: Walker) -> bool:
		return not Geometry2D.is_point_in_polygon(w.pos, ground) and not Geometry2D.is_point_in_polygon(w.pos, beside)))
	colleagues = colleagues.filter(func(c: PoliceCar) -> bool:
		var box := _box(c.handling, -HALF_POLICE, HALF_POLICE)
		c.visible = not _meet(box, ground) and not (steps_out and _meet(box, beside)) and not _meet(box, _box(theirs, -HALF_SUSPECT, HALF_SUSPECT)) and not _meet(box, _box(police, -HALF_POLICE, HALF_POLICE))
		return c.visible)
	_plan_run()
	suspect.node.transform = set_place * Transform3D(Basis.from_scale(Vector3(side, 1, 1)), Vector3.ZERO)
	suspect.clip = ""
	suspect.act("sit")
	suspect.player.seek(0, true)
	suspect.hold(false)
	suspect.node.show()
	cover.show()
	_go(Stage.GETTING_OUT if steps_out else Stage.RUNNING if long > 1 else Stage.ARRESTING)


## The shortest way round the cars to the suspect's door, squeezing past them only if there is no other.
func _plan_run() -> void:
	for margin: float in [0.4, 0.25, 0.1]:
		_find_way(margin)
		if long > 0:
			break
	run = maxf(0, long - (LONGEST_WALK if calm else LONGEST_RUN))


func _find_way(room: float) -> void:
	var police: CarState = car.handling
	var theirs := chase.suspect
	var stance: Array = _plan().stance
	var goal := _spot(theirs, stance[0][0] * side, stance[0][1])
	var margin := Vector2.ONE * room
	var solid: Array[PackedVector2Array] = [_box(police, -HALF_POLICE - margin, HALF_POLICE + margin), _box(theirs, -HALF_SUSPECT - margin, HALF_SUSPECT + margin)]
	if steps_out:
		solid.append(_box(police, Vector2(0.9, 0.45 - room), Vector2(1.85 + room, 1.1))) # the open door
	for other in _bystanders():
		if other.pos.distance_squared_to(goal) < 900:
			solid.append(_box(other, Vector2(-1.0 - room, -other.half - room), Vector2(1.0 + room, other.half + room)))
	var by_car: Array = book.arrest.by_car
	var places := PackedVector2Array([goal])
	if steps_out:
		places.append(_spot(police, by_car[0][0], by_car[0][1]))
	else: # from behind the police car, or in front of it
		for y in [-HALF_POLICE.y - 0.6, HALF_POLICE.y + 0.6]:
			places.append(_spot(police, 0, y))
	var starts := places.size() - 1
	for box in solid:
		var middle := (box[0] + box[2]) / 2
		for corner in box:
			places.append(corner + (corner - middle).normalized() * 0.08)
	# Outwards from the goal.
	var far := PackedFloat32Array()
	far.resize(places.size())
	far.fill(INF)
	far[0] = 0
	var after := PackedInt32Array()
	after.resize(places.size())
	var left := range(places.size())
	while left:
		var at: int = left[0]
		for i: int in left:
			if far[i] < far[at]:
				at = i
		left.erase(at)
		if far[at] == INF:
			break
		for i: int in left:
			var d := far[at] + places[at].distance_to(places[i])
			if d < far[i] and _open(places[at], places[i], solid):
				far[i] = d
				after[i] = at
	var start := 1
	if starts > 1 and far[2] < far[1]:
		start = 2
	way = PackedVector2Array([goal])
	long = 0
	if far[start] < INF:
		way.clear()
		var at := start
		while at:
			way.append(places[at])
			at = after[at]
		way.append(goal)
		long = far[start]


## Whether somebody can go straight from one place to the other. Either may stand against a car.
func _open(a: Vector2, b: Vector2, solid: Array[PackedVector2Array]) -> bool:
	for box in solid:
		for piece in Geometry2D.intersect_polyline_with_polygon(PackedVector2Array([a, b]), box):
			if piece[0].distance_to(piece[-1]) > 0.02:
				return false
	return not _hits(a, b, Walls.facing(chase.suspect, SOLID))


func _hits(a: Vector2, b: Vector2, layers: int) -> bool:
	if a.is_equal_approx(b):
		return false
	return not get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(a.x, 1.2, a.y), Vector3(b.x, 1.2, b.y), layers)).is_empty()


# Playing it.

func _place_at(along: float) -> Vector2:
	for i in range(1, way.size()):
		var piece := way[i].distance_to(way[i - 1])
		if along <= piece:
			return way[i - 1].move_toward(way[i], along)
		along -= piece
	return way[-1]


func _heading_at(along: float) -> float:
	for i in range(1, way.size()):
		var piece := way[i].distance_to(way[i - 1])
		if along <= piece:
			return CarState.heading_to(way[i - 1], way[i])
		along -= piece
	return _end_heading()


## Which way the officer faces to break the window.
func _end_heading() -> float:
	return chase.suspect.heading + deg_to_rad(_plan().stance[1]) * side


func _run(dt: float) -> void:
	var left := long - run
	pace = move_toward(pace, minf(WALK_SPEED if calm else RUN_SPEED, sqrt(2 * 5.0 * maxf(0, left)) + 0.6), 11 * dt)
	var step := stride * (0.45 if calm else 1.0)
	var foot := floori(run / step)
	run += pace * dt
	if run > long * flees_at:
		_flee()
		return
	if floori(run / step) != foot:
		var at := _place_at(run)
		_sound("step_%d" % (foot % 3), Terrain.at(at, set_place.origin.y), 0.5)
	# Around the corners, and at the end towards the car.
	var wanted := _end_heading() if left < 0.8 else _heading_at(run + 0.5)
	facing += clampf(angle_difference(facing, wanted), -9 * dt, 9 * dt)
	if run >= long:
		_go(Stage.ARRESTING)


## The same for a driver who has given up.
func _detain(before: float) -> void:
	var events: Dictionary = book.arrest.calm.events
	var now := func(event: String) -> bool: return before < events[event] and clock >= events[event]
	var out := Vector3(0.95 * side, 0, 0)
	for knock in ["knock_1", "knock_2", "knock_3"]:
		if now.call(knock):
			_sound("baton", set_place * (out + Vector3.UP * 1.2), 0.3)
	if flees_at < INF and clock > events.knock_3 + 0.25:
		_flee()
		return
	if now.call("unlock"):
		_sound("car_door", set_place * (out + Vector3.UP * 0.8), 0.7)
	if now.call("cuff_1"):
		_sound("cuffs", set_place * Vector3(1.5 * side, 1.0, 1.0), 0.7)
	if now.call("cuff_2"):
		_sound("cuffs", set_place * Vector3(1.5 * side, 1.0, 1.0), 0.7)
		suspect.hold(true)
		chase.arresting = false
	var open := smoothstep(events.unlock, events.door_open, clock)
	_door().swing(WIDE_OPEN * open)
	suspect_car.lamp.light_energy = open


func _arrest(before: float) -> void:
	var events: Dictionary = book.arrest.events
	var now := func(event: String) -> bool: return before < events[event] and clock >= events[event]
	var out := Vector3(0.95 * side, 0, 0)
	if now.call("hit"):
		_sound("baton", set_place * (out + Vector3.UP * 1.2), 0.8)
	if now.call("smash"):
		_door().smash()
		_sound("glass", set_place * (out + Vector3.UP * 1.2), 1.0)
	if now.call("baton_away"):
		officer.hold(false)
	if now.call("unlock"):
		_sound("car_door", set_place * (out + Vector3.UP * 0.8), 0.8)
	if now.call("land"):
		_sound("thud", set_place * Vector3(1.4 * side, 0.2, 0.9), 0.9)
	if now.call("cuff_1"):
		_sound("cuffs", set_place * Vector3(1.4 * side, 0.4, 0.6), 0.7)
	if now.call("cuff_2"):
		_sound("cuffs", set_place * Vector3(1.4 * side, 0.4, 0.6), 0.7)
		suspect.hold(true)
		chase.arresting = false # time for the radio and the music to say so
	var open := smoothstep(events.unlock, events.door_open, clock)
	_door().swing(WIDE_OPEN * open)
	suspect_car.lamp.light_energy = open


func _sound(sound: String, at: Vector3, loud: float) -> void:
	var voice := voices[next_voice]
	next_voice = (next_voice + 1) % voices.size()
	voice.stream = load(Sounds.FOLDER + sound + ".res")
	voice.position = at
	voice.volume_linear = loud
	voice.pitch_scale = randf_range(0.95, 1.05)
	voice.play()


## Shows the people, and points the camera. `ahead` is the time in seconds since the last physics step.
func film(camera: Camera3D, dt: float, ahead: float) -> void:
	var now := maxf(0, clock + ahead)
	var passed := maxf(0, now - shown_to)
	shown_to = maxf(shown_to, now)
	drift += dt
	match stage:
		Stage.GETTING_OUT:
			var by_car: Array = book.arrest.by_car
			officer.node.transform = police_place * Transform3D(Basis(Vector3.UP, deg_to_rad(by_car[1])), Vector3(by_car[0][0], 0, -by_car[0][1]))
			officer.player.advance(passed)
			suspect.player.advance(passed)
			_shoot(camera, 0, OUT_SHOT[0], OUT_SHOT[1], OUT_SHOT[2], police_place, 1, now)
		Stage.RUNNING:
			var at := _place_at(run + pace * ahead)
			var stood := Transform3D(Basis(Vector3.UP, facing), Terrain.at(at, set_place.origin.y))
			# The street may slope, and the arrest goes by the car.
			var near := smoothstep(1.2, 0.0, long - run)
			officer.node.transform = _mirror(stood.interpolate_with(_stand(), near) if near > 0 else stood)
			officer.act("run" if pace > 1.6 and not calm else "walk", 0.15)
			var speeds: Dictionary = book.scene[0].speeds
			officer.player.advance(passed * clampf(pace / speeds[officer.clip], 0.6, 1.3))
			suspect.player.advance(passed)
			_shoot_run(camera, officer.node.position)
		Stage.FLED:
			officer.player.advance(passed)
			_watch(camera, dt)
		Stage.ARRESTING, Stage.LEAVING:
			if officer.node.visible and officer.clip in ["arrest", "detain"]:
				officer.node.transform = _mirror(_stand())
				officer.player.advance(passed)
				suspect.player.advance(passed)
				if stage == Stage.ARRESTING:
					var shots := CALM_SHOTS if calm else SHOTS
					var which := 0
					for i in shots.size():
						if now >= shots[i][0]:
							which = i
					_shoot(camera, which, shots[which][1], shots[which][2], shots[which][3], set_place, side, now - shots[which][0])
	black.color.a = 0.0
	if stage == Stage.LEAVING:
		black.color.a = 1 - absf(clampf(now / FADE, 0, 2) - 1)
	elif stage == Stage.FLED:
		black.color.a = 1 - minf(1, absf(now - LEFT_STANDING) / FADE)
	hint.text = Pad.name_of("Enter", "A") + ": skip"
	hint.visible = stage < Stage.FLED


func _mirror(place: Transform3D) -> Transform3D:
	return place * Transform3D(Basis.from_scale(Vector3(side, 1, 1)), Vector3.ZERO)


## Where the officer stands for the arrest.
func _stand() -> Transform3D:
	var stance: Array = _plan().stance
	return set_place * Transform3D(Basis(Vector3.UP, deg_to_rad(stance[1]) * side), Vector3(stance[0][0] * side, 0, -stance[0][1]))


# The camera.

## The point in the street for a place given as metres out, ahead and up.
static func _in_street(place: Transform3D, on: float, p: Vector3) -> Vector3:
	var at := place * Vector3(p.x * on, 0, -p.y)
	at.y = maxf(at.y + p.z, Terrain.surface(Vector2(at.x, at.z), place.origin.y) + 0.35)
	return at


## Whether nothing stands between the camera and what it looks at.
func _sees(eye: Vector3, what: Vector3) -> bool:
	var a := Vector2(what.x, what.z)
	var b := Vector2(eye.x, eye.z)
	if _hits(a, b + (b - a).normalized() * 0.4, Walls.facing(chase.suspect, Walls.HOUSES | Walls.THINGS)):
		return false
	# Not right up against a corner either, which would fill the picture.
	var ball := SphereShape3D.new()
	ball.radius = 0.45
	var ask := PhysicsShapeQueryParameters3D.new()
	ask.shape = ball
	ask.transform.origin = Vector3(b.x, 1.2, b.y)
	ask.collision_mask = Walls.facing(chase.suspect, SOLID)
	if get_world_3d().direct_space_state.intersect_shape(ask, 1):
		return false
	var others: Array[CarState] = [car.handling, chase.suspect]
	others.append_array(_bystanders())
	for other in others:
		if other.pos.distance_squared_to(b) > 200:
			continue
		var box := _box(other, Vector2(-1.1, -other.half - 0.15), Vector2(1.1, other.half + 0.15))
		if Geometry2D.is_point_in_polygon(b, box):
			return false
		# The end of the line may lie in a car, because that is where things happen.
		if other == chase.suspect or other == car.handling and stage == Stage.GETTING_OUT:
			continue
		if not Geometry2D.intersect_polyline_with_polygon(PackedVector2Array([a, b]), box).is_empty():
			return false
	return true


func _choose(places: Array, targets: Array[Vector3], place: Transform3D, on: float) -> Vector3:
	for p: Vector3 in places:
		var eye := _in_street(place, on, p)
		if targets.all(func(t: Vector3) -> bool: return _sees(eye, t)):
			return eye
	return _in_street(place, on, Vector3(1.6, -1.8, 3.4)) # from above, over whatever is in the way


## Holds one shot, creeping closer, with the slight unsteadiness of a camera on somebody's shoulder.
func _shoot(camera: Camera3D, which: int, places: Array, at: Vector3, wide: float, place: Transform3D, on: float, since: float) -> void:
	var what := place * Vector3(at.x * on, at.z, -at.y)
	if shot != which:
		shot = which
		from = _choose(places, [what], place, on)
	_point(camera, from.lerp(what, 0.012 * since), what, wide)


## Watches the officer run up.
func _shoot_run(camera: Camera3D, at: Vector3) -> void:
	if shot != 0:
		shot = 0
		var targets: Array[Vector3] = []
		for share: float in [0.0, 0.5, 1.0]:
			targets.append(Terrain.at(_place_at(lerpf(run, long, share)), set_place.origin.y))
		from = _choose(RUN_SHOTS, targets, set_place, side)
	var what := at + Vector3.UP * 1.0
	_point(camera, from, what, clampf(rad_to_deg(2 * atan(1.7 / from.distance_to(what))), 24, 50))


## From where the camera is, after the car that is getting away, with the officer at the edge of the picture if they
## are near it. The camera may be between the two, so it turns by angles and not to a point between them.
func _watch(camera: Camera3D, dt: float) -> void:
	var to_car := (suspect_car.get_global_transform_interpolated().origin + Vector3.UP * 0.9 - camera.position).normalized()
	var to_officer := (officer.node.position + Vector3.UP * 1.1 - camera.position).normalized()
	var apart := to_car.angle_to(to_officer)
	var way := to_car.slerp(to_officer, minf(0.3, 0.2 / maxf(apart, 0.01))) if apart < 2.5 else to_car
	var looking := -camera.basis.z
	way = looking.slerp(way, 1 - exp(-14 * dt)) if looking.angle_to(way) < 2.5 else way
	_point(camera, camera.position, camera.position + way * 6, lerpf(camera.fov, 52, 1 - exp(-6 * dt)))


func _point(camera: Camera3D, eye: Vector3, what: Vector3, wide: float) -> void:
	var shake := Vector3(sin(drift * 1.3) + 0.5 * sin(drift * 2.9), sin(drift * 1.7 + 1) + 0.4 * sin(drift * 3.7), sin(drift * 1.1 + 2))
	camera.position = eye + shake * 0.008
	camera.look_at(what + Vector3(shake.y, shake.x, -shake.y) * 0.012)
	camera.fov = wide
