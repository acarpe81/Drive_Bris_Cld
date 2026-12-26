class_name Suspect
extends CarState
## The fleeing driver: picks roads that lead away from the police and drives along them
## (src/chase/suspect.js). Moving the car, and what it hits, is up to whoever calls this.

const TOP_SPEED := 23.0 # m/s, about 51 mph
const ACCELERATION := 7.0
const BRAKING := 13.0
const CORNER_GRIP := 9.0 # sideways m/s² it will accept in a bend
const MAX_TURN_RATE := 1.9

var roads: RoadNetwork
var chance: RandomNumberGenerator
var speed := 0.0
var damage := 0.0 # 0 is undamaged, 1 is wrecked
var braking := false
var turning := 0.0 # radians a second
var stuck_for := 0.0
var reversing_for := 0.0
var visits: Dictionary[int, int] = {} # how often each node has been planned into the route
var previous := 0
var path := PackedInt32Array()
## For when the player is at the wheel: the same driving as in the police car.
var handling := Handling.new()


func _init(network: RoadNetwork, random: RandomNumberGenerator) -> void:
	roads = network
	chance = random
	half = 1.95


## Puts the car on the road from one node to a linked one, facing the second.
func place(from: int, to: int, police: Vector2) -> void:
	pos = (roads.nodes[from] + roads.nodes[to]) / 2
	y = (roads.height_at(from) + roads.height_at(to)) / 2
	Terrain.settle(self)
	heading = heading_to(roads.nodes[from], roads.nodes[to])
	speed = 0
	velocity = Vector2.ZERO
	damage = 0
	stuck_for = 0
	reversing_for = 0
	visits.clear()
	previous = from
	path = PackedInt32Array([to])
	_extend_path(police)


func _choose(from: int, at: int, police: Vector2) -> int:
	var here := roads.nodes[at]
	var inbound := heading_to(roads.nodes[from], here)
	var best := from # at a dead end, turn round
	var best_score := -INF
	for id in roads.links[at]:
		if id == from:
			continue
		var turn := absf(angle_difference(inbound, heading_to(here, roads.nodes[id])))
		var gain := roads.nodes[roads.follow_to_junction(at, id)].distance_to(police) - here.distance_to(police)
		var score := clampf(gain, -60, 60) - turn * 8
		if not roads.on_loop[id]:
			score -= 300
		score -= visits.get(id, 0) * 70 # or it would circle traffic islands
		score += chance.randf() * 110 # enough chance that no two chases take the same route
		if score > best_score:
			best_score = score
			best = id
	return best


func _extend_path(police: Vector2) -> void:
	var length := 0.0
	var last := pos
	for id in path:
		length += roads.nodes[id].distance_to(last)
		last = roads.nodes[id]
	while length < 60:
		var at := path[-1]
		var next := _choose(path[-2] if path.size() > 1 else previous, at, police)
		length += maxf(1, roads.nodes[at].distance_to(roads.nodes[next]))
		path.append(next)
		visits[next] = visits.get(next, 0) + 1


# The point a set distance ahead along the planned roads.
func _aim(distance: float) -> Vector2:
	# Start from the car's place on the current road, so it is drawn back to the middle.
	var at := Geometry2D.get_closest_point_to_segment(pos, roads.nodes[previous], roads.nodes[path[0]])
	for id in path:
		var next := roads.nodes[id]
		var d := next.distance_to(at)
		if d >= distance:
			return at.move_toward(next, distance)
		distance -= d
		at = next
	return at


func _corner_limit() -> float:
	var limit := TOP_SPEED
	var from := roads.nodes[previous]
	var last := pos
	var travelled := 0.0
	for i in path.size() - 1:
		var at := roads.nodes[path[i]]
		travelled += at.distance_to(last)
		var turn := absf(angle_difference(heading_to(from, at), heading_to(at, roads.nodes[path[i + 1]])))
		if turn > 0.15:
			var slow_in := maxf(0, travelled - 6)
			limit = minf(limit, sqrt(CORNER_GRIP * 9 / turn + 2 * BRAKING * 0.7 * slow_in))
		last = at
		from = at
	return limit


## Steers and changes speed for dt seconds.
func think(dt: float, police: Vector2) -> void:
	# Move on once past the next node, measured along the road, so a wide line still counts.
	while path.size() > 1:
		var at := roads.nodes[path[0]]
		if (at - pos).dot((at - roads.nodes[previous]).normalized()) > 2:
			break
		previous = path[0]
		path.remove_at(0)
	_extend_path(police)

	var error := angle_difference(heading, heading_to(pos, _aim(6 + absf(speed) * 0.35)))
	var before := heading
	braking = false
	if reversing_for > 0:
		reversing_for -= dt
		speed = maxf(-6, speed - ACCELERATION * dt)
		heading += clampf(error, -1, 1) * dt
	else:
		var target := minf(TOP_SPEED * (1 - 0.6 * damage), _corner_limit())
		if absf(error) > 1:
			target = minf(target, 6)
		braking = speed > target + 0.5
		speed = move_toward(speed, target, (ACCELERATION if speed < target else BRAKING) * dt)
		var pace := absf(speed)
		var rate := minf(minf(MAX_TURN_RATE, pace / 4.5), CORNER_GRIP * 1.5 / maxf(pace, 1))
		heading += clampf(error * 4, -rate, rate) * dt
		stuck_for = stuck_for + dt if pace < 1.5 else 0.0
		if stuck_for > 1.2:
			stuck_for = 0
			reversing_for = 0.9
	turning = (heading - before) / dt
	velocity = facing(heading) * speed


## Lets the player drive for dt seconds, with some share of the engine's power.
func drive(dt: float, pedals: Dictionary, power: float) -> void:
	tell_handling()
	var ahead := facing(heading) * 1.3
	handling.climb = (Terrain.surface(pos + ahead, y) - Terrain.surface(pos - ahead, y)) / 2.6
	handling.step(pedals.throttle * power, pedals.brake, pedals.steer, pedals.handbrake, dt)
	heading = handling.heading
	velocity = handling.velocity
	turning = handling.yaw_rate
	braking = handling.braking
	read_velocity()


## Call once the car has been moved and pushed about, so that the handling knows.
func tell_handling() -> void:
	handling.pos = pos
	handling.velocity = velocity
	handling.heading = heading
	handling.y = y
	handling.high = high


## Call after something else has changed the velocity, such as a collision.
func read_velocity() -> void:
	speed = velocity.dot(facing(heading))
