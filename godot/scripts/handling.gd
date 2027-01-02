class_name Handling
extends CarState
## The browser game's car handling (src/vehicle/physics.js), grown a good deal livelier.
## A "bicycle" model: one front and one rear tyre, each with limited grip. Distances are in metres,
## heading 0 faces -Z and positive turns left. Everything here is quicker than in the browser game: the engine, the
## brakes, the tyres' hold in bends and the steering. The weight also moves, onto the front wheels under braking and
## onto the back ones when pulling away, and the tyres hold as well as they are loaded.

const MASS := 1700.0
const YAW_INERTIA := 2200.0
const AXLE_DISTANCE := 1.35
const ENGINE_POWER := 230_000.0
const MAX_DRIVE_FORCE := 12_500.0
const REVERSE_FORCE := 7500.0
const MAX_REVERSE_SPEED := 11.0
const FRONT_GRIP := 1.5
const REAR_GRIP := 1.65
const TYRE_STIFFNESS := 13.0
const BRAKE_SHARE := 0.68 # of the tyres' grip. The rest is for steering, so that the car still turns while it brakes hard
const BRAKE_BITE := 2.0 # how much harder the brakes pull than such tyres really could
const BRAKE_CURVE := 0.6 # below 1, a light press on a gamepad's trigger already brakes well
const STABILITY := 7.0
const HANDBRAKE_SIDE_GRIP := 0.45
const DRAG := 0.6
const COAST_FORCE := 1700.0 # the engine holding the car back with no foot on the pedals
const MAX_STEER := 0.6
const STEER_RATE := 7.5 # of the full turn of the wheel, each second
const UNWIND := 1.5 # how much quicker the wheel goes back to the middle than away from it
const LEAN := 0.13 # share of the weight that moves to the other axle for each 10 m/s² of braking or pulling away
const MOST_LEAN := 0.2
const GRAVITY := 9.81
const HILL := 0.75 # share of a hill's real pull, to keep the driving light
const MAX_STEP := 1.0 / 240.0

## What sort of vehicle this is. These are the police car's; heavier ones change them (`carry`).
var power := ENGINE_POWER
var thrust := MAX_DRIVE_FORCE
var axles := AXLE_DISTANCE # metres from the middle to each axle
var spin := YAW_INERTIA # how unwilling it is to turn, for a car of MASS
var grip := 1.0 # of the tyres, as a share of the police car's
var brakes := BRAKE_BITE
var most_steer := MAX_STEER
var fastest := INF # m/s that a governor on the engine allows

var steer := 0.0
var wheel_angle := 0.0
var forward_accel := 0.0
var left_accel := 0.0
var braking := false
var lean := 0.0 # the share of the weight that is now on the front axle beyond its half, or off it if negative
## How steeply the road rises ahead: metres up for each metre along.
var climb := 0.0
## What crashes have done to it: the share of the engine's power that is left, how far it pulls to the left, in
## radians, and the share of the tyres' grip that bent wheels leave.
var health := 1.0
var pull := 0.0
var hold := 1.0


func forward_speed() -> float:
	return -velocity.x * sin(heading) - velocity.y * cos(heading)


func left_speed() -> float:
	return -velocity.x * cos(heading) + velocity.y * sin(heading)


## Takes the state of the bodywork over into how the car drives. It never gets so bad that it cannot be driven.
func feel() -> void:
	var c := crumple.corners
	health = 1.0 - 0.5 * smoothstep(0.1, 0.6, crumple.nose)
	# The wheel in the more damaged corner drags, and points a little the wrong way.
	pull = clampf((c[0] - c[1]) * 0.045, -0.02, 0.02)
	hold = 1.0 - 0.16 * smoothstep(0.1, 0.6, maxf(maxf(c[0], c[1]), maxf(c[2], c[3])))


## Makes this a larger vehicle: its shares of the police car's power, pull and grip, and metres from its middle to
## each axle. Its real weight belongs in `mass`, which only crashes use.
func carry(power_share: float, pull_share: float, grip_share: float, to_axle: float, unwilling: float) -> void:
	power = ENGINE_POWER * power_share
	thrust = MAX_DRIVE_FORCE * pull_share
	grip = grip_share
	axles = to_axle
	spin = YAW_INERTIA * unwilling


## Changes velocity and heading over dt seconds. Moving the car is up to whoever calls this.
func step(throttle: float, brake: float, steering: float, handbrake: bool, dt: float) -> void:
	var steps := ceili(dt / MAX_STEP)
	for i in steps:
		_step(throttle, brake, steering, handbrake, dt / steps)


