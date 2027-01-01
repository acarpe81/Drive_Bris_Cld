class_name Hose
extends Node3D
## The hose along the ground from the fire engine's pump to the firefighter. It is a chain that is dragged along by
## its end, and lies where it is left.

const LINKS := 44
const THICK := 0.036 # half its width, in metres
const SIDES := 6
const SLACK := 2.0 # metres of hose lying about, over what it takes to get there
const LONGEST := 45.0 # metres

var ends := [Vector3.ZERO, Vector3.ZERO] # at the pump, and in the firefighter's hands
var out := 0.0 # metres of it that are off the engine
var nodes := PackedVector2Array()
var mesh := ImmediateMesh.new()


func _init() -> void:
	name = "Hose"
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	var drawn := MeshInstance3D.new()
	drawn.mesh = mesh
	var look := StandardMaterial3D.new()
	look.albedo_color = Color(0.42, 0.10, 0.045)
	look.roughness = 1.0
	look.metallic_specular = 0.1
	drawn.material_override = look
	drawn.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	drawn.custom_aabb = AABB(Vector3(-3000, -50, -3000), Vector3(6000, 300, 6000))
	add_child(drawn)
	hide()


## `ahead` is the way that the firefighter first pulled it.
func begin(pump: Vector3, hand: Vector3) -> void:
	ends = [pump, hand]
	out = pump.distance_to(hand) + SLACK
	nodes.clear()
	var a := Vector2(pump.x, pump.z)
	var b := Vector2(hand.x, hand.z)
	for i in LINKS:
		var t := i / (LINKS - 1.0)
		nodes.append(a.lerp(b, t) + (b - a).orthogonal().normalized() * sin(t * TAU) * 0.6)
	show()


## Pulls it along behind its end.
func drag(hand: Vector3) -> void:
	ends[1] = hand
	var a := Vector2(ends[0].x, ends[0].z)
	var b := Vector2(hand.x, hand.z)
	out = maxf(out, minf(a.distance_to(b) + SLACK, LONGEST + SLACK))
	var link := out / (LINKS - 1)
	nodes[0] = a
	nodes[LINKS - 1] = b
	# Each link can be slack, but never longer than it is. The far end pulls the near one.
	for turn in 6:
		for i in range(LINKS - 2, 0, -1):
			nodes[i] = _within(nodes[i], nodes[i + 1], link)
		for i in range(1, LINKS - 1):
			nodes[i] = _within(nodes[i], nodes[i - 1], link)
	# A stiff hose has no sharp corners.
	for i in range(1, LINKS - 1):
		var between := (nodes[i - 1] + nodes[i + 1]) / 2
		if between.distance_to(nodes[i]) > link * 0.22:
			nodes[i] = nodes[i].lerp(between, 0.25)


static func _within(at: Vector2, of: Vector2, link: float) -> Vector2:
	var off := at - of
	return at if off.length_squared() <= link * link else of + off.normalized() * link


func show_hose() -> void:
	if not visible:
		return
	var points := PackedVector3Array()
	var link := out / (LINKS - 1)
	for i in LINKS:
		var at := nodes[i]
		var y := Terrain.surface(at, ends[1].y - 1) + THICK
		# Up to the pump at one end, and to the hands at the other.
		var from_pump := i * link
		var to_hand := (LINKS - 1 - i) * link
		y = maxf(lerpf(y, ends[0].y, smoothstep(2.4, 0.0, from_pump) ** 2.0), lerpf(y, ends[1].y, smoothstep(3.2, 0.0, to_hand) ** 2.0))
		points.append(Vector3(at.x, y, at.y))
	points[0] = ends[0]
	points[LINKS - 1] = ends[1]
	mesh.clear_surfaces()
	mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	var last: Array[Vector3] = []
	var last_out: Array[Vector3] = []
	for i in LINKS:
		var way := (points[mini(i + 1, LINKS - 1)] - points[maxi(i - 1, 0)]).normalized()
		if way == Vector3.ZERO:
			way = Vector3.RIGHT
		var right := way.cross(Vector3.UP if absf(way.y) < 0.95 else Vector3.RIGHT).normalized()
		var up := right.cross(way)
		var ring: Array[Vector3] = []
		var outwards: Array[Vector3] = []
		for n in SIDES:
			var turn := TAU * n / SIDES
			var off := right * cos(turn) + up * sin(turn)
			outwards.append(off)
			ring.append(points[i] + off * THICK)
		if i > 0:
			for n in SIDES:
				var m := (n + 1) % SIDES
				for corner: Array in [[last, last_out, n], [ring, outwards, n], [ring, outwards, m], [last, last_out, n], [ring, outwards, m], [last, last_out, m]]:
					mesh.surface_set_normal(corner[1][corner[2]])
					mesh.surface_add_vertex(corner[0][corner[2]])
		last = ring
		last_out = outwards
	mesh.surface_end()
