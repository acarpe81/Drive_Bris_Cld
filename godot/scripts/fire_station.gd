class_name FireStation
extends Node3D
## A fire station with bays that a fire engine really drives out of. It stands on the outline that the map has for the
## real one, with a front, doors and a hall made here. Temple's looks after photographs: red brick, grey doors, and
## narrow windows in pairs, with a corner clad in dark grey. Southmead's has the same look, without knowing the real one.

const HIGH := 8.2 # metres to the roof
const BAY := 4.2 # width of a doorway, and its height
const DOOR := 4.3
const PIER := 0.6 # between two doorways
const MOST_BAYS := 4
const THICK := 0.35
const OPENS_IN := 3.2 # seconds
const APRON := 9.0
const RED := Color(0.42, 0.018, 0.014)

var title := ""
var outline := PackedVector2Array()
var front := [Vector2.ZERO, Vector2.ZERO] # the ends of the wall with the doors
var out := Vector2.ZERO # from it towards the street
var along := Vector2.ZERO
var floor_y := 0.0
var bays := 1
var ours := 0 # the bay that the engine stands in
var deep := 13.0 # metres that the hall goes back
var shut: StaticBody3D # our door, while it is down
var doors: Array[Node3D] = []
var opened := 0.0 # 0 to 1
var lamps: Array[Light3D] = []
var voice := AudioStreamPlayer3D.new()
var bell := AudioStreamPlayer3D.new()
var opening := false
var sheets := {} # material name to SurfaceTool


## Builds those that the map has a place for. They are part of the town, whatever game is played.
static func raise(street: Dictionary, roads: RoadNetwork, parent: Node) -> Array[FireStation]:
	var made: Array[FireStation] = []
	for real: Dictionary in street.get("stations", []):
		made.append(FireStation.new(real.name, real.outer, street, roads))
		parent.add_child(made[-1])
	return made


func _init(called: String, ring: Array, street: Dictionary, roads: RoadNetwork) -> void:
	title = called
	name = called.replace(" ", "")
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	for p: Array in ring:
		outline.append(Vector2(p[0], p[1]))
	if outline[0].is_equal_approx(outline[-1]):
		outline.remove_at(outline.size() - 1)
	for i in range(outline.size() - 1, -1, -1): # a corner in the middle of a straight wall is none
		var before := outline[i - 1]
		var after := outline[(i + 1) % outline.size()]
		if Geometry2D.get_closest_point_to_segment(outline[i], before, after).distance_to(outline[i]) < 0.08:
			outline.remove_at(i)
	if not Geometry2D.is_polygon_clockwise(outline):
		outline.reverse()
	_choose_front(street, roads)
	var middle: Vector2 = (front[0] + front[1]) / 2
	floor_y = Terrain.ground(middle)
	_measure_hall()
	_build()


## The wall that a fire engine gets out of most easily: long, and with nothing between it and a street nearby.
func _choose_front(street: Dictionary, roads: RoadNetwork) -> void:
	var best := -INF
	var lines: Array[PackedVector2Array] = [] # walls round about
	for wall: Dictionary in street.walls:
		if outline[0].distance_to(Vector2(wall.outer[0][0], wall.outer[0][1])) < 130:
			for i in wall.outer.size():
				var p: Array = wall.outer[i]
				var q: Array = wall.outer[(i + 1) % wall.outer.size()]
				lines.append(PackedVector2Array([Vector2(p[0], p[1]), Vector2(q[0], q[1])]))
	var open_ground := func(from: Vector2, to: Vector2) -> bool:
		return not lines.any(func(l: PackedVector2Array) -> bool: return Geometry2D.segment_intersects_segment(from, to, l[0], l[1]) != null)
	for i in outline.size():
		var a := outline[i]
		var b := outline[(i + 1) % outline.size()]
		var long := a.distance_to(b)
		if long < BAY + PIER * 2:
			continue
		var facing := (b - a).orthogonal() / long
		if Geometry2D.is_point_in_polygon((a + b) / 2 + facing * 0.3, outline):
			facing = -facing
		var middle := (a + b) / 2
		var stand := middle + facing * 9
		var road := _nearest_road(stand, roads)
		var worth := minf(long, 20.0) - road.distance_to(stand) * 1.2
		var back := 4.0
		var roomy := func(share: float, far: float) -> bool: return Geometry2D.is_point_in_polygon(a.lerp(b, share) - facing * far, outline)
		while back < 13 and roomy.call(0.2, back) and roomy.call(0.5, back) and roomy.call(0.8, back):
			back += 1
		worth += back * 3 # room for an engine behind the doors
		if not open_ground.call(middle + facing * 1.0, middle + facing * 11):
			worth -= 40
		if not open_ground.call(stand, road):
			worth -= 25
		if worth > best:
			best = worth
			front = [a, b]
			out = facing
	along = (front[1] - front[0]).normalized()
	bays = clampi(int((front[0].distance_to(front[1]) - PIER) / (BAY + PIER)), 1, MOST_BAYS)
	ours = bays / 2


