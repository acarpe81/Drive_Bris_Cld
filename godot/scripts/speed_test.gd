class_name SpeedTest
extends CanvasLayer
## Tries every graphics level in the same places with the same view, shows how fast each one ran, and keeps the best
## looking one that is smooth. It runs the same way in the Linux and the Windows version, so that they can be compared.

signal done

const PLACES := [1, 8] # in Areas.ALL: the busiest streets, and terraces with gardens and parked cars
const SETTLE := 3.0 # seconds before counting, while things load and the light settles
const LOOK := 4.0 # seconds of counting, in which the view goes once round the car
const SMOOTH := 40.0 # frames a second

var main: Node3D
var running := false
var level := 0
var place := 0
var since := 0.0
var last := 0 # when the last frame was, in microseconds
var frames := PackedFloat32Array() # milliseconds, for this level
var chip := 0.0 # milliseconds of the graphics chip's time, added up over the frames
var rules := 0.0 # and of the processor's
var rows: Array[Dictionary] = []
var before := {} # what to put back afterwards
var words := Label.new()


func _init(of: Node3D) -> void:
	main = of
	name = "SpeedTest"
	layer = 3
	process_mode = Node.PROCESS_MODE_ALWAYS
	words.add_theme_font_size_override("font_size", 20)
	var back := StyleBoxFlat.new()
	back.bg_color = Color(0.03, 0.045, 0.06, 0.88)
	back.set_content_margin_all(22)
	back.set_corner_radius_all(8)
	words.add_theme_stylebox_override("normal", back)
	# Letters of one width, for the table.
	var font := SystemFont.new()
	font.font_names = ["DejaVu Sans Mono", "Noto Sans Mono", "Consolas", "Courier New", "monospace"]
	words.add_theme_font_override("font", font)
	words.position = Vector2(24, 24)
	add_child(words)
	hide()


## How long it takes.
static func seconds() -> int:
	return roundi(Graphics.levels().size() * PLACES.size() * (SETTLE + LOOK))


func start() -> void:
	before = {"area": main.area, "getaway": main.chase.getaway, "mode": main.modes.find_key(main.mode) if main.mode else "", "sync": DisplayServer.window_get_vsync_mode()}
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED) # or no level could be faster than the screen
	RenderingServer.viewport_set_measure_render_time(main.get_viewport().get_viewport_rid(), true)
	main.play_as(false)
	main.car.player_drives = false
	main.car.pedals = {"throttle": 0.0, "brake": 0.0, "steer": 0.0, "handbrake": true}
	main.automatic = false
	rows.clear()
	level = 0
	running = true
	last = Time.get_ticks_usec()
	show()
	_begin_level()


func _begin_level() -> void:
	main.set_detail(level)
	frames.clear()
	chip = 0
	rules = 0
	place = 0
	_begin_place()


func _begin_place() -> void:
	seed(5) # the same traffic every time
	main.start_in(PLACES[place])
	main.hud.hide()
	since = 0
	words.text = "Speed test: %s, %d of %d.   %s: stop" % [Graphics.levels()[level].name, level * PLACES.size() + place + 1,
		Graphics.levels().size() * PLACES.size(), Pad.name_of("Esc", "B")]


func _process(dt: float) -> void:
	if not running:
		return
	var now := Time.get_ticks_usec()
	var took := (now - last) / 1000.0
	last = now
	since += maxf(dt, took / 1000) # Godot counts a very slow frame as a shorter one
	if since < SETTLE:
		return
	main.look.turn = wrapf((since - SETTLE) / LOOK * TAU, -PI, PI)
	var screen: RID = main.get_viewport().get_viewport_rid()
	frames.append(took)
	chip += RenderingServer.viewport_get_measured_render_time_gpu(screen)
	rules += RenderingServer.viewport_get_measured_render_time_cpu(screen) + RenderingServer.get_frame_setup_time_cpu() \
		+ (Performance.get_monitor(Performance.TIME_PROCESS)) * 1000
	if since < SETTLE + LOOK:
		return
	place += 1
	if place < PLACES.size():
		_begin_place()
		return
	rows.append(measure(frames, chip, rules))
	level += 1
	if level < Graphics.levels().size():
		_begin_level()
	else:
		_finish()


## The usual speed, and the speed in the slowest hundredth of the frames, which is what stutters.
static func measure(times: PackedFloat32Array, on_chip: float, on_processor: float) -> Dictionary:
	var sorted := times.duplicate()
	sorted.sort()
	var total := 0.0
	for t in sorted:
		total += t
	var worst := sorted.slice(-maxi(1, sorted.size() / 100))
	var slow := 0.0
	for t in worst:
		slow += t
	return {"rate": 1000 * sorted.size() / total, "low": 1000 * worst.size() / slow, "chip": on_chip / sorted.size(), "rules": on_processor / sorted.size()}


## The best looking level that is smooth, or the last one.
static func best(of: Array[Dictionary]) -> int:
	for i in of.size():
		if of[i].rate >= SMOOTH:
			return i
	return of.size() - 1


func _finish() -> void:
	var chosen := best(rows)
	_put_back()
	main.set_detail(chosen)
	Graphics.remember(chosen)
	words.text = report(chosen) + "\n\n%s: go on" % Pad.name_of("Enter", "A")
	print(words.text)


func report(chosen: int) -> String:
	var size := DisplayServer.window_get_size()
	var lines := ["Drive Bristol, %s, %d x %d" % [Deck.way_of_running(), size.x, size.y], RenderingServer.get_video_adapter_name(), "",
		"%-20s %10s %10s %14s %12s" % ["Graphics", "Frames/s", "Slowest", "Graphics chip", "Processor"]]
	for i in rows.size():
		lines.append("%-20s %10d %10d %11.1f ms %9.1f ms" % [Graphics.levels()[i].name, roundi(rows[i].rate), roundi(rows[i].low), rows[i].chip, rows[i].rules])
	lines.append("")
	lines.append("Now set to: %s" % Graphics.levels()[chosen].name)
	return "\n".join(lines)


func _put_back() -> void:
	running = false
	DisplayServer.window_set_vsync_mode(before.sync)
	RenderingServer.viewport_set_measure_render_time(main.get_viewport().get_viewport_rid(), false)
	main.play_as(before.getaway)
	main.take_on(before.mode)
	main.car.player_drives = not before.getaway and not before.mode
	main.area = before.area
	main.get_tree().paused = true


## Before the game sees them, as the keys and buttons do other things there.
func _input(event: InputEvent) -> void:
	if not visible or event is InputEventMouse:
		return
	get_viewport().set_input_as_handled()
	if not event.is_pressed() or event.is_echo():
		return
	var button: int = event.button_index if event is InputEventJoypadButton else -1
	var key: Key = event.physical_keycode if event is InputEventKey else KEY_NONE
	if running and (button == JOY_BUTTON_B or key == KEY_ESCAPE):
		_put_back()
		main.set_detail(main.first_detail())
	elif running or not (button in [JOY_BUTTON_A, JOY_BUTTON_B, JOY_BUTTON_X, JOY_BUTTON_START] or key in [KEY_ENTER, KEY_KP_ENTER, KEY_ESCAPE, KEY_SPACE]):
		return
	hide()
	done.emit()
