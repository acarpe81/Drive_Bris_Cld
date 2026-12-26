class_name Pad
extends Node
## Whatever gamepads are connected, read as one. A Steam Deck counts its own controls as a gamepad, so another
## that is plugged in, or even the one that Steam makes up, need not be number 0.

signal changed ## The player has gone over from the keys to a gamepad, or back.

static var used := false ## Whether the player's hands are on a gamepad, so that the words on screen name its buttons.


func _init() -> void:
	name = "Pad"
	process_mode = Node.PROCESS_MODE_ALWAYS
	used = Deck.here()


## A mouse that moves says nothing: the Deck's touch pads do that by accident.
func _input(event: InputEvent) -> void:
	var now := used
	if event is InputEventJoypadButton or (event is InputEventJoypadMotion and absf(event.axis_value) > 0.5):
		now = true
	elif event is InputEventKey:
		now = false
	if now != used:
		used = now
		changed.emit()


## How far a stick or a trigger is pushed, on the gamepad that pushes it furthest.
static func axis(which: JoyAxis) -> float:
	var most := Input.get_joy_axis(0, which)
	for device in Input.get_connected_joypads():
		var value := Input.get_joy_axis(device, which)
		if absf(value) > absf(most):
			most = value
	return most


static func pressed(button: JoyButton) -> bool:
	return Input.is_joy_button_pressed(0, button) or Input.get_connected_joypads().any(
		func(device: int) -> bool: return Input.is_joy_button_pressed(device, button))


## What to press, by the name on the key or on the gamepad's button.
static func name_of(key: String, button: String) -> String:
	return button if used else key


## The buttons over the triggers have other names on a Steam Deck than on most gamepads.
static func shoulder(side: String) -> String:
	return side + "1" if Deck.here() else side + "B"
