class_name Rescue
extends Node3D
## The short films of the ambulance game. At the scene, the crew of two run to the patient, kneel beside them, and
## take the stretcher aboard on the lift. At the hospital, they roll it out and in through the doors. Enter skips a film.
## The people move by the clips made for the walkers and for the arrest; only the hands on the stretcher are posed here.

enum Scene { NONE, FADE_IN, RUN, CARE, LOAD, UNLOAD, INSIDE, LEAVING }

const FADE := 0.4 # seconds
const RUN_SPEED := 4.0 # m/s
const LONGEST_RUN := 9.0 # metres; the film begins this close to the patient
const CARE_FOR := 3.6 # seconds
const LOAD_FOR := 7.0
const PUSH_SPEED := 1.5 # m/s
const SOLID := Walls.HOUSES | Walls.RAILS | Walls.THINGS | Walls.LAMPS

# The van, in metres from its middle. Minus is behind it.
const HALF_VAN := Vector2(1.18, 3.25)
const FLOOR := 0.78 # as in tools/ambulance/van.py
const LIFT_TOP := 0.06 # the lift when it is down, as in tools/ambulance/build.py
const LIFT_EDGE := -4.88
const FLAP_FOOT := -5.12
const LOADED := -1.15 # the middle of the stretcher when it is inside
const LIFTED := Vector2(0.20, -4.0) # when it is on the lift, and how far that is to the right
const OUTSIDE := -7.2 # and when it is behind the van
const BEHIND := 9.4 # metres that the stretcher and those who push it need
# The stretcher is rolled on to the lift, raised, and pulled inside, from and to these times in seconds. When it comes
# out, the same is played backwards.
const ROLLS := Vector2(0.2, 2.4)
const RISES := Vector2(2.6, 4.5)
const SLIDES := Vector2(4.7, 6.8)

const WHEELS := 0.70 # from the middle of the stretcher to its wheels
const MATTRESS := 0.845
const ARMS := 1.42 # from the middle of the stretcher to whoever pushes it
const HANDLE := Vector3(0.2, 0.87, 1.04)

# Kneeling comes from the officer's part in the arrest, while the handcuffs go on.
const KNEEL_FROM := 7.2 # seconds
const KNEEL_TO := 9.8
const KNEEL_HANDS := Vector2(-1.2, 0.17) # where the hands are then, x and z
const KNEEL_TURN := 0.6435 # and which way they reach, as a heading

const COATS := [Color(0.012, 0.042, 0.022), Color(0.012, 0.042, 0.022)]
const LOOKS := [
	{"skin": Vector3(0.37, 0.225, 0.165), "hair": Vector3(0.05, 0.028, 0.016), "tall": 1.0},
	{"skin": Vector3(0.16, 0.085, 0.055), "hair": Vector3(0.012, 0.009, 0.008), "tall": 0.95},
]

# Where to film from: metres to the right, up and behind the middle of what is filmed.
const RUN_FROM := [Vector3(3.2, 1.3, -2.6), Vector3(-3.2, 1.3, -2.6), Vector3(4.2, 1.5, 1.2), Vector3(-4.2, 1.5, 1.2), Vector3(0.4, 2.4, -4.4)]
const CARE_FROM := [Vector3(2.4, 1.15, -2.5), Vector3(-2.4, 1.15, -2.5), Vector3(2.6, 1.3, 2.4), Vector3(-2.6, 1.3, 2.4), Vector3(0.6, 2.6, 3.2)]
const VAN_FROM := [Vector3(3.6, 1.7, 9.2), Vector3(-3.6, 1.7, 9.2), Vector3(4.6, 1.8, 6.4), Vector3(-4.6, 1.8, 6.4), Vector3(1.6, 2.6, 10.4), Vector3(0.0, 3.4, 11.5)]
const INSIDE_FROM := [Vector3(-3.4, 1.7, 9.5), Vector3(3.4, 1.7, 9.5), Vector3(-5.4, 1.8, 7.0), Vector3(5.4, 1.8, 7.0), Vector3(0, 3.2, 10)]

var van: Ambulance
var main: Node3D
var stage := Scene.NONE
var clock := 0.0
var crew: Array[Arrest.Actor] = []
var bed: Node3D
var patient: Arrest.Actor
var tall := 1.75 # metres, of the patient
var cover := CanvasLayer.new()
var black := ColorRect.new()
var hint := Label.new()
var looks: Array[ShaderMaterial] = []
var stride := 1.0

