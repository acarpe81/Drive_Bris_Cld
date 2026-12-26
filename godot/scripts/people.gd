class_name People
extends RefCounted
## People on the pavements: they stroll, stand about, wait for a gap before they cross, jump out of the
## way of cars and are knocked down by those they do not see in time. Everyone gets up again.
## Each person thinks 10 times a second, and keeps going in between.

## A car hit somebody, at a speed in m/s.
signal hit(speed: float, at: Vector2)

const COUNT := 72
const FORGET := 135.0 # metres
const APPEAR := 55.0 # people arrive at least this far away, out of sight
const PLAIN_SIGHT := 105.0 # or in view beyond this
const TURNS := 12
const CELL := 30.0
const KNOCK_SPEED := 2.2 # m/s: slower cars only push people aside
const STAND_SHARE := 0.2
const PAIR_SHARE := 0.22
const PHONE_SHARE := 0.16
const STARE := 24.0 # metres: most people this near to a spectacle stop to watch
const STAY_BACK := 7.0 # and this near, everybody does
const HOLDS := Walls.HOUSES | Walls.RAILS | Walls.THINGS

var count := COUNT
var walkers: Array[Walker] = []
var points := PackedVector2Array()
var room := PackedFloat32Array() # metres free round each point
var heights: Dictionary[int, float] = {} # of those points that are on a footbridge
var next: Array[PackedInt32Array] = []
var over_road: Dictionary[int, bool] = {} # links that cross a road
var stops: Array = []
var cells: Dictionary[Vector2i, PackedInt32Array] = {}
var cast: Array = []
var chance := RandomNumberGenerator.new()
var clear_view: Callable
var space: Callable # gives the physics space to look for walls in
var turn := 0
## Something to stop and look at, in the street.
var spectacle := Vector2.INF


func _init(street: Dictionary, the_cast: Array, view: Callable, the_space: Callable) -> void:
	cast = the_cast
	clear_view = view
	space = the_space
	for p: Array in street.walks.points:
		var cell := _cell(Vector2(p[0], p[1]))
		if not cells.has(cell):
			cells[cell] = PackedInt32Array()
		cells[cell].append(points.size())
		if p.size() > 3:
			heights[points.size()] = p[3]
		points.append(Vector2(p[0], p[1]))
		room.append(p[2])
	next.resize(points.size())
	for link: Array in street.walks.links:
		var a := int(link[0])
		var b := int(link[1])
		next[a].append(b)
		next[b].append(a)
		if link[2]:
			over_road[_key(a, b)] = true
	stops = street.walks.stops


static func _cell(at: Vector2) -> Vector2i:
	return Vector2i((at / CELL).floor())


func _key(a: int, b: int) -> int:
	return mini(a, b) * points.size() + maxi(a, b)


func crosses(a: int, b: int) -> bool:
	return over_road.has(_key(a, b))


## Those that cars should stop for.
func in_the_road() -> Array[CarState]:
	var out: Array[CarState] = []
	for w in walkers:
		if w.on_road():
			out.append(w)
	return out


func clear() -> void:
	walkers.clear()


## `suspect` may be null. `siren` is true while the police car's siren or lights are on.
## `police` are police cars that the player does not drive.
func update(dt: float, player: CarState, suspect: CarState, traffic: Array[TrafficCar], siren: bool, police: Array[CarState] = []) -> void:
	turn = (turn + 1) % TURNS
	if walkers.is_empty():
		for i in count:
			_arrive(player, true)
	elif turn == 0:
		walkers = walkers.filter(func(w: Walker) -> bool: return w.pos.distance_squared_to(player.pos) < FORGET * FORGET)
		if walkers.size() < count:
			_arrive(player, false)
	# Cars that keep to their lane only matter to people who are in the road.
	var wild: Array[CarState] = [player]
	if suspect:
		wild.append(suspect)
	wild.append_array(police)
	var tame: Array[CarState] = []
	for car in traffic:
		(wild if car.loose > 0 else tame).append(car)
	for i in walkers.size():
		var w := walkers[i]
		w.lasting += dt
		if i % TURNS == turn:
			_think(w, player, siren, wild, tame)
		if (i + turn) % 3 == 0:
			Terrain.settle(w)
			_look_out(w, dt * 3, wild + tame if w.on_road() else wild)
		_move(w, dt)
		for car in wild:
			_touch(w, car)
		if w.on_road():
			for car in tame:
				_touch(w, car)


