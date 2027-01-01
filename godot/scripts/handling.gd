class_name Handling
extends CarState
## The browser game's car handling (src/vehicle/physics.js), so that both versions drive the same.
## A "bicycle" model: one front and one rear tyre, each with limited grip. Distances are in metres,
## heading 0 faces -Z and positive turns left. The brakes are stronger here than in the browser game.

const MASS := 1700.0
const YAW_INERTIA := 2200.0
const AXLE_DISTANCE := 1.35
const ENGINE_POWER := 160_000.0
const MAX_DRIVE_FORCE := 9000.0
const REVERSE_FORCE := 5000.0
const MAX_REVERSE_SPEED := 11.0
const FRONT_GRIP := 1.3
const REAR_GRIP := 1.43
const TYRE_STIFFNESS := 11.0
const BRAKE_SHARE := 0.85 # of the tyres' grip, which leaves some for steering
const BRAKE_BITE := 1.4 # how much harder the brakes pull than such tyres really could
const BRAKE_CURVE := 0.6 # below 1, a light press on a gamepad's trigger already brakes well
const STABILITY := 5.0
const HANDBRAKE_SIDE_GRIP := 0.45
const DRAG := 0.6
const COAST_FORCE := 900.0
const MAX_STEER := 0.6
const STEER_RATE := 5.5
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

	steer = move_toward(steer, clampf(steering, -1, 1), STEER_RATE * dt)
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

	var axle_load := MASS * GRAVITY / 2 * hold * grip
	var bite := brakes if braking else 1.0
	var coast := COAST_FORCE if drive == 0 else 0.0
	var front := _tyre(forward, left + axles * yaw_rate, wheel_angle, FRONT_GRIP * axle_load, 1.0,
		drive / 2, brake_share * BRAKE_SHARE * FRONT_GRIP * axle_load + coast / 2, bite, dt)
	var rear := _tyre(forward, left - axles * yaw_rate, 0.0, REAR_GRIP * axle_load, HANDBRAKE_SIDE_GRIP if handbrake else 1.0,
		0.0 if handbrake else drive / 2, (0.75 if handbrake else brake_share * BRAKE_SHARE) * REAR_GRIP * axle_load + coast / 2, 1.0 if handbrake else bite, dt)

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
## using up more of its grip.
func _tyre(along: float, across: float, angle: float, grip: float, side_grip: float, drive: float, resist: float, bite: float, dt: float) -> Vector2:
	var rolling := along * cos(angle) + across * sin(angle)
	var sliding := -along * sin(angle) + across * cos(angle)
	var stopping := absf(rolling) * MASS / 2 / dt / bite
	var lengthways := clampf(drive - signf(rolling) * minf(resist, stopping), -grip, grip)
	var spare := sqrt(grip * grip - lengthways * lengthways) * side_grip
	var slip := atan2(sliding, maxf(absf(rolling), 3))
	var sideways := -spare * sin(1.4 * atan(TYRE_STIFFNESS * slip))
	return Vector2(lengthways * bite * cos(angle) - sideways * sin(angle), lengthways * sin(angle) + sideways * cos(angle))
