class_name Chase
extends RefCounted
## The rules of the chase (src/chase/chase.js). Call update() after the player's car has moved.

## Two cars hit each other, at a closing speed in m/s.
signal bumped(speed: float, at: Vector2)

enum Phase { WAITING, CHASING, CAUGHT, ESCAPED }

const START_DISTANCE := 60.0 # how far away the suspect appears
const START_CLEAR := 30.0 # and never nearer than this, or it would begin with a crash
const START_SPEED := 14.0 # m/s, already on the move
const CATCH_DISTANCE := 11.0 # stay this close to fill the arrest bar
const CATCH_SECONDS := 3.0 # with the suspect stopped or nearly stopped
const TAIL_SECONDS := 14.0 # while it is still driving, so ramming or boxing it in is much quicker
const STOPPED_SPEED := 10.0 # m/s, so a badly damaged suspect counts as stopped
const ARREST_DRAIN := 0.08 # share of the arrest bar lost each second when further away
const SIGHT_DISTANCE := 140.0
const CLOSE_DISTANCE := 70.0 # this close, the police can keep track of the suspect round corners
const ESCAPE_SECONDS := 25.0 # out of sight for this long and the suspect is gone
const RAM_SPEED := 3.0 # slower bumps are not worth a word on the radio

var phase := Phase.WAITING
## Whether the player is the one being chased (pursuit.gd).
var getaway := false
## Caught, but not in handcuffs yet (arrest.gd).
var arresting := false
## Whether it began with a quiet tail (traffic_stop.gd), and whether the driver stopped for the police and gave up.
var tailed := false
var calm := false
var roads: RoadNetwork
var suspect: Suspect
var chance := RandomNumberGenerator.new()
## Says whether no building stands between two points.
var clear_view: Callable
var elapsed := 0.0
var arrest := 0.0 # 0 to 1
var escape := 0.0 # 0 to 1
var distance := 0.0
var visible := false
var last_seen := Vector2.ZERO
var rams := 0
var pits := 0 # times that the player has spun it round


func _init(network: RoadNetwork, view: Callable) -> void:
	roads = network
	clear_view = view
	suspect = Suspect.new(roads, chance)


## Starts, or restarts, a chase with the suspect on a road near the player.
func start(player: CarState) -> void:
	roads.find_shut(clear_view)
	var places: Array[Array] = [] # score, from, to
	var top := INF
	for i in roads.starts.size():
		var a := roads.starts[i]
		var b := roads.ends[i]
		if not roads.for_route[i] or not roads.on_loop[a] or not roads.on_loop[b] or roads.shut.has(Vector2i(a, b)):
			continue
		var middle := (roads.nodes[a] + roads.nodes[b]) / 2
		var score := absf(middle.distance_to(player.pos) - START_DISTANCE)
		if middle.distance_to(player.pos) < START_CLEAR:
			score += 200
		if score > top + 30:
			continue # too poor to be chosen, whatever the view
		if not clear_view.call(player.pos, middle):
			score += 100
		if (middle - player.pos).dot(CarState.facing(player.heading)) <= 0:
			score += 50
		if roads.nodes[a].distance_to(player.pos) > roads.nodes[b].distance_to(player.pos):
			places.append([score, b, a])
		else:
			places.append([score, a, b])
		top = minf(top, score)
	# Any of the better places will do, so that chases do not all begin alike.
	places = places.filter(func(place: Array) -> bool: return place[0] <= top + 30)
	var chosen: Array = places[chance.randi() % places.size()]
	suspect.place(chosen[1], chosen[2], player.pos)
	suspect.speed = START_SPEED
	tailed = false
	_begin(player)


## Starts a chase of a driver who was being tailed, from where their car is now.
func run_for_it(player: CarState) -> void:
	roads.find_shut(clear_view)
	suspect.set_off(player.pos)
	suspect.take_heart()
	tailed = true
	_begin(player)


## The driver has stopped and gives up without a chase, after so many seconds of being followed.
func give_up(player: CarState, after: float) -> void:
	_begin(player)
	phase = Phase.CAUGHT
	tailed = true
	calm = true
	elapsed = after
	arrest = 1


func _begin(player: CarState) -> void:
	phase = Phase.CHASING
	arresting = false
	calm = false
	elapsed = 0
	arrest = 0
	escape = 0
	rams = 0
	pits = 0
	_measure(player)


func _measure(player: CarState) -> void:
	distance = Vector2(suspect.pos.distance_to(player.pos), suspect.y - player.y).length()
	visible = distance < CLOSE_DISTANCE or (distance < SIGHT_DISTANCE and clear_view.call(player.pos, suspect.pos))
	if visible:
		last_seen = suspect.pos


## `move` drives the suspect's car forwards for a moment and stops it at walls.
func update(dt: float, player: CarState, move: Callable) -> void:
	if phase == Phase.WAITING or phase == Phase.ESCAPED:
		return
	if phase == Phase.CAUGHT:
		# The suspect gives up, pulls up and stays there, still solid.
		if suspect.spinning:
			suspect.dazed_for = 1
			suspect.think(dt, player.pos)
		else:
			suspect.speed = move_toward(suspect.speed, 0, Suspect.BRAKING * dt)
			suspect.velocity = CarState.facing(suspect.heading) * suspect.speed
			suspect.turning = 0
		suspect.braking = true
		move.call(dt)
		var hit := CarState.collide(player, suspect)
		if not suspect.spinning:
			suspect.yaw_rate = 0
		suspect.read_velocity()
		bumped.emit(hit, (player.pos + suspect.pos) / 2)
		return
	elapsed += dt
	suspect.think(dt, player.pos)
	move.call(dt)
	var closing := CarState.collide(player, suspect)
	var pitted := closing > 0 and suspect.pitted_by(player)
	if pitted:
		pits += 1
	elif closing > 0:
		suspect.take_hit()
	else:
		suspect.read_velocity()
	bumped.emit(closing, (player.pos + suspect.pos) / 2)
	if closing > RAM_SPEED or pitted:
		rams += 1

	_measure(player)
	if distance < CATCH_DISTANCE:
		arrest += dt / (CATCH_SECONDS if suspect.velocity.length() < STOPPED_SPEED else TAIL_SECONDS)
	else:
		arrest -= dt * ARREST_DRAIN
	arrest = clampf(arrest, 0, 1)
	escape = 0.0 if visible else minf(1, escape + dt / ESCAPE_SECONDS)
	if arrest >= 1:
		phase = Phase.CAUGHT
	elif escape >= 1:
		phase = Phase.ESCAPED