# Arriving.

func _arrive(player: CarState, anywhere: bool) -> void:
	for attempt in 12:
		var spot := player.pos + Vector2.from_angle(chance.randf() * TAU) * (sqrt(chance.randf()) * (FORGET - 10))
		var ids: PackedInt32Array = cells.get(_cell(spot), PackedInt32Array())
		if ids.is_empty():
			continue
		var id := ids[chance.randi() % ids.size()]
		var at := points[id]
		var distance := at.distance_to(player.pos)
		if distance > FORGET - 5 or distance < (5.0 if anywhere else APPEAR):
			continue
		if not anywhere and distance < PLAIN_SIGHT and clear_view.call(player.pos, at):
			continue
		if walkers.any(func(w: Walker) -> bool: return w.pos.distance_squared_to(at) < 9):
			continue
		var w := _new_walker(id)
		var kind := chance.randf()
		if kind < STAND_SHARE:
			_stand_somewhere(w)
		elif kind < STAND_SHARE + PAIR_SHARE and walkers.size() < count and room[id] >= 0.75:
			var friend := _new_walker(id)
			friend.friend = w
			friend.beside = 1.0 if chance.randf() < 0.5 else -1.0
			friend.pos += _right(w.heading) * friend.beside * 0.7
			friend.heading = w.heading
			friend.phone = false
			friend.nerve = w.nerve + 0.1
		return


func _new_walker(id: int) -> Walker:
	var w := Walker.new()
	w.seed = chance.randi() % 100000
	w.who = chance.randi() % cast.size()
	w.pace = chance.randf_range(0.9, 1.16)
	w.side = chance.randf_range(-1, 1)
	w.phone = chance.randf() < PHONE_SHARE
	w.nerve = chance.randf_range(0.12, 0.4) + (0.35 if w.phone else 0.0)
	w.from = id
	w.to = next[id][chance.randi() % next[id].size()]
	w.pos = points[id]
	w.y = heights.get(id, Terrain.ground(w.pos))
	if crosses(w.from, w.to):
		w.to = id
	else:
		w.pos = points[w.from].lerp(points[w.to], chance.randf())
	w.heading = CarState.heading_to(points[w.from], points[w.to]) if w.to != id else chance.randf() * TAU
	walkers.append(w)
	return w


## Somebody hanging about: at a bus stop if one is near, or else at the edge of the pavement.
func _stand_somewhere(w: Walker) -> void:
	w.pose = ["idle", "idle_phone", "idle_pockets"][chance.randi() % 3]
	w.look = w.heading + (PI / 2 if chance.randf() < 0.5 else -PI / 2) + chance.randf_range(-0.6, 0.6)
	w.pos = points[w.from] + _right(w.heading) * room[w.from] * (1.0 if chance.randf() < 0.5 else -1.0)
	for stop: Array in stops:
		var at := Vector2(stop[0], stop[1])
		if at.distance_squared_to(w.pos) < 50 * 50 and not walkers.any(func(o: Walker) -> bool: return o.pos.distance_squared_to(at) < 0.5):
			w.pos = at
			w.look = stop[2] + chance.randf_range(-0.7, 0.7)
			break
	w.heading = w.look
	w.begin(Walker.Doing.STANDING, chance.randf_range(20, 90))


# Thinking.

static func _right(heading: float) -> Vector2:
	return Vector2(cos(heading), -sin(heading))