static func _nearest_road(at: Vector2, roads: RoadNetwork) -> Vector2:
	var best := Vector2.INF
	for i in roads.starts.size():
		if roads.for_route[i]:
			var p := Geometry2D.get_closest_point_to_segment(at, roads.nodes[roads.starts[i]], roads.nodes[roads.ends[i]])
			if best == Vector2.INF or p.distance_squared_to(at) < best.distance_squared_to(at):
				best = p
	return best


## The hall goes back as far as the building does behind all its doors.
func _measure_hall() -> void:
	deep = 14.0
	for bay in bays:
		for side: float in [-0.5, 0.5]:
			var at := _doorway(bay) + along * side * (BAY + PIER * 1.6)
			var far := 4.0
			while far < deep and Geometry2D.is_point_in_polygon(at - out * (far + 0.6), outline):
				far += 0.5
			deep = minf(deep, maxf(far, 9.6))


## The middle of a doorway, on the ground plan.
func _doorway(bay: int) -> Vector2:
	var middle: Vector2 = (front[0] + front[1]) / 2
	return middle + along * (bay - (bays - 1) / 2.0) * (BAY + PIER)


## Where the engine stands, and which way it points.
func berth() -> Dictionary:
	return {"at": _doorway(ours) - out * 5.2, "heading": CarState.heading_to(Vector2.ZERO, out)}


func inside(at: Vector2) -> bool:
	return (at - _doorway(ours)).dot(out) < 4.2 and at.distance_to(_doorway(ours)) < 16


## Shuts the doors at once.
func close() -> void:
	opening = false
	opened = 0
	_move_door()


func open() -> void:
	opening = true
	voice.play()


func ring() -> void:
	bell.play()


func _process(dt: float) -> void:
	if opening and opened < 1:
		opened = minf(1, opened + dt / OPENS_IN)
		if opened == 1:
			voice.stop()
		_move_door()


func _move_door() -> void:
	doors[ours].position.y = opened * (DOOR - 0.15)
	shut.collision_layer = Walls.HOUSES if opened < 0.9 else 0


func _at(p: Vector2, y: float) -> Vector3:
	return Vector3(p.x, floor_y + y, p.y)


func _sheet(what: String) -> SurfaceTool:
	if not sheets.has(what):
		var made := SurfaceTool.new()
		made.begin(Mesh.PRIMITIVE_TRIANGLES)
		sheets[what] = made
	return sheets[what]


## A four-sided piece. Its picture is measured in metres.
func _quad(what: String, a: Vector3, b: Vector3, c: Vector3, d: Vector3, facing: Vector3) -> void:
	var sheet := _sheet(what)
	var u := (b - a).normalized()
	var v := (d - a - u * (d - a).dot(u)).normalized()
	var corners := [a, b, c, d]
	var order := [0, 1, 2, 0, 2, 3]
	if (b - a).cross(c - a).dot(facing) > 0: # the engine draws what winds clockwise
		order = [0, 2, 1, 0, 3, 2]
	for i: int in order:
		var p: Vector3 = corners[i]
		sheet.set_normal(facing)
		sheet.set_uv(Vector2((p - a).dot(u), -(p - a).dot(v)))
		sheet.add_vertex(p)


