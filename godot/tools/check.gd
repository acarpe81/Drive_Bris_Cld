extends SceneTree
## Drives the game without a screen and checks that it behaves. Give the names of the parts to run,
## or none for all of them:
##   godot --headless --path godot --script res://tools/check.gd -- rules drawn driving hills streets pavements walls water chase pace arrest stop traffic people sound music radio mouse areas helicopter cars damage pit getaway pursuit ambulance deck fire game
## The physics steps run as fast as the computer allows, so this takes less time than playing.

const STEP := 1.0 / 120
const BRIDGE := "Clifton Suspension Bridge"

var failures := 0
var main: Node3D
var car: PoliceCar
var roads: RoadNetwork
var boxes: Array[Rect2] = [] # round each house
var border := PackedVector2Array() # the edge of the map
var menu_first := false # whether the game began by asking where to start


func _init() -> void:
	run.call_deferred()


func expect(what: String, fine: bool, found: Variant) -> void:
	print("ok    " if fine else "WRONG ", what, ": ", found)
	if not fine:
		failures += 1


func run() -> void:
	main = (load("res://main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	menu_first = main.menu.visible and paused
	main.start_in(0)
	car = main.car
	car.player_drives = false
	roads = main.chase.roads
	main.set_process(false)
	await physics_frame
	main.set_physics_process(false) # stepped from here instead
	var parts := OS.get_cmdline_user_args()
	for part: String in ["rules", "drawn", "driving", "hills", "streets", "pavements", "walls", "water", "chase", "pace", "arrest", "stop", "traffic", "people", "sound", "music", "radio", "mouse", "areas", "helicopter", "cars", "damage", "pit", "getaway", "pursuit", "ambulance", "deck", "fire", "game"]:
		if parts.is_empty() or part in parts:
			var since := Time.get_ticks_msec()
			car.mend()
			await physics_frame # or cars would move too far at each step, if the part before waited for a picture
			await call("check_" + part)
			print("      %s took %.1f s" % [part, (Time.get_ticks_msec() - since) / 1000.0])
	print("%d wrong" % failures)
	quit(1 if failures else 0)


func drive(seconds: float, throttle: float, brake := 0.0, steer := 0.0) -> void:
	car.pedals = {"throttle": throttle, "brake": brake, "steer": steer, "handbrake": false}
	for i in int(seconds / STEP):
		car.drive(STEP)


func in_house(at: Vector2) -> bool:
	if boxes.is_empty():
		for wall: Dictionary in main.street.walls:
			var box := Rect2(wall.outer[0][0], wall.outer[0][1], 0, 0)
			for p: Array in wall.outer:
				box = box.expand(Vector2(p[0], p[1]))
			boxes.append(box)
	for i in boxes.size():
		if boxes[i].has_point(at) and _inside(at, main.street.walls[i]):
			return true
	return false


func in_water(at: Vector2) -> bool:
	return main.street.water.any(func(pool: Dictionary) -> bool: return _inside(at, pool)) and roads.distance_off(at) > 1.2


## Whether a place is on the map and at least so many metres from its edge.
func on_map(at: Vector2, margin := 0.0) -> bool:
	if border.is_empty():
		for p: Array in main.street.outline:
			border.append(Vector2(p[0], p[1]))
	if not Geometry2D.is_point_in_polygon(at, border):
		return false
	for i in border.size() if margin > 0 else 0:
		if Geometry2D.get_closest_point_to_segment(at, border[i - 1], border[i]).distance_to(at) < margin:
			return false
	return true


func _inside(at: Vector2, shape: Dictionary) -> bool:
	return _in_ring(at, shape.outer) and not shape.get("holes", []).any(func(hole: Array) -> bool: return _in_ring(at, hole))


func _in_ring(at: Vector2, ring: Array) -> bool:
	var points := PackedVector2Array()
	for p: Array in ring:
		points.append(Vector2(p[0], p[1]))
	return Geometry2D.is_point_in_polygon(at, points)


func check_rules() -> void:
	var clash := false
	for t in 700:
		clash = clash or (Traffic.light_at(0, t / 10.0) != "red" and Traffic.light_at(1, t / 10.0) != "red")
	expect("crossing streets are never green together", not clash, not clash)
	var a := CarState.new()
	var b := CarState.new()
	a.velocity = Vector2(0, -20)
	b.pos = Vector2(0, -4)
	b.velocity = Vector2(0, -10)
	var closing := CarState.collide(a, b)
	expect("ramming from behind pushes the other car on", closing == 10 and a.velocity.y > -20 and b.velocity.y < -10, [closing, a.velocity, b.velocity])
	expect("street name at the start", main.hud.street_at(Vector2(main.street.start.x, main.street.start.z)) == "Prince Street", main.hud.street_at(Vector2(main.street.start.x, main.street.start.z)))


## Whatever the car runs into has to be drawn.
func check_drawn() -> void:
	for folder in ["Lamps", "Props", "Parked", "FarTrees"]:
		var all := 0
		var lost := 0
		for node: MultiMeshInstance3D in main.get_node("Street/" + folder).get_children():
			var values := node.multimesh.buffer
			all += node.multimesh.instance_count
			for i in node.multimesh.instance_count:
				var at := i * (16 if node.multimesh.use_colors else 12)
				lost += int(at + 11 >= values.size() or (values[at] == 0 and values[at + 2] == 0))
		expect("%s have a place and a size, but not" % folder, all > 0 and lost == 0, [lost, all])


func check_driving() -> void:
	main.put_player(380, -81, -PI / 2 - 0.07)
	var from: Vector2 = car.handling.pos
	drive(4, 1)
	var speed := car.handling.forward_speed()
	expect("speed after 4 s of throttle, m/s", speed > 14 and speed < 26, speed)
	expect("distance covered, m", car.handling.pos.distance_to(from) > 25, car.handling.pos.distance_to(from))
	# From 50 mph, as the suspect flees.
	car.handling.velocity = CarState.facing(car.handling.heading) * 22.35
	from = car.handling.pos
	var braked := 0.0
	while car.handling.forward_speed() > 0.3 and braked < 5:
		drive(STEP * 1.5, 0, 1)
		braked += STEP
	expect("stops from 50 mph in, seconds and m", braked < 1.6 and car.handling.pos.distance_to(from) < 18, [braked, car.handling.pos.distance_to(from)])
	drive(3, 0, 1)
	expect("speed after braking then reversing, m/s", car.handling.forward_speed() < 0.5, car.handling.forward_speed())
	main.put_player(480, -73, -PI / 2)
	drive(2, 1)
	drive(1.2, 0.3, 0, -1)
	expect("turning right changes the heading, degrees", rad_to_deg(car.handling.heading) < -130, rad_to_deg(car.handling.heading))
	main.put_player(480, -73, -PI / 2)
	car.handling.velocity = CarState.facing(car.handling.heading) * 18
	drive(0.8, 0, 1, -0.3)
	expect("it still steers while braking hard, degrees", rad_to_deg(car.handling.heading) < -96 and rad_to_deg(car.handling.heading) > -170, rad_to_deg(car.handling.heading))


## The points along the longest road of a name.
func road_named(name: String) -> PackedVector2Array:
	var best := PackedVector2Array()
	for road: Dictionary in main.street.roads:
		if road.get("name") and road.name == name:
			var way := _line(road.points)
			if best.is_empty() or way[0].distance_to(way[-1]) > best[0].distance_to(best[-1]):
				best = way
	return best


## Steers along a line and returns the heights passed. After clipping a corner, it backs off and tries again.
func follow(way: PackedVector2Array, speed: float, seconds: float) -> Array:
	car.mend()
	main.put_player(way[0].x, way[0].y, CarState.heading_to(way[0], way[1]))
	var heights := [car.handling.y]
	var next := 1
	var stuck := 0.0
	var backing := 0.0
	var turned := 0.0
	for i in int(seconds / STEP):
		var at: Vector2 = car.handling.pos
		while next < way.size() and at.distance_to(way[next]) < 6:
			next += 1
		if next == way.size():
			break
		var line := (way[next] - way[next - 1]).normalized()
		var aim := way[next - 1] + line * ((at - way[next - 1]).dot(line) + 8)
		var error := angle_difference(car.handling.heading, CarState.heading_to(at, aim))
		car.pedals = {"throttle": 1.0 if car.handling.forward_speed() < speed else 0.0, "brake": 0.0, "steer": clampf(error * 3, -1, 1), "handbrake": false}
		stuck = stuck + STEP if car.handling.velocity.length() < 0.5 else 0.0
		backing = 1.5 if stuck > 1 else backing - STEP
		if backing > 0:
			stuck = 0
			car.pedals = {"throttle": 0.0, "brake": 1.0, "steer": clampf(error * -3, -1, 1), "handbrake": false}
		car.drive(STEP)
		if i % 12 == 0:
			heights.append(car.handling.y)
	return heights


func check_hills() -> void:
	var spot := Vector2(main.street.start.x, main.street.start.z)
	expect("the harbour is low and the Downs are high, m", Terrain.ground(spot) < 15 and Terrain.ground(Vector2(-1700, -1900)) > 70, [Terrain.ground(spot), Terrain.ground(Vector2(-1700, -1900))])
	var climb := follow([Vector2(-1, -294), Vector2(-24, -323), Vector2(-113, -432), Vector2(-225, -570)], 12, 40)
	expect("Park Street climbs, m", absf(climb[-1] - climb[0]) > 12, [climb[0], climb[-1]])

	# Over the Suspension Bridge, which must not drop the car into the gorge, and which must hold it.
	var bridge: Dictionary
	for deck: Dictionary in main.street.decks:
		var middle: Array = deck.points[deck.points.size() / 2]
		if middle[0] < -1700 and deck.width > 5 and (not bridge or deck.points.size() > bridge.points.size()):
			bridge = deck
	var a := Vector2(bridge.points[0][0], bridge.points[0][1])
	var b := Vector2(bridge.points[-1][0], bridge.points[-1][1])
	var heights := follow([a, b], 12, 40)
	expect("the car drives over the Suspension Bridge", heights.min() > 60 and car.handling.pos.distance_to(b) < 8, [heights.min(), car.handling.pos, b])
	heights = follow([b, a], 12, 40)
	expect("and back again", heights.min() > 60 and car.handling.pos.distance_to(a) < 8, [heights.min(), car.handling.pos, a])
	var middle := (a + b) / 2
	var escaped := []
	for degrees in range(0, 360, 45):
		main.put_player(middle.x, middle.y, CarState.heading_to(a, b) + deg_to_rad(degrees))
		drive(4, 1, 0, 0.05)
		if car.handling.y < 60:
			escaped.append(degrees)
	expect("nobody drives off the side of it, but at", escaped.is_empty(), escaped)

	# Below it, the same place on the map is another road.
	var under := Terrain.ground(middle)
	expect("the gorge is far below the bridge, m", heights.min() - under > 50, heights.min() - under)
	var low := follow(road_named("Hotwell Road"), 14, 60)
	expect("the road below the bridge stays below it", low.size() > 300 and low.max() < 30, [low.min(), low.max(), car.handling.pos])
	expect("street name on the bridge", main.hud.street_at(middle, true) == BRIDGE, main.hud.street_at(middle, true))


## Drives over every road bridge and along a sample of the streets, to find anything left standing in the way.
func check_streets() -> void:
	var ways: Array[PackedVector2Array] = []
	for deck: Dictionary in main.street.decks:
		if deck.width >= 5:
			ways.append(_line(deck.points))
	var bridges := ways.size()
	var long: Array = main.street.roads.filter(func(road: Dictionary) -> bool:
		return road.cars != "none" and road.class != "service" and not road.get("heights") and _line(road.points)[0].distance_to(_line(road.points)[-1]) > 60)
	for i in range(0, long.size(), maxi(1, long.size() / 110)):
		ways.append(_line(long[i].points))
	var blocked := []
	var arches := 0
	for way in ways:
		# Roads run off the edge of the map, and some lanes go through an arch in a house.
		if not Array(way).all(on_map.bind(8.0)):
			continue
		if _through_house(way):
			arches += 1
			continue
		var length := 0.0
		for i in range(1, way.size()):
			length += way[i].distance_to(way[i - 1])
		follow(way, 11, length / 8 + 12)
		if car.handling.pos.distance_to(way[-1]) > 12:
			blocked.append([way[0], car.handling.pos, way[-1]])
	print("      %d of them pass through houses and were left out" % arches)
	expect("%d road bridges and %d streets can be driven from end to end, but not" % [bridges, ways.size() - bridges], blocked.size() < 3, blocked) # two lanes squeeze past the corner of a house


## Looks along every pavement, path and street for barriers that nobody could see: those along the water, the
## cliffs and the edge of the map must not cross them.
func check_pavements() -> void:
	var walks: Dictionary = main.street.walks
	var space: PhysicsDirectSpaceState3D = main.get_world_3d().direct_space_state
	# The low ends of bridges have parapets that can be seen.
	var parapets: Array = main.street.rails.filter(func(r: Array) -> bool: return r[4] == 2)
	var found := []
	var looks := [0]
	var look := func(a: Vector2, b: Vector2) -> void:
		if not on_map(a, 1) or not on_map(b, 1) or a.is_equal_approx(b):
			return
		looks[0] += 1
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(a.x, 1, a.y), Vector3(b.x, 1, b.y), Walls.RAILS))
		if hit:
			var at := Vector2(hit.position.x, hit.position.z)
			if not parapets.any(func(r: Array) -> bool: return Geometry2D.get_closest_point_to_segment(at, Vector2(r[0], r[1]), Vector2(r[2], r[3])).distance_to(at) < 0.1):
				found.append(at.round())
	for link: Array in walks.links:
		var a: Array = walks.points[link[0]]
		var b: Array = walks.points[link[1]]
		if a.size() == 3 and b.size() == 3:
			look.call(Vector2(a[0], a[1]), Vector2(b[0], b[1]))
	# A few by the Portway end at the foot of the rock.
	expect("%d stretches of pavement and path are open, but not" % looks[0], found.size() < 15, [found.size(), found.slice(0, 25)])
	found = []
	looks[0] = 0
	for road: Dictionary in main.street.roads:
		if road.get("heights"):
			continue
		var line := _line(road.points)
		for i in range(1, line.size()):
			var side: Vector2 = (line[i] - line[i - 1]).normalized().orthogonal() * float(road.width) * 0.42
			for off: Vector2 in [Vector2.ZERO, side, -side]:
				look.call(line[i - 1] + off, line[i] + off)
	expect("%d stretches of street are open, but not" % looks[0], found.is_empty(), [found.size(), found.slice(0, 25)])


func _through_house(way: PackedVector2Array) -> bool:
	for i in range(1, way.size()):
		for part in ceili(way[i].distance_to(way[i - 1]) / 2):
			if in_house(way[i - 1].move_toward(way[i], part * 2)):
				return true
	return false


func _line(points: Array) -> PackedVector2Array:
	var line := PackedVector2Array()
	for p: Array in points:
		line.append(Vector2(p[0], p[1]))
	return line


func check_walls() -> void:
	var stuck := []
	var inside := []
	for degrees in range(-80, 81, 10):
		main.put_player(430, -78, deg_to_rad(degrees))
		drive(5, 1)
		if in_house(car.handling.pos):
			inside.append(degrees)
		var from: Vector2 = car.handling.pos
		drive(3, 0, 1)
		if car.handling.pos.distance_to(from) < 1: # it may since have backed into something else
			stuck.append(degrees)
	expect("walls stop the car at every angle, went in at", inside.is_empty(), inside)
	expect("the car can back away again, stuck at", stuck.is_empty(), stuck)