var parked := Vector2.ZERO
var lying := Vector2.ZERO # where the patient is, and the way from their feet to their head
var lie := Vector2.RIGHT
var doors := {} # of the hospital: {at, out}
var starts := PackedVector2Array()
var goals := PackedVector2Array()
var long := 0.0 # metres to run
var hide_patient := Callable() # called when they are lifted on to the stretcher
var finished := Callable() # called while the picture is black
var after := Scene.NONE
var shown_to := 0.0
var shot := -1
var eye := Vector3.ZERO
var drift := 0.0
var voices: Array[AudioStreamPlayer3D] = []
var strode := Vector2.INF # where the crew were along the van when last shown


func _init(the_main: Node3D, the_van: Ambulance) -> void:
	name = "Rescue"
	main = the_main
	van = the_van
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF


func _ready() -> void:
	var book: Dictionary = main.arrest.book
	var who: Dictionary = book.scene[0]
	stride = who.speeds.run * 0.5
	for i in 2:
		var look := ShaderMaterial.new()
		look.shader = load("res://shaders/person.gdshader")
		look.set_shader_parameter("badge", load("res://people/ambulance.png"))
		looks.append(look)
		var green := Vector3(COATS[i].r, COATS[i].g, COATS[i].b)
		var member := Arrest.Actor.new(who, look, 3, {
			"skin": LOOKS[i].skin, "hair": LOOKS[i].hair, "top": green, "bottom": green, "hat": green,
			"shoe": Vector3(0.012, 0.012, 0.013), "bag": green,
		})
		add_child(member.node)
		member.node.hide()
		crew.append(member)
	bed = (load("res://ambulance/stretcher.glb") as PackedScene).instantiate()
	add_child(bed)
	bed.hide()
	for i in 3:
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
	black.color = Color(0, 0, 0, 0)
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


func playing() -> bool:
	return stage != Scene.NONE


func skip() -> void:
	if playing() and stage != Scene.LEAVING and stage != Scene.FADE_IN:
		_go(Scene.LEAVING)


## The film at the scene. The patient lies at `at` with their head towards `towards`. `who` is their entry in
## people.json and `colours` what they wear. `taken` is called when they are off the ground, and `done` at the end,
## while the picture is black.
func pick_up(at: Vector2, towards: Vector2, who: Dictionary, colours: Dictionary, taken: Callable, done: Callable) -> void:
	lying = at
	lie = towards.normalized()
	hide_patient = taken
	finished = done
	_dress_patient(who, colours)
	_hold_van()
	_plan_run()
	cover.show()
	black.color.a = 0
	_go(Scene.RUN if long > 1.5 else Scene.CARE)


## The film at the hospital. `bay` is where the van stands, as {at, heading}, and `entrance` {at, out}.
func hand_over(bay: Dictionary, entrance: Dictionary, done: Callable) -> void:
	doors = entrance
	finished = done
	doors.bay = bay
	_hold_van()
	cover.show()
	after = Scene.UNLOAD
	_go(Scene.FADE_IN)


## Ends it at once, with everything as it was.
func stop() -> void:
	stage = Scene.NONE
	_put_away()
	cover.hide()


func _hold_van() -> void:
	van.held = true
	parked = van.handling.pos


func _dress_patient(who: Dictionary, colours: Dictionary) -> void:
	if patient:
		patient.node.queue_free()
	var look := ShaderMaterial.new()
	look.shader = looks[0].shader
	patient = Arrest.Actor.new(who, look, 0, colours)
	tall = who.height
	add_child(patient.node)
	patient.node.hide()
	patient.act("idle")
	patient.player.advance(0)


