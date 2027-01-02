class_name Pursuer
extends RefCounted
## An officer who drives a police car after the player's getaway car. It works the pedals and the wheel of a
## PoliceCar like a player would, so the car slides, bumps and gets stuck like the player's.

const TOP_SPEED := 36.0 # m/s, about 80 mph
const CORNER_GRIP := 8.7 # sideways m/s² it dares in a bend, less than its tyres could hold
const BRAKING := 11.0
const DIRECT := 38.0 # metres: this near, with nothing between, it steers at the car and not along the street
const PLAN_EVERY := 0.4 # seconds
const RAM_BY := 3.5 # m/s faster than the car in front
const EASE_OFF := 3.5 # seconds that it hangs back after a ram
const LONG := 4.5 # metres between the middles of two cars that touch, nose to tail

var car: PoliceCar
var routes: Routes
## Says whether a car could drive straight from one place to another.
var open_way: Callable
var active := false
var sees := false
var distance := INF # to the getaway car
var way := PackedVector2Array()
var plan_in := 0.0
var direct := false
var stuck_for := 0.0
var reversing_for := 0.0
var easing := 0.0
var shy := 0.0 # seconds that it keeps to the street, after getting stuck on a short cut
var waits := 0.0 # seconds before it sets off
var far_for := 0.0 # seconds that it has been too far away to matter
var searching := -1 # the point that it is having a look at


func _init(the_car: PoliceCar, the_routes: Routes, open: Callable) -> void:
	car = the_car
	routes = the_routes
	open_way = open


## Puts it on a street, facing some place and rolling.
func appear(id: int, towards: Vector2, speed: float) -> void:
	var at := routes.place(id)
	var y := routes.height(id)
	var path := routes.between(id, routes.near(towards, y))
	var ahead := path[mini(1, path.size() - 1)] if path else towards
	if ahead.is_equal_approx(at):
		ahead = towards
	car.put_at(at.x, at.y, CarState.heading_to(at, ahead), y)
	car.handling.velocity = CarState.facing(car.handling.heading) * speed
	car.held = false
	car.mend()
	car.show()
	way.clear()
	plan_in = 0
	stuck_for = 0
	reversing_for = 0
	easing = 0
	shy = 0
	waits = 0
	far_for = 0
	searching = -1
	sees = false
	direct = false
	active = true


func leave() -> void:
	active = false
	sees = false
	distance = INF
	car.hide()


func stand() -> void:
	var rolling := car.handling.forward_speed()
	car.pedals = {"throttle": 1.0 if rolling < -0.4 else 0.0, "brake": 1.0 if rolling > 0.4 else 0.0, "steer": 0.0, "handbrake": absf(rolling) <= 0.4}


## Goes after a car that it can see.
func chase(dt: float, target: CarState, others: Array[CarState]) -> void:
	var me := car.handling
	var pace := target.velocity.length()
	easing -= dt
	shy -= dt
	_plan(dt, target.pos, target.y)
	if not direct:
		_follow_way(dt, TOP_SPEED, others)
		return
	var gap := me.pos.distance_to(target.pos) - LONG
	var wanted: float
	if pace < 4:
		# Pull up beside it.
		wanted = sqrt(2 * 5.0 * maxf(0, gap - 1.2))
	elif easing > 0:
		wanted = pace + clampf((gap - 7) * 0.8, -9, 12)
	else:
		wanted = pace + clampf(gap, RAM_BY, 14)
	var aim := target.pos + target.velocity * minf(0.5, gap / 40)
	# Close up it only has eyes for the car that it chases.
	var round_them: Array[CarState] = []
	if gap > 5:
		for other in others:
			if other != target:
				round_them.append(other)
	_steer(dt, aim, minf(wanted, TOP_SPEED), round_them)


## Goes somewhere along the streets, no faster than `most`. Says whether it is there.
func go(dt: float, to: int, most: float, others: Array[CarState]) -> bool:
	direct = false
	if car.handling.pos.distance_to(routes.place(to)) < 14:
		return true
	_plan(dt, routes.place(to), routes.height(to), false)
	_follow_way(dt, most, others)
	return false


