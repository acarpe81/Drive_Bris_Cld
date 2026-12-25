class_name HelicopterModel
extends Node3D
## The helicopter itself, shaped like the light twin that British police forces fly: four blades, and a tail
## rotor inside the fin. Like the cars, it has no maker's name and belongs to nobody real. The nose points to -z
## and the skids stand on y = 0.

const SEARCHLIGHT := Vector3(0.95, 0.35, -0.6)
const ROTOR_AT := Vector3(0, 3.25, 0)
const ROTOR := 5.1 # metres, radius
const FIN_AT := Vector3(0, 2.05, 5.45)
const TURNS := 6.67 # of the rotor each second, as in the sound

## Cuts through the body from nose to tail: where along it, the middle's height, half the width, and how far it
## reaches up and down from the middle.
const CABIN := [
	[-3.05, 1.12, 0.03, 0.03, 0.03], [-2.98, 1.12, 0.26, 0.17, 0.17], [-2.8, 1.14, 0.45, 0.32, 0.31], [-2.5, 1.17, 0.61, 0.52, 0.45],
	[-2.1, 1.22, 0.71, 0.76, 0.57], [-1.6, 1.28, 0.77, 0.94, 0.68], [-1.0, 1.33, 0.8, 1.0, 0.76], [0.0, 1.36, 0.8, 1.0, 0.79],
	[0.9, 1.4, 0.78, 0.96, 0.76], [1.5, 1.52, 0.68, 0.82, 0.66], [2.1, 1.74, 0.5, 0.58, 0.48], [2.7, 1.9, 0.33, 0.38, 0.33],
	[3.4, 1.97, 0.25, 0.28, 0.26], [4.4, 2.0, 0.21, 0.22, 0.22], [5.0, 2.03, 0.17, 0.2, 0.2],
]
const ENGINES := [
	[-0.95, 2.3, 0.1, 0.03, 0.2], [-0.75, 2.33, 0.36, 0.2, 0.25], [-0.2, 2.35, 0.52, 0.42, 0.3], [0.7, 2.35, 0.56, 0.42, 0.35],
	[1.5, 2.3, 0.48, 0.34, 0.4], [2.0, 2.25, 0.34, 0.2, 0.35], [2.2, 2.22, 0.2, 0.08, 0.3],
]

var rotor := MeshInstance3D.new()
var tail_rotor := MeshInstance3D.new()
var beacon: StandardMaterial3D # red, slow
var strobe: StandardMaterial3D # white, a double flash


func _init() -> void:
	var paint := ShaderMaterial.new()
	paint.shader = load("res://shaders/helicopter.gdshader")
	_add(_loft(CABIN, 2.6), paint)
	_add(_loft(ENGINES, 2.6), paint)
	_add(_fin(), paint)
	var dark := _plain(Color(0.035, 0.037, 0.04), 0.5)
	for side in [-1, 1]:
		_add(_box(Vector3(0.07, 0.62, 0.62)), paint, Vector3(side * 1.25, 2.02, 4.35)) # end plates of the tailplane
		_rod(Vector3(side * 1.0, 0.06, -1.75), Vector3(side * 1.0, 0.06, 1.35), 0.05, dark) # skids
		_rod(Vector3(side * 1.0, 0.06, -1.75), Vector3(side * 1.0, 0.3, -2.1), 0.05, dark)
		for z: float in [-1.15, 0.75]:
			_rod(Vector3(side * 1.0, 0.06, z), Vector3(side * 0.45, 0.66, z), 0.045, dark)
		_rod(Vector3(side * 0.3, 2.42, 1.75), Vector3(side * 0.42, 2.5, 2.45), 0.13, dark) # exhausts
	_add(_box(Vector3(2.5, 0.05, 0.42)), paint, Vector3(0, 2.02, 4.35))
	_rod(Vector3(0, 2.6, 0), ROTOR_AT, 0.11, dark)

	# The camera under the nose, and the searchlight on its arm.
	var ball := SphereMesh.new()
	ball.radius = 0.24
	ball.height = 0.48
	_add(ball, dark, Vector3(0, 0.5, -2.05))
	_rod(Vector3(0.6, 0.75, -0.6), SEARCHLIGHT, 0.05, dark)
	_rod(SEARCHLIGHT + Vector3(0, 0.22, 0), SEARCHLIGHT + Vector3(0, -0.06, 0), 0.2, dark)

	rotor = _disc(ROTOR, 4.0)
	rotor.position = ROTOR_AT
	tail_rotor = _disc(0.52, 10.0)
	tail_rotor.position = FIN_AT
	tail_rotor.rotation.z = PI / 2

	_lamp(Color(1, 0.03, 0.02), 14, Vector3(-1.32, 2.05, 4.1))
	_lamp(Color(0.05, 1, 0.25), 9, Vector3(1.32, 2.05, 4.1))
	_lamp(Color(1, 1, 1), 7, Vector3(0, 2.75, 6.25))
	beacon = _lamp(Color(1, 0.04, 0.02), 0, Vector3(0, 0.5, 0.6))
	strobe = _lamp(Color(1, 1, 1), 0, Vector3(0, 3.42, 5.75))
	_word(Vector3(0, 0.545, -0.35), Basis(Vector3.BACK, Vector3.LEFT, Vector3.DOWN), 0.4) # under the belly
	for side in [-1, 1]:
		_word(Vector3(side * 0.84, 1.12, 0.25), Basis(Vector3.UP, side * PI / 2), 0.42)


## Spins the rotors and flashes the lamps.
func turn(dt: float, time: float) -> void:
	rotor.rotation.y = fposmod(rotor.rotation.y + TURNS * TAU * dt, TAU)
	var t := fposmod(time, 1.1)
	strobe.emission_energy_multiplier = 60.0 if t < 0.05 or (t > 0.14 and t < 0.19) else 0.0
	beacon.emission_energy_multiplier = 30.0 * maxf(0, sin(time * TAU * 0.75)) ** 6