func _think(w: Walker, player: CarState, siren: bool, wild: Array[CarState], tame: Array[CarState]) -> void:
	if w.friend and (w.friend not in walkers or not w.friend.on_feet() or w.friend.pos.distance_squared_to(w.pos) > 64):
		w.friend = null
	var off := w.pos.distance_to(spectacle)
	if off < (STAY_BACK if w.seed % 4 == 0 else STARE) and w.doing in [Walker.Doing.WALKING, Walker.Doing.STANDING, Walker.Doing.SHAKEN]:
		w.look = CarState.heading_to(w.pos, spectacle)
		if w.doing != Walker.Doing.SHAKEN or w.until - w.lasting < 1:
			w.pose = "idle"
			w.begin(Walker.Doing.SHAKEN, chance.randf_range(2.5, 5))
		return
	match w.doing:
		Walker.Doing.WALKING, Walker.Doing.CROSSING:
			if w.friend == null:
				_follow_way(w)
			# Some people stop to watch the police go by.
			var near := siren and w.pos.distance_squared_to(player.pos) < 22 * 22
			if near and not w.watched and w.doing == Walker.Doing.WALKING:
				w.watched = true
				if chance.randf() < 0.45:
					w.pose = "idle"
					w.begin(Walker.Doing.SHAKEN, chance.randf_range(2.5, 5))
			elif not near:
				w.watched = false
			if w.doing == Walker.Doing.WALKING and w.friend == null and w.lasting > 60 and chance.randf() < 0.004:
				w.pose = "idle_phone"
				w.look = w.heading + chance.randf_range(-1.2, 1.2)
				w.begin(Walker.Doing.STANDING, chance.randf_range(6, 20))
		Walker.Doing.WAITING:
			w.look = CarState.heading_to(points[w.from], points[w.to])
			if w.lasting > 0.8 and _gap(w, wild, tame):
				w.begin(Walker.Doing.CROSSING)
			elif w.lasting > 20:
				_turn_back(w)
		Walker.Doing.SHAKEN:
			if w.pos.distance_squared_to(player.pos) < 40 * 40:
				w.look = CarState.heading_to(w.pos, player.pos)


## Heads for the next point, and picks another once there.
func _follow_way(w: Walker) -> void:
	var goal := _goal(w)
	if w.pos.distance_squared_to(goal) > 0.5 and (goal - w.pos).dot(points[w.to] - points[w.from]) > 0:
		return
	var crossed := w.doing == Walker.Doing.CROSSING
	if crossed:
		w.begin(Walker.Doing.WALKING)
	var ahead := points[w.to] - points[w.from]
	var best := -1
	var top := -INF
	for id in next[w.to]:
		if id == w.from:
			continue
		var over := crosses(w.to, id)
		if over and crossed:
			continue
		var bend := absf(ahead.angle_to(points[id] - points[w.to])) if ahead else 0.0
		var score := chance.randf() * 1.3 - bend - (1.0 if over else 0.0)
		if score > top:
			top = score
			best = id
	if best < 0:
		_turn_back(w)
		return
	w.from = w.to
	w.to = best
	if crosses(w.from, w.to):
		w.pose = "idle"
		w.look = CarState.heading_to(points[w.from], points[w.to])
		w.begin(Walker.Doing.WAITING)


func _turn_back(w: Walker) -> void:
	# At a dead end that is a crossing, stay on this side.
	var options := Array(next[w.from if w.doing == Walker.Doing.WAITING else w.to]).filter(func(id: int) -> bool:
		return not crosses(id, w.from if w.doing == Walker.Doing.WAITING else w.to))
	if w.doing != Walker.Doing.WAITING:
		w.from = w.to
	w.to = options[chance.randi() % options.size()] if options else w.from
	if options:
		w.begin(Walker.Doing.WALKING)
	else:
		w.look = w.heading
		w.begin(Walker.Doing.STANDING, 15)


## The point ahead, moved to the side they like to walk on.
func _goal(w: Walker) -> Vector2:
	var way := (points[w.to] - points[w.from]).normalized()
	return points[w.to] + Vector2(-way.y, way.x) * w.side * room[w.to]


