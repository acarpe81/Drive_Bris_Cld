class_name Pursuit
extends Node3D
## A game as the getaway driver: the player drives the suspect's car, and police cars that drive themselves are
## after it. This has the rules of it, and sets what the Chase says, so that the display, the music, the radio, the
## helicopter and the arrest go by the same things as when the player is the police.

## Two cars hit each other, at a closing speed in m/s.
signal bumped(speed: float, at: Vector2)
## A police car is sliding along something solid.
signal scraped(at: Vector2, car: PoliceCar)

const CARS := 3
const ARRIVES := [0.0, 25.0, 55.0] # seconds into the chase that each police car joins it
const SETS_OFF := 1.0 # seconds that the first one gives the player
const START_DISTANCE := 46.0 # metres
const START_CLEAR := 28.0
const HELP_FROM := [130.0, 210.0] # metres away, out of sight, where another car comes in
const TOO_FAR := 240.0 # from here a police car is replaced by one that is nearer
const SIGHT_DISTANCE := 130.0
const CLOSE_DISTANCE := 40.0 # this close, they keep track of the car round corners
const ESCAPE_SECONDS := 18.0 # out of everybody's sight for this long
const HELICOPTER_SHARE := 0.5 # of that speed while the helicopter can tell them where to look
const TELLS_EVERY := 4.0 # seconds between its telling them
const CATCH_DISTANCE := 9.0
const CATCH_SPEED := 3.0 # m/s: slower than this, with police this near, and it is nearly over
const CATCH_SECONDS := 4.0 # long enough to back out of a wall
const ARREST_DRAIN := 0.35 # share of the arrest bar lost each second once moving
const PATROL_SPEED := 12.0

var chase: Chase
var suspect_car: SuspectCar
var arrest: Arrest
var traffic: Traffic
var routes: Routes
var first: PoliceCar # the one that the player drives in the other game
var open_way: Callable
var units: Array[Pursuer] = []
var looking := 0 # whose turn it is to look
var told_in := 0.0
var last_way := Vector2.ZERO # how the car was moving when last seen


func _init(the_chase: Chase, theirs: SuspectCar, police: PoliceCar, the_arrest: Arrest, cars: Traffic, open: Callable) -> void:
	name = "Pursuit"
	chase = the_chase
	suspect_car = theirs
	first = police
	arrest = the_arrest
	traffic = cars
	open_way = open


## Makes the other police cars, the first time that they are needed.
func gather() -> void:
	if units:
		return
	routes = Routes.new(chase.roads, chase.clear_view)
	for i in CARS:
		var car := first
		if i > 0:
			car = PoliceCar.new()
			car.name = "PoliceCar%d" % (i + 1)
			car.unmarked = i == 1
			car.player_drives = false
			car.main_car = false
			car.beat = i * 0.27
			add_child(car)
			car.bumped.connect(func(speed: float, at: Vector2) -> void: bumped.emit(speed, at))
			car.scraped.connect(func(at: Vector2) -> void: scraped.emit(at, car))
		units.append(Pursuer.new(car, routes, open_way))


## All police cars off the road.
func clear() -> void:
	for unit in units:
		unit.leave()
		unit.car.lights_on = false
		unit.car.held = false


## The police cars that are about.
func states() -> Array[CarState]:
	var out: Array[CarState] = []
	for unit in units:
		if unit.active:
			out.append(unit.car.handling)
	return out


func cars() -> Array[PoliceCar]:
	var out: Array[PoliceCar] = []
	for unit in units:
		if unit.active:
			out.append(unit.car)
	return out


