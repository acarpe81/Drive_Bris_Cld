class_name StartMenu
extends CanvasLayer
## Asks the player where to start and which game to play. The game stands still behind it. Works by mouse, keys or gamepad.

signal chosen(area: int)
signal closed
signal detail_asked(by: int)
signal keys_asked ## to show or hide the list of keys in the game
signal test_asked

const PIN := Color(0.31, 0.55, 1)
const STOP := 2 # in CARS
const GETAWAY := 3
## The games there are. `script` is that of a GameMode; the police games, which came first, have none.
const CARS := [
	{"name": "Marked XC60", "picture": "res://police_car/marked.jpg", "about": "Police: chase the suspect and make the arrest."},
	{"name": "Unmarked XC60", "picture": "res://police_car/unmarked.jpg", "about": "Police, in plain midnight blue with hidden lights."},
	{"name": "ANPR stop", "picture": "res://police_car/stop.jpg",
		"about": "Police: a camera finds a wanted car. Tail it quietly, then light it up, and see what the driver does."},
	{"name": "Getaway driver", "picture": "res://police_car/getaway.jpg", "about": "Lose the police before they box you in."},
	{"name": "Ambulance", "picture": "res://ambulance/ambulance.jpg", "script": "res://scripts/ambulance_game.gd",
		"about": "Rush to people who are hurt or ill, and race them to the BRI or Southmead Hospital."},
	{"name": "Fire engine", "picture": "res://fire_engine/fire_engine.jpg", "script": "res://scripts/fire_game.gd",
		"about": "Race from the fire station to the blaze, then take the hose and put it out."},
]
# A and X both start, as the button marked X is the first of these on some gamepads and the second on others.
const START_BUTTONS := [JOY_BUTTON_A, JOY_BUTTON_X, JOY_BUTTON_START]
const BACK_BUTTONS := [JOY_BUTTON_B, JOY_BUTTON_BACK]
const CONTROLLER := "Controller: up and down for where to start, left and right for the game, A or X to go."
const REACH := 26.0 # how near to a pin on the map the mouse has to be

var pins: Array[Vector2] = [] # as shares of the map's width and height
var area := 0
var car := 0 # in CARS
var pushed := false # the stick to one side, so that it moves only one car at a time
var detail := "" # the graphics level
var keys_shown := true # whether the game lists its keys
var can_close := false # whether there is a game to go back to
var buttons: Array[Button] = []
var cards: Array[Button] = []

@export var plain_card: StyleBox
@export var chosen_card: StyleBox

@onready var list: VBoxContainer = $Page/Columns/Left/List
@onready var picture: TextureRect = $Page/Columns/Middle/Picture
@onready var about: Label = $Page/Columns/Middle/About
@onready var job: Label = $Page/Columns/Middle/Job
@onready var cars: HBoxContainer = $Page/Columns/Middle/Cars
@onready var map: TextureRect = $Page/Columns/Map
@onready var marks: Control = $Page/Columns/Map/Marks
@onready var hint: Label = $Page/Hint


func set_up(street: Dictionary) -> void:
	if Deck.here():
		_fit_small_screen()
	var b: Dictionary = street.bounds
	$Page/Credit.text = street.attribution.text
	# As large as fits, in the shape of the city.
	var room := map.custom_minimum_size
	var shape := Vector2(b.maxX - b.minX, b.maxZ - b.minZ)
	map.custom_minimum_size = shape * minf(room.x / shape.x, room.y / shape.y)
	for i in Areas.ALL.size():
		var at: Vector2 = Areas.spot(street, i).at
		pins.append(Vector2((at.x - b.minX) / (b.maxX - b.minX), (at.y - b.minZ) / (b.maxZ - b.minZ)))
		var button := Button.new()
		button.text = "%d   %s" % [i + 1, Areas.ALL[i].name]
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.custom_minimum_size.y = 40 if Deck.here() else 52
		button.focus_entered.connect(_show_area.bind(i))
		button.mouse_entered.connect(button.grab_focus)
		button.pressed.connect(choose.bind(i))
		list.add_child(button)
		buttons.append(button)
	var group := ButtonGroup.new()
	for i in CARS.size():
		var card := Button.new()
		card.text = CARS[i].name
		card.icon = load(CARS[i].picture)
		card.expand_icon = true
		card.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		card.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
		card.custom_minimum_size.y = 136 if Deck.here() else 138
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		card.toggle_mode = true
		card.button_group = group
		card.focus_mode = Control.FOCUS_NONE # the arrows up and down stay with the areas
		card.add_theme_font_size_override("font_size", 16)
		card.autowrap_mode = TextServer.AUTOWRAP_WORD # with six of them, the longest names need two lines
		for look: String in ["normal", "hover", "pressed", "hover_pressed"]:
			card.add_theme_stylebox_override(look, chosen_card if look.ends_with("pressed") else plain_card)
		card.pressed.connect(choose_car.bind(i))
		cars.add_child(card)
		cards.append(card)
	marks.draw.connect(_draw_marks)
	marks.gui_input.connect(_on_map_input)
	Input.joy_connection_changed.connect(func(_device: int, _connected: bool) -> void: _show_hint())