## Drives off from places all over the map in every direction, with the wheel slightly turned.
func check_water() -> void:
	var chance := RandomNumberGenerator.new()
	chance.seed = 4
	var wrong := []
	for i in 80:
		var edge := chance.randi() % roads.starts.size()
		if not roads.for_route[edge]:
			continue
		var at := (roads.nodes[roads.starts[edge]] + roads.nodes[roads.ends[edge]]) / 2
		if in_house(at):
			continue
		main.put_player(at.x, at.y, chance.randf() * TAU)
		for part in 4:
			drive(2.5, 1, 0, chance.randf_range(-0.4, 0.4))
			var now: Vector2 = car.handling.pos
			if in_water(now) or in_house(now) or not on_map(now):
				wrong.append([at, now])
				break
	expect("the car stays out of water and houses and on the map", wrong.is_empty(), wrong)


func step(suspect: bool) -> void:
	main.chase.update(STEP, car.handling, main.suspect_car.move)
	main.traffic.update(STEP, car.handling, main.chase.suspect if suspect else null, main.car.lights_on, main.slide)


func check_chase() -> void:
	var chase: Chase = main.chase
	main.put_player(main.street.start.x, main.street.start.z, main.street.start.heading)
	main.traffic.count = 0
	var furthest := []
	var off := []
	var stuck := []
	var phases := []
	for n in 6:
		chase.chance.seed = n * 99991 + 7
		chase.start(car.handling)
		expect("chase %d starts near, m" % n, chase.distance < 130, chase.distance)
		var most := 0.0
		var slow := 0.0
		var ended := false
		for i in int(60 / STEP):
			chase.update(STEP, car.handling, main.suspect_car.move)
			if chase.phase != Chase.Phase.CHASING and not ended:
				ended = true
				phases.append(chase.phase)
			chase.phase = Chase.Phase.CHASING # keep driving, to see where it goes
			most = maxf(most, chase.distance)
			slow = slow + STEP if absf(chase.suspect.speed) < 1 else 0.0
			if slow > 4:
				stuck.append(chase.suspect.pos)
				break
			if i % 60 == 0 and roads.distance_off(chase.suspect.pos) > 5:
				off.append(chase.suspect.pos)
		furthest.append(roundi(most))
	expect("the suspect never gets stuck", stuck.is_empty(), stuck)
	expect("the suspect keeps to the roads", off.is_empty(), off)
	expect("the suspect gets well away, m", furthest.min() > 200, furthest)
	expect("a parked police car loses the suspect", phases.size() == 6 and phases.all(func(p: int) -> bool: return p == Chase.Phase.ESCAPED), phases)

	# A stand-in officer that stays on the suspect's tail, ramming.
	var times := []
	for n in 4:
		chase.chance.seed = n * 777 + 3
		chase.start(car.handling)
		while chase.phase == Chase.Phase.CHASING and chase.elapsed < 90:
			var behind := chase.suspect.pos - CarState.facing(chase.suspect.heading) * 3
			car.handling.heading = CarState.heading_to(car.handling.pos, chase.suspect.pos)
			car.handling.velocity = (behind - car.handling.pos).limit_length(1) * 27
			car.handling.pos += car.handling.velocity * STEP
			Terrain.settle(car.handling)
			chase.update(STEP, car.handling, main.suspect_car.move)
		times.append([chase.phase, roundi(chase.elapsed), chase.rams])
	expect("keeping up makes the arrest: phase, seconds, rams", times.all(func(t: Array) -> bool: return t[0] == Chase.Phase.CAUGHT), times)
	chase.phase = Chase.Phase.WAITING
	main.traffic.count = Traffic.COUNT


## Drivers who flee do not all do it alike, nor at one speed.
func check_pace() -> void:
	var chase: Chase = main.chase
	main.put_player(main.street.start.x, main.street.start.z, main.street.start.heading)
	main.traffic.count = 0
	var open := {} # speeds away from bends, by kind of driver, in three chases each
	var spells := {}
	var chases := {}
	for n in 48:
		chase.chance.seed = n * 7919 + 1
		chase.start(car.handling)
		var suspect := chase.suspect
		var kind := suspect.manner
		if chases.get(kind, 0) == 3:
			continue
		chases[kind] = chases.get(kind, 0) + 1
		var speeds: Array = open.get_or_add(kind, [])
		for i in int(90 / STEP):
			# An officer who keeps some way behind, now closer and now further off.
			var back := 30 + 22 * sin(i * STEP / 7)
			car.handling.pos = suspect.pos - CarState.facing(suspect.heading) * back
			chase.update(STEP, car.handling, main.suspect_car.move)
			chase.phase = Chase.Phase.CHASING
			chase.arrest = 0
			spells.get_or_add(kind, {})[suspect.spell] = true
			if i % 60 == 0 and suspect._corner_limit() > 20 and absf(suspect.speed) > 2:
				speeds.append(suspect.speed)
	var manners := {}
	for kind: String in open:
		var speeds: Array = open[kind]
		speeds.sort()
		manners[kind] = [speeds[speeds.size() / 10], speeds[speeds.size() / 2], speeds[-speeds.size() / 10 - 1]].map(func(v: float) -> int: return roundi(v * 2.237)) + [spells[kind].keys()]
	print("      mph on open road, slow, middling and fast, by kind of driver: ", manners)
	expect("every kind of driver turns up", manners.size() == Suspect.MANNERS.size(), manners.keys())
	expect("each changes speed", manners.values().all(func(m: Array) -> bool: return m[2] - m[0] >= 8 and m[3].size() > 1), manners.size())
	expect("a hothead is faster than a stubborn one, mph", manners.hothead[1] > manners.stubborn[1] + 8, [manners.hothead[1], manners.stubborn[1]])
	chase.phase = Chase.Phase.WAITING
	main.traffic.count = Traffic.COUNT


## Keeps the player's car a way behind the wanted one, on the road that it took, for some seconds or until `done`.
func shadow(back: float, seconds: float, done := Callable()) -> void:
	var stop: TrafficStop = main.stop
	var it: Suspect = main.chase.suspect
	for i in int(seconds / STEP):
		if done.is_valid() and done.call():
			return
		if stop.active():
			if trail.is_empty() or trail[-1].distance_to(it.pos) > 0.3:
				trail.append(it.pos)
			var at := it.pos - CarState.facing(it.heading) * back
			var far := 0.0
			var gap := back
			if stop.wanted and stop.wanted.stuck_for > 5: # as anybody would, give way to cars that are in a jam with it
				gap += 14
			for n in range(trail.size() - 1, 0, -1):
				far += trail[n].distance_to(trail[n - 1])
				if far >= gap:
					at = trail[n - 1]
					break
			var before := car.handling.pos
			car.handling.pos = at
			car.handling.y = it.y
			car.handling.velocity = Vector2.ZERO
			if before.distance_to(at) > 0.02:
				car.handling.heading = lerp_angle(car.handling.heading, it.heading, 0.1)
		car.pedals = {"throttle": 0.0, "brake": 0.0, "steer": 0.0, "handbrake": true}
		main._physics_process(STEP)


var trail := PackedVector2Array()


## A wanted car is found, followed and stopped, with every kind of driver.
func check_stop() -> void:
	var stop: TrafficStop = main.stop
	var chase: Chase = main.chase
	var traffic: Traffic = main.traffic
	var radio: Radio = main.radio
	main.menu.choose_car(StartMenu.STOP)
	main._start_as_asked(1)
	expect("the game begins with an unmarked car and its lights off", stop.active() and car.unmarked and not car.lights_on and chase.phase == Chase.Phase.WAITING, stop.stage)
	expect("the list of keys says what N does here", "N: another ANPR hit" in main.hud.get_node("Keys").text, "")
	expect("the wanted car is some way off, out of sight, m", stop.distance > TrafficStop.NEAREST - 30 and stop.distance < TrafficStop.FURTHEST + 30 and not stop.visible, stop.distance)
	var found := []
	for n in 9:
		stop.chance.seed = n * 31 + 5
		main.start_in(n)
		found.append(roundi(stop.distance) if stop.active() else -1)
	expect("there is one for every area, m", found.all(func(d: int) -> bool: return d > 200), found)
	main.start_in(1)
	for i in int(20 / STEP):
		main._physics_process(STEP)
	expect("the way there is shown, and it drives about meanwhile", stop.guide.way.size() > 3 and stop.left > 100 and stop.left < 4000 and stop.stage == TrafficStop.Stage.FINDING, stop.left)
	expect("everyday cars are about too", traffic.cars.size() > 20, traffic.cars.size())
	expect("the display says so", "ANPR hit" in main.hud._message(), main.hud._message())
	car.lights_on = true
	for i in int(2 / STEP):
		main._physics_process(STEP)
	expect("lights on too early are remarked on", "Quietly" in main.hud._message(), main.hud._message())
	car.lights_on = false

	var ends := {}
	var bad := []
	var took := []
	for n in 12:
		var plan: TrafficStop.Plan = (n % 6) as TrafficStop.Plan
		stop.chance.seed = n * 1013 + 11
		chase.chance.seed = n
		traffic.chance.seed = n * 3
		car.lights_on = false
		main.start_in(n * 2 % 9)
		trail.clear()
		var name: String = TrafficStop.Plan.keys()[plan]
		shadow(18, 60, func() -> bool: return stop.checked >= 1 or not stop.active())
		if stop.stage != TrafficStop.Stage.TAILING or "Press" not in main.hud._message():
			bad.append([n, "not checked", stop.stage, stop.checked, stop.nerves])
			continue
		car.lights_on = true
		shadow(18, 0.1)
		if stop.stage != TrafficStop.Stage.LIT:
			bad.append([n, "not lit", stop.stage])
			continue
		stop.plan = plan
		var since := stop.elapsed
		shadow(18, 45, func() -> bool: return stop.stage != TrafficStop.Stage.LIT)
		if plan in [TrafficStop.Plan.BOLT, TrafficStop.Plan.LATE_BOLT]:
			if chase.phase != Chase.Phase.CHASING or not chase.tailed:
				bad.append([n, name, "did not run", stop.stage])
				continue
		else:
			if stop.stage != TrafficStop.Stage.HALTED:
				bad.append([n, name, "did not stop", stop.stage, stop.clock, stop.wanted.to_halt if stop.wanted else -1.0, chase.suspect.pos])
				continue
			took.append(snappedf(stop.elapsed - since, 0.1))
			var it: Suspect = chase.suspect
			if in_house(it.pos) or main.arrest._walled(it, Vector2(-0.85, -2.0), Vector2(0.85, 2.0)) or roads.distance_off(it.pos) > 9:
				bad.append([n, name, "stopped in a bad place", it.pos])
			shadow(11, 40, func() -> bool: return chase.phase == Chase.Phase.CHASING or (chase.phase == Chase.Phase.CAUGHT and main.arrest.stage == Arrest.Stage.DONE))
			var ran := chase.phase == Chase.Phase.CHASING
			if ran != (plan in [TrafficStop.Plan.FAKE, TrafficStop.Plan.WALK]):
				bad.append([n, name, "ended otherwise", chase.phase, main.arrest.stage, it.pos])
			if not ran and not (chase.calm and main.arrest._door().pane.visible and "without a chase" in main.hud._message()):
				bad.append([n, name, "the arrest was not calm", main.hud._message()])
		ends[name] = ends.get(name, 0) + 1
		if chase.phase == Chase.Phase.CHASING:
			var from := chase.suspect.pos
			# Somebody boxed in by a jam may take a while to barge out, or be caught there.
			var boxed_in := traffic.cars.any(func(c: TrafficCar) -> bool: return c.pos.distance_to(from) < 7 and c.speed < 3)
			for i in int(8 / STEP):
				main._physics_process(STEP)
			if (chase.suspect.pos.distance_to(from) < 35 and not boxed_in) or car.held or main.arrest.filming() or traffic.wanted:
				bad.append([n, name, "did not get away", chase.suspect.pos.distance_to(from), from, car.held, main.arrest.stage])
	expect("drivers who pull over stop, and those who run, run: each kind", ends.size() == 6, ends)
	expect("  and what went wrong", bad.is_empty(), bad)
	expect("  seconds from the lights going on to the stop", took.all(func(t: float) -> bool: return t < 35), took)

	# The film follows a car that makes off while the officer walks up to it, also when it passes the camera.
	stop.chance.seed = 4
	chase.chance.seed = 4
	car.lights_on = false
	main.start_in(1)
	trail.clear()
	shadow(13, 6)
	car.lights_on = true
	shadow(13, 30, func() -> bool: return stop.stage == TrafficStop.Stage.LIT)
	stop.plan = TrafficStop.Plan.WALK
	shadow(13, 60, func() -> bool: return stop.stage != TrafficStop.Stage.LIT)
	shadow(11, 10, func() -> bool: return main.arrest.filming())
	main.arrest.flees_at = 0.6
	main.set_process(true)
	main.set_physics_process(true)
	var widest := 0.0
	var seen := 0
	var until := Time.get_ticks_msec() + 30000
	while main.arrest.filming() and Time.get_ticks_msec() < until:
		await process_frame
		if main.arrest.stage == Arrest.Stage.FLED and main.arrest.clock > 0.3:
			var to_it: Vector3 = main.suspect_car.position + Vector3.UP * 0.8 - main.camera.position
			widest = maxf(widest, rad_to_deg((-main.camera.basis.z).angle_to(to_it)))
			seen += 1
	main.set_physics_process(false)
	main.set_process(false)
	expect("the camera keeps a car that makes off in the picture, degrees off", seen > 20 and widest < 42, [widest, seen])

	# What is drawn, when nobody has a hand in it.
	var drawn := {}
	stop.checked = 1
	for i in 2000:
		stop._light_up()
		drawn[stop.plan] = drawn.get(stop.plan, 0) + 1
	var stops: float = (drawn[TrafficStop.Plan.STOP] + drawn[TrafficStop.Plan.LATE]) / 2000.0
	expect("the share that gives up without a chase", stops > 0.4 and stops < 0.5 and drawn.size() == 6, stops)

	car.lights_on = false
	main.start_in(1)
	trail.clear()
	shadow(7.5, 90, func() -> bool: return chase.phase == Chase.Phase.CHASING)
	expect("sitting on its bumper frightens the driver off, after s", chase.phase == Chase.Phase.CHASING and radio.calls == "spooked", chase.phase)
	press(KEY_N)
	await process_frame
	await process_frame
	expect("N brings another wanted car", stop.active() and chase.phase == Chase.Phase.WAITING, stop.stage)
	main.stopping = false
	stop.clear()
	main.start_in(0)
	expect("the ordinary game has none", not stop.active() and traffic.wanted == null and not radio.busy, stop.stage)
	car.use_car(false)