## Whether nothing will come past before they are over.
func _gap(w: Walker, wild: Array[CarState], tame: Array[CarState]) -> bool:
	var middle := (points[w.from] + points[w.to]) / 2
	var seconds := points[w.from].distance_to(points[w.to]) / 1.5 + 1
	for cars in [wild, tame]:
		for car: CarState in cars:
			var to := middle - car.pos
			var pace := car.velocity.length()
			var far := to.length()
			if far < 7 and pace > 0.3:
				return false
			if pace > 0.5 and far < pace * seconds and to.dot(car.velocity) > 0.8 * far * pace:
				return false
	return true


## Notices cars that are about to run into them, and jumps aside.
func _look_out(w: Walker, dt: float, cars: Array[CarState]) -> void:
	if w.doing > Walker.Doing.SHAKEN:
		return
	for car in cars:
		var to := w.pos - car.pos
		if to.length_squared() > 900 or absf(car.y - w.y) > Terrain.APART:
			continue
		var pace := car.velocity.length()
		if pace < 2.5:
			continue
		var way := car.velocity / pace
		var ahead := to.dot(way)
		var off := way.cross(to)
		if ahead < -2 or ahead > pace * 1.7 + 3 or absf(off) > 1.9:
			continue
		w.alarm += dt
		if w.alarm < w.nerve:
			return
		# Away from the middle of the car, unless there is a wall.
		var aside := Vector2(-way.y, way.x) * (1.0 if off > 0 else -1.0)
		if _shut(w.pos, w.pos + aside * 2.2):
			aside = -aside if absf(off) < 0.9 and not _shut(w.pos, w.pos - aside * 2.6) else way
		w.velocity = (aside + way * 0.25).normalized() * chance.randf_range(3.9, 4.8)
		w.friend = null
		w.pose = "idle"
		w.begin(Walker.Doing.DODGING, 0.65)
		return
	w.alarm = 0


func _shut(from: Vector2, to: Vector2) -> bool:
	return not _wall(from, to).is_empty()


func _wall(from: Vector2, to: Vector2) -> Dictionary:
	if from.is_equal_approx(to):
		return {}
	var state: PhysicsDirectSpaceState3D = space.call()
	return state.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(from.x, 1, from.y), Vector3(to.x, 1, to.y), HOLDS))


# Moving.

func _move(w: Walker, dt: float) -> void:
	match w.doing:
		Walker.Doing.WALKING, Walker.Doing.CROSSING:
			var stroll: float = cast[w.who].speeds.walk * w.pace * (1.12 if w.doing == Walker.Doing.CROSSING else 1.0)
			if w.friend:
				_keep_up(w, dt)
				return
			w.speed = move_toward(w.speed, stroll, 1.6 * dt)
			w.heading = _turned(w.heading, CarState.heading_to(w.pos, _goal(w)), 3.2 * dt)
			w.velocity = CarState.facing(w.heading) * w.speed
			w.pos += w.velocity * dt
		Walker.Doing.STANDING, Walker.Doing.WAITING, Walker.Doing.SHAKEN:
			w.speed = 0
			w.velocity = Vector2.ZERO
			w.heading = _turned(w.heading, w.look, 2.6 * dt)
			if w.lasting > w.until:
				w.begin(Walker.Doing.WALKING)
		Walker.Doing.DODGING:
			w.speed = w.velocity.length()
			w.heading = _turned(w.heading, CarState.heading_to(Vector2.ZERO, w.velocity), 11 * dt)
			var way := w.velocity * dt
			if _shut(w.pos, w.pos + way + way.normalized() * 0.4):
				w.until = 0
			else:
				w.pos += way
			if w.lasting > w.until:
				w.look = w.heading + PI
				w.begin(Walker.Doing.SHAKEN, chance.randf_range(1.5, 4))
				_find_way(w)
		Walker.Doing.FALLING:
			_slide(w, dt)
			if w.lasting > 1.1 and w.velocity.length_squared() < 0.01:
				w.velocity = Vector2.ZERO
				w.begin(Walker.Doing.LYING, chance.randf_range(3, 7))
		Walker.Doing.LYING:
			if w.lasting > w.until:
				w.begin(Walker.Doing.RISING, 3.0)
		Walker.Doing.RISING:
			if w.lasting > w.until:
				w.look = w.heading
				w.pose = "idle"
				w.begin(Walker.Doing.SHAKEN, chance.randf_range(1, 3))
				_find_way(w)


