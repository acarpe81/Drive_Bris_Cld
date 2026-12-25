class_name StartMenu
extends CanvasLayer
## Asks the player where to start. The game stands still behind it. Works by mouse, keys or gamepad.

signal chosen(area: int)
signal closed

const PIN := Color(0.31, 0.55, 1)
const REACH := 26.0 # how near to a pin on the map the mouse has to be

var pins: Array[Vector2] = [] # as shares of the map's width and height
var area := 0
var can_close := false # whether there is a game to go back to
var buttons: Array[Button] = []

@onready var list: VBoxContainer = $Page/Columns/Left/List
@onready var picture: TextureRect = $Page/Columns/Middle/Picture
@onready var about: Label = $Page/Columns/Middle/About
@onready var map: TextureRect = $Page/Columns/Map
@onready var marks: Control = $Page/Columns/Map/Marks
@onready var hint: Label = $Page/Hint


func set_up(street: Dictionary) -> void:
	var b: Dictionary = street.bounds
	$Page/Credit.text = street.attribution.text
	for i in Areas.ALL.size():
		var at: Vector2 = Areas.spot(street, i).at
		pins.append(Vector2((at.x - b.minX) / (b.maxX - b.minX), (at.y - b.minZ) / (b.maxZ - b.minZ)))
		var button := Button.new()
		button.text = "%d   %s" % [i + 1, Areas.ALL[i].name]
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.custom_minimum_size.y = 52
		button.focus_entered.connect(_show_area.bind(i))
		button.mouse_entered.connect(button.grab_focus)
		button.pressed.connect(choose.bind(i))
		list.add_child(button)
		buttons.append(button)
	marks.draw.connect(_draw_marks)
	marks.gui_input.connect(_on_map_input)


func open(at: int, closable: bool) -> void:
	can_close = closable
	hint.text = "Arrows and Enter, a number, or the mouse to choose.    Esc: " + ("back to the game" if closable else "quit")
	show()
	buttons[at].grab_focus()
	_show_area(at)


func choose(i: int) -> void:
	hide()
	chosen.emit(i)


func close() -> void:
	hide()
	closed.emit()


func _show_area(i: int) -> void:
	area = i
	picture.texture = load("res://areas/%s.jpg" % Areas.ALL[i].picture)
	about.text = Areas.ALL[i].about
	marks.queue_redraw()


func _unhandled_input(event: InputEvent) -> void:
	if not visible or not event.is_pressed() or event.is_echo():
		return
	var key: Key = event.physical_keycode if event is InputEventKey else KEY_NONE
	var back: bool = event is InputEventJoypadButton and event.button_index == JOY_BUTTON_BACK
	# Marked as handled first, so that the game does not act on the same key once it goes on.
	if event.is_action_pressed("ui_cancel") or back or key == KEY_L:
		get_viewport().set_input_as_handled()
		if can_close:
			close()
		elif key == KEY_ESCAPE:
			get_tree().quit()
	elif key >= KEY_1 and key < KEY_1 + buttons.size():
		get_viewport().set_input_as_handled()
		choose(key - KEY_1)


## The pin nearest to a place on the map, or -1.
func _pin_at(place: Vector2) -> int:
	var best := REACH
	var found := -1
	for i in pins.size():
		var d := (pins[i] * marks.size).distance_to(place)
		if d < best:
			best = d
			found = i
	return found


func _on_map_input(event: InputEvent) -> void:
	if event is not InputEventMouse:
		return
	var pin := _pin_at(event.position)
	marks.mouse_default_cursor_shape = Control.CURSOR_ARROW if pin < 0 else Control.CURSOR_POINTING_HAND
	if pin < 0:
		return
	buttons[pin].grab_focus()
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		choose(pin)


func _draw_marks() -> void:
	var font := marks.get_theme_default_font()
	# The chosen one last, on top of any near it.
	for i: int in range(pins.size()).filter(func(n: int) -> bool: return n != area) + [area]:
		var at := pins[i] * marks.size
		var on := i == area
		var wide := 16.0 if on else 12.0
		marks.draw_circle(at, wide + 2.5, Color.WHITE if on else Color(0, 0, 0, 0.6), true, -1, true)
		marks.draw_circle(at, wide, PIN if on else Color(0.87, 0.89, 0.91), true, -1, true)
		var letters := str(i + 1)
		var tall := 20 if on else 16
		var size := font.get_string_size(letters, HORIZONTAL_ALIGNMENT_LEFT, -1, tall)
		marks.draw_string(font, at + Vector2(-size.x / 2, tall * 0.36), letters, HORIZONTAL_ALIGNMENT_LEFT, -1, tall, Color.WHITE if on else Color(0.06, 0.09, 0.12))
