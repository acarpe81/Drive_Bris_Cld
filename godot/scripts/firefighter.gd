class_name Firefighter
extends CharacterBody3D
## The firefighter with the hose, whom the player walks and points. Like the cars they move on the flat plan of the
## map, and the camera looks over their shoulder.

const WALK := 2.6 # m/s
const RUN := 4.4 # without the hose
const MOUSE := 0.0026 # radians for each pixel
const STICK := Vector2(2.3, 1.5) # radians a second
const LOWEST := -0.75
const HIGHEST := 1.05
const CHEST := Vector3(0, 1.15, 0)
const SEES := 70.0 # metres
const COLOURS := {"top": Color(0.30, 0.205, 0.095), "bottom": Color(0.28, 0.19, 0.088), "skin": Color(0.33, 0.20, 0.145),
	"hat": Color(0.60, 0.46, 0.02), "bag": Color(0.30, 0.26, 0.03), "shoe": Color(0.012, 0.012, 0.013)}

var main: Node3D
var actor: Arrest.Actor
var spine: Skeleton3D
var bone := -1
var speeds: Dictionary
var branch := Vector3.ZERO # the end of the hose, while pointing straight ahead
var pos := Vector2.ZERO
var y := 0.0
var turn := 0.0 # which way they face, and the player looks
var pitch := 0.0
var pace := Vector2.ZERO # m/s to the right and ahead
var spraying := false
var kick := 0.0 # how much the water pushes back
var held := false # the mouse
var engine: CarState # which they can't walk through, nor the camera
## For tests, instead of the keys: "move" to the right and ahead, and "spray".
var asked := {}


func _init(of: Node3D, book: Dictionary) -> void:
	main = of
	name = "Firefighter"
	motion_mode = CharacterBody3D.MOTION_MODE_FLOATING
	collision_layer = 0
	collision_mask = Walls.HOUSES | Walls.RAILS | Walls.THINGS | Walls.LAMPS
	var shape := CollisionShape3D.new()
	shape.shape = CylinderShape3D.new()
	shape.shape.radius = 0.36
	shape.shape.height = 1.2
	shape.position.y = 1
	add_child(shape)
	var who: Dictionary = book.scene.filter(func(p: Dictionary) -> bool: return p.name == "firefighter")[0]
	speeds = who.speeds
	branch = Vector3(who.branch[0], who.branch[1], who.branch[2])
	actor = make(who)
	actor.node.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	actor.node.top_level = true
	actor.hold(true)
	spine = actor.node.find_children("*", "Skeleton3D", true, false)[0]
	bone = spine.find_bone("spine_01")
	add_child(actor.node)
	hide()


## One of the crew, in their kit.
static func make(who: Dictionary) -> Arrest.Actor:
	var look := ShaderMaterial.new()
	look.shader = load("res://shaders/person.gdshader")
	var made := Arrest.Actor.new(who, look, 4, COLOURS)
	for clip: String in ["hose", "hose_walk"]:
		made.player.get_animation(clip).loop_mode = Animation.LOOP_LINEAR
	return made


func stand(at: Vector2, heading: float, near: float) -> void:
	pos = at
	turn = heading
	pitch = 0.05
	pace = Vector2.ZERO
	y = Terrain.surface(at, near)
	position = Vector3(at.x, 0, at.y)
	actor.act("hose")
	actor.player.seek(0, true)
	show()
	actor.node.show()
	reset_physics_interpolation()


func leave() -> void:
	hide()
	actor.node.hide()
	spraying = false
	let_go()


## The mouse turns the view for as long as they are on foot.
func hold_mouse() -> void:
	if not held and DisplayServer.get_name() != "headless":
		held = true
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func let_go() -> void:
	if held:
		held = false
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _notification(what: int) -> void:
	if what == NOTIFICATION_PAUSED or what == NOTIFICATION_EXIT_TREE or what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		let_go()


func turn_by(by: Vector2) -> void:
	turn = wrapf(turn - by.x, -PI, PI)
	pitch = clampf(pitch - by.y, LOWEST, HIGHEST)


## Which way they look.
func gaze() -> Vector3:
	return Basis.from_euler(Vector3(pitch, turn, 0)) * Vector3.FORWARD


func branch_at(where: Vector3) -> Vector3:
	return where + Basis(Vector3.UP, turn) * (CHEST + Basis(Vector3.RIGHT, _lean()) * (branch - CHEST))


## The place on the map with its height.
func foot() -> Vector3:
	return Vector3(pos.x, y, pos.y)


## The upper body leans back only so far.
func _lean() -> float:
	return clampf(pitch * 0.75, -0.45, 0.6)