## Call before the cars move.
func update(dt: float) -> void:
	if not playing():
		return
	var before := clock
	clock += dt
	van.handling.pos = parked # nothing may creep down a hill
	van.handling.velocity = Vector2.ZERO
	van.handling.yaw_rate = 0
	match stage:
		Scene.FADE_IN:
			if clock >= FADE:
				var bay: Dictionary = doors.bay
				van.put_at(bay.at.x, bay.at.y, bay.heading, van.handling.y)
				main.placed = Engine.get_physics_frames()
				_clear(bay.at, bay.heading)
				_hold_van()
				_go(after)
		Scene.RUN:
			if floori(before * RUN_SPEED / stride) != floori(clock * RUN_SPEED / stride):
				_sound("step_%d" % (randi() % 3), Terrain.at(_running(clock, 0), van.handling.y), 0.5)
			if clock * RUN_SPEED >= long:
				_go(Scene.CARE)
		Scene.CARE:
			if clock >= CARE_FOR:
				_go(Scene.LOAD if _room_behind() else Scene.LEAVING)
		Scene.LOAD:
			if before < 0.1 and clock >= 0.1:
				_sound("car_door", van.position + Vector3.UP, 0.5)
			if clock >= LOAD_FOR:
				_go(Scene.LEAVING)
		Scene.UNLOAD:
			if before < 0.1 and clock >= 0.1:
				_sound("car_door", van.position + Vector3.UP, 0.8)
			if clock >= LOAD_FOR:
				_go(Scene.INSIDE)
		Scene.INSIDE:
			if clock * PUSH_SPEED >= _way_in().x:
				_go(Scene.LEAVING)
		Scene.LEAVING:
			if before < FADE and clock >= FADE:
				_put_away()
				finished.call()
			if clock >= FADE * 2:
				stage = Scene.NONE
				cover.hide()


func _go(to: Scene) -> void:
	stage = to
	clock = 0
	shown_to = 0
	strode = Vector2.INF
	shot = -1
	var rolling := to in [Scene.LOAD, Scene.UNLOAD, Scene.INSIDE]
	if to == Scene.LEAVING:
		return
	for member in crew:
		member.node.visible = to != Scene.FADE_IN
		member.clip = ""
	if to == Scene.FADE_IN:
		return
	van.open_doors(rolling)
	van.seat_driver(false)
	bed.visible = rolling
	patient.node.visible = rolling
	if to == Scene.LOAD:
		hide_patient.call()


func _put_away() -> void:
	for member in crew:
		member.node.hide()
	bed.hide()
	if patient:
		patient.node.hide()
	van.open_doors(false)
	van.seat_driver(true)
	van.held = false
	main.traffic.closed = Vector2.INF


# Laying it out.

## Two ways to run to the patient, one to each side of them, from the van if it is near.
func _plan_run() -> void:
	var across := Vector2(-lie.y, lie.x)
	var side := 1.0 if (van.handling.pos - lying).dot(across) > 0 else -1.0
	goals = PackedVector2Array([lying + lie * 0.3 + across * side * 0.62, lying - lie * 0.15 - across * side * 0.62])
	starts.clear()
	long = 0
	var from := van.handling.pos
	var best := INF
	for right: float in [-1.75, 1.75]:
		for ahead: float in [2.0, 0.0, -2.0, -4.1]:
			var at := Arrest._spot(van.handling, right, ahead)
			if at.distance_to(lying) < best and not _hits(at, lying) and not _hits(at, goals[1]):
				best = at.distance_to(lying)
				from = at
	if best == INF:
		return
	long = minf(best, LONGEST_RUN)
	var way := (from - lying).normalized()
	for i in 2:
		starts.append(goals[i] + (way * long).rotated((i - 0.5) * 0.12) + way * i * 0.5)
	_clear_people(from, lying)


func _running(now: float, i: int) -> Vector2:
	return starts[i].move_toward(goals[i], now * RUN_SPEED * starts[i].distance_to(goals[i]) / long)


## Whether the stretcher can be brought up behind the van. If not, the van moves up a little, which the cut hides.
func _room_behind() -> bool:
	var it := van.handling
	var was := it.pos
	for ahead: float in [0.0, 1.5, 3.0, 5.0, -1.5]:
		it.pos = was + CarState.facing(it.heading) * ahead
		var free := not _walled(Vector2(-0.95, -BEHIND), Vector2(0.95, -3.4))
		if ahead != 0:
			free = free and not _walled(-HALF_VAN, HALF_VAN)
		if free:
			parked = it.pos
			Terrain.settle(it)
			van.show_state(0)
			_clear(it.pos, it.heading)
			return true
	it.pos = was
	return false


