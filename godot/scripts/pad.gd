class_name Pad
extends Node
## Whatever gamepads are connected, read as one. A Steam Deck counts its own controls as a gamepad, so another
## that is plugged in, or even the one that Steam makes up, need not be number 0. A computer also counts things
## that nobody holds, such as pedals, some keyboards, or a gamepad that a program makes up, and what those report can
## sit far from the middle for ever. So the view follows only the gamepad that the player has used.

signal changed ## The player has gone over from the keys to a gamepad, or back.

const SLACK := 0.2 # how far a stick can sit from the middle without being touched
const JAMMED := 4 * PI # radians the view may turn in one go before the stick must be stuck

static var hand := -1 # the gamepad that the player used last, or -1
static var rested := {} # sticks and triggers that have been seen at rest: [device, axis]
static var wound := 0.0 # radians the view has turned since the right stick was last let go
static var used := false ## Whether the player's hands are on a gamepad, so that the words on screen name its buttons.


func _init() -> void:
	name = "Pad"
	process_mode = Node.PROCESS_MODE_ALWAYS
	used = Deck.here()
	hand = -1
	wound = 0


## A mouse that moves says nothing: the Deck's touch pads do that by accident.
func _input(event: InputEvent) -> void:
	_find_hand(event)
	var now := used
	if event is InputEventJoypadButton or (event is InputEventJoypadMotion and absf(event.axis_value) > 0.5):
		now = true
	elif event is InputEventKey:
		now = false
	if now != used:
		used = now
		changed.emit()


## A button that goes down, or a trigger or left stick that leaves its rest, shows which gamepad is held.
func _find_hand(event: InputEvent) -> void:
	if event is InputEventJoypadButton and event.pressed:
		hand = event.device
	elif event is InputEventJoypadMotion and event.axis not in [JOY_AXIS_RIGHT_X, JOY_AXIS_RIGHT_Y]:
		var which := [event.device, event.axis]
		if absf(event.axis_value) < SLACK:
			rested[which] = true
		elif absf(event.axis_value) > 0.5 and rested.has(which):
			hand = event.device


## The gamepads that Godot knows the sticks of, or if there are none, whatever there is.
static func _all() -> Array[int]:
	var there := Input.get_connected_joypads()
	var known := there.filter(func(device: int) -> bool: return Input.is_joy_known(device))
	var found: Array[int] = []
	found.assign(known if known else there if there else [0])
	return found


## How fast the right stick asks the view to turn, to the right and downwards, for `speed` in radians a second with it
## pushed all the way. A small push turns it slowly. One that never ends is not a hand's.
static func look(speed: Vector2, dt: float) -> Vector2:
	if hand < 0 or hand not in _all():
		return Vector2.ZERO
	var stick := Vector2(Input.get_joy_axis(hand, JOY_AXIS_RIGHT_X), Input.get_joy_axis(hand, JOY_AXIS_RIGHT_Y))
	var push := clampf((stick.length() - SLACK) / (1 - SLACK), 0, 1)
	if push == 0:
		wound = 0
		return Vector2.ZERO
	var by := stick.normalized() * push * push * speed
	wound += absf(by.x) * dt
	return by if wound < JAMMED else Vector2.ZERO


## What is connected and where its right stick is, to find out what turns the view.
static func report() -> String:
	var lines := Input.get_connected_joypads().map(func(device: int) -> String:
		return "%s%s: right stick %.2f, %.2f%s" % [Input.get_joy_name(device), "" if Input.is_joy_known(device) else " (not a gamepad)",
			Input.get_joy_axis(device, JOY_AXIS_RIGHT_X), Input.get_joy_axis(device, JOY_AXIS_RIGHT_Y), ", in use" if device == hand else ""])
	return "\n".join(lines) if lines else "No gamepad"


## How far a stick or a trigger is pushed, on the gamepad that pushes it furthest.
static func axis(which: JoyAxis) -> float:
	var most := 0.0
	for device in _all():
		var value := Input.get_joy_axis(device, which)
		if absf(value) > absf(most):
			most = value
	return most


static func pressed(button: JoyButton) -> bool:
	return _all().any(func(device: int) -> bool: return Input.is_joy_button_pressed(device, button))


## What to press, by the name on the key or on the gamepad's button.
static func name_of(key: String, button: String) -> String:
	return button if used else key


## The buttons over the triggers have other names on a Steam Deck than on most gamepads.
static func shoulder(side: String) -> String:
	return side + "1" if Deck.here() else side + "B"