## An upright piece of wall between two places, facing one way.
func _wall(what: String, a: Vector2, b: Vector2, low: float, high: float, facing: Vector2) -> void:
	_quad(what, _at(a, low), _at(b, low), _at(b, high), _at(a, high), Vector3(facing.x, 0, facing.y))


## A box that stands on the plan: its middle, half its size along and across the front, and its heights.
func _box(what: String, middle: Vector2, half: Vector2, low: float, high: float) -> void:
	var p := [middle - along * half.x - out * half.y, middle + along * half.x - out * half.y, middle + along * half.x + out * half.y, middle - along * half.x + out * half.y]
	for i: int in 4:
		var facing: Vector2 = [-out, along, out, -along][i]
		_wall(what, p[i], p[(i + 1) % 4], low, high, facing)
	_quad(what, _at(p[0], high), _at(p[1], high), _at(p[2], high), _at(p[3], high), Vector3.UP)
	_quad(what, _at(p[0], low), _at(p[1], low), _at(p[2], low), _at(p[3], low), Vector3.DOWN)


## A floor that lies on the ground, whatever its slope.
func _drape(what: String, from: Vector2, side: Vector2, away: Vector2, lift: float) -> void:
	var m := ceili(side.length() / 1.5)
	var n := ceili(away.length() / 1.5)
	for i in m:
		for j in n:
			var c: Array[Vector3] = []
			for step: Vector2 in [Vector2(i, j), Vector2(i + 1, j), Vector2(i + 1, j + 1), Vector2(i, j + 1)]:
				var p := from + side * step.x / m + away * step.y / n
				c.append(Vector3(p.x, Terrain.ground(p) + lift, p.y))
			_quad(what, c[0], c[1], c[2], c[3], Vector3.UP)


func _build() -> void:
	var bottom := -0.5
	for p in outline:
		bottom = minf(bottom, Terrain.ground(p) - floor_y - 0.4)
	var faces := PackedVector3Array() # what is solid, on the flat plan
	var solid := func(a: Vector2, b: Vector2) -> void: Walls._upright(faces, [a.x, a.y], [b.x, b.y])
	# The next wall round the corner from the first door is clad in metal, with tall panes.
	var corner := outline.find(front[0]) - 1
	while outline[corner].distance_to(outline[corner + 1]) < 4:
		corner -= 1
	corner = posmod(corner, outline.size())
	for i in outline.size():
		var a := outline[i]
		var b := outline[(i + 1) % outline.size()]
		var facing := (b - a).orthogonal().normalized()
		if Geometry2D.is_point_in_polygon((a + b) / 2 + facing * 0.3, outline):
			facing = -facing
		if a == front[0] and b == front[1]:
			continue
		var clad := i == corner
		_wall("seams" if clad else "brick", a, b, bottom, HIGH, facing)
		_coping(a, b, facing)
		if clad:
			_big_panes(a, b, facing)
		else:
			_windows(a, b, facing)
		solid.call(a, b)
	_build_front(bottom, solid)
	_build_hall(solid)
	# The roof, with a low edge round it.
	for point in Geometry2D.triangulate_polygon(outline):
		var sheet := _sheet("roof")
		sheet.set_normal(Vector3.UP)
		sheet.set_uv(outline[point])
		sheet.add_vertex(_at(outline[point], HIGH - 0.35))
	Walls._solid(self, "Station", Walls.HOUSES, faces)
	var door_faces := PackedVector3Array()
	var from := _doorway(ours) - along * BAY / 2
	Walls._upright(door_faces, [from.x, from.y], [from.x + along.x * BAY, from.y + along.y * BAY])
	shut = Walls._solid(self, "Door", Walls.HOUSES, door_faces)
	for bay in bays:
		doors.append(_make_door(bay))
	for what: String in sheets:
		var mesh := MeshInstance3D.new()
		mesh.name = what.capitalize()
		sheets[what].generate_tangents()
		mesh.mesh = sheets[what].commit()
		mesh.material_override = _look(what)
		add_child(mesh)
	sheets.clear()
	_add_words()
	_add_lamps()
	var door := _doorway(ours)
	for player: Array in [[voice, "shutter", 9.0, 0.7], [bell, "alarm", 13.0, 0.8]]:
		player[0].stream = load(Sounds.FOLDER + player[1] + ".res")
		player[0].unit_size = player[2]
		player[0].volume_linear = player[3]
		player[0].max_distance = 140
		player[0].position = _at(door, 3.5)
		add_child(player[0])