## Both cars side by side or behind one another, on roads all over the map, and the arrest played through.
func check_arrest() -> void:
	var chase: Chase = main.chase
	var arrest: Arrest = main.arrest
	var police: PoliceCar = car
	var theirs: SuspectCar = main.suspect_car
	var clips := ["sit", "run", "idle", "arrest"]
	expect("the suspect knows how to be arrested", clips.all(func(c: String) -> bool: return arrest.suspect.player.has_animation(c)), clips)
	var chance := RandomNumberGenerator.new()
	chance.seed = 4
	var sides := {1.0: 0, -1.0: 0}
	var out := 0
	var runs := []
	var none := []
	var clash := []
	var most := 0.0
	var count := 16
	for n in count:
		var i := chance.randi() % roads.starts.size()
		while not roads.for_route[i] or not roads.on_loop[roads.starts[i]] or roads.nodes[roads.starts[i]].distance_to(roads.nodes[roads.ends[i]]) < 12:
			i = chance.randi() % roads.starts.size()
		var a := roads.starts[i]
		var b := roads.ends[i]
		main.put_player(roads.nodes[a].x, roads.nodes[a].y, 0.0, roads.height_at(a))
		chase.start(car.handling)
		main._physics_process(STEP)
		var suspect := chase.suspect
		suspect.place(a, b, car.handling.pos)
		# Close behind, alongside, or slewed across the front.
		var beside: Array = [[0.4, -5.4, 0.1], [1.9, -1.5, 0.15], [-2.0, -2.0, -0.2], [0.9, 4.6, 1.2]][n % 4]
		var at: Vector2 = suspect.pos + CarState.facing(suspect.heading) * beside[1] + Vector2(cos(suspect.heading), -sin(suspect.heading)) * beside[0]
		police.put_at(at.x, at.y, suspect.heading + beside[2], suspect.y)
		suspect.speed = 6
		chase.phase = Chase.Phase.CAUGHT
		var seen := {}
		var took := 0.0
		var far := 0.0
		while arrest.stage != Arrest.Stage.DONE and took < 60:
			var was := arrest.stage
			main._physics_process(STEP)
			took += STEP
			seen[arrest.stage] = true
			if arrest.stage == Arrest.Stage.RUNNING and was != Arrest.Stage.RUNNING:
				runs.append(snappedf(arrest.long - arrest.run, 0.1))
				for s in 21:
					var p := arrest._place_at(lerpf(arrest.run, arrest.long, s / 20.0))
					if in_house(p):
						clash.append(p)
		most = maxf(most, took)
		if not seen.has(Arrest.Stage.ARRESTING):
			none.append(suspect.pos)
			continue
		sides[arrest.side] += 1
		out += int(arrest.steps_out)
		var room := Arrest._room(arrest.side)
		if arrest._walled(suspect, room[0], room[1]) or in_house(suspect.pos) or in_house(car.handling.pos):
			clash.append(suspect.pos)
	expect("arrests that could not be shown, of %d" % count, none.size() <= 1, none)
	expect("nobody goes through a wall for one", clash.is_empty(), clash)
	expect("how often from the right and from the left, and with the officer getting out", sides[1.0] > sides[-1.0] and out > count / 2, [sides, out])
	expect("metres run", runs.size() > count / 2 and runs.max() < Arrest.LONGEST_RUN + 0.2, runs)
	expect("the longest took, in seconds", most < 35, most)
	expect("afterwards the window is broken and the door open", not arrest._door().pane.visible and arrest._door().angle > 1, arrest._door().angle)
	expect("and the officer is back, with the player at the wheel", not police.held and not chase.arresting and police.door.angle == 0 and police.body.find_child("vest", false, false).visible, main.hud._message())
	# Skipped at once, and a new chase begun in the middle of one.
	chase.start(car.handling)
	main._physics_process(STEP)
	expect("another chase begins with the car whole", arrest.stage == Arrest.Stage.IDLE and theirs.doors.all(func(d: CarDoor) -> bool: return d.pane.visible and d.angle == 0), arrest.stage)
	chase.phase = Chase.Phase.CAUGHT
	for i in int(20 / STEP):
		main._physics_process(STEP)
		if arrest.filming():
			break
	arrest.skip()
	for i in int(1.5 / STEP):
		main._physics_process(STEP)
	expect("Enter skips to the end of it", arrest.stage == Arrest.Stage.DONE and not police.held and not chase.arresting, arrest.stage)
	chase.start(car.handling)
	chase.phase = Chase.Phase.CAUGHT
	for i in int(20 / STEP):
		main._physics_process(STEP)
		if arrest.filming():
			break
	main.start_in(2)
	main._physics_process(STEP)
	expect("starting somewhere else ends it too", arrest.stage == Arrest.Stage.IDLE and not police.held and not arrest.cover.visible, arrest.stage)
	chase.phase = Chase.Phase.WAITING


func check_traffic() -> void:
	var traffic: Traffic = main.traffic
	traffic.chance.seed = 8
	var start: Dictionary = main.street.start
	main.put_player(start.x + 25, start.z - 60, 0) # off the road, out of the way
	var moved := 0.0
	var looks := 0
	var off := 0
	var wall := 0
	var since := Time.get_ticks_usec()
	var spent := 0
	for i in int(70 / STEP):
		since = Time.get_ticks_usec()
		traffic.update(STEP, car.handling, null, false, main.slide)
		spent += Time.get_ticks_usec() - since
		for c in traffic.cars:
			moved += c.velocity.length() * STEP
		if i % 240 == 0:
			for c in traffic.cars:
				looks += 1
				off += int(roads.distance_off(c.pos) > 1)
				wall += int(in_house(c.pos))
	expect("cars about", traffic.cars.size() > 25, traffic.cars.size())
	expect("average speed, m/s", moved / 70 / traffic.cars.size() > 1.8, moved / 70 / traffic.cars.size())
	expect("share of cars off the road", float(off) / looks < 0.02, float(off) / looks)
	expect("share of cars in walls", float(wall) / looks < 0.01, float(wall) / looks)
	expect("milliseconds for each step of traffic", spent / 1000.0 / (70 / STEP) < 2, spent / 1000.0 / (70 / STEP))

	# The siren, from right behind one car.
	var alarmed := []
	for siren in [false, true]:
		var c: TrafficCar = traffic.cars.filter(func(t: TrafficCar) -> bool: return t.velocity.length() > 5 and t.lane.width > 6)[0]
		for i in int(4 / STEP):
			car.handling.pos = c.pos - CarState.facing(c.heading) * 25
			car.handling.heading = c.heading
			traffic.update(STEP, car.handling, null, siren, main.slide)
		alarmed.append([c.speed, c.shift])
	expect("cars slow and pull over for the siren: speed, metres to the left", alarmed[1][0] <= 2.01 and alarmed[1][1] > alarmed[0][1], alarmed)

	# A hard hit from the side.
	var hit: TrafficCar = traffic.cars[0]
	var side := Vector2(cos(hit.heading), -sin(hit.heading))
	car.handling.pos = hit.pos + side * 2.4
	car.handling.heading = CarState.heading_to(car.handling.pos, hit.pos)
	car.handling.velocity = -side * 14
	for i in int(5 / STEP):
		traffic.update(STEP, car.handling, null, false, main.slide)
	expect("a hard hit knocks a car loose and it comes to rest", hit.loose < 0 and not in_house(hit.pos), hit.loose)


## Steps the people and the traffic together, as the game does.
func stroll(seconds: float, siren := false, each := Callable()) -> void:
	for i in int(seconds / STEP):
		main.traffic.update(STEP, car.handling, null, siren, main.slide, main.people.in_the_road())
		main.people.update(STEP, car.handling, null, main.traffic.cars, siren)
		if each:
			each.call(i)


func check_people() -> void:
	var people: People = main.people
	people.chance.seed = 5
	main.traffic.chance.seed = 5
	main.put_player(main.street.start.x, main.street.start.z, main.street.start.heading)
	# Nobody drives the police car: it is parked in the road.
	var tally := {"looks": 0, "road": 0, "wall": 0, "water": 0, "crossed": {}, "knocks": 0, "jumps": 0, "walked": 0.0}
	var before := {}
	var knock := func(_speed: float, _at: Vector2) -> void: tally.knocks += 1
	people.hit.connect(knock)
	stroll(75, false, func(i: int) -> void:
		for w in people.walkers:
			if before.has(w) and w.pos.distance_to(before[w]) > 0.12:
				tally.jumps += 1
			before[w] = w.pos
			if w.doing == Walker.Doing.CROSSING:
				tally.crossed[w] = true
		if i % 240 == 0:
			for w in people.walkers:
				tally.looks += 1
				tally.road += int(not w.on_road() and on_carriageway(w.pos))
				tally.wall += int(in_house(w.pos))
				tally.water += int(in_water(w.pos)))
	var moving := people.walkers.filter(func(w: Walker) -> bool: return w.speed > 0.5).size()
	expect("people about", people.walkers.size() >= People.COUNT - 6, people.walkers.size())
	expect("most of them are walking", moving > people.walkers.size() * 0.5, moving)
	expect("share standing in the road", float(tally.road) / tally.looks < 0.015, float(tally.road) / tally.looks)
	expect("share in walls or water", float(tally.wall + tally.water) / tally.looks < 0.01, [tally.wall, tally.water, tally.looks])
	expect("people cross roads", tally.crossed.size() >= 3, tally.crossed.size())
	expect("ordinary traffic hits nobody", tally.knocks == 0, tally.knocks)
	expect("nobody jumps from place to place", tally.jumps == 0, tally.jumps)

	var since := Time.get_ticks_usec()
	for i in 1200:
		people.update(STEP, car.handling, null, main.traffic.cars, false)
	var cost := (Time.get_ticks_usec() - since) / 1200000.0
	expect("milliseconds for each step of people", cost < 1.2, cost)

	# Driving at somebody, from far enough off to be seen and then from too close.
	for test: Array in [["from 30 m at 10 m/s", 30.0, 10.0, false], ["from 5 m at 16 m/s", 5.0, 16.0, true]]:
		tally.knocks = 0
		var target: Walker = people.walkers.filter(func(w: Walker) -> bool:
			return w.doing == Walker.Doing.WALKING and w.friend == null and w.speed > 0.8 and people.clear_view.call(w.pos, w.pos - CarState.facing(w.heading) * 32))[0]
		target.phone = false
		target.nerve = 0.3
		car.handling.heading = target.heading
		car.handling.pos = target.pos - CarState.facing(target.heading) * test[1]
		var reached := [false]
		for i in int(4 / STEP):
			car.handling.velocity = CarState.facing(car.handling.heading) * test[2] if i * STEP * test[2] < test[1] + 6 else Vector2.ZERO
			car.handling.pos += car.handling.velocity * STEP
			people.update(STEP, car.handling, null, [] as Array[TrafficCar], false)
			reached[0] = reached[0] or target.doing == Walker.Doing.FALLING
		expect("driving at someone %s knocks them over: %s" % [test[0], test[3]], reached[0] == test[3], reached[0])
		if reached[0]:
			car.handling.velocity = Vector2.ZERO
			for i in int(16 / STEP):
				people.update(STEP, car.handling, null, [] as Array[TrafficCar], false)
			expect("they get up again, clear of the walls", target.on_feet() and not in_house(target.pos), [target.doing, target.pos])
	people.hit.disconnect(knock)


func on_carriageway(at: Vector2) -> bool:
	for road: Dictionary in main.street.roads:
		if road.cars == "none" or road.class == "service":
			continue
		for i in range(1, road.points.size()):
			var a := Vector2(road.points[i - 1][0], road.points[i - 1][1])
			var b := Vector2(road.points[i][0], road.points[i][1])
			if Geometry2D.get_closest_point_to_segment(at, a, b).distance_to(at) < road.width / 2 - 0.4:
				return true
	return false


func check_sound() -> void:
	var sounds: Sounds = main.sounds
	sounds.choose(2)
	var named := sounds.siren_name()
	sounds.choose(2)
	expect("choosing a siren sounds it, choosing it again stops it", named == "Siren: Two-tone" and not sounds.siren_on, named)
	main.put_player(380, -81, -PI / 2 - 0.07)
	main.chase.phase = Chase.Phase.WAITING
	var honks := []
	for button: JoyButton in [JOY_BUTTON_LEFT_STICK, JOY_BUTTON_LEFT_SHOULDER]:
		for down in [true, false]:
			var event := InputEventJoypadButton.new()
			event.button_index = button
			event.pressed = down
			Input.parse_input_event(event)
			Input.flush_buffered_events()
			for i in 60:
				sounds.update(STEP, car, main.chase, main.traffic)
			honks.append(snappedf(sounds.horn.volume_linear, 0.1))
	expect("the horn sounds while the left stick is clicked, or the left shoulder button pressed", honks == [0.5, 0.0, 0.5, 0.0], honks)
	car.pedals = {"throttle": 1.0, "brake": 0.0, "steer": 0.0, "handbrake": false}
	var highest := 0.0
	var gears := {}
	for i in 720:
		car.handling.step(1, 0, 0, false, STEP)
		sounds.update(STEP, car, main.chase, main.traffic)
		highest = maxf(highest, sounds.rpm)
		gears[sounds.gear] = true
	expect("the engine works up through the gears", gears.size() >= 4 and highest < 4400 and highest > 3000, [gears.keys(), roundi(highest)])
	var skid := Sounds.slip(car)
	car.handling.velocity = CarState.facing(car.handling.heading + 0.5) * 15
	expect("tyres are quiet when gripping and loud when sliding", skid < 0.05 and Sounds.slip(car) > 0.8, [skid, Sounds.slip(car)])
	var playing := func() -> int: return sounds.crashes.filter(func(p: AudioStreamPlayer3D) -> bool: return p.playing).size()
	for p: AudioStreamPlayer3D in sounds.crashes:
		p.stop() # any left from earlier parts
	sounds.quiet_for = 0
	sounds.crash(0.5, Vector2.ZERO)
	var soft: int = playing.call()
	sounds.crash(12, Vector2.ZERO)
	expect("a hard hit is heard and a touch is not", soft == 0 and playing.call() == 1, [soft, playing.call()])


func check_music() -> void:
	var music: Music = main.music
	var chase: Chase = main.chase
	music.remembers = false
	music.on = true
	music.volume = 6
	var play := func(seconds: float) -> void:
		for i in int(seconds * 60):
			music.update(1.0 / 60, chase)
	chase.phase = Chase.Phase.WAITING
	play.call(3)
	expect("a quiet tune plays before a chase", music.cruise.volume_linear == 1 and music.pursuit.volume_linear == 0, music.words)
	var quiet := music.tune
	music.next()
	expect("the next tune is a different one", music.tune != quiet and music.cruise.stream == music.streams[Music.CRUISING[music.tune][0]], music.words)
	chase.start(car.handling)
	chase.visible = true
	play.call(1)
	var first := music.words
	expect("a chase has its own tune, and the quiet one waits", music.pursuit.volume_linear == 1 and music.cruise.stream_paused and music.pursuit.stream.loop, first)
	chase.visible = false
	play.call(3)
	var muffled := music.filter.cutoff_hz
	chase.visible = true
	play.call(2)
	expect("the tune is muffled while the suspect is out of sight, in hertz", muffled < 700 and music.filter.cutoff_hz > 19000, [roundi(muffled), roundi(music.filter.cutoff_hz)])
	chase.elapsed = 5
	play.call(0.1)
	chase.start(car.handling)
	play.call(0.1)
	expect("another chase has another tune", music.words != first, music.words)
	chase.phase = Chase.Phase.CAUGHT
	play.call(1)
	expect("an arrest stops the chase's tune and has its own ending", music.pursuit.volume_linear == 0 and music.ending.stream == music.streams.arrested and music.cruise.volume_linear == 0, music.ending.stream.get_length())
	music.ending.stop()
	play.call(3)
	expect("then the quiet tune carries on", music.cruise.volume_linear == 1 and not music.cruise.stream_paused, music.cruise.get_playback_position())
	music.switch()
	var silent := AudioServer.is_bus_mute(music.bus)
	music.turn(1)
	expect("music can be turned off, and turning it up brings it back", silent and not AudioServer.is_bus_mute(music.bus) and music.volume == 7, music.words)
	for file: String in Music.CHASING.map(func(t: Array) -> String: return t[0]):
		var stream: AudioStreamOggVorbis = music.streams[file]
		expect("%s goes round without its opening, in seconds" % file, stream.loop_offset > 2 and stream.get_length() - stream.loop_offset > 60, [stream.loop_offset, stream.get_length()])
	chase.phase = Chase.Phase.WAITING


