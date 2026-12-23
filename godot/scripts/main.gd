extends Node3D
## Joins the street, the car, the evening light and the camera together.

const START := [385.0, -81.0, -PI / 2 - 0.07]
const LAWN_CELL := 10.0
const MPH := 2.23694
## Best looking first. The trial steps down by itself if it runs slowly.
const DETAIL := [
	{"name": "Best", "scale": 1.0, "gi": true, "fog": true, "ssr": 96},
	{"name": "High", "scale": 0.77, "gi": true, "fog": true, "ssr": 64},
	{"name": "Medium", "scale": 0.67, "gi": false, "fog": true, "ssr": 48},
	{"name": "Fast", "scale": 0.5, "gi": false, "fog": false, "ssr": 24},
]

var street: Dictionary
var car := PoliceCar.new()
var yaw := 0.0
var pull := 0.0
var detail := 0
var slow_for := 0.0
var settling := 4.0
var automatic := true

@onready var environment: Environment = $World.environment
@onready var camera: Camera3D = $Camera


func _ready() -> void:
	street = JSON.parse_string(FileAccess.get_file_as_string("res://assets/street.json"))
	_add_walls()
	_grow_lawn()
	car.name = "PoliceCar"
	car.street = street
	add_child(car)
	reset()
	set_detail(0)
	$Screen/Credit.text = street.attribution.text
	$Screen/Credit.uri = street.attribution.url


func reset() -> void:
	car.put_at(START[0], START[1], START[2])
	yaw = START[2]
	pull = 0


func _add_walls() -> void:
	var solid := StaticBody3D.new()
	solid.name = "Solid"
	add_child(solid)
	var faces := PackedVector3Array()
	for wall: Dictionary in street.walls:
		for ring: Array in [wall.outer] + wall.get("holes", []):
			for i in ring.size():
				var a: Array = ring[i]
				var b: Array = ring[(i + 1) % ring.size()]
				var corners := [Vector3(a[0], -1, a[1]), Vector3(b[0], -1, b[1]), Vector3(b[0], 5, b[1]), Vector3(a[0], 5, a[1])]
				for n in [0, 1, 2, 0, 2, 3]:
					faces.append(corners[n])
	var shape := ConcavePolygonShape3D.new()
	shape.backface_collision = true
	shape.set_faces(faces)
	_add_shape(solid, shape, Vector3.ZERO)
	var round_things: Array = street.solids + street.lamps.map(func(lamp: Dictionary) -> Array: return [lamp.x, lamp.z, 0.1])
	for thing: Array in round_things:
		var post := CylinderShape3D.new()
		post.radius = thing[2]
		post.height = 4
		_add_shape(solid, post, Vector3(thing[0], 2, thing[1]))


func _add_shape(parent: Node, shape: Shape3D, at: Vector3) -> void:
	var node := CollisionShape3D.new()
	node.shape = shape
	node.position = at
	parent.add_child(node)


## Tufts of real blades wherever the plan shows lawn, in squares that disappear with distance.
func _grow_lawn() -> void:
	var plan: Image = (load("res://assets/lawn.png") as Texture2D).get_image()
	if plan.is_compressed():
		plan.decompress()
	var lawn: Dictionary = street.lawn
	var per_metre: float = lawn.pixels / lawn.size
	var tuft := _tuft()
	var chance := RandomNumberGenerator.new()
	chance.seed = 7
	var cells := int(lawn.size / LAWN_CELL)
	for j in cells:
		for i in cells:
			var corner := Vector3(lawn.x0 + i * LAWN_CELL, 0, lawn.z0 + j * LAWN_CELL)
			var values := PackedFloat32Array()
			for n in 1400:
				var x := chance.randf() * LAWN_CELL
				var z := chance.randf() * LAWN_CELL
				var angle := chance.randf() * TAU
				var size := chance.randf_range(0.7, 1.5)
				if plan.get_pixel(int((i * LAWN_CELL + x) * per_metre), int((j * LAWN_CELL + z) * per_metre)).r < 0.6:
					continue
				var c := cos(angle) * size
				var s := sin(angle) * size
				values.append_array([c, 0, s, x, 0, size, 0, 0, -s, 0, c, z])
			if values.is_empty():
				continue
			var many := MultiMesh.new()
			many.transform_format = MultiMesh.TRANSFORM_3D
			many.mesh = tuft
			many.instance_count = values.size() / 12
			many.buffer = values
			var node := MultiMeshInstance3D.new()
			node.multimesh = many
			node.position = corner
			node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			node.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
			node.visibility_range_end = 60
			$Lawn.add_child(node)


func _tuft() -> Mesh:
	var chance := RandomNumberGenerator.new()
	chance.seed = 3
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	tool.set_normal(Vector3.UP)
	for i in 7:
		var root := Vector3(chance.randf_range(-0.15, 0.15), 0, chance.randf_range(-0.15, 0.15))
		var side := Vector3(0.005, 0, 0).rotated(Vector3.UP, chance.randf() * TAU)
		var tip := root + Vector3(chance.randf_range(-0.04, 0.04), chance.randf_range(0.05, 0.11), chance.randf_range(-0.04, 0.04))
		tool.set_color(Color(0.35, 0.35, 0.35))
		tool.add_vertex(root - side)
		tool.add_vertex(root + side)
		tool.set_color(Color(1, 1, 0.85))
		tool.add_vertex(tip)
	var material := ShaderMaterial.new()
	material.shader = load("res://shaders/grass.gdshader")
	tool.set_material(material)
	return tool.commit()


func set_detail(level: int) -> void:
	detail = level
	var d: Dictionary = DETAIL[level]
	get_viewport().scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR2
	get_viewport().scaling_3d_scale = d.scale
	environment.sdfgi_enabled = d.gi
	environment.volumetric_fog_enabled = d.fog
	environment.ssr_max_steps = d.ssr
	settling = 2.0
	slow_for = 0.0


func _unhandled_key_input(event: InputEvent) -> void:
	if not event.pressed or event.echo:
		return
	match event.physical_keycode:
		KEY_E: car.lights_on = not car.lights_on
		KEY_R: reset()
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


func _process(dt: float) -> void:
	if Input.is_joy_button_pressed(0, JOY_BUTTON_START):
		reset()
	_follow(minf(dt, 0.1))
	$Screen/Speed.text = "%d mph" % roundi(absf(car.handling.forward_speed()) * MPH)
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


## The browser game's chase camera (src/chaseCamera.js).
func _follow(dt: float) -> void:
	yaw += angle_difference(yaw, car.handling.heading) * (1 - exp(-4.5 * dt))
	pull += (clampf(car.handling.forward_speed() / 32, 0, 1) - pull) * (1 - exp(-2 * dt))
	var at := car.get_global_transform_interpolated().origin
	var back := Vector3(sin(yaw), 0, cos(yaw))
	var distance := 6.7 + 2.6 * pull
	# Move in closer instead of looking at the inside of a building.
	var from := at + Vector3(0, 2, 0)
	var ray := PhysicsRayQueryParameters3D.create(from, from + back * (distance + 0.5), 1, [car.get_rid()])
	var hit := get_world_3d().direct_space_state.intersect_ray(ray)
	if hit and absf(hit.normal.y) < 0.5 and hit.position.distance_to(from) > 0.1 and hit.shape == 0:
		distance = maxf(1.5, hit.position.distance_to(from) - 0.5)
	camera.position = at + back * distance + Vector3(0, 2.75 + 0.5 * pull, 0)
	camera.look_at(at - back * 3 + Vector3(0, 1.25, 0))
	camera.fov = 58 + 14 * pull