static func _turned(heading: float, wanted: float, most: float) -> float:
	return heading + clampf(angle_difference(heading, wanted), -most, most)


## Two people walking together: this one stays at the other's side, or behind where it is narrow.
func _keep_up(w: Walker, dt: float) -> void:
	var lead := w.friend
	var tight := minf(room[lead.to], room[lead.from]) < 0.7
	var place := lead.pos + _right(lead.heading) * w.beside * (0.15 if tight else 0.72) - CarState.facing(lead.heading) * (0.95 if tight else 0.0)
	var want := (lead.velocity + (place - w.pos) * 1.4).limit_length(2.0)
	w.velocity = w.velocity.move_toward(want, 2.5 * dt)
	w.speed = w.velocity.length()
	if w.speed > 0.25:
		w.heading = _turned(w.heading, CarState.heading_to(Vector2.ZERO, w.velocity), 3.2 * dt)
	else:
		w.heading = _turned(w.heading, lead.heading, 2.0 * dt)
	w.pos += w.velocity * dt
	w.from = lead.from
	w.to = lead.to


## Back to the nearest bit of pavement, after leaving it in a hurry.
func _find_way(w: Walker) -> void:
	var best := INF
	for x in [-1, 0, 1]:
		for y in [-1, 0, 1]:
			for id in cells.get(_cell(w.pos) + Vector2i(x, y), PackedInt32Array()):
				var d := points[id].distance_squared_to(w.pos)
				if d < best and not _shut(w.pos, points[id]):
					best = d
					w.to = id
	w.from = w.to


func _slide(w: Walker, dt: float) -> void:
	var way := w.velocity * dt
	if way.is_zero_approx():
		return
	var wall := _wall(w.pos, w.pos + way + way.normalized() * 0.5)
	if wall:
		var out := Vector2(wall.normal.x, wall.normal.z)
		if out.dot(way) > 0:
			out = -out
		w.velocity = w.velocity.bounce(out.normalized()) * 0.25
		way = w.velocity * dt
	w.pos += way
	# Through the air first, then along the ground.
	w.velocity = w.velocity.move_toward(Vector2.ZERO, (2.0 if w.lasting < 0.4 else 9.0) * dt)


## A car against a person.
func _touch(w: Walker, car: CarState) -> void:
	var to := w.pos - car.pos
	if to.length_squared() > 49 or absf(car.y - w.y) > Terrain.APART:
		return
	var forward := CarState.facing(car.heading)
	var right := _right(car.heading)
	var along := to.dot(forward)
	var off := to.dot(right)
	var long := car.half + 0.25 - absf(along)
	var wide := 1.18 - absf(off)
	if long <= 0 or wide <= 0:
		return
	# Out through the nearest side.
	var out := right * signf(off) if wide < long else forward * signf(along)
	var pace := car.velocity.length()
	w.pos += out * (minf(long, wide) + 0.01)
	if pace < KNOCK_SPEED or not w.on_feet() or car.velocity.dot(to) < 0:
		return
	hit.emit(pace, w.pos)
	w.friend = null
	w.velocity = (car.velocity * 0.72 + right * signf(off) * pace * 0.22).limit_length(11)
	# They go over backwards, facing what hit them.
	w.heading = CarState.heading_to(w.velocity, Vector2.ZERO)
	car.velocity *= 0.97
	w.begin(Walker.Doing.FALLING)
