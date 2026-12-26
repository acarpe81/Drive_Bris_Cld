class_name Debris
extends Node3D
## What flies off a car in a crash and stays on the road: glass, bits of bumper and flakes of paint. Also the sparks
## where metal scrapes along a wall. The oldest pieces are used again for the next crash.

const PIECES := 260
const FALLING := 9.8
const GLASS := Color(0.55, 0.62, 0.63)
const RED := Color(0.35, 0.02, 0.015)
const AMBER := Color(0.55, 0.22, 0.02)
const PLASTIC := Color(0.018, 0.018, 0.02)

var pieces := MultiMeshInstance3D.new()
var sparks := GPUParticles3D.new()
var next := 0
var at := PackedVector3Array()
var speed := PackedVector3Array()
var spin := PackedVector3Array()
var floor_at := PackedFloat32Array()
var turn: Array[Basis] = []
var flying: Dictionary[int, bool] = {}
var sparking := 0.0 # seconds left


func _init() -> void:
	name = "Debris"
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	at.resize(PIECES)
	speed.resize(PIECES)
	spin.resize(PIECES)
	floor_at.resize(PIECES)
	turn.resize(PIECES)
	var shape := SurfaceTool.new()
	shape.begin(Mesh.PRIMITIVE_TRIANGLES)
	# A bent, uneven scrap with five corners.
	var rim: Array[Vector3] = [Vector3(-1, 0.1, -0.5), Vector3(0.2, -0.15, -0.9), Vector3(1, 0.12, -0.1), Vector3(0.4, -0.05, 0.7), Vector3(-0.7, 0.2, 0.6)]
	for i in 5:
		for p: Vector3 in [Vector3(0, 0.12, 0), rim[i], rim[(i + 1) % 5]]:
			shape.add_vertex(p)
	shape.generate_normals()
	var look := StandardMaterial3D.new()
	look.vertex_color_use_as_albedo = true
	look.roughness = 0.22
	look.cull_mode = BaseMaterial3D.CULL_DISABLED
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.use_colors = true
	many.mesh = shape.commit()
	many.instance_count = PIECES
	pieces.multimesh = many
	pieces.material_override = look
	pieces.custom_aabb = AABB(Vector3(-3000, -5, -3000), Vector3(6000, 160, 6000))
	pieces.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	pieces.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	add_child(pieces)
	_make_sparks()
	clear()


func _make_sparks() -> void:
	var fly := ParticleProcessMaterial.new()
	fly.direction = Vector3(0, 0.6, 0)
	fly.spread = 60
	fly.initial_velocity_min = 1.5
	fly.initial_velocity_max = 5.5
	fly.gravity = Vector3(0, -9.8, 0)
	fly.color = Color(1, 0.62, 0.22)
	var streak := QuadMesh.new()
	streak.size = Vector2(0.014, 0.09)
	var hot := StandardMaterial3D.new()
	hot.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	hot.vertex_color_use_as_albedo = true
	hot.albedo_color = Color(6, 6, 6)
	hot.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	streak.material = hot
	sparks.name = "Sparks"
	sparks.amount = 70
	sparks.lifetime = 0.4
	sparks.process_material = fly
	sparks.draw_pass_1 = streak
	sparks.transform_align = GPUParticles3D.TRANSFORM_ALIGN_Z_BILLBOARD_Y_TO_VELOCITY
	sparks.emitting = false
	sparks.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	sparks.visibility_aabb = AABB(Vector3(-6, -3, -6), Vector3(12, 8, 12))
	add_child(sparks)


func clear() -> void:
	flying.clear()
	for i in PIECES:
		pieces.multimesh.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ONE * 0.0001), Vector3(0, -50, 0)))


## Throws pieces from a place on the map. `lost` is the speed that the crash took from the car, in m/s.
func spill(from: Crumple, place: Vector2, road: float, lost: float) -> void:
	var much := int(clampf((lost - 2.5) * 4, 0, 60))
	var out := place
	for n in much:
		var i := next
		next = (next + 1) % PIECES
		at[i] = Vector3(out.x + randf_range(-0.35, 0.35), road + randf_range(0.35, 0.85), out.y + randf_range(-0.35, 0.35))
		var way := randf() * TAU
		var fast := randf_range(0.3, 1.0) * minf(lost, 14) * 0.4
		speed[i] = Vector3(cos(way) * fast, randf_range(0.2, 2.6), sin(way) * fast)
		spin[i] = Vector3(randf_range(-12, 12), randf_range(-12, 12), randf_range(-12, 12))
		floor_at[i] = Terrain.surface(place, road) + 0.02
		var kind := randf()
		var colour := GLASS if kind < 0.5 else PLASTIC if kind < 0.8 else from.paint if kind < 0.9 else RED if kind < 0.96 else AMBER
		var size := randf_range(0.008, 0.022) if kind < 0.5 or kind >= 0.9 else randf_range(0.02, 0.085) * clampf(lost / 9, 0.5, 1)
		turn[i] = Basis.from_scale(Vector3(size, size, size * randf_range(0.4, 1)))
		pieces.multimesh.set_instance_color(i, colour)
		flying[i] = true


## Sparks from a place on the map, for a moment.
func scrape(place: Vector2, road: float) -> void:
	sparks.position = Vector3(place.x, road + randf_range(0.4, 0.75), place.y)
	sparking = 0.12


func _process(dt: float) -> void:
	dt = minf(dt, 0.05)
	sparking -= dt
	sparks.emitting = sparking > 0
	for i: int in flying.keys():
		speed[i].y -= FALLING * dt
		at[i] += speed[i] * dt
		turn[i] = Basis.from_euler(spin[i] * dt) * turn[i]
		if at[i].y < floor_at[i]:
			at[i].y = floor_at[i]
			if absf(speed[i].y) > 0.9:
				speed[i] = Vector3(speed[i].x * 0.55, -speed[i].y * 0.3, speed[i].z * 0.55)
				spin[i] *= 0.6
			else: # it comes to rest lying flat
				flying.erase(i)
				turn[i] = Basis(Vector3.UP, i * 1.7) * Basis.from_scale(turn[i].get_scale())
		pieces.multimesh.set_instance_transform(i, Transform3D(turn[i], at[i]))