func _walled(low: Vector2, high: Vector2) -> bool:
	var it := van.handling
	var shape := BoxShape3D.new()
	shape.size = Vector3(high.x - low.x, 0.8, high.y - low.y)
	var ask := PhysicsShapeQueryParameters3D.new()
	ask.shape = shape
	var middle := Arrest._spot(it, (low.x + high.x) / 2, (low.y + high.y) / 2)
	ask.transform = Transform3D(Basis(Vector3.UP, it.heading), Vector3(middle.x, 1.3, middle.y))
	ask.collision_mask = Walls.facing(it, SOLID)
	return not get_world_3d().direct_space_state.intersect_shape(ask, 1).is_empty()


func _hits(a: Vector2, b: Vector2, layers := SOLID) -> bool:
	if a.is_equal_approx(b):
		return false
	return not get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(
		Vector3(a.x, 1.2, a.y), Vector3(b.x, 1.2, b.y), Walls.facing(van.handling, layers))).is_empty()


## Nobody else may be where the van stands, or where the stretcher goes.
func _clear(at: Vector2, heading: float) -> void:
	var it := CarState.new()
	it.pos = at
	it.heading = heading
	var ground := Arrest._box(it, Vector2(-1.6, -BEHIND - 1), Vector2(1.6, 3.6))
	main.traffic.cars.assign(main.traffic.cars.filter(func(c: TrafficCar) -> bool:
		return not Arrest._meet(Arrest._box(c, Vector2(-c.wide, -c.half), Vector2(c.wide, c.half)), ground)))
	main.people.walkers.assign(main.people.walkers.filter(func(w: Walker) -> bool:
		return not Geometry2D.is_point_in_polygon(w.pos, ground) or w.until == INF and w.doing == Walker.Doing.LYING))
	main.traffic.closed = at


func _clear_people(from: Vector2, to: Vector2) -> void:
	main.people.walkers.assign(main.people.walkers.filter(func(w: Walker) -> bool:
		return w.until == INF and w.doing == Walker.Doing.LYING or Geometry2D.get_closest_point_to_segment(w.pos, from, to).distance_to(w.pos) > 1.1))


# Playing it.

func _sound(sound: String, at: Vector3, loud: float) -> void:
	var voice: AudioStreamPlayer3D = voices.pop_front()
	voices.append(voice)
	voice.stream = load(Sounds.FOLDER + sound + ".res")
	voice.position = at
	voice.volume_linear = loud
	voice.pitch_scale = randf_range(0.95, 1.05)
	voice.play()


## Shows the people and points the camera. `ahead` is the time in seconds since the last step of the physics.
func film(camera: Camera3D, dt: float, ahead: float) -> void:
	var now := maxf(0, clock + ahead)
	var passed := maxf(0, now - shown_to)
	shown_to = maxf(shown_to, now)
	drift += dt
	match stage:
		Scene.RUN:
			_show_run(now, passed)
			var middle := (_running(now, 0) + _running(now, 1)) / 2
			_shoot(camera, RUN_FROM, Terrain.at(lying, van.handling.y) + Vector3.UP * 0.7, _heading(goals[0] - starts[0]), Terrain.at(middle, van.handling.y) + Vector3.UP * 0.95, 46)
		Scene.CARE:
			_show_care(now)
			var what := Terrain.at(lying, van.handling.y) + Vector3.UP * 0.5
			_shoot(camera, CARE_FROM, what, _heading(lie), what, 42 - now * 0.8)
		Scene.LOAD:
			_show_lift(now, passed)
			_shoot_van(camera)
		Scene.UNLOAD:
			_show_lift(LOAD_FOR - now, passed)
			_shoot_van(camera)
		Scene.INSIDE:
			_show_inside(now, passed)
			var what := Terrain.at(doors.at, van.handling.y) + Vector3.UP * 1.6
			_shoot(camera, INSIDE_FROM, what, _heading(-doors.out), what, 44)
	black.color.a = clampf(now / FADE, 0, 1) if stage == Scene.FADE_IN else 1 - absf(clampf(now / FADE, 0, 2) - 1) if stage == Scene.LEAVING \
		else clampf(1 - now / FADE, 0, 1) if stage == Scene.UNLOAD else 0.0
	hint.text = Pad.name_of("Enter", "A") + ": skip"
	hint.visible = stage != Scene.LEAVING and stage != Scene.FADE_IN


static func _heading(way: Vector2) -> float:
	return CarState.heading_to(Vector2.ZERO, way)


func _place(i: int, at: Vector2, heading: float) -> void:
	crew[i].node.transform = Transform3D(Basis(Vector3.UP, heading).scaled(Vector3.ONE * LOOKS[i].tall), Terrain.at(at, van.handling.y))