## Lets the radio run for some seconds, with everything said in no time. Gives what was said.
func listen(seconds: float) -> Array[String]:
	var radio: Radio = main.radio
	var heard: Array[String] = []
	for i in int(seconds / STEP):
		radio.update(STEP, main.chase, main.hud.street_at)
		if radio.player.playing:
			radio.player.stop()
			if radio.words and (heard.is_empty() or heard[-1] != radio.words):
				heard.append(radio.words)
	return heard


func check_radio() -> void:
	var radio: Radio = main.radio
	var chase: Chase = main.chase
	radio.remembers = false
	radio.on = true
	var bad := []
	for entry: Array in radio.book.clips:
		var stream := AudioStreamOggVorbis.load_from_buffer(radio.bank.slice(int(entry[2]), int(entry[2] + entry[3])))
		if not stream or absf(stream.get_length() - entry[4]) > 0.05:
			bad.append(entry[1])
	expect("%d clips can all be played, but not" % radio.book.clips.size(), bad.is_empty() and radio.book.clips.size() > 500, bad)
	var drivable := {}
	for road: Dictionary in main.street.roads:
		if road.name and road.cars != "none" and road.class != "service":
			drivable[road.name] = true
	var unknown: Array = radio.book.streets.four_seven.keys().filter(func(n: String) -> bool: return not drivable.has(n))
	expect("streets the radio knows that are not on the map", unknown.is_empty(), unknown)

	chase.phase = Chase.Phase.WAITING
	var idle := listen(200)
	expect("officers chat while there is no chase", idle.size() >= 6, idle.slice(0, 4))
	var suspect := chase.suspect
	var from := road_named("Park Street")
	var to := road_named("Hotwell Road")
	chase.phase = Chase.Phase.CHASING
	chase.elapsed = 0
	chase.visible = true
	chase.rams = 0
	suspect.damage = 0
	suspect.speed = 18
	suspect.high = false
	suspect.heading = 0
	suspect.pos = from[from.size() / 2]
	var said := listen(4)
	expect("a chase is called in, with the street", said.size() >= 3 and "Park Street" in said[-1], said)
	var tell := func(clips: Array) -> Array: return clips.map(func(clip: float) -> String: return "%s: %s" % [radio.book.names[radio.book.clips[int(clip)][0]], radio.book.clips[int(clip)][1]])
	expect("after control says who the suspect is", said.slice(1, -1) == tell.call(radio.story.who), said)
	suspect.pos = to[to.size() / 2]
	suspect.heading = PI / 2
	said = listen(2)
	expect("a turn is called out, with the next street", said.size() == 2 and "left" in said[0].to_lower() and "Hotwell Road" in said[1], said)
	said = listen(12)
	expect("the officer does not repeat the street", said.size() > 0 and not said.any(func(w: String) -> bool: return "Hotwell Road" in w), said)
	expect("the helicopter is not heard before it arrives", not said.any(func(w: String) -> bool: return "HB99" in w), radio.air_over)
	var more := []
	for at: float in Radio.TELL_AT:
		chase.elapsed = at + 1
		more.append(listen(2).slice(0, radio.story.more[more.size()].size()))
	expect("more about the suspect comes out later", more == radio.story.more.map(tell), more)
	chase.elapsed = Radio.AIR_OVER_AFTER + 1
	said = listen(1)
	expect("the helicopter's crew say when they are overhead", said.size() > 0 and "HB99" in said[0], said)
	chase.visible = false
	said = listen(4)
	expect("losing sight is reported, and the crew say where the car is", said.size() == 3 and "HB99" in said[1] and "HB99" in said[2] and "Hotwell Road" in said[2], said)
	suspect.pos = from[from.size() / 2]
	said = listen(7)
	expect("and again when it is somewhere else", said.size() == 1 and "HB99" in said[0] and "Park Street" in said[0], said)
	chase.visible = true
	said = listen(1)
	expect("so is finding it", said.size() >= 1 and "HB47" in said[0], said)
	chase.phase = Chase.Phase.CAUGHT
	said = listen(3)
	expect("an arrest is reported", said.any(func(w: String) -> bool: return "detained" in w or "custody" in w), said)
	var ending: Array = tell.call(radio.story.caught)
	expect("and how the suspect took it", said.slice(-ending.size()) == ending, said)
	var met := {}
	var twice := 0
	for i in radio.book.stories.size() * 3:
		var before := radio.story
		chase.phase = Chase.Phase.CHASING
		chase.elapsed = 0
		radio.update(STEP, chase, main.hud.street_at)
		met[radio.story.who[0]] = true
		twice += int(radio.story == before)
		chase.phase = Chase.Phase.ESCAPED
		said = listen(3)
		ending = tell.call(radio.story.escaped)
		if said.slice(-ending.size()) != ending:
			twice += 100
	expect("every suspect has a turn, %d of them, never twice running" % met.size(), met.size() == radio.book.stories.size() and twice == 0, twice)
	radio.switch()
	expect("the radio can be turned off", listen(120).is_empty() and radio.words == "" and not radio.talking(), radio.on)
	radio.switch()
	chase.phase = Chase.Phase.WAITING


func click(down: bool) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_RIGHT
	event.pressed = down
	event.position = main.hud.get_node("Map").get_global_rect().get_center() # the map must not keep it
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func drag(x: float, y: float, down := true) -> void:
	var event := InputEventMouseMotion.new()
	event.button_mask = MOUSE_BUTTON_MASK_RIGHT if down else 0
	event.screen_relative = Vector2(x, y)
	Input.parse_input_event(event)
	Input.flush_buffered_events()


## Pushes the right stick of a gamepad to the right and downwards.
func push(x: float, y: float, device := 0) -> void:
	for axis: Array in [[JOY_AXIS_RIGHT_X, x], [JOY_AXIS_RIGHT_Y, y]]:
		var event := InputEventJoypadMotion.new()
		event.device = device
		event.axis = axis[0]
		event.axis_value = axis[1]
		Input.parse_input_event(event)
	Input.flush_buffered_events()


## Which way the camera looks: degrees to the left of the car's heading, and degrees upwards.
func view() -> Vector2:
	var way: Vector3 = -main.camera.global_basis.z
	return Vector2(rad_to_deg(angle_difference(car.handling.heading, atan2(-way.x, -way.z))), rad_to_deg(asin(way.y)))


## Looking round the car with the right mouse button held, and with the right stick.
func check_mouse() -> void:
	main.put_player(380, -81, -PI / 2 - 0.07)
	var after := func(seconds: float) -> void:
		for i in int(seconds * 60):
			main._follow(1.0 / 60)
	after.call(1)
	var usual := view()
	var place: Vector3 = main.camera.position
	drag(300, 100)
	after.call(0.1)
	expect("moving the mouse without the button changes nothing", view().is_equal_approx(usual), view())
	click(true)
	drag(PI / 2 / LookAround.SPEED, 0)
	after.call(0.1)
	expect("dragging to the right looks to the right, degrees", absf(view().x + 90) < 1, view())
	drag(0, 100)
	after.call(0.1)
	expect("dragging down looks down from higher up", view().y < usual.y - 15 and main.camera.position.y > place.y + 1, view())
	drag(0, -5000)
	after.call(0.1)
	var ground := Terrain.surface(Vector2(main.camera.position.x, main.camera.position.z), car.position.y)
	expect("dragging up looks up, with the camera above the ground", view().y > 5 and main.camera.position.y > ground + 1, view())
	drag(0, 5000)
	after.call(0.1)
	expect("looking down stops before it is overhead", view().y > -75 and view().y < -45, view())
	click(false)
	drag(200, 200)
	var kept := view()
	after.call(5)
	expect("the view stays when let go in a car that stands still", view().is_equal_approx(kept), view())
	car.handling.velocity = CarState.facing(car.handling.heading) * 10
	after.call(4)
	expect("it swings back once the car moves, degrees from behind it", absf(view().x) < 1 and absf(main.look.lift) < 0.01, view())
	click(true)
	drag(400, 0)
	after.call(5)
	expect("but not while the button is held", view().x < -80, view())
	main.look.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	expect("going to another window lets go", not main.look.held, main.look.held)
	main.put_player(380, -81, -PI / 2 - 0.07)
	after.call(0.1)
	expect("starting again looks straight ahead", main.look.turn == 0 and main.look.lift == 0, view())
	click(true)
	drag(100, 0)
	var turned: float = main.look.turn
	drag(100, 0, false)
	drag(100, 0, false)
	expect("a button that came up unheard lets go", turned != 0 and not main.look.held and main.look.turn == turned, [turned, main.look.turn])
	click(false)
	main.look.clear()
	Pad.hand = -1
	push(1, 0)
	push(-0.7, 0.4, 1)
	after.call(3)
	expect("a gamepad that nobody has used does not turn the view", main.look.turn == 0 and main.look.lift == 0, view())
	push(0, 0)
	await pad(JOY_BUTTON_LEFT_SHOULDER)
	after.call(3)
	expect("nor does another one beside the one in use", Pad.hand == 0 and main.look.turn == 0 and main.look.lift == 0, view())
	push(0, 0, 1)
	push(1, 0)
	after.call(8)
	var stuck: float = main.look.turn
	after.call(2)
	expect("a stick that is stuck stops turning it", main.look.turn == stuck, view())
	push(0, 0)
	after.call(0.1)
	main.look.clear()
	push(0.15, -0.1)
	after.call(2)
	expect("a stick that does not rest quite in the middle changes nothing", main.look.turn == 0 and main.look.lift == 0, view())
	push(1, 0)
	after.call(0.5)
	expect("the right stick pushed right looks right", view().x < -60 and view().x > -100, view())
	push(0, -1)
	after.call(1)
	expect("pushed up it looks up", view().y > 5, view())
	push(0, 1)
	after.call(2)
	expect("pushed down it looks down", view().y < -45, view())
	push(0.6, 0)
	kept = view()
	after.call(0.5)
	expect("a smaller push turns more slowly", absf(angle_difference(deg_to_rad(kept.x), deg_to_rad(view().x))) < deg_to_rad(30), view())
	push(0, 0)
	kept = view()
	after.call(3)
	expect("let go, the view stays in a car that stands still", view().is_equal_approx(kept), view())
	car.handling.velocity = CarState.facing(car.handling.heading) * 10
	push(-1, 0)
	after.call(0.5)
	push(0, 0)
	kept = Vector2(main.look.turn, main.look.lift)
	after.call(0.8)
	var waited := kept == Vector2(main.look.turn, main.look.lift) and absf(kept.x) > 0.2
	after.call(4)
	expect("in a moving car it waits and then swings back", waited and absf(view().x) < 1 and absf(main.look.lift) < 0.01, [kept, view()])
	# Looking behind, while the view is also turned to the side.
	main.put_player(380, -81, -PI / 2 - 0.07)
	main.look.turn = 0.8
	main.look.lift = 0.3
	after.call(0.1)
	kept = view()
	var click_stick := func(down: bool) -> void:
		var event := InputEventJoypadButton.new()
		event.button_index = JOY_BUTTON_RIGHT_STICK
		event.pressed = down
		Input.parse_input_event(event)
		Input.flush_buffered_events()
	click_stick.call(true)
	push(0.5, 0.3)
	main._follow(1.0 / 60)
	var ahead: float = (main.camera.position - car.position).dot(-car.global_basis.z)
	expect("clicking the right stick looks behind at once, from in front of the car", absf(view().x) > 179 and absf(view().y - usual.y) < 1 and ahead > 5, [view(), ahead])
	after.call(3)
	expect("for as long as it is pressed", absf(view().x) > 179, view())
	push(0, 0)
	click_stick.call(false)
	main._follow(1.0 / 60)
	expect("let go, the view is as it was before", view().is_equal_approx(kept), view())
	hold(KEY_C, true)
	main._follow(1.0 / 60)
	var with_key := view()
	hold(KEY_C, false)
	main._follow(1.0 / 60)
	expect("C does the same", absf(with_key.x) > 179 and view().is_equal_approx(kept), [with_key, view()])
	# At every angle, in the middle of every street with a name.
	var bad := []
	var seen := 0
	for road: Dictionary in main.street.roads:
		if not road.get("name") or road.get("heights") != null:
			continue
		var line := _line(road.points)
		var middle := line[line.size() / 2]
		car.put_at(middle.x, middle.y, CarState.heading_to(line[0], line[1]))
		main.yaw = car.handling.heading
		for step in 12:
			main.look.turn = step * TAU / 12 - PI
			var back := CarState.facing(car.handling.heading + main.look.turn + PI)
			if not main.clear_view(middle, middle + back * 0.9):
				continue # the car would not fit there
			for lift: float in [LookAround.LOWEST, 0.0, LookAround.HIGHEST]:
				main.look.lift = lift
				main._follow(0.0)
				seen += 1
				var eye: Vector3 = car.global_transform.affine_inverse() * main.camera.position
				var spot := Vector2(main.camera.position.x, main.camera.position.z)
				var inside := absf(eye.x) < 1.1 and absf(eye.z) < 2.5 and eye.y < 1.9
				if inside or not main.clear_view(car.handling.pos, spot):
					bad.append([road.name, step, lift, "in the car" if inside else "behind a wall"])
	expect("views from inside the car or behind a wall, of %d" % seen, bad.is_empty(), [bad.size(), bad.slice(0, 5)])
	main.look.clear()