func _add(mesh: Mesh, look: Material, at := Vector3.ZERO) -> MeshInstance3D:
	var made := MeshInstance3D.new()
	made.mesh = mesh
	made.material_override = look
	made.position = at
	made.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF # or it would stand in its own light
	made.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	add_child(made)
	return made


func _plain(colour: Color, rough: float) -> StandardMaterial3D:
	var look := StandardMaterial3D.new()
	look.albedo_color = colour
	look.roughness = rough
	return look


func _box(size: Vector3) -> BoxMesh:
	var box := BoxMesh.new()
	box.size = size
	return box


func _rod(from: Vector3, to: Vector3, thick: float, look: Material) -> void:
	var rod := CylinderMesh.new()
	rod.top_radius = thick
	rod.bottom_radius = thick
	rod.height = from.distance_to(to)
	rod.radial_segments = 10
	rod.rings = 1
	var way := (to - from).normalized()
	_add(rod, look, (from + to) / 2).basis = Basis(Quaternion(Vector3.UP, way))


## The blur of a rotor that is going round.
func _disc(radius: float, blades: float) -> MeshInstance3D:
	var plane := PlaneMesh.new()
	plane.size = Vector2.ONE * radius * 2
	var look := ShaderMaterial.new()
	look.shader = load("res://shaders/rotor.gdshader")
	look.set_shader_parameter("blades", blades)
	return _add(plane, look)


func _lamp(colour: Color, energy: float, at: Vector3) -> StandardMaterial3D:
	var look := _plain(colour * 0.3, 0.3)
	look.emission_enabled = true
	look.emission = colour
	look.emission_energy_multiplier = energy
	var bulb := SphereMesh.new()
	bulb.radius = 0.09
	bulb.height = 0.18
	bulb.radial_segments = 12
	bulb.rings = 6
	_add(bulb, look, at)
	return look


func _word(at: Vector3, turned: Basis, tall: float) -> void:
	var word := Label3D.new()
	word.text = "POLICE"
	word.font_size = 128
	word.pixel_size = tall / 92 # the height of a capital
	word.outline_size = 0
	word.shaded = true
	word.modulate = Color(0.9, 0.9, 0.9)
	word.position = at
	word.basis = turned
	word.double_sided = false
	word.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(word)


## A skin over a row of cuts, each a rounded box.
func _loft(cuts: Array, square: float) -> ArrayMesh:
	const ROUND := 40
	const BETWEEN := 5
	var made := SurfaceTool.new()
	made.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rows := (cuts.size() - 1) * BETWEEN + 1
	for row in rows:
		var i := mini(row / BETWEEN, cuts.size() - 2)
		var t := float(row) / BETWEEN - i
		var cut := []
		for k in 5:
			cut.append(cubic_interpolate(cuts[i][k], cuts[i + 1][k], cuts[maxi(i - 1, 0)][k], cuts[mini(i + 2, cuts.size() - 1)][k], t) if k else lerpf(cuts[i][0], cuts[i + 1][0], t))
		for n in ROUND + 1:
			var angle := TAU * n / ROUND
			var x := signf(cos(angle)) * absf(cos(angle)) ** (2 / square)
			var y := signf(sin(angle)) * absf(sin(angle)) ** (2 / square)
			made.add_vertex(Vector3(x * maxf(cut[2], 0.01), cut[1] + y * maxf(cut[3] if y > 0 else cut[4], 0.01), cut[0]))
	for row in rows - 1:
		for n in ROUND:
			var a := row * (ROUND + 1) + n
			var b := a + ROUND + 1
			for v: int in [a, a + 1, b, a + 1, b + 1, b]:
				made.add_index(v)
	made.generate_normals()
	return made.commit()


## The upright fin, with the round hole that the tail rotor turns in.
func _fin() -> ArrayMesh:
	const PARTS := 48
	const THICK := 0.13
	var made := SurfaceTool.new()
	made.begin(Mesh.PRIMITIVE_TRIANGLES)
	made.set_smooth_group(-1)
	var inner := []
	var outer := []
	for n in PARTS + 1:
		var way := Vector2.from_angle(TAU * n / PARTS)
		inner.append(way * 0.54)
		# A ring that runs up into the swept fin and down into a small bumper.
		var reach := 0.74
		reach = maxf(reach, 1.62 * maxf(0, way.dot(Vector2(0.42, 0.907))) ** 14)
		reach = maxf(reach, 1.05 * maxf(0, way.dot(Vector2(0.3, -0.954))) ** 20)
		outer.append(way * reach)
	var at := func(p: Vector2, side: float) -> Vector3: return FIN_AT + Vector3(side * THICK, p.y, p.x)
	for n in PARTS:
		for side: float in [-1, 1]:
			var corners := [at.call(inner[n], side), at.call(outer[n], side), at.call(outer[n + 1], side), at.call(inner[n + 1], side)]
			_square(made, corners, side < 0)
		_square(made, [at.call(outer[n], -1), at.call(outer[n], 1), at.call(outer[n + 1], 1), at.call(outer[n + 1], -1)], true)
		_square(made, [at.call(inner[n], -1), at.call(inner[n], 1), at.call(inner[n + 1], 1), at.call(inner[n + 1], -1)], false)
	made.generate_normals()
	return made.commit()


func _square(made: SurfaceTool, corners: Array, over: bool) -> void:
	for i: int in ([0, 2, 1, 0, 3, 2] if over else [0, 1, 2, 0, 2, 3]):
		made.add_vertex(corners[i])