func _show_run(now: float, passed: float) -> void:
	for i in 2:
		_place(i, _running(now, i), _heading(goals[i] - starts[i]))
		crew[i].act("run")
		crew[i].player.advance(passed * 0.95 + (0.31 if now == passed and i else 0.0)) # not in step with each other


func _show_care(now: float) -> void:
	for i in 2:
		var to := lying + lie * (0.3 if i == 0 else -0.15)
		var heading := _heading(to - goals[i])
		var turn := heading - KNEEL_TURN
		# The clip kneels to one side of its own middle.
		var hands := KNEEL_HANDS.rotated(-turn)
		var target := goals[i].lerp(to, 0.5)
		_place(i, target - hands * LOOKS[i].tall, turn)
		crew[i].act("arrest")
		var part := KNEEL_TO - KNEEL_FROM
		crew[i].player.seek(KNEEL_FROM + pingpong(now + i * 1.1, part), true)


## How high the ground, the flap of the lift, or the lift is under a wheel, `s` metres ahead of the middle of the van.
static func _ground(s: float) -> float:
	return LIFT_TOP * clampf((s - FLAP_FOOT) / (LIFT_EDGE - FLAP_FOOT), 0, 1)


## The stretcher on its way in, `now` seconds after it began. One of the crew pushes it on to the lift and stays on the
## road, and the other pulls it in from inside.
func _show_lift(now: float, passed: float) -> void:
	var stands := van.global_transform * van.look.model.transform
	var risen := smoothstep(RISES.x, RISES.y, now)
	var rolled := lerpf(OUTSIDE, LIFTED.y, smoothstep(ROLLS.x, ROLLS.y, now))
	var pulled := lerpf(LIFTED.y, LOADED, smoothstep(SLIDES.x, SLIDES.y, now))
	var s := rolled + pulled - LIFTED.y
	var right := lerpf(LIFTED.x, 0, inverse_lerp(LIFTED.y, LOADED, pulled))
	van.raise_lift(risen)
	var up := (FLOOR - LIFT_TOP) * risen
	var front := _ground(s + WHEELS) + up
	var back := _ground(s - WHEELS) + up
	bed.transform = stands * Transform3D(Basis(Vector3.RIGHT, atan2(front - back, WHEELS * 2)), Vector3(right, (front + back) / 2, -s))
	_lay_patient()
	var ways: Array[Transform3D] = [
		Transform3D(Basis(), Vector3(LIFTED.x, 0, ARMS - rolled)),
		Transform3D(Basis(Vector3.UP, PI), Vector3(right, FLOOR, -pulled - ARMS)),
	]
	for i in 2:
		crew[i].node.transform = stands * ways[i] * Transform3D(Basis.from_scale(Vector3.ONE * LOOKS[i].tall), Vector3.ZERO)
	var moved := Vector2(rolled, pulled) - strode if strode != Vector2.INF else Vector2.ZERO
	strode = Vector2(rolled, pulled)
	_step(crew[0], moved.x, passed)
	_step(crew[1], -moved.y, passed)
	if now < RISES.x:
		_hold(crew[0], 1)
	if now > RISES.y:
		_hold(crew[1], -1)


## Walks somebody `by` metres ahead, or backwards, or lets them stand.
func _step(who: Arrest.Actor, by: float, passed: float) -> void:
	var walks := absf(by) > 0.15 * passed
	who.act("walk" if walks else "idle", 0.3)
	who.player.advance(by / 1.415 if walks else passed)


## Puts somebody's hands on the stretcher, at its foot, 1, or its head, -1.
func _hold(who: Arrest.Actor, end: float) -> void:
	_reach(who, bed.transform * Vector3(-HANDLE.x * end, HANDLE.y, HANDLE.z * end), bed.transform * Vector3(HANDLE.x * end, HANDLE.y, HANDLE.z * end))


## Metres from the back of the van to the doors, and the bend on the way.
func _way_in() -> Vector2:
	var from := Arrest._spot(van.handling, 0, OUTSIDE)
	return Vector2(from.distance_to(doors.at), 0)