## The grey metal edge along the top of a wall.
func _coping(a: Vector2, b: Vector2, facing: Vector2) -> void:
	_wall("cladding", a + facing * 0.05, b + facing * 0.05, HIGH - 0.22, HIGH + 0.03, facing)
	_quad("cladding", _at(a, HIGH - 0.22), _at(b, HIGH - 0.22), _at(b + facing * 0.05, HIGH - 0.22), _at(a + facing * 0.05, HIGH - 0.22), Vector3.DOWN)


## A window in a dark frame.
func _pane(middle: Vector2, way: Vector2, facing: Vector2, half: float, low: float, high: float, lit: bool) -> void:
	_wall("frame", middle - way * (half + 0.06) + facing * 0.03, middle + way * (half + 0.06) + facing * 0.03, low - 0.06, high + 0.06, facing)
	_wall("lit" if lit else "glass", middle - way * half + facing * 0.04, middle + way * half + facing * 0.04, low, high, facing)


## Narrow upright windows, two by two.
func _windows(a: Vector2, b: Vector2, facing: Vector2, floors := [1.1, 5.5]) -> void:
	var long := a.distance_to(b)
	var way := (b - a) / long
	var many := int((long - 1.2) / 3.6)
	for i in many:
		var middle := a + way * (long / 2 + (i - (many - 1) / 2.0) * 3.6)
		for sill: float in floors:
			for side: float in [-0.62, 0.62]:
				_pane(middle + way * side, way, facing, 0.31, sill, sill + 1.75, (i * 7 + int(sill)) % 3 == 0)


func _big_panes(a: Vector2, b: Vector2, facing: Vector2) -> void:
	var long := a.distance_to(b)
	var way := (b - a) / long
	var many := int((long - 1.6) / 1.5)
	for i in many:
		for row: Array in [[0.5, 2.9], [4.0, 5.5], [5.65, 7.3]]:
			_pane(a + way * (long / 2 + (i - (many - 1) / 2.0) * 1.5), way, facing, 0.66, row[0], row[1], (i + int(row[0])) % 4 == 1)


func _build_front(bottom: float, solid: Callable) -> void:
	var a: Vector2 = front[0]
	var b: Vector2 = front[1]
	var first := _doorway(0) - along * BAY / 2
	var last := _doorway(bays - 1) + along * BAY / 2
	# Brick at either end, and a pier between each two doors.
	var piers := [[a, first]]
	for bay in bays - 1:
		piers.append([_doorway(bay) + along * BAY / 2, _doorway(bay + 1) - along * BAY / 2])
	piers.append([last, b])
	for pier: Array in piers:
		_wall("brick", pier[0], pier[1], bottom, DOOR + 0.3, out)
		solid.call(pier[0], pier[1])
	for bay in bays:
		var one := _doorway(bay) - along * BAY / 2
		var two := _doorway(bay) + along * BAY / 2
		_wall("brick", one, one - out * THICK, bottom, DOOR, along)
		_wall("brick", two, two - out * THICK, bottom, DOOR, -along)
		_wall("brick", one, two, DOOR, DOOR + 0.3, out)
		_quad("white", _at(one, DOOR), _at(two, DOOR), _at(two - out * THICK, DOOR), _at(one - out * THICK, DOOR), Vector3.DOWN)
		if bay != ours:
			solid.call(one, two)
	_wall("brick", a, b, DOOR + 0.3, HIGH, out)
	_coping(a, b, out)
	_windows(a, b, out, [5.95])