## Every place to start is on its own street, facing along it, with room to drive off and to be chased from.
func check_areas() -> void:
	expect("the game begins by asking where to start", menu_first, menu_first)
	for i in Areas.ALL.size():
		var area: Dictionary = Areas.ALL[i]
		main.start_in(i)
		main._follow(0.0)
		expect("%s is in view at once, m" % area.name, main.camera.position.distance_to(car.position) < 10, main.camera.position.distance_to(car.position))
		await physics_frame
		var from: Vector2 = car.handling.pos
		expect("%s starts on" % area.name, main.hud.street_at(from, car.handling.high) == area.street, main.hud.street_at(from, car.handling.high))
		expect("  on the road, close to the place meant, m", roads.distance_off(from) < -1 and from.distance_to(area.near) < 12, [roads.distance_off(from), from.distance_to(area.near)])
		expect("  with a picture", ResourceLoader.exists("res://areas/%s.jpg" % area.picture), area.picture)
		var way: Vector2 = CarState.facing(car.handling.heading)
		expect("  facing the right way", way.dot((area.towards - from).normalized()) > 0.6, way)
		drive(3, 1)
		expect("  the way ahead is clear, m", car.handling.pos.distance_to(from) > 18 and not car.scraping, car.handling.pos.distance_to(from))
		main.reset()
		expect("  R comes back to it", car.handling.pos.distance_to(from) < 0.1, car.handling.pos)
		main.chase.start(car.handling)
		expect("  a chase starts near, m", main.chase.distance < 130 and main.chase.distance > 20, main.chase.distance)
		for n in int(3 / STEP):
			main.traffic.update(STEP, car.handling, null, false, main.slide)
		expect("  there is traffic", main.traffic.cars.size() > 1, main.traffic.cars.size())
	# With the keys, in the middle of a chase.
	var before: Vector2 = car.handling.pos
	main.chase.start(car.handling)
	press(KEY_L)
	await process_frame
	await process_frame
	expect("L stops the game and asks", paused and main.menu.visible and not main.hud.visible, main.menu.visible)
	press(KEY_ESCAPE)
	await process_frame
	await process_frame
	expect("Esc goes back to the same chase", not paused and not main.menu.visible and main.chase.phase == Chase.Phase.CHASING and car.handling.pos == before, car.handling.pos)
	press(KEY_L)
	await process_frame
	await process_frame
	press(KEY_3)
	await process_frame
	await process_frame
	expect("3 starts in the third area, with no chase", main.area == 2 and not paused and main.chase.phase == Chase.Phase.WAITING, main.area)
	press(KEY_L)
	await process_frame
	await process_frame
	press(KEY_DOWN)
	await process_frame
	press(KEY_ENTER)
	await process_frame
	await process_frame
	expect("the arrows and Enter choose the next one", main.area == 3 and not paused, main.area)

	# With a gamepad, whose buttons do other things in the game.
	for button: JoyButton in [JOY_BUTTON_X, JOY_BUTTON_A, JOY_BUTTON_START]:
		var last: int = main.area
		car.use_car(false)
		await pad(JOY_BUTTON_BACK)
		var asked: bool = paused and main.menu.visible
		await pad(JOY_BUTTON_DPAD_DOWN)
		await pad(JOY_BUTTON_DPAD_RIGHT)
		await pad(button)
		expect("a gamepad chooses the next area and the other car, with button %d" % button, asked and main.area == last + 1 and car.unmarked and not paused, [asked, main.area, car.unmarked])
		expect("  and that button does nothing else", not main.sounds.siren_on and main.chase.phase == Chase.Phase.WAITING, main.sounds.siren_on)
	await pad(JOY_BUTTON_BACK)
	await stick(0.6, 1)
	await stick(0, 0)
	expect("a stick pushed down, a little to the right, moves one area and keeps the car", main.menu.area == main.area + 1 and main.menu.car == 1, [main.menu.area, main.menu.car])
	await stick(-0.9, 0.1)
	await stick(0, 0)
	expect("pushed to the left it chooses the first car", main.menu.car == 0, main.menu.car)
	await pad(JOY_BUTTON_B)
	expect("B goes back without a new chase or car", not paused and car.unmarked and main.chase.phase == Chase.Phase.WAITING, main.chase.phase)
	car.use_car(false)
	main.start_in(0)


func pad(button: JoyButton) -> void:
	for down in [true, false]:
		var event := InputEventJoypadButton.new()
		event.button_index = button
		event.pressed = down
		Input.parse_input_event(event)
	await process_frame
	await process_frame


## Moves the left stick, one direction after the other, as a gamepad reports it.
func stick(x: float, y: float) -> void:
	for axis: Array in [[JOY_AXIS_LEFT_Y, y], [JOY_AXIS_LEFT_X, x]]:
		var event := InputEventJoypadMotion.new()
		event.axis = axis[0]
		event.axis_value = axis[1]
		Input.parse_input_event(event)
	await process_frame
	await process_frame


## Flies the helicopter through a chase with a police car that stays where it is, then one arrest and one escape.
func check_helicopter() -> void:
	var chase: Chase = main.chase
	var helicopter: Helicopter = main.helicopter
	main.put_player(main.street.start.x, main.street.start.z, main.street.start.heading)
	main.traffic.count = 0
	var place := func() -> Vector3: return Vector3(chase.suspect.pos.x, chase.suspect.y, chase.suspect.pos.y)
	var fly := func(seconds: float, each := Callable()) -> void:
		for i in int(seconds * 60):
			for half in 2:
				chase.update(STEP, car.handling, main.suspect_car.move)
			helicopter.update(1.0 / 60, chase, place.call(), car.position)
			if each:
				each.call()
	var flat := func(a: Vector3, b: Vector3) -> float: return Vector2(a.x - b.x, a.z - b.z).length()
	chase.phase = Chase.Phase.WAITING
	fly.call(1)
	expect("no helicopter without a chase", helicopter.doing == Helicopter.Doing.AWAY and not helicopter.visible and not helicopter.sound.playing, helicopter.doing)
	var early := []
	var arrivals := []
	var apart := []
	var lowest := INF
	for n in 3:
		chase.chance.seed = n * 551 + 2
		chase.phase = Chase.Phase.WAITING
		fly.call(0.1)
		chase.start(car.handling)
		fly.call(5)
		early.append(helicopter.doing)
		chase.elapsed = Helicopter.SETS_OFF_AFTER - 1
		var took := chase.elapsed
		while took < 90 and helicopter.brightness < 1:
			fly.call(0.1)
			took += 0.1
		arrivals.append(snappedf(took, 0.1))
		fly.call(4) # the light swings onto the car
		var tally := {"apart": 0.0, "lit": 0, "looks": 0, "low": INF}
		fly.call(35, func() -> void:
			chase.phase = Chase.Phase.CHASING # it does not get away
			chase.escape = 0
			tally.looks += 1
			tally.lit += int(flat.call(helicopter.aim, place.call()) < Helicopter.POOL)
			tally.apart = maxf(tally.apart, flat.call(helicopter.aim, place.call()))
			tally.low = minf(tally.low, helicopter.position.y - Terrain.ground(Vector2(helicopter.position.x, helicopter.position.z))))
		apart.append([snappedf(float(tally.lit) / tally.looks, 0.01), snappedf(tally.apart, 0.1)])
		lowest = minf(lowest, tally.low)
	expect("it does not come at the start of a chase", early.all(func(d: Helicopter.Doing) -> bool: return d == Helicopter.Doing.AWAY), early)
	expect("its light is on after, s", arrivals.max() < 67 and arrivals.min() > 57, arrivals)
	expect("the light stays on the car: share of the time, and furthest off in m", apart.all(func(a: Array) -> bool: return a[0] > 0.97), apart)
	expect("it stays high above the ground, m", lowest > 45, lowest)
	expect("it can be heard", helicopter.sound.playing and helicopter.sound.volume_linear > 0.3, helicopter.sound.volume_linear)
	chase.phase = Chase.Phase.CAUGHT
	car.position = place.call()
	fly.call(20)
	expect("it circles above an arrest with its light on the car", helicopter.brightness == 1 and flat.call(helicopter.position, place.call()) < 45 and flat.call(helicopter.aim, place.call()) < 3, [flat.call(helicopter.position, place.call()), flat.call(helicopter.aim, place.call())])
	car.position += Vector3(150, 0, 0)
	fly.call(8)
	expect("and leaves when the player does", helicopter.doing == Helicopter.Doing.LEAVING and helicopter.brightness == 0, helicopter.doing)
	fly.call(30)
	expect("until it is gone", helicopter.doing == Helicopter.Doing.AWAY and not helicopter.sound.playing, helicopter.doing)
	chase.start(car.handling)
	chase.elapsed = Helicopter.SETS_OFF_AFTER
	fly.call(12)
	chase.phase = Chase.Phase.ESCAPED
	fly.call(3)
	var searching := helicopter.brightness
	fly.call(4)
	expect("after an escape its light searches and goes out", searching == 1 and helicopter.brightness == 0, [searching, helicopter.brightness])
	chase.start(car.handling)
	chase.elapsed = Helicopter.SETS_OFF_AFTER
	fly.call(1)
	expect("a later chase calls it back", helicopter.doing == Helicopter.Doing.FOLLOWING, helicopter.doing)
	fly.call(12)
	chase.start(car.handling)
	fly.call(1)
	expect("a new chase sends it off, with its light out", helicopter.doing == Helicopter.Doing.LEAVING and helicopter.brightness == 0, [helicopter.doing, helicopter.brightness])
	chase.phase = Chase.Phase.WAITING
	fly.call(0.1)
	main.traffic.count = Traffic.COUNT


## The marked and the unmarked car, their lamps, and choosing between them.
func check_cars() -> void:
	var own := {
		false: ["lamp_left", "lamp_right", "strobe_0", "strobe_1", "red_0", "red_1", "head_0", "head_1"],
		true: ["visor_0", "visor_1", "covert_0", "covert_1", "rear_0", "rear_1", "cluster_0", "cluster_1", "main_0", "main_1", "sign"]}
	car.set_process(false)
	for unmarked: bool in [true, false, true, false]:
		var name := "unmarked" if unmarked else "marked"
		car.use_car(unmarked)
		var found := car.lamps.keys()
		found.sort()
		var wanted: Array = own[unmarked] + ["brake"]
		wanted.sort()
		expect("the %s car has its own lamps and no others" % name, found == wanted, found)
		expect("  and one model", car.find_children("Model*", "", false, false).size() == 1 and car.body.has_node("Marked") != unmarked and car.body.has_node("Unmarked") == unmarked, car.get_child_count())
		var paint: Color
		for mesh: MeshInstance3D in car.look.model.find_children("*", "MeshInstance3D", true, false):
			var from := mesh.mesh.surface_get_material(0)
			if from and from.resource_name == "body":
				paint = mesh.material_override.get_shader_parameter("colour")
				expect("  with markings, or without", (mesh.material_override.get_shader_parameter("picture") == null) == unmarked, mesh.name)
		expect("  in its colour", (paint.b > paint.r * 3) == unmarked, paint)
		car.lights_on = false
		var lit := []
		for t in 100:
			car.flash(t * 0.02)
			lit += car.lamps.keys().filter(func(n: String) -> bool: return car.lamps[n].emission_energy_multiplier > 0)
			lit += car.beacons.filter(func(light: OmniLight3D) -> bool: return light.light_energy > 0)
		expect("  dark with the lights off", lit.is_empty(), lit)
		car.lights_on = true
		var on := {}
		var together := []
		for t in 200:
			car.flash(t * 0.02)
			for n: String in own[unmarked]:
				if car.lamps[n].emission_energy_multiplier > 0:
					on[n] = on.get(n, 0) + 1
					if n.ends_with("_0") and car.lamps[n.replace("_0", "_1")].emission_energy_multiplier > 0:
						together.append(n)
		expect("  all of them come on", on.size() == own[unmarked].size(), on)
		expect("  and off again, but the sign", on.keys().filter(func(n: String) -> bool: return on[n] == 200) == (["sign"] if unmarked else []), on)
		expect("  the two sides take turns", together.is_empty(), together)
		car.lights_on = false
	# Choosing with the keys. Leaving the menu without starting changes nothing.
	for keys: Array in [[KEY_RIGHT, KEY_ESCAPE, false], [KEY_RIGHT, KEY_ENTER, true], [KEY_ENTER, KEY_NONE, true], [KEY_LEFT, KEY_2, false]]:
		press(KEY_L)
		await process_frame
		await process_frame
		for key: Key in keys.slice(0, 2):
			if key != KEY_NONE:
				press(key)
				await process_frame
				await process_frame
		expect("after %s the car is unmarked" % " ".join(keys.slice(0, 2).map(OS.get_keycode_string)), car.unmarked == keys[2] and not paused, car.unmarked)
	press(KEY_L)
	await process_frame
	await process_frame
	expect("the menu shows the car in use", main.menu.cards[0].button_pressed and not main.menu.cards[1].button_pressed, main.menu.car)
	main.menu.cards[1].pressed.emit()
	main.menu.choose(0)
	expect("and a click on the other one works", car.unmarked, car.unmarked)
	drive(3, 1)
	expect("the unmarked car drives, m/s", car.handling.forward_speed() > 10, car.handling.forward_speed())
	car.show_state(STEP)
	car.use_car(false)
	main.start_in(0)
	car.set_process(true)


func hold(key: Key, down: bool) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = key
	event.pressed = down
	Input.parse_input_event(event)
	Input.flush_buffered_events()


## Drives into the wall of a house at a speed, turned from it by some degrees. Returns the speed that the blow took.
func crash_into_wall(speed: float, degrees := 0.0) -> float:
	var heading := deg_to_rad(20)
	main.put_player(430, -78, heading)
	car.mend()
	var wall: Dictionary = main._look(car.handling.pos, car.handling.pos + CarState.facing(heading) * 200)
	var out := Vector2(wall.normal.x, wall.normal.z)
	if out.dot(CarState.facing(heading)) > 0:
		out = -out
	var at := Vector2(wall.position.x, wall.position.z)
	heading = CarState.heading_to(out, Vector2.ZERO)
	main.put_player(at.x + out.x * 5, at.y + out.y * 5, heading + deg_to_rad(degrees))
	car.handling.velocity = -out * speed
	var hardest := [0.0]
	var note := func(hard: float, _at: Vector2) -> void: hardest[0] = maxf(hardest[0], hard)
	car.bumped.connect(note)
	drive(5.5 / speed + 0.5, 0)
	car.bumped.disconnect(note)
	return hardest[0]


