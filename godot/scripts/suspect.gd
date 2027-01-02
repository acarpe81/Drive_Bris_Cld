class_name Suspect
extends CarState
## The fleeing driver: picks roads that lead away from the police and drives along them
## (src/chase/suspect.js). Moving the car, and what it hits, is up to whoever calls this.

const TOP_SPEED := 23.0 # m/s, about 51 mph
const ACCELERATION := 7.0
const BRAKING := 13.0
const CORNER_GRIP := 9.0 # sideways m/s² it will accept in a bend
const MAX_TURN_RATE := 1.9
const SKID_GRIP := 8.0 # m/s² with which a sideways skid slows
const LONGEST_SKID := 2.5 # seconds
# The PIT manoeuvre: a police car beside its back wheel turns into it, the back tyres let go, and it spins.
const PIT_SPEED := 7.0 # m/s, about 16 mph; slower than this, the tyres hold
const PIT_BEHIND := 0.15 # metres behind its middle from where a push turns it round instead of aside
const PIT_SWAY := 0.8 # radians a second that the pushes have to add up to
const SWAY_FADES := 3.0 # how quickly the driver catches pushes that are too weak
const PIT_TURN := [1.6, 3.3] # radians that it spins round, when slow and at full speed
const PIT_RATE := [1.8, 3.4] # and how quickly, in radians a second
const SPIN_GRIP := 8.0 # m/s² with which it slows meanwhile
const DAZED := [1.6, 3.0] # seconds that the driver then needs to get going again
## How it may be driven for a while: the share of the top speed and of the grip in bends that is used, and for how
## many seconds. None is slower than STOPPED_SPEED in chase.gd, which would count as giving up.
const SPELLS := {
	"flat_out": {"push": 1.0, "grip": 1.0, "least": 5.0, "most": 12.0},
	"brisk": {"push": 0.8, "grip": 0.9, "least": 5.0, "most": 11.0},
	"easing": {"push": 0.56, "grip": 0.65, "least": 5.0, "most": 10.0},
	"dab": {"push": 0.47, "grip": 1.0, "least": 0.7, "most": 1.3}, # of the brakes, to shake off whoever is behind
}
## What kinds of driver there are, how common each is, and how likely each spell is, with the police near and not.
const MANNERS := {
	"hothead": {"share": 0.34, "near": {"flat_out": 5, "brisk": 3, "dab": 0.5}, "far": {"flat_out": 3, "brisk": 3, "easing": 1}},
	"jumpy": {"share": 0.28, "near": {"flat_out": 3, "brisk": 2, "easing": 1, "dab": 2}, "far": {"flat_out": 2, "brisk": 2, "easing": 2}},
	"sly": {"share": 0.24, "near": {"flat_out": 2, "brisk": 4, "easing": 1.5}, "far": {"brisk": 1, "easing": 4}}, # blends in once out of sight
	"stubborn": {"share": 0.14, "near": {"easing": 5, "brisk": 3}, "far": {"easing": 5, "brisk": 2}}, # will not stop, and will not speed
}
const NEAR := 45.0 # metres to the police that count as near
const PRESSED := 18.0 # so near that nobody but the stubborn goes on dawdling
const LIFTING := 0.18 # of the top speed, for each second that the driver eases off
const PUSHING := 0.45 # and puts the foot down

var roads: RoadNetwork
var chance: RandomNumberGenerator
var speed := 0.0
var damage := 0.0 # 0 is undamaged, 1 is wrecked
var adrift := 0.0 # seconds since it was knocked out of the driver's control, or 0
var spinning := false # whether that was a PIT; then it goes right round
var to_turn := 0.0 # radians that it still has to spin, positive to the left
var spin_rate := 0.0
var dazed_for := 0.0 # seconds that it will stand still
var sway := 0.0 # radians a second that a police car has pushed its tail aside
var braking := false
var turning := 0.0 # radians a second
var stuck_for := 0.0
var reversing_for := 0.0
var visits: Dictionary[int, int] = {} # how often each node has been planned into the route
var previous := 0
var manner := "hothead"
var spell := "flat_out"
var spell_left := 0.0 # seconds
var push := 1.0 # the share of the top speed it is being driven at
var path := PackedInt32Array()
## For when the player is at the wheel: the same driving as in the police car.
var handling: Handling