## Starts, or restarts, with the first police car a little way behind the player.
func start() -> void:
	gather()
	clear()
	var me := chase.suspect
	suspect_car.mend()
	var best := -1
	var top := INF
	for id in routes.around(me.pos, START_CLEAR, START_DISTANCE * 2, chase.chance, 200):
		var at := routes.place(id)
		var score := absf(at.distance_to(me.pos) - START_DISTANCE)
		if absf(routes.height(id) - me.y) > 12:
			score += 100
		if (at - me.pos).normalized().dot(CarState.facing(me.heading)) > -0.5:
			score += 60
		if not chase.clear_view.call(me.pos, at):
			score += 50
		if score < top:
			top = score
			best = id
	units[0].appear(best, me.pos, 0)
	units[0].waits = SETS_OFF
	units[0].car.lights_on = true
	chase.phase = Chase.Phase.CHASING
	chase.arresting = false
	chase.elapsed = 0
	chase.arrest = 0
	chase.escape = 0
	chase.rams = 0
	chase.visible = true
	chase.last_seen = me.pos
	chase.distance = units[0].car.handling.pos.distance_to(me.pos)
	told_in = 0


## Moves the player's car and the police for one step. `pedals` are the player's.
func update(dt: float, pedals: Dictionary) -> void:
	var me := chase.suspect
	if chase.phase == Chase.Phase.CAUGHT:
		_hold(dt)
		return
	me.drive(dt, pedals)
	suspect_car.move(dt)
	if chase.phase == Chase.Phase.CHASING:
		chase.elapsed += dt
		_send(dt)
		_look()
		_think(dt)
	else:
		_go_home(dt)
	var about := units.filter(func(unit: Pursuer) -> bool: return unit.active)
	for unit: Pursuer in about:
		unit.car.drive(dt)
	for i in about.size():
		_touch(about[i])
		for j in range(i + 1, about.size()):
			var a: CarState = about[i].car.handling
			var b: CarState = about[j].car.handling
			bumped.emit(CarState.collide(a, b), (a.pos + b.pos) / 2)
	if chase.phase == Chase.Phase.CHASING:
		_judge(dt)


func show_state(dt: float) -> void:
	for car in cars():
		car.show_state(dt)


## Lets the car roll to a stop, with the police round it.
func _hold(dt: float) -> void:
	for unit in units:
		if unit.active:
			unit.stand()
			unit.car.drive(dt)
	# The chase stops the suspect as it does in the other game.
	chase.update(dt, arrest.car.handling, suspect_car.move)
	chase.suspect.tell_handling()


## A police car against the player's.
func _touch(unit: Pursuer) -> void:
	var me := chase.suspect
	var closing := CarState.collide(unit.car.handling, me)
	me.read_velocity()
	bumped.emit(closing, (unit.car.handling.pos + me.pos) / 2)
	if closing > Chase.RAM_SPEED and chase.phase == Chase.Phase.CHASING:
		chase.rams += 1
	if closing > 1.5:
		unit.easing = Pursuer.EASE_OFF


## Brings in more cars, and those that fell far behind again from somewhere nearer.
func _send(dt: float) -> void:
	var me := chase.suspect
	for i in units.size():
		var unit := units[i]
		if not unit.active:
			if chase.elapsed > ARRIVES[i] and _known():
				_bring(unit)
		elif unit.distance > TOO_FAR:
			unit.far_for += dt
			if unit.far_for > 3 and _known() and not chase.clear_view.call(unit.car.handling.pos, me.pos):
				_bring(unit)
		else:
			unit.far_for = 0


## Whether they know where the car is now.
func _known() -> bool:
	return chase.visible or helped()


## Whether the helicopter is above the car.
func helped() -> bool:
	return chase.elapsed > Radio.AIR_OVER_AFTER


func _bring(unit: Pursuer) -> void:
	var me := chase.suspect
	var best := -1
	var top := -INF
	for id in routes.around(me.pos, HELP_FROM[0], HELP_FROM[1], chase.chance):
		var at := routes.place(id)
		if chase.clear_view.call(me.pos, at) or traffic.cars.any(func(c: TrafficCar) -> bool: return c.pos.distance_squared_to(at) < 64):
			continue
		if units.any(func(u: Pursuer) -> bool: return u.active and u.car.handling.pos.distance_squared_to(at) < 400):
			continue
		# Rather in front of the car than behind it.
		var score := (at - me.pos).normalized().dot(me.velocity.limit_length(1)) + chase.chance.randf()
		if score > top:
			top = score
			best = id
	if best < 0:
		return # nowhere just now; it is tried again
	unit.appear(best, me.pos, 10)
	unit.distance = routes.place(best).distance_to(me.pos)
	unit.car.lights_on = true


