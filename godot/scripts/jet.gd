class_name Jet
extends Node3D
## The water from the hose: which way to throw it so that it lands where the player looks, where it does land, and
## how it is drawn.

const SPEED := 27.0 # m/s as it leaves the hose
const SLOWED := 0.35 # share of its speed that the air takes each second
const FALL := 9.81
const STEP := 0.05 # seconds between the points of the curve
const LONGEST := 60.0 # metres

var main: Node3D
var blaze: Blaze
var on := false
var reach := 0.0 # metres of the curve that the water has got along
var path := PackedVector3Array()
var landed := Vector3.INF # where it comes down, or INF
var against := Vector3.UP # which way that surface faces
var strip := MeshInstance3D.new()
var lines := ImmediateMesh.new()
var splash: GPUParticles3D
var mist: GPUParticles3D


func _init(of: Node3D, fire: Blaze) -> void:
	main = of
	blaze = fire
	name = "Jet"
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	strip.mesh = lines
	var look := ShaderMaterial.new()
	look.shader = load("res://shaders/jet.gdshader")
	look.render_priority = 72
	strip.material_override = look
	strip.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	strip.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	strip.custom_aabb = AABB(Vector3(-3000, -50, -3000), Vector3(6000, 300, 6000))
	add_child(strip)
	splash = Blaze._cloud(70, 0.7, Vector3(0.25, 0.25, 0.25), "drops")
	var fly: ParticleProcessMaterial = splash.process_material
	fly.direction = Vector3(0, 0, 1)
	fly.spread = 62
	fly.initial_velocity_min = 1.5
	fly.initial_velocity_max = 6.0
	fly.gravity = Vector3(0, -9.8, 0)
	fly.scale_min = 0.12
	fly.scale_max = 0.4
	add_child(splash)
	mist = Blaze._cloud(26, 1.1, Vector3(0.3, 0.3, 0.3), "smoke")
	fly = mist.process_material
	fly.direction = Vector3(0, 0, 1)
	fly.spread = 60
	fly.initial_velocity_min = 0.6
	fly.initial_velocity_max = 2.0
	fly.gravity = Vector3(0, -0.8, 0)
	fly.scale_min = 0.9
	fly.scale_max = 2.0
	fly.color_ramp = Blaze._fade([0, 0.15, 1], [0, 0.5, 0])
	var soft := (mist.draw_pass_1 as QuadMesh).material as ShaderMaterial
	soft.set_shader_parameter("colour", Color(0.62, 0.66, 0.70))
	soft.set_shader_parameter("thick", 0.35)
	add_child(mist)


## The way to point the hose so that the water comes down on a place, or as near to it as it will go.
static func throw(from: Vector3, to: Vector3) -> Vector3:
	var flat := Vector2(to.x - from.x, to.z - from.z)
	var far := maxf(flat.length(), 0.3)
	var way := flat / flat.length() if flat.length() > 0.01 else Vector2(0, -1)
	var low := -1.3
	var high := clampf(atan(520.0 / (FALL * far)), 0.72, 1.45) # any steeper and it would not get as high there
	for i in 16:
		var pitch := (low + high) / 2
		if _height_at(pitch, far) < to.y - from.y:
			low = pitch
		else:
			high = pitch
	var up := (low + high) / 2
	return Vector3(way.x * cos(up), sin(up), way.y * cos(up)) * SPEED


## How far up or down the water has gone once it is this far away.
static func _height_at(pitch: float, far: float) -> float:
	var left := 1 - far * SLOWED / (SPEED * cos(pitch))
	if left <= 0.01:
		return -INF # it never gets that far
	var t := -log(left) / SLOWED
	return (SPEED * sin(pitch) + FALL / SLOWED) / SLOWED * (1 - left) - FALL * t / SLOWED


## Follows the water from a place until it strikes something.
func trace(from: Vector3, velocity: Vector3) -> void:
	path.clear()
	path.append(from)
	landed = Vector3.INF
	var at := from
	var gone := 0.0
	while gone < LONGEST:
		velocity += (Vector3.DOWN * FALL - velocity * SLOWED) * STEP
		var next := at + velocity * STEP
		if meets(at, next):
			path.append(landed)
			return
		gone += at.distance_to(next)
		at = next
		path.append(at)


## What a straight line first runs into: a wall, the burning car or the ground. Fills in `landed` and `against`.
func meets(from: Vector3, to: Vector3) -> bool:
	var car: Variant = blaze.meets_car(from, to)
	if car != null:
		landed = car
		against = (from - to).normalized()
		return true
	var a := Vector2(from.x, from.z)
	var b := Vector2(to.x, to.z)
	if not a.is_equal_approx(b):
		var hit: Dictionary = main._look(a, b)
		if hit:
			var p := Vector2(hit.position.x, hit.position.z)
			var there := from.lerp(to, a.distance_to(p) / a.distance_to(b))
			if not _over(p, there.y):
				landed = there
				against = Vector3(hit.normal.x, 0, hit.normal.z).normalized()
				if against.dot(from - to) < 0:
					against = -against
				return true
	var under := Terrain.surface(b, to.y)
	if to.y < under and from.y >= Terrain.surface(a, from.y) - 0.3:
		var above := maxf(0.0, from.y - Terrain.surface(a, from.y))
		landed = from.lerp(to, above / maxf(above + under - to.y, 0.001))
		against = Vector3.UP
		return true
	return false


## Whether water at this height clears the roof of the house on fire.
func _over(at: Vector2, y: float) -> bool:
	var place := blaze.place
	if place == null or place.wall.is_empty() or y < place.top:
		return false
	return Geometry2D.get_closest_point_to_segment(at, place.wall[0], place.wall[1]).distance_to(at) < 0.5


## Call at each physics step. Returns how hard the fire was that the water put down, 0 for none.
func update(dt: float, from: Vector3, velocity: Vector3) -> float:
	if on:
		reach = minf(reach + SPEED * 0.8 * dt, LONGEST)
	else:
		reach = 0
		return 0
	trace(from, velocity)
	if landed == Vector3.INF or reach < from.distance_to(landed):
		return 0
	return blaze.soak(landed, dt)


## Draws it from where the hose is now.
func show_water(from: Vector3) -> void:
	lines.clear_surfaces()
	var there := on and landed != Vector3.INF and reach >= path[0].distance_to(landed)
	splash.emitting = there
	mist.emitting = there
	if there:
		var facing := Basis.looking_at(-against, Vector3.UP if absf(against.y) < 0.9 else Vector3.RIGHT)
		splash.transform = Transform3D(facing, landed + against * 0.08)
		mist.transform = splash.transform
	if not on or path.size() < 2:
		return
	lines.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	var gone := 0.0
	var moved := from - path[0]
	for i in path.size():
		var at := path[i] + moved * exp(-i * 0.4)
		if i > 0:
			gone += path[i].distance_to(path[i - 1])
		var way := (path[mini(i + 1, path.size() - 1)] - path[maxi(i - 1, 0)]).normalized()
		for side: float in [-1.0, 1.0]:
			lines.surface_set_normal(way)
			lines.surface_set_uv(Vector2(side, gone))
			lines.surface_add_vertex(at)
		if gone > reach:
			break
	lines.surface_end()