func _plan(dt: float, to: Vector2, y: float, may_cut := true) -> void:
	plan_in -= dt
	if plan_in > 0:
		return
	plan_in = PLAN_EVERY
	var me := car.handling
	var near := me.pos.distance_to(to)
	direct = may_cut and shy <= 0 and near < DIRECT and absf(me.y - y) < Terrain.APART and (near < 7 or open_way.call(me, to))
	if direct:
		return
	way = routes.between(routes.near(me.pos + CarState.facing(me.heading) * 3, me.y), routes.near(to, y))
	if may_cut:
		way.append(to)


func _follow_way(dt: float, most: float, others: Array[CarState]) -> void:
	var me := car.handling
	while way.size() > 1 and (way[0] - me.pos).dot(way[1] - way[0]) <= 0:
		way.remove_at(0)
	if way.is_empty():
		stand()
		return
	var pace := maxf(0, me.forward_speed())
	var left := 6 + pace * 0.38
	var aim := me.pos
	for at in way:
		var d := aim.distance_to(at)
		if d >= left:
			aim = aim.move_toward(at, left)
			break
		left -= d
		aim = at
	_steer(dt, aim, minf(most, _corner_limit()), others)


## As fast as the bends ahead allow (suspect.gd).
func _corner_limit() -> float:
	var limit := TOP_SPEED
	var from := car.handling.pos
	var last := from
	var travelled := 0.0
	for i in way.size() - 1:
		var at := way[i]
		travelled += at.distance_to(last)
		if travelled > 90:
			break
		var turn := absf(angle_difference(CarState.heading_to(from, at), CarState.heading_to(at, way[i + 1]))) if from.distance_to(at) > 2 else 0.0
		if turn > 0.15:
			limit = minf(limit, sqrt(CORNER_GRIP * 9 / turn + 2 * BRAKING * 0.7 * maxf(0, travelled - 6)))
		last = at
		from = at
	return limit


func _steer(dt: float, aim: Vector2, wanted: float, others: Array[CarState]) -> void:
	var me := car.handling
	var pace := me.forward_speed()
	var forward := CarState.facing(me.heading)
	var right := Vector2(-forward.y, forward.x)
	# Round whatever is in the way.
	var nearest := 6 + maxf(0, pace) * 0.9
	var dodge := Vector2.ZERO
	for other in others:
		if other == me or absf(other.y - me.y) > Terrain.APART:
			continue
		var to := other.pos - me.pos
		var ahead := to.dot(forward) - other.half
		var off := to.dot(right)
		if ahead < 0.5 or ahead > nearest or absf(off) > 2.3 or other.velocity.dot(forward) > pace + 1:
			continue
		nearest = ahead
		dodge = right * (2.5 - absf(off)) * (-1.0 if off > 0 else 1.0)
		if ahead < pace * 0.35:
			wanted = minf(wanted, maxf(7, other.velocity.dot(forward) + 5))
	aim += dodge

	var error := angle_difference(me.heading, CarState.heading_to(me.pos, aim))
	if reversing_for > 0:
		reversing_for -= dt
		car.pedals = {"throttle": 0.0, "brake": 0.8, "steer": -signf(error), "handbrake": false}
		return
	if absf(error) > 1:
		wanted = minf(wanted, 7)
	var short := wanted - pace
	car.pedals = {
		"throttle": clampf(short * 0.6, 0, 1), "brake": clampf(-short / 6, 0, 1) if short < -1 and pace > 0.4 else 0.0,
		"steer": clampf(error * 3, -1, 1), "handbrake": wanted < 0.5 and pace < 1}
	stuck_for = stuck_for + dt if absf(pace) < 1.2 and wanted > 2 else 0.0
	if stuck_for > 1.0:
		stuck_for = 0
		reversing_for = 1.5
		if direct:
			shy = 4
			plan_in = 0
