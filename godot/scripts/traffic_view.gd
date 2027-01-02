class_name TrafficView
extends Node3D
## Draws the traffic: all cars of a kind together, and real headlights on the nearest ones.

const BEAMS := 10
const BEAM_REACH := 95.0

var traffic: Traffic
var paints: Dictionary
var sets := {} # kind to its MultiMeshes, by part
var beams: Array[SpotLight3D] = []
var lit: Array[TrafficCar] = [] # the car each beam belongs to, or null


func _init(of: Traffic, colours: Dictionary) -> void:
	traffic = of
	paints = colours
	name = "Traffic"
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF


func _ready() -> void:
	var looks := {}
	for kind: Dictionary in Traffic.KINDS:
		var parts := {}
		for part in ["body", "wheels", "head", "tail", "sign"]:
			var path := "res://assets/built/%s_%s.res" % [kind.name, part]
			if not ResourceLoader.exists(path):
				continue
			var many := MultiMesh.new()
			many.transform_format = MultiMesh.TRANSFORM_3D
			many.use_colors = part != "wheels"
			many.use_custom_data = part != "wheels"
			many.mesh = load(path)
			many.instance_count = traffic.count
			if part != "wheels":
				# Lamps of all kinds share a material, but each kind has a size of its own.
				var look: ShaderMaterial = many.mesh.surface_get_material(0).duplicate()
				Crumple.new(kind.half, kind.wide, kind.high, kind.folds).dress(look)
				looks[many] = look
			many.visible_instance_count = 0
			var node := MultiMeshInstance3D.new()
			node.name = "%s_%s" % [kind.name, part]
			node.multimesh = many
			node.material_override = looks.get(many)
			node.custom_aabb = AABB(Vector3(-3000, -5, -3000), Vector3(6000, 160, 6000))
			node.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
			if part != "body":
				node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(node)
			parts[part] = many
		sets[kind.name] = parts
	for i in BEAMS:
		var beam := SpotLight3D.new()
		beam.light_color = Color(1, 0.93, 0.8)
		beam.light_energy = 0
		beam.light_specular = 0.35 # or the wet road under them burns out
		beam.light_volumetric_fog_energy = 0.3
		beam.spot_range = 24
		beam.spot_angle = 38
		beam.spot_attenuation = 0.9
		beam.spot_angle_attenuation = 1.4
		add_child(beam)
		beams.append(beam)
	lit.resize(BEAMS)


## `ahead` is the time in seconds since the last physics step.
func show_cars(watcher: Vector2, time: float, ahead: float) -> void:
	var counts := {}
	for car in traffic.cars:
		if car == traffic.wanted:
			continue
		var parts: Dictionary = sets[car.kind.name]
		var i: int = counts.get(car.kind.name, 0)
		counts[car.kind.name] = i + 1
		var at := _place(car, ahead)
		var hazard := car.loose != 0
		var flash := fposmod(time, 0.8) < 0.4
		for part: String in parts:
			var many: MultiMesh = parts[part]
			many.set_instance_transform(i, at)
			if part != "wheels":
				many.set_instance_custom_data(i, Color(car.crumple.layer if car.crumple else 0, 0, 0))
			match part:
				"body":
					var paint: Array = paints[car.kind.name][car.id % 24]
					many.set_instance_color(i, Color(paint[0], paint[1], paint[2]))
					car.paint = Color(paint[0], paint[1], paint[2])
				"head":
					many.set_instance_color(i, Color(7, 6.4, 5.4) if not hazard else Color(6, 2.2, 0.1) if flash else Color(0.1, 0.1, 0.1))
				"tail":
					var red := Color(6.5, 0.16, 0.1) if car.braking else Color(1.5, 0.05, 0.03)
					many.set_instance_color(i, red if not hazard else Color(6, 2.2, 0.1) if flash else Color(0.12, 0.01, 0.01))
				"sign":
					many.set_instance_color(i, Color(2.6, 1.7, 0.6))
	for kind: String in sets:
		for many: MultiMesh in sets[kind].values():
			many.visible_instance_count = counts.get(kind, 0)
	_move_beams(watcher, ahead)


func _place(car: TrafficCar, ahead: float) -> Transform3D:
	var at := car.pos + car.velocity * ahead
	return Terrain.stance(at, car.heading + car.yaw_rate * ahead, car.y, car.half * 0.62, 0.8)


func _move_beams(watcher: Vector2, ahead: float) -> void:
	var near: Array[TrafficCar] = traffic.cars.filter(func(car: TrafficCar) -> bool:
		return car.loose == 0 and car != traffic.wanted and car.pos.distance_squared_to(watcher) < BEAM_REACH * BEAM_REACH)
	near.sort_custom(func(a: TrafficCar, b: TrafficCar) -> bool:
		return a.pos.distance_squared_to(watcher) < b.pos.distance_squared_to(watcher))
	near.resize(mini(near.size(), BEAMS))
	for i in BEAMS:
		if lit[i] and lit[i] not in near:
			lit[i] = null
	for car in near:
		if car not in lit:
			lit[lit.find(null)] = car
	for i in BEAMS:
		var car := lit[i]
		beams[i].visible = car != null
		if car:
			beams[i].transform = _place(car, ahead) * Transform3D(Basis(Vector3.RIGHT, -0.16), Vector3(0, 0.75, -car.half - 0.1))
			beams[i].light_energy = 3 * clampf((BEAM_REACH - car.pos.distance_to(watcher)) / 25, 0, 1)