## One car looks at each step.
func _look() -> void:
	looking = (looking + 1) % units.size()
	var unit := units[looking]
	var me := chase.suspect
	if unit.active:
		var at := unit.car.handling
		unit.distance = Vector2(at.pos.distance_to(me.pos), at.y - me.y).length()
		unit.sees = unit.distance < CLOSE_DISTANCE or (unit.distance < SIGHT_DISTANCE and chase.clear_view.call(at.pos, me.pos))
	chase.visible = units.any(func(u: Pursuer) -> bool: return u.sees)
	chase.distance = units.reduce(func(least: float, u: Pursuer) -> float: return minf(least, u.distance), INF)
	if chase.visible:
		chase.last_seen = me.pos
		last_way = me.velocity


func _think(dt: float) -> void:
	var me := chase.suspect
	told_in -= dt
	if not chase.visible and helped() and told_in <= 0:
		told_in = TELLS_EVERY
		chase.last_seen = me.pos
		last_way = me.velocity
		for unit in units:
			unit.searching = -1
	var others: Array[CarState] = []
	others.assign(traffic.cars)
	others.append_array(states())
	for unit in units:
		if not unit.active:
			continue
		unit.waits -= dt
		if unit.waits > 0:
			unit.stand()
		elif chase.visible:
			unit.searching = -1
			unit.chase(dt, me, others)
		else:
			# First where the car was going, and then round about.
			if unit.searching < 0:
				unit.searching = routes.near(chase.last_seen + last_way * 1.5, me.y)
				unit.plan_in = 0
			if unit.go(dt, unit.searching, Pursuer.TOP_SPEED * 0.7, others):
				var places := routes.around(chase.last_seen, 25, 130, chase.chance, 1)
				unit.searching = places[0] if places else -1


func _judge(dt: float) -> void:
	var me := chase.suspect
	var nearest: Pursuer
	for unit in units:
		if unit.active and (nearest == null or unit.distance < nearest.distance):
			nearest = unit
	if nearest and nearest.distance < CATCH_DISTANCE and me.velocity.length() < CATCH_SPEED:
		chase.arrest += dt / CATCH_SECONDS
	else:
		chase.arrest -= dt * ARREST_DRAIN
	chase.arrest = clampf(chase.arrest, 0, 1)
	chase.escape = 0.0 if chase.visible else minf(1, chase.escape + dt / ESCAPE_SECONDS * (HELICOPTER_SHARE if helped() else 1.0))
	if chase.arrest >= 1:
		chase.phase = Chase.Phase.CAUGHT
		arrest.car = nearest.car
		arrest.colleagues = cars().filter(func(car: PoliceCar) -> bool: return car != nearest.car)
	elif chase.escape >= 1:
		chase.phase = Chase.Phase.ESCAPED


## They give up: lights off, and away once nobody is looking.
func _go_home(dt: float) -> void:
	var me := chase.suspect
	var others: Array[CarState] = []
	others.assign(traffic.cars)
	others.append_array(states())
	for unit in units:
		if not unit.active:
			continue
		unit.car.lights_on = false
		unit.sees = false
		var at := unit.car.handling.pos
		if at.distance_to(me.pos) > 90 and not chase.clear_view.call(at, me.pos):
			unit.leave()
		elif unit.searching < 0 or unit.go(dt, unit.searching, PATROL_SPEED, others):
			var places := routes.around(me.pos, 200, 500, chase.chance, 1)
			unit.searching = places[0] if places else -1
