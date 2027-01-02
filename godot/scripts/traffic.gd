class_name Traffic
extends RefCounted
## Everyday traffic: cars that keep left, slow for bends, queue, stop at red lights and pull over for
## a police car with its lights or siren on (src/traffic/traffic.js). Each car thinks 30 times a
## second, a quarter of them at each step, and rolls straight on in between.

## A car in the traffic was hit, at a closing speed in m/s.
signal bumped(speed: float, at: Vector2)

const COUNT := 44
const APPEAR := 130.0 # metres: cars join the traffic at least this far away, out of sight
const FORGET := 290.0 # and leave it beyond this
const ACCELERATION := 2.4
const BRAKING := 5.5
const GAP := 2.4 # metres left to the car in front
const HEAR_SIREN := 55.0 # metres
const PATIENCE := 5.0 # seconds of waiting for other cars before squeezing past
const HIT_SPEED := 1.2 # a bump harder than this knocks a car out of its lane
const TURNS := 4
const CLOSED := 13.0 # metres
const KINDS := [
	{"name": "hatch", "half": 2.02, "wide": 0.88, "high": 1.5, "mass": 1250.0, "folds": Vector2(1.0, 0.6), "share": 0.46, "big": false},
	{"name": "suv", "half": 2.27, "wide": 0.94, "high": 1.69, "mass": 1850.0, "folds": Vector2(1.2, 0.7), "share": 0.22, "big": false},
	{"name": "taxi", "half": 2.27, "wide": 0.94, "high": 1.69, "mass": 2000.0, "folds": Vector2(1.2, 0.7), "share": 0.1, "big": false},
	{"name": "van", "half": 2.62, "wide": 0.98, "high": 2.09, "mass": 2300.0, "folds": Vector2(0.8, 0.6), "share": 0.16, "big": false},
	{"name": "bus", "half": 5.4, "wide": 1.25, "high": 4.33, "mass": 11500.0, "folds": Vector2(0.5, 0.5), "share": 0.06, "big": true},
]
const BIG_ROADS := ["primary", "secondary", "trunk", "tertiary"]

const GREEN := 11.0 # seconds
const AMBER := 2.5
const ALL_RED := 2.0

var count := COUNT
var cars: Array[TrafficCar] = []
var lanes: Array[Dictionary] = []
var leaving: Dictionary[int, Array] = {} # node to the lanes that start there
var time := 0.0
var chance := RandomNumberGenerator.new()
var clear_view: Callable
var turn := 0
## The car that the police are quietly following, which is drawn by SuspectCar and is never forgotten.
var wanted: TrafficCar
## Nobody drives any nearer to this place than CLOSED metres.
var closed := Vector2.INF


func _init(street: Dictionary, view: Callable) -> void:
	clear_view = view
	for road: Dictionary in street.roads:
		if road.cars != "open" or road.class == "service" or road.points.size() < 2:
			continue
		var line := PackedVector2Array()
		for p: Array in road.points:
			line.append(Vector2(p[0], p[1]))
		_add_lane(road, int(road.from), int(road.to), line, street.signals)
		if not road.oneway:
			line.reverse()
			_add_lane(road, int(road.to), int(road.from), line, street.signals)
	_drop_dead_ends()


## Streets running roughly north to south get green together, then those running east to west, so no
## two crossing streets are ever green at once.
static func light_group(angle: float) -> int:
	return 0 if absf(cos(angle)) > sqrt(0.5) else 1


## "green", "amber" or "red" for a group of streets at a time in seconds.
static func light_at(group: int, at: float) -> String:
	var turn_long := GREEN + AMBER + ALL_RED
	var t := fposmod(at - group * turn_long, turn_long * 2)
	return "green" if t < GREEN else "amber" if t < GREEN + AMBER else "red"


func _add_lane(road: Dictionary, from: int, to: int, line: PackedVector2Array, lights: Array) -> void:
	# Keep left: the middle of the left half, or of the whole of a one-way street.
	var off: float = 0.0 if road.oneway else road.width / 4
	var points := PackedVector2Array()
	var long := 0.0
	for i in line.size():
		if i > 0:
			long += line[i].distance_to(line[i - 1])
		var way := (line[mini(line.size() - 1, i + 1)] - line[maxi(0, i - 1)]).normalized()
		points.append(line[i] + Vector2(way.y, -way.x) * off)
	# Cut the corners off, so that a car turns through a junction in a curve.
	var cut := minf(5, long * 0.3)
	points = _trim(points, cut)
	points.reverse()
	points = _trim(points, cut)
	points.reverse()
	var ys: Array = road.get("heights", []) if road.get("heights") else []
	var group := light_group(CarState.heading_to(points[0], points[-1]))
	var found: Array[Array] = [] # index in the points, place
	for light: Array in lights:
		var at := Vector2(light[0], light[1])
		var best: float = road.width / 2 + 1.5
		var stop := []
		for i in range(1, points.size()):
			var near := Geometry2D.get_closest_point_to_segment(at, points[i - 1], points[i])
			if near.distance_to(at) < best:
				best = near.distance_to(at)
				stop = [i, near]
		if stop:
			found.append(stop)
	# Put each stop line into the lane as a point of its own.
	found.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
	var stops := PackedInt32Array()
	stops.resize(points.size())
	stops.fill(-1)
	for stop in found:
		points.insert(stop[0], stop[1])
		stops.insert(stop[0], group)
	lanes.append({
		"from": from, "to": to, "points": points, "stops": stops, "long": long, "off": off,
		"rise": Vector2(ys[0], ys[-1]) if ys else Vector2.INF, "width": float(road.width),
		"big": road.class in BIG_ROADS, "speed": minf(road.speedMph, 30) * 0.44704,
	})


