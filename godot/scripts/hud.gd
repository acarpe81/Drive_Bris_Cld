class_name Hud
extends CanvasLayer
## Everything written over the picture: the chase, the small map, speed and street name.

const MAP_SIZE := 230.0
const REACH := 130.0
const STREET_REACH := 14.0 # metres from the middle of a street that still count as in it
const POLICE_KEYS := "E: blue lights    Q: siren    1 2 3 4: choose a siren    "
const PAD_KEYS := "{right}: accelerate    {left}: brake and reverse    A: handbrake    Right stick: look around, click it: look behind
B: start a chase    Y: blue lights    X: siren    D-pad left and right: choose a siren    {horn} or click the left stick: horn    {radio}: police radio
D-pad up: next tune    D-pad down: music on or off    Menu: back to the start, with the car mended
View: pause, start somewhere else, or change the graphics; there, click the left stick: hide this"
const POLICE_PAD_KEYS := "Y: blue lights    X: siren    D-pad left and right: choose a siren    "
const DARK := Color(0.063, 0.094, 0.118, 0.8)

var streets: Array[Dictionary] = []
var next_look := 0.0
var player: CarState
var chase: Chase
var map_look := ShaderMaterial.new()
var marks := Control.new()
var pursuit: Pursuit
var stop: TrafficStop # with its wanted car, in a game that begins with one
var mode: GameMode # what is played instead of a police game, or null
var keys := "" # as written in main.tscn, for the police
var filming := false # while a film plays, most of this is out of the way

@onready var status: Label = $Chase/Status
@onready var bars: Control = $Chase/Bars
@onready var arrest: ProgressBar = $Chase/Bars/Arrest
@onready var escape: ProgressBar = $Chase/Bars/Escape


func set_up(street: Dictionary, the_chase: Chase, the_pursuit: Pursuit, the_stop: TrafficStop) -> void:
	stop = the_stop
	chase = the_chase
	pursuit = the_pursuit
	keys = $Keys.text
	show_keys()
	for road: Dictionary in street.roads:
		if road.name:
			var line := PackedVector2Array()
			for p: Array in road.points:
				line.append(Vector2(p[0], p[1]))
			var box := Rect2(line[0], Vector2.ZERO)
			for p in line:
				box = box.expand(p)
			streets.append({"name": road.name, "high": road.get("heights") != null, "line": line, "box": box.grow(STREET_REACH)})
	$Credit.text = street.attribution.text
	$Credit.uri = street.attribution.url
	map_look.shader = load("res://shaders/minimap.gdshader")
	map_look.set_shader_parameter("plan", load("res://assets/minimap.png"))
	var b: Dictionary = street.bounds
	map_look.set_shader_parameter("bounds", Vector4(b.minX, b.minZ, b.maxX, b.maxZ))
	map_look.set_shader_parameter("reach", REACH)
	$Map.material = map_look
	marks.set_anchors_preset(Control.PRESET_FULL_RECT)
	marks.draw.connect(_draw_marks)
	$Map.add_child(marks)


## Shows the keys that do something in this game. A getaway car has no lights to flash and no sirens.
func show_keys() -> void:
	var words := keys
	if Pad.used:
		var trigger := "2" if Deck.here() else "T"
		words = PAD_KEYS.format({"left": "L" + trigger, "right": "R" + trigger, "horn": Pad.shoulder("L"), "radio": Pad.shoulder("R")})
	if mode:
		words = words.replace("1 2 3 4: choose", " ".join(range(1, mode.vehicle.sirens.size() + 1)) + ": choose")
		$Keys.text = mode.keys(words)
		return
	if stop.main.stopping:
		words = words.replace("start a chase", "another ANPR hit")
	$Keys.text = words.replace(POLICE_KEYS, "").replace(POLICE_PAD_KEYS, "") if chase.getaway else words


func update(car: CarState, time: float) -> void:
	player = car
	map_look.set_shader_parameter("middle", car.pos)
	map_look.set_shader_parameter("heading", car.heading)
	marks.queue_redraw()
	$Speed.text = "%d mph" % roundi(car.velocity.length() * 2.23694)
	_show_bars()
	for part: Control in [$Map, $Speed, $Street, $Siren, $Music, status]:
		part.visible = not filming
	$Keys.modulate.a = 0.0 if filming else 1.0
	status.text = mode.message() if mode else _message()
	var look: StyleBoxFlat = status.get_theme_stylebox("normal")
	look.bg_color = DARK
	var over := chase.phase == Chase.Phase.CAUGHT or chase.phase == Chase.Phase.ESCAPED
	var won := (chase.phase == Chase.Phase.CAUGHT) != chase.getaway
	if mode:
		over = mode.tone() != GameMode.Tone.PLAIN
		won = mode.tone() == GameMode.Tone.GOOD
	if over:
		look.bg_color = Color(0.11, 0.42, 0.23, 0.9) if won else Color(0.6, 0.2, 0.07, 0.9)
	if time > next_look:
		next_look = time + 0.3
		var name := street_at(car.pos, car.high)
		if name: # between streets, keep the last name on screen
			$Street.text = name


func _show_bars() -> void:
	bars.visible = chase.phase != Chase.Phase.WAITING and not filming
	var shown: Array[Array] = [["Arrest", chase.arrest], ["Losing them", chase.escape]]
	if mode or stop.active():
		shown = mode.bars() if mode else stop.bars()
		bars.visible = not shown.is_empty() and not filming
	for i in 2:
		var bar: ProgressBar = [arrest, escape][i]
		var title: Label = [$Chase/Bars/ArrestName, $Chase/Bars/EscapeName][i]
		bar.visible = i < shown.size()
		title.visible = bar.visible
		if bar.visible:
			title.text = shown[i][0]
			bar.value = shown[i][1]