## With larger words, there is less room for the pictures.
func _fit_small_screen() -> void:
	var page: Control = $Page
	page.offset_left = -595
	page.offset_right = 595
	page.offset_top = -365
	page.offset_bottom = 365
	$Page/Title.label_settings.font_size = 36
	$Page/Gap.custom_minimum_size.y = 0
	$Page/Columns.add_theme_constant_override("separation", 20)
	$Page/Columns/Left.custom_minimum_size.x = 262
	picture.custom_minimum_size.y = 222
	map.custom_minimum_size = Vector2(420, 398)


func open(at: int, in_car: int, closable: bool) -> void:
	can_close = closable
	_show_hint()
	show()
	buttons[at].grab_focus()
	choose_car(in_car)
	_show_area(at)


func _show_hint() -> void:
	hint.text = "Up, down and Enter, a number, or the mouse: where to start.    Left and right, or the mouse: the game.    Esc: " + ("back to the game" if can_close else "quit")
	if Input.get_connected_joypads():
		hint.text = CONTROLLER + ("    B: back to the game" if can_close else "") + "\n" + hint.text
	if Deck.here():
		hint.text = CONTROLLER + ("    B: back" if can_close else "")
	var change := "%s and %s" % [Pad.shoulder("L"), Pad.shoulder("R")]
	hint.text += "\nGraphics: %s.    %s: change    %s: speed test, about %d seconds" % [detail, change if Pad.used else "G", Pad.name_of("V", "Y"), SpeedTest.seconds()]
	if Pad.used:
		hint.text += "    Click the left stick: list of buttons %s" % ("on" if keys_shown else "off")


func show_detail(level: String) -> void:
	detail = level
	_show_hint()


func show_keys(shown: bool) -> void:
	keys_shown = shown
	_show_hint()


## Which game to play, once an area is chosen.
func choose_car(i: int) -> void:
	car = i
	cards[i].button_pressed = true
	job.text = CARS[i].about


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


## Before the buttons see it, as they would take left and right to be a move to another button.
func _input(event: InputEvent) -> void:
	if not visible:
		return
	for i in 2:
		if event.is_action_pressed(["ui_left", "ui_right"][i]):
			get_viewport().set_input_as_handled()
			if event is InputEventJoypadMotion:
				# A stick pushed up or down is never quite straight.
				if pushed or absf(event.axis_value) <= absf(Input.get_joy_axis(event.device, JOY_AXIS_LEFT_Y)):
					continue
				pushed = true
			choose_car(clampi(car + [-1, 1][i], 0, CARS.size() - 1))
	if event is InputEventJoypadMotion and event.axis == JOY_AXIS_LEFT_X and absf(event.axis_value) < 0.4:
		pushed = false
	# Godot's own actions for accepting and going back have no gamepad buttons. Marked as handled first, so that the
	# game does not act on the same button once it goes on.
	if event is InputEventJoypadButton and event.pressed:
		if event.button_index in START_BUTTONS:
			get_viewport().set_input_as_handled()
			choose(area)
		elif event.button_index in BACK_BUTTONS:
			get_viewport().set_input_as_handled()
			if can_close:
				close()
		elif event.button_index in [JOY_BUTTON_LEFT_SHOULDER, JOY_BUTTON_RIGHT_SHOULDER]:
			get_viewport().set_input_as_handled()
			detail_asked.emit(-1 if event.button_index == JOY_BUTTON_LEFT_SHOULDER else 1)
		elif event.button_index == JOY_BUTTON_LEFT_STICK: # which sounds the horn in the game
			get_viewport().set_input_as_handled()
			keys_asked.emit()
		elif event.button_index == JOY_BUTTON_Y:
			get_viewport().set_input_as_handled()
			test_asked.emit()


func _unhandled_input(event: InputEvent) -> void:
	if not visible or not event.is_pressed() or event.is_echo():
		return
	var key: Key = event.physical_keycode if event is InputEventKey else KEY_NONE
	# Handled first here too.
	if event.is_action_pressed("ui_cancel") or key == KEY_L:
		get_viewport().set_input_as_handled()
		if can_close:
			close()
		elif key == KEY_ESCAPE:
			get_tree().quit()
	elif key == KEY_G or key == KEY_V:
		get_viewport().set_input_as_handled()
		if key == KEY_G:
			detail_asked.emit(1)
		else:
			test_asked.emit()
	elif key >= KEY_0 and key <= KEY_9 and (key - KEY_1 + 10) % 10 < buttons.size(): # 0 is the tenth
		get_viewport().set_input_as_handled()
		choose((key - KEY_1 + 10) % 10)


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