## Marks the lanes that go through a house, by an arch or a passage that the game does not have. Nobody minds if an
## everyday car does that, but one that the player follows had better not.
func find_shut() -> void:
	if lanes and lanes[0].has("shut"):
		return
	for lane in lanes:
		lane.shut = false
		for i in range(1, lane.points.size()):
			lane.shut = lane.shut or not clear_view.call(lane.points[i - 1], lane.points[i])


static func _trim(points: PackedVector2Array, cut: float) -> PackedVector2Array:
	while points.size() > 2 and points[0].distance_to(points[1]) <= cut:
		cut -= points[0].distance_to(points[1])
		points.remove_at(0)
	points[0] = points[0].lerp(points[1], minf(0.45, cut / maxf(points[0].distance_to(points[1]), 1e-6)))
	return points


# Lanes that lead nowhere would strand cars at the edge of the map.
func _drop_dead_ends() -> void:
	while true:
		leaving.clear()
		for lane in lanes:
			if not leaving.has(lane.from):
				leaving[lane.from] = []
			leaving[lane.from].append(lane)
		var kept := lanes.filter(func(lane: Dictionary) -> bool:
			return leaving.get(lane.to, []).any(func(next: Dictionary) -> bool: return next.to != lane.from))
		if kept.size() == lanes.size():
			return
		lanes = kept


func _spawn(player: CarState, anywhere: bool) -> TrafficCar:
	for attempt in 14:
		var lane: Dictionary = lanes[chance.randi() % lanes.size()]
		var points: PackedVector2Array = lane.points
		var start := chance.randi() % (points.size() - 1)
		var at := points[start]
		var distance := at.distance_to(player.pos)
		if distance > FORGET - 30 or distance < (22.0 if anywhere else APPEAR):
			continue
		if not anywhere and distance < 230 and clear_view.call(player.pos, at):
			continue
		if cars.any(func(c: TrafficCar) -> bool: return c.pos.distance_to(at) < 16):
			continue
		var pick := chance.randf()
		var kind: Dictionary = KINDS[0]
		for k: Dictionary in KINDS:
			pick -= k.share
			if pick < 0:
				kind = k
				break
		if kind.big and (not lane.big or lane.width < 6):
			kind = KINDS[0]
		return make(kind, lane, start)
	return null


## A car on its way along a lane, from one of its points.
func make(kind: Dictionary, lane: Dictionary, start: int, fussy := false) -> TrafficCar:
	var car := TrafficCar.new()
	car.fussy = fussy
	car.kind = kind
	car.half = kind.half
	car.wide = kind.wide
	car.mass = kind.mass
	car.lane = lane
	car.path = lane.points.slice(start)
	car.stops = lane.stops.slice(start)
	car.lengths = PackedFloat32Array([0])
	for i in range(1, car.path.size()):
		car.lengths.append(car.path[i].distance_to(car.path[i - 1]))
	car.speed = lane.speed * 0.6
	car.heading = CarState.heading_to(car.path[0], car.path[1])
	car.id = chance.randi() % 1000000
	car.manner = chance.randf_range(0.85, 1.15)
	_extend(car)
	car.follow_path()
	# On a bridge, start on it and not on the ground below.
	var rise: Vector2 = lane.rise
	car.y = lerpf(rise.x, rise.y, 0.5) if rise.is_finite() else Terrain.ground(car.pos)
	Terrain.settle(car)
	return car