## `high` is true for somebody on a bridge.
func street_at(at: Vector2, high := false) -> String:
	var best := STREET_REACH
	var name := ""
	for street in streets:
		if not street.box.has_point(at) or (high and not street.high):
			continue
		for i in range(1, street.line.size()):
			var d := Geometry2D.get_closest_point_to_segment(at, street.line[i - 1], street.line[i]).distance_to(at)
			if d < best:
				best = d
				name = street.name
	return name


func _message() -> String:
	var again := Pad.name_of("N", "B")
	if chase.getaway:
		return _getaway_message()
	if stop.active():
		return stop.message()
	var metres := "%d m" % roundi(chase.distance)
	match chase.phase:
		Chase.Phase.CAUGHT when chase.arresting:
			return "You've got them!" if chase.calm else "You've got them! They are pulling up."
		Chase.Phase.CAUGHT when chase.calm:
			return "Arrested without a chase. Press %s for another ANPR hit." % again
		Chase.Phase.CAUGHT when chase.tailed:
			return "Suspect arrested after a chase of %d seconds. Press %s for another ANPR hit." % [roundi(chase.elapsed), again]
		Chase.Phase.CAUGHT:
			return "Suspect arrested in %d seconds. Press %s for another chase." % [roundi(chase.elapsed), again]
		Chase.Phase.ESCAPED:
			return "The suspect got away. Press %s to try again." % again
		Chase.Phase.CHASING:
			if not chase.visible:
				return "Out of sight! Head for the orange marker%s." % (", or the helicopter's light" if chase.elapsed > Radio.AIR_OVER_AFTER else "")
			if chase.suspect.spinning:
				return "You've spun it out! Stop beside it before the driver gets going again."
			if chase.distance < Chase.CATCH_DISTANCE:
				return "Stay close, or steer into its back corner to spin it round! " + metres
			return "Catch the red car. " + metres
	return "Press %s to start a chase." % again


func _getaway_message() -> String:
	var again := Pad.name_of("N", "B")
	match chase.phase:
		Chase.Phase.CAUGHT when chase.arresting:
			return "They've got you!"
		Chase.Phase.CAUGHT:
			return "You were arrested after %d seconds. Press %s to try again." % [roundi(chase.elapsed), again]
		Chase.Phase.ESCAPED:
			return "You got away in %d seconds! Press %s for another chase." % [roundi(chase.elapsed), again]
		Chase.Phase.CHASING:
			if not chase.visible:
				return "Out of sight! Stay hidden%s." % (", but the helicopter is telling them where to look" if pursuit.helped() else "")
			if chase.arrest > 0.05:
				return "Keep moving, or they will arrest you!"
			return "Lose the police! The nearest is %d m away." % roundi(chase.distance)
	return "Press %s to start a chase." % again


func _draw_marks() -> void:
	if not player:
		return
	var middle := marks.size / 2
	if mode:
		_draw_work(middle, mode.way, mode.marks())
	elif stop.active():
		_draw_work(middle, stop.guide.way, stop.marks())
	elif chase.getaway:
		_draw_police(middle)
	elif chase.phase != Chase.Phase.WAITING:
		var at := (chase.suspect.pos if chase.visible else chase.last_seen) - player.pos
		# Hold a far-off marker at the edge of the map.
		at = at.limit_length(REACH - 12).rotated(player.heading) * middle.x / REACH
		marks.draw_circle(middle + at, 7, Color(0, 0, 0, 0.5), true, -1, true)
		marks.draw_circle(middle + at, 5.5, Color(0.88, 0.19, 0.23) if chase.visible else Color(0.91, 0.64, 0.24), true, -1, true)
	marks.draw_colored_polygon(PackedVector2Array([middle + Vector2(0, -10), middle + Vector2(7, 8), middle + Vector2(-7, 8)]), Color(0.88, 0.19, 0.23) if chase.getaway else Color(0.17, 0.42, 1))


## The way there and the places that matter.
func _draw_work(middle: Vector2, way: PackedVector2Array, dots: Array[Array]) -> void:
	var scale := middle.x / REACH
	var line := PackedVector2Array([middle])
	for p in way:
		var at := (p - player.pos).rotated(player.heading) * scale
		if at.length() > middle.x - 4:
			# Cut off where it leaves the map.
			var last := line[-1] - middle
			var out := Geometry2D.segment_intersects_circle(last, at, Vector2.ZERO, middle.x - 4)
			line.append(middle + last.lerp(at, out if out >= 0 else 0.0))
			break
		line.append(middle + at)
	if line.size() > 1 and not way.is_empty():
		marks.draw_polyline(line, Color(0, 0, 0, 0.45), 8, true)
		marks.draw_polyline(line, Color(0.36, 0.78, 1), 4.5, true)
	for mark in dots:
		var at: Vector2 = (mark[0] - player.pos).limit_length(REACH - 12).rotated(player.heading) * scale
		marks.draw_circle(middle + at, 8.5, Color(0, 0, 0, 0.55), true, -1, true)
		marks.draw_circle(middle + at, 6.5, mark[1], true, -1, true)


func _draw_police(middle: Vector2) -> void:
	for car in pursuit.cars():
		var at := (car.handling.pos - player.pos).limit_length(REACH - 12).rotated(player.heading) * middle.x / REACH
		marks.draw_circle(middle + at, 7.5, Color(0, 0, 0, 0.5), true, -1, true)
		# Its lights flash here too.
		var flash := car.lights_on and fposmod(Time.get_ticks_msec() / 1000.0 + car.beat, 0.5) < 0.25
		marks.draw_circle(middle + at, 6, Color(0.75, 0.86, 1) if flash else Color(0.17, 0.42, 1), true, -1, true)