func check_damage() -> void:
	# The sums of a crash.
	for degrees: float in [0, 35, 90, 180]:
		var a := CarState.new()
		var b := CarState.new()
		a.mass = 2050
		b.mass = 1250
		for c: CarState in [a, b]:
			c.crumple = Crumple.new(c.half, c.wide, 1.6, Vector2(1.2, 0.8))
		a.velocity = Vector2(0, -16)
		b.heading = deg_to_rad(degrees)
		b.pos = Vector2(0.8, -4)
		var hit := 0.0
		for i in 60:
			hit = maxf(hit, CarState.collide(a, b))
			a.pos += a.velocity * STEP
			b.pos += b.velocity * STEP
		var kept := a.velocity * a.mass + b.velocity * b.mass
		expect("at %d degrees, weight times speed is the same before and after" % degrees, kept.distance_to(Vector2(0, -16 * 2050)) < 1 and hit > 9, [hit, kept / 2050])
		expect("  the lighter car is damaged more, and an uneven hit turns it", b.crumple.harm > a.crumple.harm and a.crumple.harm > 0 and absf(b.yaw_rate) > 0.15, [a.crumple.harm, b.crumple.harm, a.yaw_rate, b.yaw_rate])
		var energy := a.velocity.length_squared() * a.mass + b.velocity.length_squared() * b.mass + a.yaw_rate ** 2 * a.inertia() + b.yaw_rate ** 2 * b.inertia()
		expect("  no energy comes from nowhere", energy < 256 * 2050, energy / (256 * 2050))

	# Into a wall, faster and faster.
	var crushed := []
	var health := []
	for speed: float in [1.4, 5, 10, 15, 25, 35]:
		var lost := crash_into_wall(speed)
		crushed.append(snappedf(car.crumple.nose, 0.01))
		health.append(snappedf(car.handling.health, 0.01))
		print("      at %d mph: lost %.1f m/s, crush %.2f m, corners %s, harm %.2f, turning %.2f, moving %.1f" % [speed * 2.237, lost, car.crumple.nose, car.crumple.corners, car.crumple.harm, car.handling.yaw_rate, car.handling.forward_speed()])
	var rising := range(1, crushed.size()).all(func(i: int) -> bool: return crushed[i] >= crushed[i - 1])
	expect("metres of crush grow with speed, from none at walking pace", rising and crushed[0] == 0 and crushed[1] > 0.03 and crushed[1] < 0.3 and crushed[3] > 0.35, crushed)
	expect("the engine suffers, but never stops", health[0] == 1 and health[-1] < 0.7 and health[-1] >= 0.5, health)
	var cabin := 0.0
	var worst := 0.0
	for z in range(-23, 24):
		for x in range(-9, 10, 3):
			var by := car.crumple.shift_at(Vector3(x / 10.0, 0.7, z / 10.0)).length()
			worst = maxf(worst, by)
			if z > -8 and z < 13:
				cabin = maxf(cabin, by)
	expect("the cabin holds in the worst crash, while the front folds up", cabin < 0.2 and worst > 0.5, [cabin, worst])
	var from := car.handling.pos
	car.handling.velocity = Vector2.ZERO
	drive(1.5, 0, 1)
	expect("a wreck can still back away", car.handling.pos.distance_to(from) > 1, car.handling.pos.distance_to(from))
	main.put_player(380, -81, -PI / 2 - 0.07)
	from = car.handling.pos
	drive(5, 1)
	expect("and drive on, slower: m/s after 5 s", car.handling.forward_speed() > 9 and car.handling.pos.distance_to(from) > 20, car.handling.forward_speed())

	# One corner at a time.
	for degrees: float in [-35, 35]:
		crash_into_wall(14, degrees)
		var c := car.crumple.corners
		var left := degrees < 0
		expect("turned %d degrees, one front corner takes it and the car pulls to that side" % degrees, (c[0] > c[1] + 0.1) == left and (c[1] > c[0] + 0.1) != left and (car.handling.pull > 0.003) == left and absf(car.handling.pull) > 0.003, [c, car.handling.pull])
		expect("  and the lamp there goes out", car.beams.size() == 2, car.handling.yaw_rate)
		car.flash(0.1)
		expect("  while the other still shines", (car.beams[0].light_energy < 3) == left and (car.beams[1].light_energy < 3) != left, [car.beams[0].light_energy, car.beams[1].light_energy])
	car.mend()
	var untouched := car.crumple.nose == 0 and car.handling.health == 1 and car.handling.pull == 0 and car.look.fixed.all(func(e: Array) -> bool: return (e[0] as Node3D).position.is_equal_approx(e[1]) or e[2].is_zero_approx())
	expect("mended, it is as new", untouched and car.crumple.moved.count(Vector3.ZERO) == car.crumple.moved.size(), car.crumple.nose)

	# How long the sums take, as they must not make the picture stutter.
	var since := Time.get_ticks_usec()
	for i in 10:
		car.crumple.press(Vector2(0, -2.3), Vector2(0, 1), 9, 1, Vector2.ZERO, 0, 0)
	expect("milliseconds for a crash", (Time.get_ticks_usec() - since) / 10000.0 < 16, (Time.get_ticks_usec() - since) / 10000.0)
	since = Time.get_ticks_usec()
	for i in 10:
		car.crumple.scrape(Vector2(0.95, -1), 0.05)
	expect("milliseconds for a scrape", (Time.get_ticks_usec() - since) / 10000.0 < 6, (Time.get_ticks_usec() - since) / 10000.0)
	car.mend()

	# More wrecks than there is room for.
	var wrecks: Array[TrafficCar] = []
	for i in 40:
		var wreck := TrafficCar.new()
		wreck.kind = Traffic.KINDS[i % 5]
		wreck.half = wreck.kind.half
		wreck.struck(Vector2(0, -wreck.half), Vector2(0, 1), 9)
		wrecks.append(wreck)
	var layers := wrecks.map(func(w: TrafficCar) -> int: return w.crumple.layer).filter(func(n: int) -> bool: return n > 0)
	var twice := layers.filter(func(n: int) -> bool: return layers.count(n) > 1)
	expect("each dented car has its own dents", twice.is_empty() and layers.size() == Crumple.LAYERS - 3 and wrecks[-1].crumple.layer > 0 and layers.min() > 2, layers)
	wrecks.clear()

	# A nudge behind the back wheel turns the suspect round, and it drives on.
	var chase: Chase = main.chase
	main.traffic.count = 0
	main.traffic.cars.clear()
	var line := road_named("Hotwell Road")
	chase.chance.seed = 5
	chase.start(car.handling)
	var suspect := chase.suspect
	for i in int(3 / STEP):
		chase.update(STEP, car.handling, main.suspect_car.move)
	var ahead := CarState.facing(suspect.heading)
	var right := Vector2(-ahead.y, ahead.x)
	car.put_at((suspect.pos - ahead * 2.4 - right * 1.95).x, (suspect.pos - ahead * 2.4 - right * 1.95).y, suspect.heading - 0.12, suspect.y)
	car.handling.velocity = suspect.velocity + right * 5 + ahead * 1
	var was := suspect.heading
	var round := 0.0
	var skidded := false
	for i in int(8 / STEP):
		if i < 40:
			car.handling.pos += car.handling.velocity * STEP
		chase.update(STEP, car.handling, main.suspect_car.move)
		skidded = skidded or suspect.adrift > 0
		if skidded and i < 2.5 / STEP:
			round = maxf(round, absf(angle_difference(was, suspect.heading)))
	expect("a nudge beside the back wheel spins the suspect, degrees", skidded and rad_to_deg(round) > 25, rad_to_deg(round))
	expect("who then gets going again", suspect.adrift == 0 and absf(suspect.speed) > 3, suspect.speed)
	chase.phase = Chase.Phase.WAITING
	main.traffic.count = Traffic.COUNT
	main.start_in(0)


## Puts the police car beside the suspect's tail, both at a speed, `side` metres to the right of its middle and `back`
## metres behind it, and steers in for up to `seconds`. Returns whether that spun the suspect.
func pit(speed: float, side: float, back: float, turn_in: float, seconds := 2.0) -> bool:
	var it: Suspect = main.chase.suspect
	it.settle()
	it.speed = speed
	it.velocity = CarState.facing(it.heading) * speed
	var ahead := CarState.facing(it.heading)
	var at := it.pos - ahead * back + Vector2(-ahead.y, ahead.x) * side
	car.mend()
	car.put_at(at.x, at.y, it.heading, it.y)
	car.handling.velocity = it.velocity
	for i in int(seconds / STEP):
		it.push = speed / Suspect.TOP_SPEED
		it.spell_left = 9
		var short := it.speed + 0.5 - car.handling.forward_speed()
		car.pedals = {"throttle": clampf(short, 0, 1), "brake": clampf(-short - 1, 0, 1), "steer": signf(side) * turn_in, "handbrake": false}
		car.drive(STEP)
		main.chase.update(STEP, car.handling, main.suspect_car.move)
		if it.spinning:
			return true
	return false


## The player spins the suspect round by steering into its back corner.
func check_pit() -> void:
	var chase: Chase = main.chase
	var it := chase.suspect
	main.traffic.count = 0
	main.traffic.cars.clear()
	chase.chance.seed = 5
	chase.start(car.handling)
	# On the longest wide straight there is.
	var longest := 0.0
	var on := 0
	for i in roads.starts.size():
		var long := roads.nodes[roads.starts[i]].distance_to(roads.nodes[roads.ends[i]])
		if long > longest and roads.for_route[i] and roads.on_loop[roads.starts[i]] and roads.on_loop[roads.ends[i]] and roads.widths[i] >= 7 and not roads.shut.has(Vector2i(roads.starts[i], roads.ends[i])):
			longest = long
			on = i
	var line_up := func() -> void:
		chase.phase = Chase.Phase.CHASING
		chase.arrest = 0
		it.place(roads.starts[on], roads.ends[on], car.handling.pos)
		it.pos = roads.nodes[roads.starts[on]].move_toward(roads.nodes[roads.ends[on]], 15)
	for speed: float in [9, 15, 22]:
		for side: float in [2.1, -2.1]:
			for turn_in: float in [0.15, 0.8]:
				for stays: bool in [true, false]:
					line_up.call()
					var what := "%d mph, from the %s, steering %s, then %s" % [roundi(speed * 2.237), "right" if side > 0 else "left", "gently" if turn_in < 0.5 else "hard", "stopping beside it" if stays else "driving off"]
					var was := it.heading
					var mine := it.heading
					var spun := pit(speed, side, 3.4, turn_in)
					var last := was
					var turned := 0.0
					var swung := 0.0
					var halted := -1.0
					var clock := 0.0
					while clock < 14 and chase.phase == Chase.Phase.CHASING and (it.spinning or stays or clock < 10):
						clock += STEP
						var me := car.handling
						if stays:
							var off := it.pos - me.pos
							var aim := clampf(angle_difference(me.heading, CarState.heading_to(me.pos, it.pos)) * 2, -1, 1) if off.length() > 6 else 0.0
							var short := sqrt(16 * maxf(0, off.length() - 7)) - me.forward_speed()
							car.pedals = {"throttle": clampf(short * 0.5, 0, 1), "brake": clampf(-short, 0, 1) if me.forward_speed() > 0.3 else 0.0, "steer": aim, "handbrake": me.forward_speed() < 0.5 and off.length() < 8}
							car.drive(STEP)
						else: # out of the way
							me.pos += CarState.facing(mine) * 30 * STEP
							me.velocity = Vector2.ZERO
							if clock < 0.5:
								swung = maxf(swung, absf(angle_difference(mine, me.heading)))
						chase.update(STEP, me, main.suspect_car.move)
						if it.spinning:
							turned += angle_difference(last, it.heading)
							if halted < 0 and it.velocity.length() < 0.3:
								halted = clock
						last = it.heading
						if clock < 1 and stays:
							swung = maxf(swung, absf(angle_difference(mine, me.heading)))
					var found := "turned %d degrees, still after %.1f s, %s at %.1f s, police car swung %d degrees, dent %.2f m" % [rad_to_deg(turned), halted, Chase.Phase.find_key(chase.phase), clock, rad_to_deg(swung), car.crumple.nose]
					expect(what, spun and turned * side < 0 and absf(turned) > 1.2 and rad_to_deg(swung) < 30 and car.crumple.nose < 0.05 and (chase.phase == Chase.Phase.CAUGHT if stays else not it.spinning and it.speed > 5), found)

	# The film of the arrest follows, also when the suspect is still sliding as the bar fills up.
	line_up.call()
	pit(20, 2.1, 3.4, 0.5)
	chase.arrest = 0.99
	var until := 0.0
	var sliding := 0.0
	while not main.arrest.filming() and until < 12:
		until += STEP
		car.pedals = {"throttle": 0.0, "brake": 1.0, "steer": 0.0, "handbrake": false}
		main._physics_process(STEP)
		if chase.phase == Chase.Phase.CAUGHT and sliding == 0:
			sliding = it.velocity.length()
	expect("the arrest waits until it has stopped spinning: seconds, and m/s when caught", main.arrest.filming() and sliding > 2 and until < 7 and it.velocity.length() < 0.1, [until, sliding])
	chase.phase = Chase.Phase.WAITING
	main.arrest.update(0)
	car.held = false
	main.traffic.cars.clear()

	# What is not a PIT.
	line_up.call()
	expect("not at walking pace", not pit(5, 2.1, 3.4, 0.5), it.speed)
	line_up.call()
	expect("not against its doors", not pit(15, 2.1, 0.3, 0.4, 1.0), it.touched)
	line_up.call()
	expect("nor squarely from behind", not pit(15, 0.01, 4.5, 0.0) and it.touched.y < -1.9, it.touched)
	line_up.call()
	expect("nor just by driving beside it", not pit(15, 2.1, 3.4, 0.0), it.sway)

	# In the middle of chases all over the map, with walls, kerbs and bends about.
	var tried := 0
	var worked := 0
	var bad := []
	var away := []
	for n in 24:
		chase.chance.seed = n * 3331 + 11
		main.put_player(Areas.spot(main.street, n % 9).at.x, Areas.spot(main.street, n % 9).at.y, Areas.spot(main.street, n % 9).heading)
		chase.start(car.handling)
		for i in int((4 + n % 5) / STEP):
			chase.update(STEP, car.handling, main.suspect_car.move)
			chase.phase = Chase.Phase.CHASING
		if it.speed < 8:
			continue
		tried += 1
		if not pit(it.speed, 2.1 if n % 2 else -2.1, 3.4, 0.5):
			continue
		worked += 1
		var clock := 0.0
		car.handling.velocity = Vector2.ZERO
		while it.spinning and clock < 12:
			clock += STEP
			chase.update(STEP, car.handling, main.suspect_car.move)
			chase.arrest = 0
		var from := it.pos
		if it.spinning or in_house(it.pos) or in_water(it.pos):
			bad.append([n, it.pos, clock])
		for i in int(8 / STEP):
			chase.update(STEP, car.handling, main.suspect_car.move)
			chase.phase = Chase.Phase.CHASING
		away.append(roundi(it.pos.distance_to(from)))
	expect("it works in the middle of a chase: times of", worked > tried * 0.7, [worked, tried])
	expect("the suspect never ends up in a house or the water", bad.is_empty(), bad)
	expect("and can drive on, metres in 8 s", away.filter(func(m: int) -> bool: return m < 10).size() <= 1, away)
	chase.phase = Chase.Phase.WAITING
	main.traffic.count = Traffic.COUNT
	main.start_in(0)


func press(key: Key) -> void:
	for down in [true, false]:
		var event := InputEventKey.new()
		event.physical_keycode = key
		event.keycode = key # for the menu's arrows and Enter
		event.pressed = down
		Input.parse_input_event(event)


## The police cars after somebody who drives off through the streets.
func check_pursuit() -> void:
	var chase: Chase = main.chase
	var pursuit: Pursuit = main.pursuit
	main.suspect_car.player_drives = false
	main.play_as(true)
	await physics_frame
	var me := chase.suspect
	var results := []
	var off := []
	var stuck := []
	var steps := {"count": 0, "time": 0}
	var most := 0
	for n: int in [0, 2, 5, 8]:
		chase.chance.seed = n * 733 + 5
		main.traffic.chance.seed = n
		main.start_in(n)
		var guide := Suspect.new(roads, chase.chance)
		guide.previous = pursuit.routes.graph.get_closest_point(Vector3(me.pos.x, me.y, me.pos.y))
		var best := INF
		for i in roads.starts.size():
			if roads.for_route[i] and roads.on_loop[roads.starts[i]] and roads.on_loop[roads.ends[i]]:
				var a := roads.nodes[roads.starts[i]]
				var b := roads.nodes[roads.ends[i]]
				var far := Geometry2D.get_closest_point_to_segment(me.pos, a, b).distance_to(me.pos)
				if far < best:
					best = far
					var ahead := (b - a).dot(CarState.facing(me.heading)) > 0
					guide.previous = roads.starts[i] if ahead else roads.ends[i]
					guide.path = PackedInt32Array([roads.ends[i] if ahead else roads.starts[i]])
		var tally := {"about": 0, "still": {}}
		var since := Time.get_ticks_usec()
		var hidden := [0.0, 0.0]
		flee(120, guide, func(i: int) -> void:
			steps.count += 1
			tally.about = maxi(tally.about, pursuit.cars().size())
			hidden[0] = 0.0 if chase.visible else hidden[0] + STEP
			hidden[1] = maxf(hidden[1], hidden[0])
			if i % 60 == 0:
				for unit: Pursuer in pursuit.units:
					if not unit.active:
						continue
					var at := unit.car.handling
					if not at.high and (in_house(at.pos) or in_water(at.pos)):
						off.append(at.pos)
					# Not getting anywhere, though the car is far off.
					var last: Array = tally.still.get(unit, [at.pos, 0])
					tally.still[unit] = [at.pos, 0] if at.pos.distance_to(last[0]) > 4 or unit.distance < 20 or unit.waits > 0 else [last[0], last[1] + 1]
					if tally.still[unit][1] == 20:
						stuck.append([Areas.ALL[main.area].name, at.pos, unit.sees]))
		steps.time += Time.get_ticks_usec() - since
		most = maxi(most, tally.about)
		results.append([Areas.ALL[n].name, Chase.Phase.keys()[chase.phase], roundi(chase.elapsed), "rams %d" % chase.rams, "damage %.2f" % me.damage, "cars %d" % tally.about, "hidden %.0f" % hidden[1]])
	for result: Array in results:
		print("      ", result)
	expect("fleeing at an even pace lasts a while, s", results.all(func(r: Array) -> bool: return r[2] > 12), results.map(func(r: Array) -> int: return r[2]))
	expect("another police car joins in", most > 1, most)
	main.start_in(0)
	chase.elapsed = Pursuit.ARRIVES[-1]
	for i in int(1 / STEP):
		main._physics_process(STEP)
	expect("and in the end all of them", pursuit.cars().size() == Pursuit.CARS, pursuit.cars().map(func(c: PoliceCar) -> float: return c.handling.pos.distance_to(me.pos)))
	expect("they stay out of houses and water", off.is_empty(), off)
	expect("they do not stay stuck for 10 s, but", stuck.size() < 3, stuck)
	expect("milliseconds for each step of all this", steps.time / 1000.0 / steps.count < 6, steps.time / 1000.0 / steps.count)
	main.play_as(false)
	main.start_in(0)
	car.player_drives = false