## Adds roads to the end of a car's path until it can see far enough ahead.
func _extend(car: TrafficCar) -> void:
	var ahead := -car.done
	for length in car.lengths:
		ahead += length
	while ahead < 60:
		var arriving := CarState.heading_to(car.path[-2], car.path[-1])
		var all: Array = leaving.get(car.lane.to, [])
		if car.fussy:
			all = all.filter(func(next: Dictionary) -> bool: return not next.get("shut", false))
		var options := all.filter(func(next: Dictionary) -> bool: return next.to != car.lane.from and (next.big or not car.kind.big))
		var best := {}
		var best_score := -INF
		for next: Dictionary in options if options else all:
			var bend := absf(angle_difference(arriving, CarState.heading_to(next.points[0], next.points[1])))
			var score: float = chance.randf() * 1.6 - bend - (9.0 if next.to == car.lane.from else 0.0) + (0.5 if next.big else 0.0) - 2.5 * car.seen.get(next.to, 0)
			if score > best_score:
				best_score = score
				best = next
		if best.is_empty():
			break
		car.lane = best
		if car.fussy:
			car.seen[best.to] = car.seen.get(best.to, 0) + 1
		for i in best.points.size():
			var length: float = best.points[i].distance_to(car.path[-1])
			car.path.append(best.points[i])
			car.stops.append(best.stops[i])
			car.lengths.append(length)
			ahead += length
	# The back wheels still need the last stretch.
	while car.path.size() > 2 and car.done >= car.lengths[1] + 7:
		car.done -= car.lengths[1]
		car.path.remove_at(0)
		car.stops.remove_at(0)
		car.lengths.remove_at(0)


static func _brake_to(speed: float, distance: float) -> float:
	return sqrt(speed * speed + 2 * BRAKING * 0.55 * maxf(0, distance))


## The speed that the road, the lights and other cars allow.
func _limit(car: TrafficCar, others: Array[CarState], give_way: bool) -> float:
	var limit: float = car.lane.speed * car.manner
	var along := -car.done
	for i in range(1, car.path.size()):
		if along >= 45:
			break
		along += car.lengths[i]
		if car.stops[i] >= 0:
			var light := light_at(car.stops[i], time)
			var room := along - car.half - 1.5
			# At amber, stop only if there is room to.
			if room > -1 and (light == "red" or (light == "amber" and room > car.speed * car.speed / (2 * BRAKING))):
				limit = minf(limit, _brake_to(0, room))
		if along > 0 and i + 1 < car.path.size():
			var bend := absf((car.path[i] - car.path[i - 1]).angle_to(car.path[i + 1] - car.path[i]))
			if bend > 0.2:
				limit = minf(limit, _brake_to(maxf(3.2, 9.5 - bend * 5), along - 4))
	var forward := CarState.facing(car.heading)
	var off := closed - car.pos
	if off.length_squared() < 2500 and off.dot(forward) > 0 and absf(off.cross(forward)) < 9:
		limit = minf(limit, _brake_to(0, off.length() - car.half - CLOSED))
	var blocked := false
	var oncoming := false
	car.held = false
	for other in others:
		var to := other.pos - car.pos
		if to.length_squared() > 1100 or other == car or absf(other.y - car.y) > Terrain.APART:
			continue
		var ahead := to.dot(forward)
		if ahead < 0 or ahead > 32:
			continue
		var same := cos(other.heading - car.heading)
		var pace := other.velocity.length()
		if same < -0.5 and pace > 0.5 and to.length_squared() < 784:
			oncoming = true
		var slant := 1 - absf(same)
		if absf(to.cross(forward)) > 1.75 + slant * (other.half - 1):
			continue
		var theirs := maxf(0, other.velocity.dot(forward))
		var traffic := other as TrafficCar
		var wreck := traffic == null or traffic.loose != 0 or traffic.to_halt < 1
		# A stopped police car or a wreck needs more room, to be able to pull out round it.
		var obstacle := wreck and pace < 0.5
		if obstacle and car.passing > 0:
			limit = minf(limit, 3.2)
			continue
		# Where streets cross, somebody has to go first.
		if car.squeeze > 0 and not wreck and same < 0.6:
			continue
		var room := ahead - car.half - absf(same) * other.half - slant - (5.0 if obstacle else GAP)
		if room < 1:
			car.held = true
			blocked = blocked or obstacle
		limit = minf(limit, 0.0 if room < 0 else _brake_to(theirs, room))
	if car.to_halt < INF:
		limit = minf(limit, _brake_to(0, car.to_halt))
	# Pull out once nothing is coming the other way.
	if blocked and car.waited > PATIENCE * 0.5 and not oncoming:
		car.passing = 6.5
	return minf(limit, 2) if give_way else limit


static func _must_give_way(car: TrafficCar, to: CarState) -> bool:
	if absf(car.y - to.y) > Terrain.APART * 2:
		return false
	var between := car.pos - to.pos
	# Once it has gone past, carry on.
	return between.length() <= HEAR_SIREN and between.dot(CarState.facing(to.heading)) > -5


