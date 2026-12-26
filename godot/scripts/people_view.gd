class_name PeopleView
extends Node3D
## Draws the people: a figure for each, borrowed from a store and handed back when they leave.

const NEAR := 16.0 # metres: the full figure up to here
const MIDDLE := 45.0 # a simpler one up to here, and beyond it one of a few hundred triangles
const OUT_OF_SIGHT := 150.0


## One figure on the screen.
class Figure:
	var node: Node3D
	var player: AnimationPlayer
	var meshes: Array[MeshInstance3D] = []
	var clip := ""
	var owed := 0.0 # seconds of movement not shown yet


var people: People
var cast: Array
var hats: Array
var scenes: Array[PackedScene] = []
var look := ShaderMaterial.new()
var spare: Dictionary[int, Array] = {} # number in the cast to unused figures
var shown: Dictionary[Walker, Figure] = {}
var frame := 0


func _init(of: People, book: Dictionary) -> void:
	people = of
	cast = book.cast
	hats = book.hats
	name = "People"
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF


func _ready() -> void:
	look.shader = load("res://shaders/person.gdshader")
	for i in cast.size():
		scenes.append(load("res://people/%s.glb" % cast[i].name))
		spare[i] = []
		# Some in store, so that nobody's arrival is felt.
		for n in 3:
			spare[i].append(_make(i))


func _make(who: int) -> Figure:
	var figure := Figure.new()
	figure.node = scenes[who].instantiate()
	figure.player = figure.node.find_children("*", "AnimationPlayer", true, false)[0]
	figure.player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	for clip in figure.player.get_animation_list():
		if clip not in ["fall", "get_up"]:
			figure.player.get_animation(clip).loop_mode = Animation.LOOP_LINEAR
	for mesh: MeshInstance3D in figure.node.find_children("Level*", "MeshInstance3D", true, false):
		mesh.material_override = look
		mesh.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		match mesh.name.right(1):
			"0":
				mesh.visibility_range_end = NEAR
			"1":
				mesh.visibility_range_begin = NEAR
				mesh.visibility_range_end = MIDDLE
			"2":
				mesh.visibility_range_begin = MIDDLE
				mesh.visibility_range_end = OUT_OF_SIGHT
				mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mesh.set_instance_shader_parameter("cloth", int(cast[who].cloth))
		mesh.set_instance_shader_parameter("zip", 1.0 if cast[who].zip else 0.0)
		figure.meshes.append(mesh)
	figure.node.hide()
	add_child(figure.node)
	return figure


func _dress(figure: Figure, w: Walker) -> void:
	var who: Dictionary = cast[w.who]
	var chance := RandomNumberGenerator.new()
	chance.seed = w.seed
	var pick := func(list: Array) -> Vector3:
		var c: Array = list[chance.randi() % list.size()]
		return Vector3(c[0], c[1], c[2]) * chance.randf_range(0.8, 1.2)
	var colours := {
		"skin": pick.call(who.skin), "top": pick.call(who.tops), "bottom": pick.call(who.bottoms), "hair": pick.call(who.hairs), "hat": pick.call(hats),
		"shoe": pick.call([[0.02, 0.018, 0.017], [0.05, 0.032, 0.02], [0.3, 0.3, 0.29]]), "bag": pick.call([[0.018, 0.018, 0.02], [0.04, 0.045, 0.03], [0.07, 0.04, 0.022], [0.03, 0.04, 0.07]]),
	}
	for mesh in figure.meshes:
		for part: String in colours:
			mesh.set_instance_shader_parameter(part, colours[part])


## `ahead` is the time in seconds since the last physics step.
func show_people(watcher: Vector2, dt: float, ahead: float) -> void:
	frame += 1
	for w: Walker in shown.keys():
		if w not in people.walkers:
			var gone := shown[w]
			gone.node.hide()
			spare[w.who].append(gone)
			shown.erase(w)
	for i in people.walkers.size():
		var w := people.walkers[i]
		if not shown.has(w):
			var new: Figure = spare[w.who].pop_back() if spare[w.who] else _make(w.who)
			shown[w] = new
			new.clip = ""
			_dress(new, w)
			new.node.show()
		var figure := shown[w]
		var at := w.pos + w.velocity * ahead
		figure.node.transform = Transform3D(Basis(Vector3.UP, w.heading), Vector3(at.x, Terrain.surface(at, w.y) + _hop(w), at.y))
		_act(figure, w)
		# Far-off people move in fewer, larger steps.
		figure.owed += dt
		var far := w.pos.distance_squared_to(watcher)
		var every := 1 if far < 35 * 35 else 2 if far < 70 * 70 else 4
		if (i + frame) % every == 0:
			figure.player.advance(figure.owed)
			figure.owed = 0


## Somebody who is hit hard leaves the ground for a moment.
static func _hop(w: Walker) -> float:
	if w.doing != Walker.Doing.FALLING:
		return 0.0
	var t := w.lasting / 0.5
	return 0.45 * 4 * t * (1 - t) if t < 1 else 0.0


func _act(figure: Figure, w: Walker) -> void:
	var clip := w.pose
	var pace := 1.0
	match w.doing:
		Walker.Doing.WALKING, Walker.Doing.CROSSING, Walker.Doing.DODGING:
			var speeds: Dictionary = cast[w.who].speeds
			if w.speed < 0.2:
				clip = "idle"
			elif w.speed > 2.4:
				clip = "run"
			else:
				clip = "walk_phone" if w.phone else "walk"
			pace = w.speed / speeds[clip] if clip != "idle" else 1.0
		Walker.Doing.FALLING, Walker.Doing.LYING:
			clip = "fall"
		Walker.Doing.RISING:
			clip = "get_up"
	if clip != figure.clip:
		var fresh := figure.clip == ""
		var soon := 0.06 if clip == "fall" else 0.12 if clip in ["run", "get_up"] else 0.3
		figure.player.play(clip, 0.0 if fresh else soon)
		if fresh and clip not in ["fall", "get_up"]:
			figure.player.seek(fmod(w.seed * 0.137, figure.player.current_animation_length))
		elif fresh and w.doing == Walker.Doing.LYING:
			figure.player.seek(figure.player.current_animation_length) # already on the ground
		figure.clip = clip
		for mesh in figure.meshes:
			mesh.set_instance_shader_parameter("phone", 1.0 if clip.ends_with("phone") else 0.0)
	figure.player.speed_scale = pace