func _build_hall(solid: Callable) -> void:
	var one := _doorway(0) - along * (BAY / 2 + PIER * 0.6) - out * THICK
	var two := _doorway(bays - 1) + along * (BAY / 2 + PIER * 0.6) - out * THICK
	var back := -out * (deep - THICK)
	_wall("inside", one, one + back, -0.4, DOOR + 0.6, along)
	_wall("inside", two, two + back, -0.4, DOOR + 0.6, -along)
	_wall("inside", one + back, two + back, -0.4, DOOR + 0.6, out)
	_wall("inside", one, two, DOOR, DOOR + 0.6, -out)
	_wall("stripe", one + back + out * 0.01, two + back + out * 0.01, 0.9, 1.15, out)
	_quad("inside", _at(one, DOOR + 0.6), _at(two, DOOR + 0.6), _at(two + back, DOOR + 0.6), _at(one + back, DOOR + 0.6), Vector3.DOWN)
	for wall: Array in [[one, one + back], [two, two + back], [one + back, two + back]]:
		solid.call(wall[0], wall[1])
	_drape("floor", one + out * THICK, two - one, back - out * THICK, 0.035)
	# Yellow lines between the bays.
	for bay in bays + 1:
		var line := _doorway(0) + along * ((bay - 0.5) * (BAY + PIER) - 0.06)
		_drape("yellow", line, along * 0.12, back, 0.045)
	# Fire kit on pegs along the back wall: a coat over boots, and a helmet above.
	var wide := one.distance_to(two)
	for i in int((wide - 1) / 0.75):
		var peg := one + back + along * (0.7 + i * 0.75) + out * 0.2
		_box("coat", peg, Vector2(0.24, 0.12), 0.75, 1.55)
		_box("coat", peg, Vector2(0.17, 0.11), 0.28, 0.75)
		_box("boot", peg + out * 0.05, Vector2(0.15, 0.15), 0.0, 0.28)
		_box("helmet", peg + out * 0.04, Vector2(0.13, 0.15), 1.72, 1.9)
	_box("frame", (one + two) / 2 + back + out * 0.25, Vector2(wide / 2 - 0.3, 0.2), 1.64, 1.7)
	# Hoses, rolled up on a rack at the side.
	for i in 5:
		for shelf in 2:
			_box("hose", one + back * 0.55 - out * i * 0.55 + along * 0.4, Vector2(0.26, 0.08), 0.5 + shelf * 0.7, 1.02 + shelf * 0.7)


func _make_door(bay: int) -> Node3D:
	var door := Node3D.new()
	door.name = "Door%d" % bay
	add_child(door)
	var kept := sheets
	sheets = {}
	var one := _doorway(bay) - along * (BAY / 2 + 0.05) - out * 0.27
	var two := _doorway(bay) + along * (BAY / 2 + 0.05) - out * 0.27
	var rows := 8
	for row in rows:
		var low := row * DOOR / rows - (0.35 if row == 0 else 0.0)
		var high := (row + 1) * DOOR / rows - 0.03
		for facing: Vector2 in [out, -out]:
			_wall("door", one, two, low, high, facing)
			if row == 4:
				for pane in 4: # small windows at the height of the eyes
					var middle := one.lerp(two, (pane + 0.5) / 4)
					_wall("frame", middle - along * 0.31 + facing * 0.01, middle + along * 0.31 + facing * 0.01, low + 0.09, high - 0.09, facing)
					_wall("lit", middle - along * 0.27 + facing * 0.015, middle + along * 0.27 + facing * 0.015, low + 0.13, high - 0.13, facing)
			_wall("frame", one - facing * 0.01, two - facing * 0.01, high - 0.02, high + 0.05, facing)
	for what: String in sheets:
		var mesh := MeshInstance3D.new()
		sheets[what].generate_tangents()
		mesh.mesh = sheets[what].commit()
		mesh.material_override = _look(what)
		door.add_child(mesh)
	sheets = kept
	return door