func _init(network: RoadNetwork, random: RandomNumberGenerator) -> void:
	roads = network
	chance = random
	half = 2.04
	wide = 0.88
	mass = 1250
	crumple = Crumple.new(half, wide, 1.5, Vector2(1.1, 0.7))
	crumple.paint = Color(0.35, 0.02, 0.02)
	crumple.claim(true)
	equip()
	crumple.changed.connect(func() -> void: handling.feel())


## Puts the car on the road from one node to a linked one, facing the second.
func place(from: int, to: int, police: Vector2) -> void:
	pos = (roads.nodes[from] + roads.nodes[to]) / 2
	y = (roads.height_at(from) + roads.height_at(to)) / 2
	Terrain.settle(self)
	heading = heading_to(roads.nodes[from], roads.nodes[to])
	speed = 0
	velocity = Vector2.ZERO
	damage = 0
	settle()
	crumple.mend()
	stuck_for = 0
	reversing_for = 0
	visits.clear()
	previous = from
	path = PackedInt32Array([to])
	_extend_path(police)
	take_heart()


## Lets the driver flee from where the car is now, which may be in its lane or at the kerb: the way it faces, or with
## `turn_round` away from the police, whichever way it faces.
func set_off(police: Vector2, turn_round := false) -> void:
	var best := INF
	var wish := pos - police if turn_round else facing(heading)
	for i in roads.starts.size():
		var a := roads.starts[i]
		var b := roads.ends[i]
		if not roads.for_route[i] or roads.shut.has(Vector2i(a, b)):
			continue
		var near := Geometry2D.get_closest_point_to_segment(pos, roads.nodes[a], roads.nodes[b])
		var score := near.distance_to(pos)
		if score > 30 or score > best:
			continue
		var way := absf(cos(angle_difference(heading, heading_to(roads.nodes[a], roads.nodes[b]))))
		score += (1 - way) * 12 + (0.0 if roads.on_loop[a] and roads.on_loop[b] else 20.0) + minf(40, absf((roads.height_at(a) + roads.height_at(b)) / 2 - y) * 4)
		if score >= best:
			continue
		best = score
		var onwards := (roads.nodes[b] - roads.nodes[a]).dot(wish) > 0
		previous = a if onwards else b
		path = PackedInt32Array([b if onwards else a])
	settle()
	stuck_for = 0
	reversing_for = 0
	visits.clear()
	_extend_path(police)


## Somebody new at the wheel, who sets off in a hurry.
func take_heart() -> void:
	var pick := chance.randf()
	for name: String in MANNERS:
		manner = name
		pick -= MANNERS[name].share
		if pick < 0:
			break
	_begin_spell("brisk" if manner == "stubborn" else "flat_out")
	push = SPELLS[spell].push


func _begin_spell(name: String) -> void:
	spell = name
	spell_left = chance.randf_range(SPELLS[name].least, SPELLS[name].most) * (0.6 if manner == "jumpy" else 1.0)


## Now and then the driver changes their mind about how fast to go.
func _mind_the_pace(dt: float, police: Vector2) -> void:
	var off := pos.distance_to(police)
	spell_left -= dt
	if spell == "easing" and off < PRESSED and manner != "stubborn":
		spell_left = minf(spell_left, 0)
	if spell_left <= 0:
		var likely: Dictionary = MANNERS[manner]["near" if off < NEAR else "far"]
		var total := 0.0
		for name: String in likely:
			total += _weight(likely, name, off)
		var pick := chance.randf() * total
		for name: String in likely:
			pick -= _weight(likely, name, off)
			if pick < 0:
				_begin_spell(name)
				break
	var wanted: float = SPELLS[spell].push
	push = move_toward(push, wanted, (PUSHING if wanted > push else 1.5 if spell == "dab" else LIFTING) * dt)


## Nobody dabs the brakes twice running, or with nobody there to mind, and a change is likelier than more of the same.
func _weight(likely: Dictionary, name: String, off: float) -> float:
	if (name == "dab" and (spell == "dab" or off > PRESSED)) or (name == "easing" and off < PRESSED and manner != "stubborn"):
		return 0
	return likely[name] * (0.4 if name == spell else 1.0)


