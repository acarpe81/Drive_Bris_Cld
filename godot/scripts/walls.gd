class_name Walls
extends StaticBody3D
## Everything that stops a car, apart from other cars. Each sort has its own layer, so that a check of
## whether one place can be seen from another looks only at the houses.

const HOUSES := 1
const RAILS := 2 # along the water, cliffs and the edge of the map; tools/export/barriers.js draws something at each
const THINGS := 4 # trees, the statue, parked cars and garden walls
const LAMPS := 8 # only the player hits lamp posts
const BRIDGES := 16 # the sides of bridges, for those on them


## Makes the bodies under `parent` from street.json.
static func build(street: Dictionary, parent: Node) -> void:
	var faces := PackedVector3Array()
	for wall: Dictionary in street.walls:
		for ring: Array in [wall.outer] + wall.get("holes", []):
			for i in ring.size():
				_upright(faces, ring[i], ring[(i + 1) % ring.size()])
	_solid(parent, "Houses", HOUSES, faces)

	faces = PackedVector3Array()
	var sides := PackedVector3Array()
	for rail: Array in street.rails:
		# 0 is on the ground, 1 is on a bridge high above it, and 2 is on one not far above it.
		if rail[4] != 1:
			_upright(faces, [rail[0], rail[1]], [rail[2], rail[3]])
		if rail[4] != 0:
			_upright(sides, [rail[0], rail[1]], [rail[2], rail[3]])
	_solid(parent, "Bridges", BRIDGES, sides)
	var b: Dictionary = street.bounds
	var corners := [[b.minX, b.minZ], [b.maxX, b.minZ], [b.maxX, b.maxZ], [b.minX, b.maxZ]]
	for i in 4:
		_upright(faces, corners[i], corners[(i + 1) % 4])
	_solid(parent, "Rails", RAILS, faces)

	var things := _solid(parent, "Things", THINGS)
	for thing: Array in street.solids:
		_add(things, _post(thing[2]), Transform3D(Basis.IDENTITY, Vector3(thing[0], 2, thing[1])))
	var car := BoxShape3D.new()
	car.size = Vector3(1.8, 1.5, 4.2)
	for parked: Array in street.parkedSolid:
		_add(things, car, Transform3D(Basis(Vector3.UP, parked[2]), Vector3(parked[0], 0.8, parked[1])))

	faces = PackedVector3Array()
	for wall: Array in street.gardenWalls:
		_upright(faces, [wall[0], wall[1]], [wall[2], wall[3]])
	_solid(parent, "GardenWalls", THINGS, faces)

	var lamps := _solid(parent, "LampPosts", LAMPS)
	var post := _post(0.1)
	for lamp: Array in street.lamps:
		if lamp[5] == 0: # those on bridges stand behind the parapet
			_add(lamps, post, Transform3D(Basis.IDENTITY, Vector3(lamp[0], 2, lamp[2])))


## The layers that stop a car: high on a bridge, only its sides do.
static func facing(car: CarState, layers: int) -> int:
	return BRIDGES if car.high else layers


static func _upright(faces: PackedVector3Array, a: Array, b: Array) -> void:
	var corners := [Vector3(a[0], -1, a[1]), Vector3(b[0], -1, b[1]), Vector3(b[0], 5, b[1]), Vector3(a[0], 5, a[1])]
	for n in [0, 1, 2, 0, 2, 3]:
		faces.append(corners[n])


static func _post(radius: float) -> CylinderShape3D:
	var shape := CylinderShape3D.new()
	shape.radius = radius
	shape.height = 4
	return shape


static func _solid(parent: Node, called: String, layer: int, faces := PackedVector3Array()) -> Walls:
	var solid := Walls.new()
	solid.name = called
	solid.collision_layer = layer
	solid.collision_mask = 0
	parent.add_child(solid)
	if faces:
		var shape := ConcavePolygonShape3D.new()
		shape.backface_collision = true
		shape.set_faces(faces)
		_add(solid, shape, Transform3D.IDENTITY)
	return solid


## Without a node for each shape, which for two thousand posts would be slow to load.
static func _add(solid: Walls, shape: Shape3D, at: Transform3D) -> void:
	var owner_id := solid.create_shape_owner(solid)
	solid.shape_owner_add_shape(owner_id, shape)
	solid.shape_owner_set_transform(owner_id, at)