## A step. `tied` is where the hose begins, and `longest` how far from there they can go.
func update(dt: float, tied: Vector2, longest: float) -> void:
	var want := Vector2.ZERO
	if asked:
		want = asked.get("move", Vector2.ZERO)
		spraying = asked.get("spray", false)
	else:
		var key := func(a: Key, b: Key) -> float: return 1.0 if Input.is_physical_key_pressed(a) or Input.is_physical_key_pressed(b) else 0.0
		want = Vector2(key.call(KEY_D, KEY_RIGHT) - key.call(KEY_A, KEY_LEFT), key.call(KEY_W, KEY_UP) - key.call(KEY_S, KEY_DOWN))
		var stick := Vector2(Pad.axis(JOY_AXIS_LEFT_X), -Pad.axis(JOY_AXIS_LEFT_Y))
		if stick.length() > 0.18:
			want += stick
		spraying = Input.is_physical_key_pressed(KEY_SPACE) or (held and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)) or Pad.axis(JOY_AXIS_TRIGGER_RIGHT) > 0.35
	want = want.limit_length(1) * (WALK * 0.6 if spraying else WALK)
	pace += (want - pace) * (1 - exp(-9 * dt))
	kick = move_toward(kick, 1.0 if spraying else 0.0, 4 * dt)
	var ahead := CarState.facing(turn)
	var way := ahead * pace.y + Vector2(-ahead.y, ahead.x) * pace.x
	# At the end of the hose they can only go round, or back.
	var off := pos - tied
	if off.length() > longest and way.dot(off) > 0:
		way = way.slide(off.normalized())
	velocity = Vector3(way.x, 0, way.y)
	position = Vector3(pos.x, 0, pos.y)
	move_and_slide()
	pos = Vector2(position.x, position.z)
	if engine:
		pos = _beside(pos, 0.4)
	y = Terrain.surface(pos, y)


## The nearest place to one that is outside the engine by some metres.
func _beside(at: Vector2, by: float) -> Vector2:
	var it := engine.inside(at)
	var deep := Vector2(engine.wide + by - absf(it.x), engine.half + by - absf(it.y))
	if deep.x <= 0 or deep.y <= 0:
		return at
	var ahead := CarState.facing(engine.heading)
	if deep.x < deep.y:
		return at + Vector2(-ahead.y, ahead.x) * deep.x * (1.0 if it.x > 0 else -1.0)
	return at + ahead * deep.y * (1.0 if it.y > 0 else -1.0)


func look_round(dt: float) -> void:
	var stick := Vector2(Pad.axis(JOY_AXIS_RIGHT_X), Pad.axis(JOY_AXIS_RIGHT_Y))
	var push := clampf((stick.length() - 0.15) / 0.85, 0, 1)
	if push > 0:
		turn_by(stick.normalized() * push * push * STICK * dt)


## Poses them where they are drawn, and returns that place.
func show_state(dt: float, where: Vector3) -> void:
	var fast := pace.length()
	actor.act("hose_walk" if fast > 0.25 else "hose", 0.2)
	actor.player.advance(dt * (clampf(fast / speeds.hose_walk, 0.4, 1.7) * (-1.0 if pace.y < -0.3 else 1.0) if fast > 0.25 else 1.0))
	actor.node.transform = Transform3D(Basis(Vector3.UP, turn), where)
	# They lean to point the hose up or down.
	var rest := spine.get_bone_pose_rotation(bone)
	var up := spine.get_bone_global_pose(spine.get_bone_parent(bone)).basis.get_rotation_quaternion()
	var lean := Quaternion(Vector3.RIGHT, _lean() - 0.03 * kick)
	spine.set_bone_pose_rotation(bone, up.inverse() * lean * up * rest)


## Hears the mouse before the display does, as look_around.gd does.
func _input(event: InputEvent) -> void:
	if held and event is InputEventMouseMotion:
		turn_by(event.screen_relative * MOUSE)


## Where the camera is: over the left shoulder, nearer if there is a wall behind.
func view(where: Vector3) -> Transform3D:
	var eye := where + Vector3(0, 1.62, 0)
	var turned := Basis.from_euler(Vector3(pitch, turn, 0))
	var back := turned * Vector3(-0.62, 0.22, 2.7) # the hose is on the right, so look past the left shoulder
	var flat := Vector2(eye.x, eye.z)
	var hit: Dictionary = main._look(flat, flat + Vector2(back.x, back.z) * 1.15)
	if hit:
		back *= clampf((Vector2(hit.position.x, hit.position.z).distance_to(flat) - 0.25) / Vector2(back.x, back.z).length(), 0.05, 1)
	if engine:
		# In front of the engine, not in it.
		for i in 10:
			var spot := flat + Vector2(back.x, back.z)
			if spot.is_equal_approx(_beside(spot, 0.3)):
				break
			back *= 0.86
	var at := eye + back
	at.y = maxf(at.y, Terrain.surface(Vector2(at.x, at.z), where.y) + 0.35)
	return Transform3D(turned, at)
