class_name LookAround
extends Node
## Turns the view round the police car while the right mouse button is held, or with the right stick of a
## gamepad. Once either is let go, the view stays where it is for a moment, and then swings back behind the
## car if the car is moving. Clicking the right stick, or C, looks behind for as long as it is pressed.

const SPEED := 0.004 # radians for each pixel of the screen the mouse moves
const STICK := Vector2(2.8, 1.6) # radians a second with the stick pushed all the way, sideways and up or down
const SLACK := 0.2 # how far a stick can sit from the middle without being touched
const LOWEST := -0.6 # radians
const HIGHEST := 0.95
const WAIT := 1.0 # seconds before the view swings back
const MOVING := 2.0 # metres a second

var turn := 0.0 # radians to the left of the usual view
var lift := 0.0 # radians the camera is raised round the car
var held := false
var behind := false # looking back over the front of the car, instead of as turned
var since := 0.0 # seconds since the button or the stick was let go
var pointer := Vector2.ZERO # where to put the mouse pointer back


## Hears the mouse before the display does, because the small map and the labels would keep clicks to themselves.
func _input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT:
		if event.pressed:
			_hold()
		else:
			let_go()
	elif event is InputEventMouseMotion and held and not behind:
		_turn(event.screen_relative * SPEED)


## Turns by some radians to the right and downwards.
func _turn(by: Vector2) -> void:
	turn = wrapf(turn - by.x, -PI, PI)
	lift = clampf(lift + by.y, LOWEST, HIGHEST)


## The button may come up while another window has the mouse.
func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_PAUSED or what == NOTIFICATION_EXIT_TREE:
		let_go()


## A captured pointer is hidden and never reaches the edge of the screen.
func _hold() -> void:
	if held:
		return
	held = true
	pointer = get_viewport().get_mouse_position()
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func let_go() -> void:
	if not held:
		return
	held = false
	since = 0
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	get_viewport().warp_mouse(pointer)


## Straight back behind the car.
func clear() -> void:
	turn = 0
	lift = 0


func update(dt: float, speed: float) -> void:
	since += dt
	behind = Input.is_physical_key_pressed(KEY_C) or Input.is_joy_button_pressed(0, JOY_BUTTON_RIGHT_STICK)
	var stick := Vector2(Input.get_joy_axis(0, JOY_AXIS_RIGHT_X), Input.get_joy_axis(0, JOY_AXIS_RIGHT_Y))
	var push := clampf((stick.length() - SLACK) / (1 - SLACK), 0, 1)
	if push > 0 and not behind: # clicking the stick also moves it a little
		# Squared, so that a small push turns the view slowly.
		_turn(stick.normalized() * push * push * STICK * dt)
		since = 0
	if held or since < WAIT or speed < MOVING:
		return
	var left := exp(-3.5 * dt)
	turn *= left
	lift *= left
