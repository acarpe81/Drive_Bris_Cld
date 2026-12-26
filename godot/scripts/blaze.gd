class_name Blaze
extends Node3D
## A fire: how it grows, spreads from one place to the next, and goes out under water, and what is seen of it. How long
## it burns decides how much of the place is lost.

const GROWS := 0.035 # share of its full strength that a fire gains each second
const SPREADS := 0.011 # how fast a full fire warms what is next to it
const COOLS := 0.30 # share of a fire's strength that the jet takes each second, square on
const WET_FOR := 45.0 # seconds before something soaked could catch fire again
const NEAR := 1.7 # metres from the middle of a window within which water does any good
const FLICKER := 5.0

## How each place of `place.seats` burns.
class Flame:
	var heat := 0.0 # 0 to 1
	var warmth := 0.0 # it catches fire at 1
	var wet := 0.0 # seconds
	var burnt := 0.0 # how much of it is black
	var out := false
	var fire: GPUParticles3D
	var smoke: GPUParticles3D
	var steam: GPUParticles3D
	var steaming := 0.0


var place: FirePlace
var flames: Array[Flame] = []
var damage := 0.0 # share of the place that is lost, and at 1 all of it is
var slowly := 240.0 # seconds that it takes for all of it, if every window burns
var light := OmniLight3D.new()
var voice := AudioStreamPlayer3D.new()
var walls: Array[ShaderMaterial] = []
var wreck: Node3D
var paint := Color(0.3, 0.32, 0.36)
var body: MeshInstance3D
var solid: StaticBody3D
var plume: GPUParticles3D # the smoke over the roofs, which shows the way from far off
var share := 1.0 # of the particles, less on a Steam Deck
var time := 0.0


func _init() -> void:
	name = "Blaze"
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	light.light_color = Color(1, 0.42, 0.12)
	light.omni_range = 26
	light.omni_attenuation = 1.1
	light.light_specular = 0.25
	light.light_volumetric_fog_energy = 0.7
	light.visible = false
	add_child(light)
	_make_plume()


func _make_plume() -> void:
	plume = _cloud(44, 15, Vector3(1.5, 0.3, 1.0), "smoke")
	plume.visibility_aabb = AABB(Vector3(-40, -5, -40), Vector3(80, 90, 80))
	var rise: ParticleProcessMaterial = plume.process_material
	rise.direction = Vector3.UP
	rise.spread = 9
	rise.initial_velocity_min = 2.4
	rise.initial_velocity_max = 3.6
	rise.gravity = Vector3(0.16, 0.02, 0.07)
	rise.scale_min = 11
	rise.scale_max = 19
	rise.scale_curve = _curve([Vector2(0, 0.1), Vector2(0.4, 0.55), Vector2(1, 1)])
	rise.color_ramp = _fade([0, 0.08, 0.5, 1], [0, 0.7, 0.45, 0])
	var look := (plume.draw_pass_1 as QuadMesh).material as ShaderMaterial
	look.set_shader_parameter("colour", Color(0.13, 0.125, 0.13))
	look.set_shader_parameter("thick", 0.7)
	add_child(plume)


func _ready() -> void:
	voice.stream = load("res://assets/built/fire.res")
	voice.unit_size = 12
	voice.max_distance = 160
	voice.volume_linear = 0
	add_child(voice)


## The walls that it may blacken.
func find_walls(buildings: Node) -> void:
	var seen := {}
	for mesh: MeshInstance3D in buildings.get_children():
		var look := mesh.mesh.surface_get_material(0) as ShaderMaterial
		if String(mesh.name).begins_with("facade") and not seen.has(look):
			seen[look] = true
			walls.append(look)


## Starts to burn. `seconds` is how long all of it would take to burn down.
func begin(where: FirePlace, seconds: float) -> void:
	clear()
	place = where
	slowly = seconds
	damage = 0
	for i in place.seats.size():
		var flame := Flame.new()
		_dress(flame, place.seats[i])
		flames.append(flame)
	flames[0].heat = 0.6
	if place.car:
		_stand_car()
	else:
		flames[1].warmth = 0.8
	light.position = place.middle + Vector3(place.out.x, 0.3, place.out.y) * 1.8
	light.visible = true
	voice.position = place.middle
	voice.play()
	plume.position = Vector3(place.middle.x, place.top + 1.0, place.middle.z)
	plume.restart()
	_show()


func clear() -> void:
	for flame in flames:
		for part: Node in [flame.fire, flame.smoke, flame.steam]:
			part.queue_free()
	flames.clear()
	if wreck:
		wreck.queue_free()
		solid.queue_free()
	wreck = null
	solid = null
	place = null
	light.visible = false
	plume.emitting = false
	voice.stop()
	for look in walls:
		look.set_shader_parameter("fire_count", 0)


## How strongly it all burns, 0 to 1.
func strength() -> float:
	var sum := 0.0
	for flame in flames:
		sum += flame.heat
	return sum / maxi(flames.size(), 1)


func burning() -> int:
	return flames.filter(func(f: Flame) -> bool: return f.heat > 0).size()


func is_out() -> bool:
	return place != null and burning() == 0