func _look(what: String) -> StandardMaterial3D:
	var look := StandardMaterial3D.new()
	look.roughness = 0.75
	look.metallic_specular = 0.3
	match what:
		"brick":
			_photo(look, "brick", 2.0, Color(0.92, 0.68, 0.57))
		"floor":
			_photo(look, "concrete", 2.7, Color(0.75, 0.75, 0.76))
			look.roughness = 0.45
		"roof":
			look.albedo_color = Color(0.09, 0.09, 0.095)
		"cladding":
			look.albedo_color = Color(0.21, 0.22, 0.235)
			look.roughness = 0.5
		"seams": # sheets of metal with upright ribs
			look.albedo_color = Color(0.25, 0.26, 0.275)
			look.roughness = 0.5
			look.albedo_texture = _ribs()
			look.uv1_scale = Vector3.ONE / 0.45
		"door":
			look.albedo_color = Color(0.24, 0.25, 0.26)
			look.roughness = 0.5
		"silver": # lit from in front, like the letters
			look.albedo_color = Color(0.8, 0.81, 0.82)
			look.emission_enabled = true
			look.emission = Color(0.8, 0.81, 0.82)
			look.emission_energy_multiplier = 0.35
		"white":
			look.albedo_color = Color(0.75, 0.75, 0.73)
		"inside":
			look.albedo_color = Color(0.72, 0.71, 0.66)
		"stripe", "yellow":
			look.albedo_color = Color(0.85, 0.62, 0.06) if what == "yellow" else RED.linear_to_srgb()
		"frame":
			look.albedo_color = Color(0.1, 0.1, 0.105)
			look.roughness = 0.45
		"glass":
			look.albedo_color = Color(0.03, 0.035, 0.045)
			look.roughness = 0.06
			look.metallic_specular = 0.7
		"lit":
			look.albedo_color = Color(0.2, 0.17, 0.12)
			look.emission_enabled = true
			look.emission = Color(1, 0.8, 0.55)
			look.emission_energy_multiplier = 0.55
			look.roughness = 0.1
		"pane":
			look.albedo_color = Color(0.1, 0.12, 0.13, 0.35)
			look.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			look.roughness = 0.08
		"lamp":
			look.albedo_color = Color.WHITE
			look.emission_enabled = true
			look.emission = Color(0.95, 0.97, 1)
			look.emission_energy_multiplier = 5
		"coat":
			look.albedo_color = Color(0.47, 0.39, 0.26)
		"boot":
			look.albedo_color = Color(0.05, 0.05, 0.05)
		"helmet":
			look.albedo_color = Color(0.8, 0.71, 0.12)
			look.roughness = 0.3
		"hose":
			look.albedo_color = Color(0.55, 0.16, 0.08)
	return look


static func _ribs() -> ImageTexture:
	var image := Image.create(32, 4, true, Image.FORMAT_RGB8)
	for x in 32:
		for y in 4:
			image.set_pixel(x, y, Color.WHITE * (0.5 if x == 0 else 1.25 if x == 1 else 1.0))
	image.generate_mipmaps()
	return ImageTexture.create_from_image(image)


## `metres` is how much of a wall the photograph shows.
func _photo(look: StandardMaterial3D, picture: String, metres: float, tint: Color) -> void:
	look.albedo_texture = load("res://photos/%s_colour.webp" % picture)
	look.albedo_color = tint
	look.uv1_scale = Vector3.ONE / metres


