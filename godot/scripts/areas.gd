class_name Areas
## The parts of the map that a game can start in. Each is a street and a place near it. The exact spot is
## worked out from the map, in the left lane, so that it stays on the road when the map changes.

## `near` and `towards` are x and z in metres. `towards` is a place in the direction to face.
## `picture` is a file in areas/, made with tools/shot.gd.
const ALL: Array[Dictionary] = [
	{"name": "Harbourside", "picture": "harbourside", "street": "Prince Street", "near": Vector2(308, 2), "towards": Vector2(320, -70),
		"about": "Prince Street, between the floating harbour and Queen Square."},
	{"name": "City Centre", "picture": "centre", "street": "St Augustine's Parade", "near": Vector2(217, -290), "towards": Vector2(230, -364),
		"about": "St Augustine's Parade, in the middle of town."},
	{"name": "Park Street", "picture": "park-street", "street": "Park Street", "near": Vector2(-56, -361), "towards": Vector2(-225, -571),
		"about": "The steep shopping street, from the bottom of the hill."},
	{"name": "Clifton Village", "picture": "clifton-village", "street": "Princess Victoria Street", "near": Vector2(-1430, -412), "towards": Vector2(-1353, -444),
		"about": "Princess Victoria Street, narrow and lined with shops, close to the gorge."},
	{"name": "Suspension Bridge", "picture": "bridge", "street": "Suspension Bridge Road", "near": Vector2(-1739, -575), "towards": Vector2(-1955, -440),
		"about": "The Clifton side, facing Brunel's bridge over the Avon Gorge."},
	{"name": "Hotwells", "picture": "hotwells", "street": "Hotwell Road", "near": Vector2(-700, 70), "towards": Vector2(-530, 4),
		"about": "Hotwell Road, a fast run along the harbour towards the city."},
	{"name": "Whiteladies Road", "picture": "whiteladies", "street": "Whiteladies Road", "near": Vector2(-585, -1495), "towards": Vector2(-602, -1558),
		"about": "The long, wide road from Clifton up to the Downs."},
	{"name": "The Downs", "picture": "downs", "street": "Ladies Mile", "near": Vector2(-1770, -1663), "towards": Vector2(-1351, -2465),
		"about": "Ladies Mile, a long and quiet straight over open grass."},
	{"name": "Redland", "picture": "redland", "street": "Chandos Road", "near": Vector2(-395, -1892), "towards": Vector2(-204, -1993),
		"about": "Chandos Road, among terraced streets with parked cars on both sides."},
	{"name": "Southmead", "picture": "southmead", "street": "Southmead Road", "near": Vector2(-62, -4881), "towards": Vector2(-105, -4837),
		"about": "Southmead Road, in the north of the city, with a fire station and a big hospital close by."},
]


## Where the car stands to start in an area, and its heading: {at, heading}.
static func spot(street: Dictionary, area: int) -> Dictionary:
	var wanted: Dictionary = ALL[area]
	var best := INF
	var found := {}
	for road: Dictionary in street.roads:
		if road.name != wanted.street or road.cars == "none":
			continue
		for i in range(1, road.points.size()):
			var a := Vector2(road.points[i - 1][0], road.points[i - 1][1])
			var b := Vector2(road.points[i][0], road.points[i][1])
			var near := Geometry2D.get_closest_point_to_segment(wanted.near, a, b)
			if near.distance_to(wanted.near) >= best:
				continue
			var way := (b - a).normalized()
			if way.dot(wanted.towards - near) < 0:
				if road.oneway:
					continue # the other side of a divided road
				way = -way
			best = near.distance_to(wanted.near)
			var left: Vector2 = Vector2(way.y, -way.x) * (0.0 if road.oneway else road.width / 4)
			found = {"at": near + left, "heading": CarState.heading_to(Vector2.ZERO, way)}
	return found