func _choose(from: int, at: int, police: Vector2) -> int:
	var here := roads.nodes[at]
	var inbound := heading_to(roads.nodes[from], here)
	var best := from # at a dead end, turn round
	var best_score := -INF
	for id in roads.links[at]:
		if id == from or roads.shut.has(Vector2i(at, id)):
			continue
		var turn := absf(angle_difference(inbound, heading_to(here, roads.nodes[id])))
		var gain := roads.nodes[roads.follow_to_junction(at, id)].distance_to(police) - here.distance_to(police)
		var score := clampf(gain, -60, 60) - turn * 8
		if not roads.on_loop[id] or roads.leads_nowhere(at, id):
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


# Whether the car is on the road after the next node already, without having been to the node: a driver who cuts a
# hairpin would otherwise turn back for it, and go round and round.
func _has_cut(at: Vector2) -> bool:
	var after := roads.nodes[path[1]]
	if (at - roads.nodes[previous]).dot(after - at) > 0:
		return false
	var off := Geometry2D.get_closest_point_to_segment(pos, at, after).distance_to(pos)
	return off < 2.5 and off < Geometry2D.get_closest_point_to_segment(pos, roads.nodes[previous], at).distance_to(pos)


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
	var grip: float = SPELLS[spell].grip
	var from := roads.nodes[previous]
	var last := pos
	var travelled := 0.0
	for i in path.size() - 1:
		var at := roads.nodes[path[i]]
		travelled += at.distance_to(last)
		var turn := absf(angle_difference(heading_to(from, at), heading_to(at, roads.nodes[path[i + 1]])))
		if turn > 0.15:
			var slow_in := maxf(0, travelled - 6)
			limit = minf(limit, sqrt(CORNER_GRIP * grip * 9 / turn + 2 * BRAKING * 0.7 * slow_in))
		last = at
		from = at
	return limit


## Steers and changes speed for dt seconds.
func think(dt: float, police: Vector2) -> void:
	if spinning:
		_spin(dt)
		if not spinning:
			set_off(police, true)
			_begin_spell("flat_out")
		return
	if adrift > 0:
		_skid(dt)
		return
	# Move on once past the next node, measured along the road, so a wide line still counts.
	while path.size() > 1:
		var at := roads.nodes[path[0]]
		if (at - pos).dot((at - roads.nodes[previous]).normalized()) > 2 and not _has_cut(at):
			break
		previous = path[0]
		path.remove_at(0)
	_extend_path(police)
	_mind_the_pace(dt, police)

	var error := angle_difference(heading, heading_to(pos, _aim(6 + absf(speed) * 0.35)))
	var before := heading
	braking = false
	if reversing_for > 0:
		reversing_for -= dt
		speed = maxf(-6, speed - ACCELERATION * dt)
		heading += clampf(error, -1, 1) * dt
	else:
		var target := minf(TOP_SPEED * push * (1 - 0.6 * damage), _corner_limit())
		if absf(error) > 1:
			target = minf(target, 6)
		braking = speed > target + 0.5
		speed = move_toward(speed, target, (ACCELERATION if speed < target else BRAKING) * dt)
		var pace := absf(speed)
		var rate := minf(minf(MAX_TURN_RATE, pace / 4.5), CORNER_GRIP * 1.5 / maxf(pace, 1))
		heading += clampf(error * 4, -rate, rate) * dt
		heading += sway * dt
		sway *= exp(-SWAY_FADES * dt)
		stuck_for = stuck_for + dt if pace < 1.5 else 0.0
		if stuck_for > 1.2:
			stuck_for = 0
			reversing_for = 0.9
	turning = (heading - before) / dt
	velocity = facing(heading) * speed


## Lets the player drive for dt seconds.
func drive(dt: float, pedals: Dictionary) -> void:
	tell_handling()
	var ahead := facing(heading) * 1.3
	handling.climb = (Terrain.surface(pos + ahead, y) - Terrain.surface(pos - ahead, y)) / 2.6
	handling.step(pedals.throttle, pedals.brake, pedals.steer, pedals.handbrake, dt)
	heading = handling.heading
	velocity = handling.velocity
	yaw_rate = handling.yaw_rate
	turning = yaw_rate
	braking = handling.braking
	read_velocity()