## Drives the getaway car along the streets, away from the police, as well as the suspect of the other game does.
func flee(seconds: float, guide: Suspect, each := Callable()) -> void:
	var chase: Chase = main.chase
	var me := chase.suspect
	for i in int(seconds / STEP):
		var nearest: Vector2 = me.pos - CarState.facing(me.heading) * 50
		for police: CarState in main.pursuit.states():
			if police.pos.distance_to(me.pos) < nearest.distance_to(me.pos):
				nearest = police.pos
		guide.pos = me.pos
		guide.heading = me.heading
		guide.speed = me.speed
		var backing := guide.reversing_for > 0
		guide.think(STEP, nearest)
		var error := angle_difference(me.heading, CarState.heading_to(me.pos, guide._aim(6 + absf(me.speed) * 0.35)))
		main.suspect_car.pedals = {"throttle": 1.0 if guide.speed >= me.speed and not backing else 0.0, "brake": 1.0 if guide.braking or backing else 0.0,
			"steer": clampf(error * 3, -1, 1) * (-1.0 if backing else 1.0), "handbrake": false}
		main._physics_process(STEP)
		if each:
			each.call(i)
		if chase.phase != Chase.Phase.CHASING:
			return


## The other way round: the player flees, and the police drive themselves.
func check_getaway() -> void:
	var chase: Chase = main.chase
	var pursuit: Pursuit = main.pursuit
	var theirs: SuspectCar = main.suspect_car
	theirs.player_drives = false
	main.start_in(0)
	press(KEY_L)
	await process_frame
	await process_frame
	for i in StartMenu.GETAWAY - main.menu.car:
		press(KEY_RIGHT)
		await process_frame
	expect("the arrows reach the getaway driver", main.menu.car == StartMenu.GETAWAY and main.menu.cards[StartMenu.GETAWAY].button_pressed, main.menu.car)
	expect("  which has a picture", main.menu.cards[StartMenu.GETAWAY].icon != null, main.menu.cards[StartMenu.GETAWAY].text)
	press(KEY_1)
	await process_frame
	await process_frame
	await physics_frame # cars that are moved outside one move too far
	var me := chase.suspect
	var spot := Areas.spot(main.street, 0)
	expect("the player starts in the red car, in the place asked for", chase.getaway and theirs.visible and me.pos.distance_to(spot.at) < 1 and main.my_car() == theirs, me.pos.distance_to(spot.at))
	expect("with one police car behind it, lights on, m", chase.phase == Chase.Phase.CHASING and pursuit.cars() == [car] and car.visible and car.lights_on and chase.distance > 25 and chase.distance < 130, chase.distance)
	var radio: Radio = main.radio
	radio.remembers = false
	radio.on = true
	radio.phase = Chase.Phase.WAITING
	var said := listen(3)
	expect("control tells the others who the player is", radio.story.who.all(func(clip: float) -> bool: return "Control: " + str(radio.book.clips[int(clip)][1]) in said), said)
	expect("the list of keys leaves out the police's", "siren" not in main.hud.get_node("Keys").text and "horn" in main.hud.get_node("Keys").text, main.hud.get_node("Keys").text)
	press(KEY_Q)
	press(KEY_E)
	await process_frame
	await process_frame
	await physics_frame
	expect("which do nothing", not main.sounds.siren_on and car.lights_on, main.sounds.siren_on)
	main._follow(0.0)
	expect("the camera is behind it, m", main.camera.position.distance_to(theirs.position) < 10, main.camera.position.distance_to(theirs.position))

	# Staying where it is.
	var park := func(seconds: float) -> void:
		theirs.pedals = {"throttle": 0.0, "brake": 0.0, "steer": 0.0, "handbrake": true}
		for i in int(seconds / STEP):
			main._physics_process(STEP)
	var waited := []
	for i in Areas.ALL.size():
		main.start_in(i)
		var began: float = chase.distance
		while chase.phase == Chase.Phase.CHASING and chase.elapsed < 40:
			park.call(0.1)
		waited.append([Areas.ALL[i].name, roundi(began), snappedf(chase.elapsed, 0.1), chase.phase == Chase.Phase.CAUGHT])
	expect("a parked car is soon caught in every area: m, s", waited.all(func(w: Array) -> bool: return w[3] and w[2] < 25 and w[1] < 130), waited)
	var filmed := false
	var took := 0.0
	while main.arrest.stage != Arrest.Stage.DONE and took < 60:
		park.call(0.1)
		filmed = filmed or main.arrest.filming()
		took += 0.1
	expect("the arrest is shown, s", filmed and took < 40, took)
	expect("and the player told", "You were arrested" in main.hud._message(), main.hud._message())
	press(KEY_N)
	await process_frame
	await process_frame
	await physics_frame
	park.call(0.1)
	expect("N starts again with the car whole", chase.phase == Chase.Phase.CHASING and me.damage == 0 and theirs.doors.all(func(d: CarDoor) -> bool: return d.pane.visible and d.angle == 0), chase.phase)

	# Out of sight.
	main.start_in(0)
	park.call(1)
	var away := Areas.spot(main.street, 7)
	theirs.put_at(away.at.x, away.at.y, away.heading)
	park.call(5)
	expect("out of their sight, the player is told so", not chase.visible and "Out of sight" in main.hud._message(), main.hud._message())
	park.call(Pursuit.ESCAPE_SECONDS - 3)
	expect("and gets away", chase.phase == Chase.Phase.ESCAPED and "You got away" in main.hud._message(), main.hud._message())
	park.call(2)
	expect("and the police go home", pursuit.cars().is_empty(), pursuit.cars().size())
	var from := me.pos
	theirs.pedals = {"throttle": 1.0, "brake": 0.0, "steer": 0.0, "handbrake": false}
	for i in int(3 / STEP):
		main._physics_process(STEP)
	expect("the car can still be driven, m", me.pos.distance_to(from) > 15, me.pos.distance_to(from))

	# Back to the police car.
	main.play_as(false)
	main.start_in(0)
	car.player_drives = false
	main._physics_process(STEP)
	expect("changing back gives the player the police car", car.visible and not theirs.visible and not car.lights_on and not car.held and chase.phase == Chase.Phase.WAITING and "siren" in main.hud.get_node("Keys").text, chase.phase)
	drive(3, 1)
	expect("which drives, m", car.handling.pos.distance_to(spot.at) > 18, car.handling.pos.distance_to(spot.at))


## The whole game as it is played, keys and all, driving flat out after the suspect.
## The levels, words and buttons for a Steam Deck, and the speed test, whose clock is worked by hand.
## A place some metres along a line, or past its end.
static func along(line: PackedVector2Array, metres: float) -> Vector2:
	for i in range(1, line.size()):
		var piece := line[i].distance_to(line[i - 1])
		if metres <= piece:
			return line[i - 1].move_toward(line[i], metres)
		metres -= piece
	return line[-1]


## Follows the way on the small map, as a careful player would. Returns the pedals for this moment.
func steer_along(it: CarState, way: PackedVector2Array, end: Vector2) -> Dictionary:
	var pace := it.velocity.length()
	var line := PackedVector2Array([it.pos])
	line.append_array(way)
	var fast := 16.0
	for far: float in [8, 14, 20, 28, 36]:
		var there := along(line, far)
		var before := along(line, far - 6)
		if there.distance_to(before) > 2:
			var bend := absf(angle_difference(it.heading, CarState.heading_to(before, there)))
			fast = minf(fast, sqrt(pow(clampf(16 - bend * 11, 3.5, 16), 2) + 2 * 2.5 * maxf(0, far - 12)))
	fast = minf(fast, sqrt(2 * 2.5 * maxf(0, it.pos.distance_to(end) - 3)))
	var aim := along(line, 5 + pace * 0.5)
	# Keep left, a little.
	var side := (aim - it.pos).normalized()
	aim += Vector2(side.y, -side.x) * minf(1.2, it.pos.distance_to(end) * 0.05)
	var turn := angle_difference(it.heading, CarState.heading_to(it.pos, aim))
	return {"throttle": clampf((fast - pace) * 0.5, 0, 1), "brake": clampf((pace - fast) * 0.5, 0, 1), "steer": clampf(turn * 2.2, -1, 1), "handbrake": false}


## Drives the ambulance through a whole call, and says how it went.
func _drive_a_call(game: AmbulanceGame, van: Ambulance) -> String:
	main.start_in(1)
	main.traffic.cars.clear()
	main.new_chase()
	var there := 0.0
	var knocks := [0]
	var count := func(speed: float, _at: Vector2) -> void: knocks[0] += int(speed > 2)
	van.bumped.connect(count)
	var stuck := 0.0
	var backing := 0.0
	var turned := 0.0
	for i in int(400 / STEP):
		var it := van.handling
		var to: Vector2 = game.place.at if game.phase == AmbulanceGame.Phase.RESPONDING else game.goal.place.bay if game.goal else it.pos
		if i % 6 == 0:
			van.pedals = steer_along(it, game.way, to)
		stuck = stuck + STEP if it.velocity.length() < 0.5 and not game.rescue.playing() else 0.0
		if stuck > 1.5:
			backing = 2.4
			turned = signf(van.pedals.steer)
			stuck = 0
		if backing > 0:
			backing -= STEP
			van.pedals = {"throttle": 0.0, "brake": 0.8, "steer": -turned, "handbrake": false}
		main._physics_process(STEP)
		if game.phase == AmbulanceGame.Phase.LOADING and there == 0:
			there = game.condition
		if game.phase >= AmbulanceGame.Phase.DONE:
			break
	van.bumped.disconnect(count)
	return "%s after %d s, bar at %.2f and then %.2f, %d knocks" % [AmbulanceGame.Phase.keys()[game.phase], game.took, there, game.condition, knocks[0]]


func check_ambulance() -> void:
	main.take_on("res://scripts/ambulance_game.gd")
	main.start_in(1)
	var game: AmbulanceGame = main.mode
	var van: Ambulance = game.vehicle
	van.player_drives = false
	van.pedals = {"throttle": 0.0, "brake": 0.0, "steer": 0.0, "handbrake": true}
	await physics_frame
	expect("the ambulance takes the police car's place", van.visible and not main.car.visible and main.my_car() == van, main.my_car().name)
	var names := []
	for i in 4:
		main.sounds.choose(i)
		names.append(main.sounds.siren_name())
	expect("it has an ambulance's sirens and bullhorn", names == ["Siren: Wail", "Siren: Yelp", "Siren: Two-tone", "Siren: Two-tone"] and main.sounds.horn.stream == load("res://assets/built/bullhorn.res"), names)
	main.sounds.set_siren(false)
	var needs := {}
	for one: Dictionary in main.radio.book.cases:
		needs[one.needs] = needs.get(one.needs, 0) + 1
		if main.people.cast.find_custom(func(who: Dictionary) -> bool: return who.name == one.look) < 0:
			expect("somebody can play each patient", false, one.look)
	expect("there are patients for both hospitals", needs.heart > 1 and needs.trauma > 1, needs)
	for i in 240:
		main._physics_process(STEP)
	expect("a call comes by itself", game.phase == AmbulanceGame.Phase.RESPONDING and van.lights_on, main.mode.message())

	# Where the calls are.
	var spots := []
	var wrong := []
	var slowest := 0
	for n in 40:
		var start := Areas.spot(main.street, n % Areas.ALL.size())
		van.put_at(start.at.x, start.at.y, start.heading)
		var scene: String = ["ill", "hit", "crash"][n % 3]
		var since := Time.get_ticks_msec()
		var place := game.find_place(scene)
		slowest = maxi(slowest, Time.get_ticks_msec() - since)
		if place.is_empty():
			wrong.append([scene, Areas.ALL[n % Areas.ALL.size()].name])
			continue
		spots.append(place.at)
		if in_house(place.at) or in_water(place.at) or not on_map(place.at, 40) or place.cars.any(func(spot: Array) -> bool: return in_house(spot[0])):
			wrong.append([scene, place.street, place.at])
	expect("every start has places for a call, none in a house, in water or off the map", wrong.is_empty(), wrong if wrong else spots.size())
	expect("and they are found quickly", slowest < 100, "%d ms" % slowest)

	# Whole calls, with the driving in between left out.
	for which: String in ["heart", "trauma"]:
		game.chance.seed = 4
		main.start_in(1 if which == "heart" else 8)
		game._untold = [range(main.radio.book.cases.size()).filter(func(i: int) -> bool: return main.radio.book.cases[i].needs == which)[-1]]
		while game.case.is_empty() or game.case.needs != which or game.phase != AmbulanceGame.Phase.RESPONDING:
			main.new_chase()
		var place := game.place
		van.put_at(place.road.x, place.road.y, CarState.heading_to(place.road, place.at) + PI / 2)
		var scenes := {}
		var films := func(seconds: float, until: AmbulanceGame.Phase) -> void:
			for i in int(seconds / STEP):
				main._physics_process(STEP)
				if i % 4 == 0:
					main._process(STEP * 4)
				if game.rescue.playing():
					scenes[game.rescue.stage] = true
				elif game.phase == until:
					return
		films.call(25, AmbulanceGame.Phase.RUSHING)
		expect("the patient is taken on board", game.phase == AmbulanceGame.Phase.RUSHING and scenes.has(Rescue.Scene.CARE) and game.patient == null, [game.case.short, scenes.keys()])
		expect("and goes to the right hospital", game.goal == game.hospitals["bri" if which == "heart" else "southmead"], game.message())
		var before := game.condition
		game._knocked(8, van.handling.pos)
		expect("a knock hurts them", game.condition < before - 0.05, "%.2f to %.2f" % [before, game.condition])
		var bay: Vector2 = game.goal.place.bay
		van.pedals = {"throttle": 0.0, "brake": 0.0, "steer": 0.0, "handbrake": true}
		van.put_at(bay.x + 2, bay.y + 2, game.goal.place.heading + 0.3)
		var done := game.delivered
		films.call(20, AmbulanceGame.Phase.DONE)
		expect("and is handed over", game.phase == AmbulanceGame.Phase.DONE and game.delivered == done + 1 and scenes.has(Rescue.Scene.INSIDE), game.message())
		expect("after which the van is as before", not van.held and van.body.get_node("DoorsShut").visible and not game.rescue.bed.visible and main.traffic.closed == Vector2.INF, van.handling.pos.distance_to(bay))

	# One that is driven all the way, without other traffic, as this driver doesn't know how to get out of a queue. It
	# also gets caught on a corner now and then, and the physics are not the same each time, so it has three tries.
	main.traffic.count = 0
	var tries := []
	while tries.size() < 3 and game.phase != AmbulanceGame.Phase.DONE or tries.is_empty():
		tries.append(_drive_a_call(game, van))
	expect("a careful driver gets there in time, in three tries", game.phase == AmbulanceGame.Phase.DONE, tries)
	main.traffic.count = Traffic.COUNT
	main.play_as(false)
	expect("the police car comes back", main.car.visible and not van.visible and main.my_car() == main.car, main.my_car().name)
	expect("with its own sirens and horn", main.sounds.sirens == Sounds.SIRENS and main.sounds.horn.stream == load("res://assets/built/horn.res"), main.sounds.sirens)
	main.car.player_drives = false