## The star of the brigade and its name, in silver letters over the doors.
func _add_words() -> void:
	var basis_ := Basis(Vector3.UP, atan2(out.x, out.y))
	var star := _doorway(ours) - along * 2.55
	if signf(along.dot(Vector2(basis_.x.x, basis_.x.z))) < 0: # it stands to the left of the words
		star = _doorway(ours) + along * 2.55
	var kept := sheets
	sheets = {}
	for disc: Array in [["silver", 0.56, 0.34, 0.06], ["frame", 0.29, 0.29, 0.065], ["silver", 0.24, 0.24, 0.07], ["frame", 0.13, 0.05, 0.075]]:
		var sheet := _sheet(disc[0])
		for i in 16:
			for corner: int in [-1, i + 1, i]:
				var far: float = 0.0 if corner < 0 else disc[1] if corner % 2 == 0 else disc[2]
				sheet.set_normal(basis_.z)
				sheet.set_uv(Vector2.ZERO)
				sheet.add_vertex(_at(star + out * disc[3], DOOR + 0.92) + basis_ * Vector3(sin(corner * PI / 8), cos(corner * PI / 8), 0) * far)
	for what: String in sheets:
		var mesh := MeshInstance3D.new()
		mesh.mesh = sheets[what].commit()
		mesh.material_override = _look(what)
		mesh.material_override.cull_mode = BaseMaterial3D.CULL_DISABLED
		add_child(mesh)
	sheets = kept
	for line: Array in [["Avon Fire & Rescue Service", 0.0046, 1.10], [title.get_slice(" ", 0), 0.0036, 0.66]]:
		var words := Label3D.new()
		words.text = line[0]
		words.font_size = 96
		words.outline_size = 0
		words.pixel_size = line[1]
		words.modulate = Color(0.87, 0.88, 0.89)
		words.shaded = false
		words.double_sided = false
		words.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		words.transform = Transform3D(basis_, _at(star + out * 0.06, DOOR + line[2]) + basis_.x * 0.8)
		words.offset.x = 0
		add_child(words)
	for bay in bays:
		var number := Label3D.new()
		number.text = str(bay + 1)
		number.font_size = 96
		number.outline_size = 0
		number.pixel_size = 0.005
		number.modulate = Color(0.9, 0.88, 0.82)
		number.shaded = true
		number.transform = Transform3D(basis_, _at(_doorway(bay) - along * (BAY / 2 + PIER / 2) + out * 0.03, 2.6))
		add_child(number)


func _add_lamps() -> void:
	for bay in bays:
		var at := _doorway(bay) - out * deep * 0.5
		var tube := MeshInstance3D.new()
		tube.mesh = BoxMesh.new()
		tube.mesh.size = Vector3(0.22, 0.06, deep * 0.6)
		tube.material_override = _look("lamp")
		tube.transform = Transform3D(Basis(Vector3.UP, atan2(out.x, out.y)), _at(at, DOOR + 0.52))
		tube.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(tube)
	for place: Array in [[_doorway(ours) - out * deep * 0.35, DOOR + 0.1, 4.0, 12.0], [_doorway(ours) - out * deep * 0.8, DOOR + 0.1, 3.0, 10.0]]:
		var lamp := OmniLight3D.new()
		lamp.position = _at(place[0], place[1])
		lamp.light_color = Color(0.95, 0.97, 1)
		lamp.light_energy = place[2]
		lamp.light_specular = 0.2
		lamp.omni_range = place[3]
		add_child(lamp)
		lamps.append(lamp)
	var middle: Vector2 = (front[0] + front[1]) / 2
	for side: float in [-0.27, 0.27]: # on the doors and the brick
		var wash := OmniLight3D.new()
		wash.position = _at(middle + along * side * front[0].distance_to(front[1]) + out * 4.5, 5.5)
		wash.light_color = Color(1, 0.93, 0.82)
		wash.light_energy = 2.2
		wash.light_specular = 0.1
		wash.omni_range = 13
		add_child(wash)
		lamps.append(wash)
	var over := SpotLight3D.new() # lights the forecourt
	over.position = _at(_doorway(ours) + out * 0.7, DOOR + 1.6)
	over.rotation = Vector3(-1.05, atan2(-out.x, -out.y), 0)
	over.light_color = Color(1, 0.93, 0.82)
	over.light_energy = 6
	over.light_specular = 0.15
	over.spot_range = 20
	over.spot_angle = 62
	add_child(over)
	lamps.append(over)
	for lamp: Light3D in lamps: # nobody sees them from far away
		lamp.distance_fade_enabled = true
		lamp.distance_fade_begin = 110
		lamp.distance_fade_length = 30


## Seen from across the forecourt, a little to one side, as the doors go up.
func film(camera: Camera3D, share: float) -> void:
	var door := _doorway(ours)
	var eye := door + out * lerpf(15.5, 13.5, share) + along * lerpf(7.5, 6.0, share)
	var y := maxf(Terrain.surface(eye, floor_y) + 1.5, floor_y + 1.3)
	camera.look_at_from_position(Vector3(eye.x, y, eye.y), _at(door - out * 1.5, 2.5))
	camera.fov = 52