## A car to drive off in, with nobody's foot on the pedals yet.
func equip() -> void:
	handling = Handling.new()
	handling.half = half
	handling.wide = wide
	handling.mass = mass
	handling.crumple = crumple
	handling.feel()


## Call once the car has been moved and pushed about, so that the handling knows.
func tell_handling() -> void:
	handling.pos = pos
	handling.velocity = velocity
	handling.heading = heading
	handling.yaw_rate = yaw_rate
	handling.y = y
	handling.high = high


## Sliding and spinning after a knock, until the tyres grip again and the driver has it back.
func _skid(dt: float) -> void:
	adrift += dt
	braking = true
	var before := heading
	heading += yaw_rate * dt
	yaw_rate *= exp(-1.7 * dt)
	var ahead := facing(heading)
	var right := Vector2(-ahead.y, ahead.x)
	var along := move_toward(velocity.dot(ahead), 0, 3.0 * dt)
	var across := move_toward(velocity.dot(right), 0, SKID_GRIP * dt)
	velocity = ahead * along + right * across
	speed = along
	turning = (heading - before) / dt
	if (absf(across) < 1.0 and absf(yaw_rate) < 0.5) or adrift > LONGEST_SKID:
		settle()


## Round and round after a PIT, tyres smoking, until it stands still and the driver has come to.
func _spin(dt: float) -> void:
	adrift += dt
	braking = true
	var before := heading
	var pace := velocity.length()
	if to_turn != 0 and pace > 1.5:
		yaw_rate = move_toward(yaw_rate, signf(to_turn) * spin_rate, 10 * dt)
		to_turn = move_toward(to_turn, 0, maxf(0, yaw_rate * signf(to_turn)) * dt)
	else:
		to_turn = 0
		yaw_rate *= exp(-6 * dt)
	heading += yaw_rate * dt
	velocity = velocity.move_toward(Vector2.ZERO, SPIN_GRIP * dt)
	speed = velocity.dot(facing(heading))
	turning = (heading - before) / dt
	if pace < 0.3 and absf(yaw_rate) < 0.2:
		dazed_for -= dt
		if dazed_for <= 0:
			settle()


## The driver has it back under control.
func settle() -> void:
	adrift = 0
	yaw_rate = 0
	spinning = false
	sway = 0


## Call after a police car has run into it. Whether that was a PIT: a push from the side on its tail, by a car that
## goes along with it. Pushes that are too weak alone add up while the police car keeps turning in.
func pitted_by(police: CarState) -> bool:
	if adrift > 0 or speed < PIT_SPEED or touched.y > -PIT_BEHIND or absf(shoved.x) < 0.7 or shoved.x * touched.x > 0:
		return false
	if inside(police.pos).y > touched.y or police.velocity.dot(facing(heading)) < speed * 0.5:
		return false
	sway += yaw_rate
	if absf(sway) < PIT_SWAY:
		return false
	var fast := clampf(inverse_lerp(PIT_SPEED, TOP_SPEED, speed), 0, 1)
	spinning = true
	adrift = 0.001
	to_turn = signf(sway) * lerpf(PIT_TURN[0], PIT_TURN[1], fast) * chance.randf_range(0.85, 1.15)
	spin_rate = lerpf(PIT_RATE[0], PIT_RATE[1], fast)
	dazed_for = chance.randf_range(DAZED[0], DAZED[1])
	yaw_rate = clampf(sway, -2, 2)
	read_velocity()
	return true


## Call after a crash with another car: a hard enough knock sends it into a skid.
func take_hit() -> void:
	var across := absf(velocity.dot(facing(heading + PI / 2)))
	if across > 2.0 or absf(yaw_rate) > 0.9:
		adrift = maxf(adrift, 0.001)
		yaw_rate = clampf(yaw_rate, -4, 4)
	elif adrift == 0:
		yaw_rate = 0
	read_velocity()


func struck(at: Vector2, way: Vector2, lost: float, sharp := 1.0) -> float:
	if lost > Crumple.LEAST:
		damage = minf(1, damage + (lost - Crumple.LEAST) * Crumple.HARM)
	return super(at, way, lost, sharp)


## Call after something else has changed the velocity, such as a collision.
func read_velocity() -> void:
	speed = velocity.dot(facing(heading))