func _step(throttle: float, brake: float, steering: float, handbrake: bool, dt: float) -> void:
	var forward := forward_speed()
	var left := left_speed()
	var speed := velocity.length()

	var turned := clampf(steering, -1, 1)
	steer = move_toward(steer, turned, STEER_RATE * (UNWIND if turned * steer < 0 or absf(turned) < absf(steer) else 1.0) * dt)
	wheel_angle = steer * _steer_limit(forward, left) + pull

	var drive := 0.0
	var brake_share := 0.0
	if brake > 0:
		if forward > 0.3 or throttle > 0:
			brake_share = brake ** BRAKE_CURVE
		else:
			drive = -brake * REVERSE_FORCE * clampf((MAX_REVERSE_SPEED + forward) / 2, 0, 1)
	elif throttle > 0:
		if forward < -0.3:
			brake_share = throttle ** BRAKE_CURVE
		else:
			drive = throttle * minf(thrust, power * health / maxf(forward, 1)) * clampf(fastest - forward, 0, 1)
	braking = brake_share > 0

	lean += (clampf(-forward_accel * LEAN / 10, -MOST_LEAN, MOST_LEAN) - lean) * minf(10 * dt, 1)
	var axle_load := MASS * GRAVITY / 2 * hold * grip
	var front_grip := FRONT_GRIP * axle_load * (1 + lean)
	var rear_grip := REAR_GRIP * axle_load * (1 - lean)
	var bite := brakes if braking else 1.0
	var coast := COAST_FORCE if drive == 0 else 0.0
	var front := _tyre(forward, left + axles * yaw_rate, wheel_angle, front_grip, 1.0,
		drive / 2, brake_share * BRAKE_SHARE * front_grip + coast / 2, bite, dt)
	var rear := _tyre(forward, left - axles * yaw_rate, 0.0, rear_grip, HANDBRAKE_SIDE_GRIP if handbrake else 1.0,
		0.0 if handbrake else drive / 2, (0.75 if handbrake else brake_share * BRAKE_SHARE) * rear_grip + coast / 2, 1.0 if handbrake else bite, dt)

	forward_accel = (front.x + rear.x - DRAG * speed * forward) / MASS
	left_accel = (front.y + rear.y - DRAG * speed * left) / MASS
	var pull := GRAVITY * climb * HILL
	velocity.x += ((pull - forward_accel) * sin(heading) - left_accel * cos(heading)) * dt
	velocity.y += ((pull - forward_accel) * cos(heading) + left_accel * sin(heading)) * dt
	yaw_rate += axles * (front.y - rear.y) / spin * dt

	if not handbrake:
		var limit := FRONT_GRIP * grip * GRAVITY / maxf(speed, 1)
		var asked := clampf(forward * tan(wheel_angle) / (2 * axles), -limit, limit)
		var excess := yaw_rate - asked
		if excess * yaw_rate > 0:
			yaw_rate -= excess * minf(STABILITY * dt, 1)

	if drive == 0 and velocity.length() < 0.1:
		velocity = Vector2.ZERO
		yaw_rate = 0
	heading += yaw_rate * dt


func _steer_limit(forward: float, left: float) -> float:
	var cornering := 2 * axles * FRONT_GRIP * grip * GRAVITY / maxf(forward * forward, 1)
	var slide := atan2(left, forward) if forward > 3 else 0.0
	var catching := absf(slide) if signf(steer) == signf(slide) else 0.0
	return minf(most_steer, atan(cornering) + 0.06 + catching)


## Force from one axle in the car's frame: x forwards, y to the left. `bite` makes its brakes stronger without
## using up more of its grip. Turned front wheels that brake would also push the nose out of the bend, which is left
## out, or hard braking would leave next to no steering.
func _tyre(along: float, across: float, angle: float, grip: float, side_grip: float, drive: float, resist: float, bite: float, dt: float) -> Vector2:
	var rolling := along * cos(angle) + across * sin(angle)
	var sliding := -along * sin(angle) + across * cos(angle)
	var stopping := absf(rolling) * MASS / 2 / dt / bite
	var lengthways := clampf(drive - signf(rolling) * minf(resist, stopping), -grip, grip)
	var spare := sqrt(grip * grip - lengthways * lengthways) * side_grip
	var slip := atan2(sliding, maxf(absf(rolling), 3))
	var sideways := -spare * sin(1.4 * atan(TYRE_STIFFNESS * slip))
	return Vector2(lengthways * bite * cos(angle) - sideways * sin(angle), maxf(lengthways, 0) * sin(angle) + sideways * cos(angle))