## `suspect` may be null. `siren` is true while the police want to be let past. `collide(car, dt)`
## moves a sliding car and keeps it out of walls. `walkers` are people in the road.
## `police` are police cars that the player does not drive, on their way with lights and siren.
func update(dt: float, player: CarState, suspect: Suspect, siren: bool, collide: Callable, walkers: Array[CarState] = [], police: Array[CarState] = []) -> void:
	time += dt
	turn = (turn + 1) % TURNS
	if turn == 0:
		_come_and_go(player)
	var others: Array[CarState] = []
	others.assign(cars)
	others.append(player)
	others.append_array(walkers)
	others.append_array(police)
	if suspect:
		others.append(suspect)
	for i in cars.size():
		var car := cars[i]
		if car.loose:
			_slide(car, dt, collide)
		elif i % TURNS == turn:
			_drive(car, dt * TURNS, others, (siren and _must_give_way(car, player)) or (suspect != null and _must_give_way(car, suspect))
				or police.any(func(p: CarState) -> bool: return _must_give_way(car, p)))
		else:
			car.pos += car.velocity * dt
			car.heading += car.yaw_rate * dt
		if i % TURNS == turn or car.loose > 0:
			Terrain.settle(car)
		_bump(car, player)
		if suspect and _bump(car, suspect):
			suspect.take_hit()
		for other in police:
			_bump(car, other)


func _come_and_go(player: CarState) -> void:
	var first := cars.is_empty() or cars == ([wanted] as Array[TrafficCar])
	cars = cars.filter(func(c: TrafficCar) -> bool:
		var distance := c.pos.distance_to(player.pos)
		if c == wanted:
			return true
		if distance > FORGET:
			return false
		# A wreck is towed away once nobody is looking.
		return not ((c.loose < 0 or c.stuck_for > 40) and distance > 90 and not clear_view.call(player.pos, c.pos)))
	for i in (count if first else mini(1, count - cars.size())):
		var car := _spawn(player, first)
		if car:
			cars.append(car)


func _drive(car: TrafficCar, dt: float, others: Array[CarState], give_way: bool) -> void:
	give_way = give_way and not car.deaf
	var limit := _limit(car, others, give_way)
	car.waited = car.waited + dt if car.held and car.speed < 0.4 else 0.0
	if car.waited > PATIENCE:
		car.squeeze = 2.5
		car.waited = 0
	car.squeeze = maxf(0, car.squeeze - dt)
	car.passing = maxf(0, car.passing - dt)
	car.stuck_for = car.stuck_for + dt if car.speed < 0.3 else 0.0
	var before := car.speed
	car.speed = move_toward(car.speed, limit, (ACCELERATION * car.manner if car.speed < limit else BRAKING) * dt)
	car.braking = car.speed < before - 1e-4 or car.speed < 0.3
	# Pull in towards the kerb on the left, but only while rolling: cars do not move sideways.
	var kerb := 0.0
	if car.passing > 1.5:
		kerb = -2.9
	elif give_way:
		kerb = maxf(0, car.lane.width / 2 - car.lane.off - 0.75)
	if car.to_halt < INF:
		kerb = car.halt_kerb
		car.to_halt = maxf(0, car.to_halt - car.speed * dt)
	car.shift = move_toward(car.shift, kerb, minf(1.5, car.speed * 0.5) * dt)
	car.done += car.speed * dt
	_extend(car)
	var was := car.heading
	car.follow_path()
	car.yaw_rate = clampf(angle_difference(was, car.heading) / dt, -2, 2) if car.speed > 0.1 else 0.0
	car.velocity = CarState.facing(car.heading) * car.speed


func _bump(car: TrafficCar, other: CarState) -> bool:
	if other.pos.distance_squared_to(car.pos) > 100:
		return false
	var hit := CarState.collide(other, car)
	bumped.emit(hit, (car.pos + other.pos) / 2)
	if hit > HIT_SPEED or (hit > 0 and car.loose != 0):
		if car.loose <= 0:
			car.loose = 0.001
		car.yaw_rate = clampf(car.yaw_rate, -4, 4)
		car.speed = 0
	return hit > 0


# Knocked out of its lane: it skids to a stop and stays there with its hazard lights on.
func _slide(car: TrafficCar, dt: float, collide: Callable) -> void:
	car.braking = true
	if car.loose < 0:
		return
	car.loose += dt
	car.velocity = car.velocity.move_toward(Vector2.ZERO, 7.5 * dt)
	collide.call(car, dt)
	# It can take others with it.
	if car.velocity.length_squared() > 1:
		for other in cars:
			if other != car:
				_bump(other, car)
	car.heading += car.yaw_rate * dt
	car.yaw_rate *= exp(-2.6 * dt)
	if car.loose > 0.5 and car.velocity.length() < 0.05:
		car.velocity = Vector2.ZERO
		car.loose = -1