## A step of the fire's life.
func update(dt: float) -> void:
	if place == null:
		return
	for i in flames.size():
		var flame := flames[i]
		flame.wet = maxf(0, flame.wet - dt)
		if flame.heat > 0:
			flame.heat = minf(1, flame.heat + GROWS * dt * (0.4 if flame.wet > 0 else 1.0))
			flame.burnt = minf(1, flame.burnt + flame.heat * dt * 0.12)
		elif flame.wet == 0:
			for j in flames.size():
				var off := place.seats[i].at.distance_to(place.seats[j].at)
				if flames[j].heat > 0.35 and off < 4.6:
					flame.warmth += SPREADS * flames[j].heat * dt * (1.4 if place.seats[i].at.y > place.seats[j].at.y + 1 else 1.0)
			if flame.warmth >= 1:
				flame.heat = 0.12
				flame.out = false
	damage = minf(1, damage + strength() * dt / slowly)


## Water lands at a point. Returns the strength of what it struck there, 0 for nothing alight.
func soak(at: Vector3, dt: float) -> float:
	var struck := 0.0
	for i in flames.size():
		var flame := flames[i]
		var off := at.distance_to(place.seats[i].at)
		var good := clampf((NEAR - off) / (NEAR * 0.65), 0, 1)
		if good <= 0:
			continue
		flame.warmth = maxf(0, flame.warmth - good * dt)
		flame.wet = maxf(flame.wet, WET_FOR * good)
		if flame.heat > 0:
			struck = maxf(struck, flame.heat * good)
			flame.steaming = 0.5
			flame.heat = maxf(0, flame.heat - COOLS * good * dt)
			if flame.heat < 0.02:
				flame.heat = 0
				flame.warmth = 0
				flame.out = true
				flame.steaming = 4.0
	return struck


func _process(dt: float) -> void:
	time += dt
	if place:
		for flame in flames:
			flame.steaming -= dt
		_show()


func _show() -> void:
	var fires := PackedVector4Array()
	var burnt := PackedFloat32Array()
	var sum := 0.0
	for i in flames.size():
		var flame := flames[i]
		var seat := place.seats[i]
		sum += flame.heat
		fires.append(Vector4(seat.at.x, seat.at.y, seat.at.z, flame.heat))
		burnt.append(flame.burnt)
		flame.fire.emitting = flame.heat > 0
		flame.fire.amount_ratio = clampf((0.25 + 0.75 * flame.heat) * share, 0.05, 1)
		flame.fire.scale = Vector3.ONE * (0.45 + 0.75 * flame.heat) * seat.size
		flame.smoke.emitting = flame.heat > 0
		flame.smoke.amount_ratio = clampf((0.2 + 0.8 * flame.heat) * share, 0.05, 1)
		flame.steam.emitting = flame.steaming > 0
	plume.emitting = sum > 0.3
	plume.amount_ratio = clampf(sum / 3, 0.2, 1) * share
	light.light_energy = 5.5 * sqrt(sum) * (0.8 + 0.2 * sin(time * 11.3) * sin(time * 7.1) + 0.12 * sin(time * 23.0))
	voice.volume_linear = clampf(0.25 + sum * 0.25, 0, 1) if sum > 0 else 0.0
	if place.car:
		# Bare, burnt metal where the paint was.
		var black := 0.0
		for flame in flames:
			black += flame.burnt / flames.size()
		body.set_instance_shader_parameter("burnt", black)
		return
	fires.resize(8)
	burnt.resize(8)
	for look in walls:
		look.set_shader_parameter("fire_count", flames.size())
		look.set_shader_parameter("fires", fires)
		look.set_shader_parameter("burnt", burnt)


## A car of the everyday sort, standing where it was left.
func _stand_car() -> void:
	var it := place.car
	wreck = Node3D.new()
	wreck.transform = Terrain.stance(it.pos, it.heading, it.y, it.half * 0.62, 0.8)
	for part: String in ["body", "wheels"]:
		var mesh := MeshInstance3D.new()
		mesh.mesh = load("res://assets/built/%s_%s.res" % [it.kind.name, part])
		mesh.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		if part == "body":
			body = mesh
			var look: ShaderMaterial = mesh.mesh.surface_get_material(0).duplicate()
			look.shader = load("res://shaders/burning_car.gdshader")
			look.set_shader_parameter("paint", paint)
			mesh.material_override = look
		wreck.add_child(mesh)
	add_child(wreck)
	# It is as solid as the walls, which stand on the flat plan of the map.
	solid = StaticBody3D.new()
	solid.collision_layer = Walls.THINGS
	solid.collision_mask = 0
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = Vector3(it.wide * 2, 4, it.half * 2)
	solid.add_child(shape)
	solid.position = Vector3(it.pos.x, 1, it.pos.y)
	solid.rotation.y = it.heading
	add_child(solid)