func check_deck() -> void:
	var keys: Label = main.get_node("Screen/Keys")
	for deck in [true, false]:
		Deck.found = deck
		var steps := range(Graphics.levels().size()).map(func(i: int) -> Dictionary: return Graphics.level(i))
		var falling := true
		for i in range(1, steps.size()):
			for part in ["scale", "ssr", "people", "cars", "lamp_shadows", "lamp_light", "atlas", "sun", "trees", "lawn"]:
				falling = falling and steps[i][part] <= steps[i - 1][part]
		expect("each %s level is lighter than the one before" % ("Deck" if deck else "computer"), falling and steps.size() == 4, steps.size())
		for i in steps.size():
			main.set_detail(i)
			expect("  %s is in force" % steps[i].name, absf(root.scaling_3d_scale - steps[i].scale) < 0.001, root.scaling_3d_scale)
		main.set_detail(1)
		car.use_car(true)
		var casting := 0
		for mesh: MeshInstance3D in car.look.model.find_children("*", "MeshInstance3D", true, false):
			if mesh.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
				for part in mesh.mesh.get_surface_count():
					var arrays := mesh.mesh.surface_get_arrays(part)
					casting += (arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX] else arrays[Mesh.ARRAY_VERTEX]).size() / 3
		expect("  the police car's shadow is a simple shape on the Deck alone, triangles", casting == 24 if deck else casting > 100000, casting)
		car.use_car(false)
	car.lights_on = false
	car.flash(0.1)
	var dark: bool = car.beacons.all(func(light: Light3D) -> bool: return not light.visible)
	car.lights_on = true
	car.flash(0.1)
	expect("blue lights cast shadows only while they are on", dark and car.beacons.all(func(light: Light3D) -> bool: return light.visible), dark)
	car.lights_on = false
	car.flash(0.1)
	main.start_in(0)
	press(KEY_H)
	await process_frame
	press(KEY_H)
	await process_frame
	expect("with the keys, the words name keys", "N: start a chase" in keys.text and "Press N" in main.hud._message(), main.hud._message())
	await pad(JOY_BUTTON_BACK)
	await pad(JOY_BUTTON_LEFT_STICK)
	expect("clicking the left stick on the start screen hides the list of buttons", not keys.visible and "buttons off" in main.menu.hint.text, main.menu.hint.text)
	await pad(JOY_BUTTON_LEFT_STICK)
	await pad(JOY_BUTTON_BACK)
	expect("  and shows it again", keys.visible and not main.menu.visible, keys.visible)
	expect("with a gamepad, they name its buttons", "B: start a chase" in keys.text and "Press B" in main.hud._message() and "RT: accelerate" in keys.text, main.hud._message())
	main.radio.remembers = false
	var on: bool = main.radio.on
	await pad(JOY_BUTTON_RIGHT_SHOULDER)
	expect("the right shoulder button switches the radio", main.radio.on != on, main.radio.on)
	await pad(JOY_BUTTON_RIGHT_SHOULDER)

	var saved := FileAccess.get_file_as_bytes(Graphics.SETTINGS)
	Deck.found = true
	main.set_detail(1)
	await pad(JOY_BUTTON_BACK)
	await pad(JOY_BUTTON_RIGHT_SHOULDER)
	expect("on the start screen it chooses the next graphics", main.detail == 2 and "smooth" in main.menu.hint.text and main.radio.on == on, main.menu.hint.text)
	expect("  which are remembered", Graphics.remembered() == 2 and main.first_detail() == 2, Graphics.remembered())
	await pad(JOY_BUTTON_LEFT_SHOULDER)
	expect("the left one goes back", main.detail == 1, main.detail)

	var test: SpeedTest = main.speed_test
	var rows: Array[Dictionary] = [{"rate": 21.0}, {"rate": 44.0}, {"rate": 58.0}]
	expect("the test keeps the best looking level that is smooth", SpeedTest.best(rows) == 1 and SpeedTest.best(rows.slice(0, 1) as Array[Dictionary]) == 0, SpeedTest.best(rows))
	var found := SpeedTest.measure(PackedFloat32Array([20, 20, 20, 40]), 40, 20)
	expect("  and works out speeds", found.rate == 40 and found.low == 25 and found.chip == 10, found)
	test.set_process(false)
	main.area = 4
	await pad(JOY_BUTTON_Y)
	expect("Y starts the speed test", test.running and not main.menu.visible and not paused, test.words.text)
	for i in 500:
		if not test.running:
			break
		test._process(0.25)
	expect("it tries every level", test.rows.size() == 4 and not test.running and paused, test.rows.size())
	expect("  shows them all", Graphics.DECK.all(func(l: Dictionary) -> bool: return l.name in test.words.text), test.words.text.get_slice("\n", 0))
	expect("  and remembers its choice", Graphics.remembered() == main.detail, main.detail)
	await pad(JOY_BUTTON_A)
	expect("A goes back to the start screen, at the same area", main.menu.visible and main.area == 4 and not test.visible and paused, main.area)
	await pad(JOY_BUTTON_Y)
	await pad(JOY_BUTTON_B)
	expect("B stops a test", not test.running and main.menu.visible and paused, main.menu.visible)
	expect("the player drives again", car.player_drives, car.player_drives)
	test.set_process(true)
	car.player_drives = false
	Deck.found = false
	if saved:
		FileAccess.open(Graphics.SETTINGS, FileAccess.WRITE).store_buffer(saved)
	else:
		DirAccess.remove_absolute(Graphics.SETTINGS)
	main.set_detail(0)
	press(KEY_F12) # hands back on the keys, for the parts after this
	await process_frame
	main.start_in(0)


## The fire engine game: the station, a call-out, the hose, and what wins and loses.
func check_fire() -> void:
	main.take_on("res://scripts/fire_game.gd")
	var game: FireGame = main.mode
	var engine: FireEngine = game.vehicle
	engine.player_drives = false
	game.chance.seed = 5
	main.start_in(0)
	await physics_frame
	expect("both fire stations are on the map", main.stations.size() == 2, main.stations.map(func(s: FireStation) -> String: return s.title))
	expect("the engine stands in one, behind its door", game.station != null and game.station.inside(engine.handling.pos) and game.station.shut.collision_layer != 0, engine.handling.pos)
	var fire := game.place
	expect("there is a call, to a street with a name", fire != null and fire.road != "" and game.message().begins_with("Fire call"), game.message())
	var stood := engine.handling.pos
	engine.pedals = {"throttle": 1.0, "brake": 0.0, "steer": 0.0, "handbrake": false}
	for i in 240:
		main._physics_process(STEP)
	expect("it waits for the door", engine.handling.pos.distance_to(stood) < 0.5, engine.handling.pos.distance_to(stood))
	game.station._process(4)
	var hits := [0.0]
	var hit := func(speed: float, _at: Vector2) -> void: hits[0] = maxf(hits[0], speed)
	engine.bumped.connect(hit)
	for i in 900:
		engine.pedals = {"throttle": 0.5 if engine.handling.forward_speed() < 5 else 0.0, "brake": 0.0, "steer": 0.0, "handbrake": false}
		main._physics_process(STEP)
		if engine.handling.pos.distance_to(stood) > 13:
			break
	engine.bumped.disconnect(hit)
	expect("and then drives out without touching anything, m", engine.handling.pos.distance_to(stood) > 12 and hits[0] < 0.5, "%.1f, hit at %.1f m/s" % [engine.handling.pos.distance_to(stood), hits[0]])
	expect("the way there is shown, m", game.left > 300 and game.left < 5000 and game.way.size() > 5, game.left)

	# How it drives.
	var h := Handling.new()
	engine.handling = h
	engine._equip()
	var seconds := 0.0
	while h.forward_speed() < 13.4 and seconds < 60:
		h.step(1, 0, 0, false, STEP)
		seconds += STEP
	expect("30 mph takes a lorry's time, s", seconds > 4 and seconds < 12, seconds)
	var far := 0.0
	while h.forward_speed() > 0.2:
		h.step(0, 1, 0, false, STEP)
		far += h.forward_speed() * STEP
	expect("and stops from there in, m", far > 9 and far < 22, far)

	# At the fire. A minute's burning makes it spread.
	for i in 900:
		game.blaze.update(0.1)
	expect("a fire left alone spreads", game.blaze.burning() > 2 and game.blaze.damage > 0.1, "%d burn, %.2f lost" % [game.blaze.burning(), game.blaze.damage])
	main.put_player(fire.stop.x, fire.stop.y, fire.stop_heading, fire.middle.y)
	await physics_frame
	for i in 30:
		engine.pedals = {"throttle": 0.0, "brake": 0.0, "steer": 0.0, "handbrake": true}
		main._physics_process(STEP)
	expect("near it, the game says to get out", game.can_get_out() and "get out" in game.message(), game.message())
	press(KEY_ENTER)
	await process_frame
	await process_frame
	var man := game.man
	expect("Enter does so", game.on_foot() and engine.held, game.message())
	expect("beside the engine and not in a wall", not in_house(man.pos) and absf(engine.handling.inside(man.pos).x) > 1.25, man.pos)
	var before := game.blaze.strength()
	var most := 0.0
	seconds = 0
	while game.stage == FireGame.Stage.WORKING and seconds < 150:
		var worst := 0
		for i in game.blaze.flames.size():
			if game.blaze.flames[i].heat > game.blaze.flames[worst].heat:
				worst = i
		if int(seconds * 120) % 60 == 0:
			look_at_fire(man, fire.seats[worst].at)
		var close := Vector2(fire.middle.x, fire.middle.z).distance_to(man.pos) < 13
		man.asked = {"move": Vector2(0, 0 if close else 1), "spray": seconds > 1}
		main._physics_process(STEP)
		seconds += STEP
		if game.jet.landed != Vector3.INF and seconds > 4:
			most = maxf(most, game.used)
	expect("the water puts it out, s", game.stage == FireGame.Stage.SAVED and seconds > 8, "%.0f s, it burned at %.2f" % [seconds, before])
	expect("  with water from the tank, litres", most > 100 and game.tank < FireGame.TANK, most)
	expect("  and the game says how it went", game.tone() == GameMode.Tone.GOOD and "saved" in game.message(), game.message())
	press(KEY_ENTER)
	press(KEY_N)
	await process_frame
	await process_frame
	expect("N gives the next call, from the station", game.stage == FireGame.Stage.TURNOUT and not game.on_foot() and game.station.inside(engine.handling.pos), game.message())

	# Nobody comes.
	for i in 6000:
		game.blaze.update(0.1)
	main._physics_process(STEP)
	expect("a fire that nobody comes to is lost", game.tone() == GameMode.Tone.BAD, game.message())
	# Every sort of place, all over the map.
	var kinds := {}
	var wrong := []
	for i in 60:
		var there := FirePlace.find(main, main.routes(), engine.handling.pos, 200, 3000, game.chance)
		if there == null:
			wrong.append("none")
			continue
		kinds[there.what] = kinds.get(there.what, 0) + 1
		var from := Vector3(there.stop.x, there.middle.y, there.stop.y)
		for seat in there.seats:
			if there.car == null and (seat.at - from).dot(seat.out) > 0:
				wrong.append("%s faces away from %s" % [there.what, there.road])
	expect("fires start in many sorts of places", kinds.size() >= 4 and wrong.is_empty(), "%s %s" % [kinds, wrong])
	press(KEY_L)
	await process_frame
	await process_frame
	expect("the start screen shows which game it is", main.menu.visible and StartMenu.CARS[main.menu.car].name == "Fire engine", StartMenu.CARS[main.menu.car].name)
	main.take_on("")
	main.start_in(0)
	expect("and the police car comes back", main.my_car() == car and car.visible and not engine.visible and not game.blaze.light.visible, main.my_car().name)


func look_at_fire(man: Firefighter, at: Vector3) -> void:
	for i in 4: # the camera moves as they turn
		var way := (at - man.view(man.foot()).origin).normalized()
		man.turn = atan2(-way.x, -way.z)
		man.pitch = asin(way.y)


func check_game() -> void:
	car.player_drives = false # the parts before this may have handed it back to the keys
	main.reset()
	main.set_process(true)
	main.set_physics_process(true)
	press(KEY_N)
	press(KEY_E)
	press(KEY_Q)
	await process_frame
	await process_frame
	main.chase.elapsed = Helicopter.SETS_OFF_AFTER - 4
	var dark := ["lamp_left", "lamp_right", "strobe_0", "strobe_1", "red_0", "red_1", "head_0", "head_1", "brake"].filter(func(n: String) -> bool: return not car.lamps.has(n))
	expect("the police car has all its lamps, but not", dark.is_empty(), dark)
	expect("N starts a chase, E the lights and Q the siren", main.chase.phase == Chase.Phase.CHASING and car.lights_on and main.sounds.siren_on, main.chase.phase)
	var from: Vector2 = car.handling.pos
	var most := 0.0
	var called := []
	var until := Time.get_ticks_msec() + 12000
	while Time.get_ticks_msec() < until:
		var error := angle_difference(car.handling.heading, CarState.heading_to(car.handling.pos, main.chase.suspect.pos))
		car.pedals = {"throttle": 1.0 if absf(error) < 1 else 0.4, "brake": 0.0, "steer": clampf(error * 2, -1, 1), "handbrake": false}
		await process_frame
		most = maxf(most, car.handling.pos.distance_to(from))
		if main.get_node("Screen/Chase/Radio").visible and main.get_node("Screen/Chase/Radio").text not in called:
			called.append(main.get_node("Screen/Chase/Radio").text)
	expect("the radio calls it in", called.size() > 1, called)
	expect("the player drives off, m", most > 40, most)
	expect("the helicopter has come", main.helicopter.visible and main.helicopter.sound.playing, main.helicopter.position.distance_to(car.position))
	main.set_process(false)
	main.set_physics_process(false)
	var since := Time.get_ticks_usec()
	for i in 200:
		main._physics_process(STEP)
		main._physics_process(STEP)
		main._process(STEP * 2)
	var cost := (Time.get_ticks_usec() - since) / 200000.0
	expect("milliseconds of game rules for each frame at 60 a second", cost < 5, cost)
	expect("still on the map and out of the water", not in_water(car.handling.pos) and not in_house(car.handling.pos), car.handling.pos)
	expect("the display follows", main.hud.get_node("Street").text != "" and main.traffic_view.sets.hatch.body.visible_instance_count > 0, main.hud.get_node("Street").text)