## Pushed in through the doors of the hospital, head first.
func _show_inside(now: float, passed: float) -> void:
	var from := Arrest._spot(van.handling, 0, OUTSIDE)
	var way: Vector2 = (doors.at - from).normalized()
	var at := from + way * now * PUSH_SPEED
	var heading := _heading(-way)
	bed.transform = Transform3D(Basis(Vector3.UP, heading), Terrain.at(at, van.handling.y))
	_lay_patient()
	_place(0, at - way * ARMS, _heading(way))
	_place(1, at + Vector2(-way.y, way.x) * 0.86 - way * 0.2, _heading(way))
	for member in crew:
		member.act("walk")
		member.player.advance(passed * PUSH_SPEED / 1.415)
	_reach(crew[0], bed.transform * Vector3(HANDLE.x, HANDLE.y, -HANDLE.z), bed.transform * Vector3(-HANDLE.x, HANDLE.y, -HANDLE.z))


## On their back, with the head at the end that is away from the front of the van.
func _lay_patient() -> void:
	patient.node.transform = bed.transform * Transform3D(Basis(Vector3.RIGHT, PI / 2), Vector3(0, MATTRESS + 0.11, 0.93 - tall))


## Turns somebody's arms so that their hands are on something.
func _reach(who: Arrest.Actor, left: Vector3, right: Vector3) -> void:
	var bones: Skeleton3D = who.node.find_children("*", "Skeleton3D", true, false)[0]
	var into := bones.global_transform.affine_inverse()
	for side: String in ["l", "r"]:
		var upper := bones.find_bone("upperarm_" + side)
		var hand := bones.find_bone("hand_" + side)
		var goal := into * (left if side == "l" else right)
		for turn in 2:
			var arm := bones.get_bone_global_pose(upper)
			var now := bones.get_bone_global_pose(hand).origin - arm.origin
			var swing := Quaternion(now.normalized(), (goal - arm.origin).normalized())
			var parent := bones.get_bone_global_pose(bones.get_bone_parent(upper)).basis.orthonormalized()
			bones.set_bone_pose_rotation(upper, (parent.inverse() * Basis(swing) * arm.basis.orthonormalized()).get_rotation_quaternion())


# The camera.

func _shoot_van(camera: Camera3D) -> void:
	var what := van.position + Vector3(sin(van.handling.heading), 0, cos(van.handling.heading)) * 4.4 + Vector3.UP * 1.25
	var places := VAN_FROM.map(func(p: Vector3) -> Vector3: return p - Vector3(0, 0, 4.1))
	_shoot(camera, places, what, van.handling.heading, what, 48)


## Films from the first of some places that has a clear view of `what`, and then looks at `at`.
func _shoot(camera: Camera3D, places: Array, what: Vector3, heading: float, at: Vector3, wide: float) -> void:
	if shot != stage:
		shot = stage
		eye = _choose(places, what, heading)
	var shake := Vector3(sin(drift * 1.3) + 0.5 * sin(drift * 2.9), sin(drift * 1.7 + 1) + 0.4 * sin(drift * 3.7), sin(drift * 1.1 + 2))
	camera.position = eye + shake * 0.008
	camera.look_at(at + Vector3(shake.y, shake.x, -shake.y) * 0.012)
	camera.fov = wide


func _choose(places: Array, what: Vector3, heading: float) -> Vector3:
	var to := func(p: Vector3) -> Vector3:
		var from := what + Basis(Vector3.UP, heading) * Vector3(p.x, 0, p.z)
		from.y = Terrain.surface(Vector2(from.x, from.z), van.handling.y) + p.y
		return from
	for p: Vector3 in places:
		if _sees(to.call(p), what):
			return to.call(p)
	return to.call(Vector3(1.5, 4.2, 2.5)) # from above, over whatever is in the way


func _sees(from: Vector3, what: Vector3) -> bool:
	var a := Vector2(what.x, what.z)
	var b := Vector2(from.x, from.z)
	if _hits(a, b + (b - a).normalized() * 0.4, Walls.HOUSES | Walls.THINGS):
		return false
	var others: Array[CarState] = [van.handling]
	others.append_array(main.traffic.cars)
	for other in others:
		if other.pos.distance_squared_to(b) > 300:
			continue
		var box := Arrest._box(other, Vector2(-1.3, -other.half - 0.2), Vector2(1.3, other.half + 0.2))
		if Geometry2D.is_point_in_polygon(b, box):
			return false
		if (other != van.handling or stage < Scene.LOAD) and not Geometry2D.intersect_polyline_with_polygon(PackedVector2Array([a, b]), box).is_empty():
			return false
	return true
