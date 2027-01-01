class_name Music
extends Node
## The music: tunes for driving round, faster ones for a chase, and a few bars for how it ended. The tunes
## are made by tools/music. While the suspect is out of sight, the chase's tune is muffled.

const FOLDER := "res://music/"
const CRUISING := [["harbour_fog", "Harbour Fog"], ["docks_dub", "Docks Dub"], ["park_street_rain", "Park Street Rain"]]
const CHASING := [["portway_pursuit", "Portway Pursuit"], ["blues_and_twos", "Blues and Twos"]]
const SETTINGS := "user://music.cfg"
const LOUDEST := 10
const LOUD := 1.4 # at the loudest setting; the tunes are made quieter than the engines and sirens
const WORDS_SECONDS := 5.0
const CLEAR := 20000.0 # hertz: the filter lets everything through
const MUFFLED := 650.0

var on := true
var volume := 6 # 0 to LOUDEST
var remembers := true # whether to save the two above for next time
var cruise := AudioStreamPlayer.new()
var pursuit := AudioStreamPlayer.new()
var ending := AudioStreamPlayer.new()
var streams := {}
var tune := randi() % CRUISING.size()
var chase_tune := randi() % CHASING.size()
var chasing := false
var chased_for := 0.0
var gave_up := false # whether the suspect has been arrested without a chase
var filter := AudioEffectLowPassFilter.new()
var bus := -1
var words := "" # what to show on the screen, and for how many more seconds
var words_for := 0.0


func _ready() -> void:
	name = "Music"
	bus = AudioServer.get_bus_index("Music")
	if bus < 0:
		AudioServer.add_bus()
		bus = AudioServer.bus_count - 1
		AudioServer.set_bus_name(bus, "Music")
	while AudioServer.get_bus_effect_count(bus):
		AudioServer.remove_bus_effect(bus, 0)
	filter.cutoff_hz = CLEAR
	AudioServer.add_bus_effect(bus, filter)
	for player: AudioStreamPlayer in [cruise, pursuit, ending]:
		player.bus = "Music"
		add_child(player)
	var loops: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(FOLDER + "loops.json"))
	for file: String in (CRUISING + CHASING).map(func(t: Array) -> String: return t[0]) + ["arrested", "escaped"]:
		streams[file] = load(FOLDER + file + ".ogg")
		if file in loops:
			streams[file].loop = true
			streams[file].loop_offset = loops[file]
	cruise.finished.connect(_play_cruise.bind(1))
	var saved := ConfigFile.new()
	if saved.load(SETTINGS) == OK:
		on = saved.get_value("music", "on", on)
		volume = clampi(saved.get_value("music", "volume", volume), 0, LOUDEST)
	_play_cruise(0)
	_set_volume()


## Goes on to the next tune, of the kind that suits what is happening.
func next() -> void:
	if not on:
		switch()
	elif chasing:
		_play_chase()
	else:
		_play_cruise(1)


func switch() -> void:
	on = not on
	_set_volume()
	_say("Music: " + (_title() if on else "off"))
	_remember()


## Louder or quieter by `steps`.
func turn(steps: int) -> void:
	volume = clampi(volume + steps, 0, LOUDEST)
	on = true
	_set_volume()
	_say("Music volume: %d" % volume)
	_remember()


## `mode` is what the player plays instead of a police game, or null.
func update(dt: float, chase: Chase, mode: GameMode = null) -> void:
	words_for = maxf(0, words_for - dt)
	var now := chase.phase == Chase.Phase.CHASING or (chase.phase == Chase.Phase.CAUGHT and chase.arresting and not chase.calm)
	var won := (chase.phase == Chase.Phase.CAUGHT) != chase.getaway
	var ended := chase.phase != Chase.Phase.WAITING
	if mode:
		now = mode.urgent()
		won = mode.tone() == GameMode.Tone.GOOD
		ended = mode.tone() != GameMode.Tone.PLAIN
	if now and (not chasing or chase.elapsed < chased_for): # or a new chase was started during the last
		chasing = true
		ending.stop()
		_play_chase()
	elif chasing and not now:
		chasing = false
		if ended:
			ending.stream = streams["arrested" if won else "escaped"]
			ending.play()
	var quietly := chase.phase == Chase.Phase.CAUGHT and chase.calm and not chase.arresting
	if quietly and not gave_up and not mode:
		ending.stream = streams["arrested"]
		ending.play()
	gave_up = quietly
	chased_for = chase.elapsed
	_fade(pursuit, 1.0 if chasing else 0.0, dt / (0.05 if chasing else 0.3))
	# The quiet music waits for the last notes of the chase, and carries on from where it stopped.
	var quiet := not chasing and not ending.playing
	_fade(cruise, 1.0 if quiet else 0.0, dt / (2.5 if quiet else 0.4))
	var wanted := MUFFLED if chasing and not mode and not chase.visible else CLEAR
	# Even steps in pitch, not in hertz. Opens up faster than it closes.
	filter.cutoff_hz = exp(lerpf(log(filter.cutoff_hz), log(wanted), 1 - exp(-dt * (6.0 if wanted == CLEAR else 2.5))))


func _play_cruise(steps: int) -> void:
	tune = (tune + steps) % CRUISING.size()
	cruise.stream = streams[CRUISING[tune][0]]
	cruise.play()
	_say("Music: " + _title())


## Each chase has a different tune from the last.
func _play_chase() -> void:
	chase_tune = (chase_tune + 1) % CHASING.size()
	pursuit.stream = streams[CHASING[chase_tune][0]]
	pursuit.stream_paused = false
	pursuit.play()
	_say("Music: " + _title())


func _title() -> String:
	return CHASING[chase_tune][1] if chasing else CRUISING[tune][1]


func _say(what: String) -> void:
	words = what
	words_for = WORDS_SECONDS if on or what.ends_with("off") else 0.0


func _set_volume() -> void:
	AudioServer.set_bus_volume_linear(bus, LOUD * (float(volume) / LOUDEST) ** 1.5)
	AudioServer.set_bus_mute(bus, not on or volume == 0)


func _remember() -> void:
	if remembers:
		var saved := ConfigFile.new()
		saved.set_value("music", "on", on)
		saved.set_value("music", "volume", volume)
		saved.save(SETTINGS)


## Moves a tune's loudness by a share of the whole, and pauses it once it is silent.
func _fade(player: AudioStreamPlayer, wanted: float, step: float) -> void:
	player.volume_linear = move_toward(player.volume_linear, wanted, step)
	player.stream_paused = player.volume_linear == 0