## Whether the way from one point to the next goes into the burning car, and where.
func meets_car(from: Vector3, to: Vector3) -> Variant:
	if place == null or place.car == null:
		return null
	var there := wreck.transform.affine_inverse()
	var it := place.car
	var box := AABB(Vector3(-it.wide, 0.15, -it.half), Vector3(it.wide * 2, it.kind.high - 0.15, it.half * 2))
	var hit: Variant = box.intersects_segment(there * from, there * to)
	return wreck.transform * (hit as Vector3) if hit != null else null


func _dress(flame: Flame, seat: FirePlace.Seat) -> void:
	var flat := Vector3(seat.out.x, 0, seat.out.z)
	var facing := Basis.looking_at(-flat.normalized(), Vector3.UP) if flat.length() > 0.1 else Basis.IDENTITY # z is outwards
	var window := place.car == null
	flame.fire = _cloud(30, 0.95, Vector3(0.42, 0.45, 0.06) if window else Vector3(0.5, 0.05, 0.35), "flame")
	var rise: ParticleProcessMaterial = flame.fire.process_material
	rise.direction = Vector3(0, 1, 0.55 if window else 0.0)
	rise.spread = 14
	rise.initial_velocity_min = 0.7
	rise.initial_velocity_max = 1.9
	rise.gravity = Vector3(0, 2.2, 0)
	rise.scale_min = 0.9
	rise.scale_max = 2.0
	rise.scale_curve = _curve([Vector2(0, 0.55), Vector2(0.3, 1), Vector2(1, 0.6)])
	flame.smoke = _cloud(34, 6.5, Vector3(0.45, 0.2, 0.2), "smoke")
	rise = flame.smoke.process_material
	rise.direction = Vector3(0, 1, 0.35)
	rise.spread = 12
	rise.initial_velocity_min = 1.6
	rise.initial_velocity_max = 2.8
	rise.gravity = Vector3(0.28, 0.25, 0.12) # the wind takes it
	rise.damping_min = 0.1
	rise.damping_max = 0.3
	rise.scale_min = 4.5
	rise.scale_max = 8.0
	rise.scale_curve = _curve([Vector2(0, 0.13), Vector2(0.35, 0.5), Vector2(1, 1)])
	rise.color_ramp = _fade([0, 0.05, 0.4, 1], [0, 0.75, 0.55, 0])
	var look := (flame.smoke.draw_pass_1 as QuadMesh).material as ShaderMaterial
	look.set_shader_parameter("colour", Color(0.14, 0.135, 0.14))
	look.set_shader_parameter("glow", 0.6)
	look.set_shader_parameter("thick", 0.62)
	flame.steam = steam_cloud()
	for part: GPUParticles3D in [flame.fire, flame.smoke, flame.steam]:
		part.transform = Transform3D(facing, seat.at + (seat.out * 0.12 if window else Vector3.ZERO))
		add_child(part)
	flame.smoke.position.y += 0.9


## White steam where water meets fire.
static func steam_cloud() -> GPUParticles3D:
	var made := _cloud(26, 2.6, Vector3(0.5, 0.4, 0.1), "smoke")
	var rise: ParticleProcessMaterial = made.process_material
	rise.direction = Vector3(0, 0.8, 1)
	rise.spread = 35
	rise.initial_velocity_min = 0.8
	rise.initial_velocity_max = 2.4
	rise.gravity = Vector3(0.2, 0.9, 0.1)
	rise.damping_min = 0.4
	rise.damping_max = 0.9
	rise.scale_min = 1.6
	rise.scale_max = 3.4
	rise.scale_curve = _curve([Vector2(0, 0.25), Vector2(1, 1)])
	rise.color_ramp = _fade([0, 0.1, 1], [0, 0.55, 0])
	var look := (made.draw_pass_1 as QuadMesh).material as ShaderMaterial
	look.set_shader_parameter("colour", Color(0.72, 0.72, 0.74))
	look.set_shader_parameter("thick", 0.5)
	return made


static func _cloud(many: int, seconds: float, box: Vector3, shader: String) -> GPUParticles3D:
	var made := GPUParticles3D.new()
	made.amount = many
	made.lifetime = seconds
	made.randomness = 0.4
	made.local_coords = false
	made.emitting = false
	made.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	made.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	made.visibility_aabb = AABB(Vector3(-12, -4, -12), Vector3(24, 34, 24))
	var fly := ParticleProcessMaterial.new()
	fly.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	fly.emission_box_extents = box
	fly.angle_min = -180
	fly.angle_max = 180
	made.process_material = fly
	var card := QuadMesh.new()
	var look := ShaderMaterial.new()
	look.shader = load("res://shaders/%s.gdshader" % shader)
	look.render_priority = 71 if shader == "flame" else 70
	card.material = look
	made.draw_pass_1 = card
	return made


static func _curve(points: Array) -> CurveTexture:
	var made := CurveTexture.new()
	made.curve = Curve.new()
	for p: Vector2 in points:
		made.curve.add_point(p)
	return made


static func _fade(at: Array, alpha: Array) -> GradientTexture1D:
	var made := GradientTexture1D.new()
	made.gradient = Gradient.new()
	made.gradient.offsets = PackedFloat32Array(at)
	var colours := PackedColorArray()
	for a: float in alpha:
		colours.append(Color(1, 1, 1, a))
	made.gradient.colors = colours
	return made
