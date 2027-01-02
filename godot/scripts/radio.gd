class_name Radio
extends Node
## The police radio. Control and the other officers talk about their own small jobs, and in a chase the player's
## officer says where the suspect is going, street by street. Control knows who the suspect is and what they did, and
## more about them comes out as the chase goes on. When the player has lost it,
## the helicopter's crew do. The voices are made by tools/radio.

const FOLDER := "res://radio/"
const SETTINGS := "user://radio.cfg"
const LOUD := 1.5
const FIRST_TALK := 10.0 # seconds into the game
const BETWEEN_TALKS := [28.0, 60.0]
const GAP := -1 # in the queue: a moment before somebody else answers
const GAP_SECONDS := 0.3
const WORDS_STAY := 1.2 # seconds that the words stay on the screen afterwards
const LOST_FOR := 1.5 # out of sight for this long before it is reported
const AIR_OVER_AFTER := Helicopter.SETS_OFF_AFTER + 11 # seconds into a chase, when the helicopter is above the suspect
const GUIDE_EVERY := 5.0 # seconds between its crew saying where a car is that the player has lost
const ON_STREET_FOR := 0.4 # before its name is given out, so that crossing a street does not count
const LOOK_EVERY := 0.2 # seconds between looking up the street
const BETWEEN_RAMS := 9.0
const TELL_AT := [24.0, 44.0] # seconds into a chase that there is something more to say about the suspect
const FILL_AFTER := 7.0 # seconds of quiet in a chase
const TURN := 0.7 # radians that make it "left" or "right"
const HARD_CRASH := 9.0 # m/s
const BETWEEN_CRASHES := 90.0

var on := true
var busy := false # while a wanted car is being tailed, nobody chats
var calls := "bolted" # what the officer says when a driver who was being tailed makes off
var remembers := true # whether to save that for next time
var words := "" # what to show on the screen
var player := AudioStreamPlayer.new()
var book: Dictionary
var bank: PackedByteArray
var queue: Array[int] = []
var gap := 0.0
var quiet_for := 0.0 # seconds since anybody spoke
var next_talk := FIRST_TALK
var talks: Array = [] # still to come, in a new order each time round
var stories: Array = [] # and so are these, of who the suspect is
var story: Dictionary # the one for this chase
var told := 0 # how much more has been said about the suspect
var latest := {} # which way of saying each event was used last
var since_crash := BETWEEN_CRASHES

# The chase, as far as it has been reported.
var phase := Chase.Phase.WAITING
var elapsed := 0.0
var in_sight := true
var hidden_for := 0.0
var air_over := false
var guide_in := 0.0
var rams := 0
var since_ram := BETWEEN_RAMS
var slowing := false
var street := "" # the last one given out
var look_in := 0.0
var now_on := "" # where the suspect is, and for how long
var now_on_for := 0.0
var eased := false # whether the officer has said that the driver slowed down
var heading := 0.0 # of the suspect along the last street, before it turned off


func _ready() -> void:
	name = "Radio"
	book = JSON.parse_string(FileAccess.get_file_as_string(FOLDER + "radio.json"))
	bank = FileAccess.get_file_as_bytes(FOLDER + "voices.bin")
	if AudioServer.get_bus_index("Radio") < 0:
		AudioServer.add_bus()
		AudioServer.set_bus_name(AudioServer.bus_count - 1, "Radio")
	player.bus = "Radio"
	player.volume_linear = LOUD
	add_child(player)
	# The music steps back while somebody speaks.
	var music := AudioServer.get_bus_index("Music")
	if music >= 0:
		var hush := AudioEffectCompressor.new()
		hush.sidechain = "Radio"
		hush.threshold = -32
		hush.ratio = 3
		hush.attack_us = 20000
		hush.release_ms = 500
		AudioServer.add_bus_effect(music, hush)
	var saved := ConfigFile.new()
	if saved.load(SETTINGS) == OK:
		on = saved.get_value("radio", "on", on)


func switch() -> void:
	on = not on
	queue.clear()
	player.stop()
	words = "Police radio: " + ("on" if on else "off")
	quiet_for = 0
	if remembers:
		var saved := ConfigFile.new()
		saved.set_value("radio", "on", on)
		saved.save(SETTINGS)


func talking() -> bool:
	return player.playing or not queue.is_empty()


## `street_at` gives the name of the street at a place.
func update(dt: float, chase: Chase, street_at: Callable) -> void:
	since_crash += dt
	speak(dt)
	var started := chase.phase == Chase.Phase.CHASING and (phase != Chase.Phase.CHASING or chase.elapsed < elapsed)
	elapsed = chase.elapsed
	if started:
		_begin(chase)
	elif chase.phase == Chase.Phase.CAUGHT and chase.arresting:
		pass # nothing is said until the handcuffs are on
	elif chase.phase != phase:
		if chase.phase == Chase.Phase.CAUGHT:
			_end("caught", "detained" if chase.calm else "caught")
		elif chase.phase == Chase.Phase.ESCAPED:
			_end("escaped")
		next_talk = randf_range(BETWEEN_TALKS[0], BETWEEN_TALKS[1])
	if not (chase.phase == Chase.Phase.CAUGHT and chase.arresting):
		phase = chase.phase
	if phase == Chase.Phase.CHASING and chase.arresting:
		return
	if phase == Chase.Phase.CHASING:
		_follow(dt, chase, street_at)
	elif not talking() and not busy:
		next_talk -= dt
		if next_talk <= 0:
			next_talk = randf_range(BETWEEN_TALKS[0], BETWEEN_TALKS[1])
			if talks.is_empty():
				talks = book.chatter.duplicate()
				talks.shuffle()
			say(talks.pop_back())


## The player's car hit something, at a speed in m/s.
func crash(speed: float, _at: Vector2) -> void:
	if speed > HARD_CRASH and phase != Chase.Phase.CHASING and since_crash > BETWEEN_CRASHES and not talking():
		since_crash = 0
		report("crash")


## Says one of the things there are to say about an event. `at_once` cuts off whoever is speaking.
func report(event: String, at_once := false) -> void:
	var ways: Array = book.events[event]
	if not air_over:
		ways = ways.filter(func(talk: Array) -> bool:
			return talk.all(func(clip: float) -> bool: return book.clips[int(clip)][0] != "nine_nine"))
	var way := randi() % ways.size()
	if ways.size() > 1 and way == latest.get(event, -1):
		way = (way + 1) % ways.size()
	latest[event] = way
	say(ways[way], at_once)


## Queues some clips, by their numbers in the book.
func say(clips: Array, at_once := false) -> void:
	if not on:
		return
	if at_once:
		queue.clear()
		player.stop()
	if queue:
		queue.append(GAP)
	var speaker := ""
	for number: float in clips: # as JSON gives them
		var clip := int(number)
		var who: String = book.clips[clip][0]
		if who != speaker:
			if speaker:
				queue.append_array([int(book.close), GAP])
			queue.append(int(book.open))
			speaker = who
		queue.append(clip)
	queue.append(int(book.close))


## Stops whoever is speaking, and forgets what was going on.
func silence() -> void:
	queue.clear()
	player.stop()
	words = ""
	phase = Chase.Phase.WAITING


## Plays what is waiting to be said. `update` does this too.
func speak(dt: float) -> void:
	if player.playing:
		quiet_for = 0
		return
	gap -= dt
	if gap > 0:
		return
	if queue.is_empty():
		quiet_for += dt
		if quiet_for > WORDS_STAY:
			words = ""
		return
	var clip: int = queue.pop_front()
	if clip == GAP:
		gap = GAP_SECONDS
		return
	var entry: Array = book.clips[clip]
	player.stream = AudioStreamOggVorbis.load_from_buffer(bank.slice(int(entry[2]), int(entry[2] + entry[3])))
	player.play()
	quiet_for = 0
	if entry[0]:
		words = "%s: %s" % [book.names[entry[0]], entry[1]]


func _begin(chase: Chase) -> void:
	in_sight = true
	hidden_for = 0
	air_over = false
	rams = 0
	since_ram = BETWEEN_RAMS
	slowing = false
	street = ""
	now_on = ""
	heading = chase.suspect.heading
	told = 0
	eased = false
	if chase.tailed: # it was said before who this is
		report(calls, true)
		return
	pick_story()
	report("start", true)
	say(story.who)


## Somebody new to be after.
func pick_story() -> void:
	var before := story
	if stories.is_empty():
		stories = book.stories.duplicate()
		stories.shuffle()
	story = stories.pop_back()
	if story == before: # the last of one round and the first of the next
		story = stories.pop_back()
		stories.append(before)


func _end(event: String, called: String = event) -> void:
	report(called, true)
	if story:
		say(story[event])


func _follow(dt: float, chase: Chase, street_at: Callable) -> void:
	var suspect := chase.suspect
	since_ram += dt
	now_on_for += dt
	look_in -= dt
	if look_in <= 0:
		look_in = LOOK_EVERY
		var name_now: String = street_at.call(suspect.pos, suspect.high)
		if name_now != now_on:
			now_on = name_now
			now_on_for = 0
	var here := now_on
	if here == street:
		# A second or so behind, as the street's name changes when the car is already half way round the corner.
		heading = lerp_angle(heading, suspect.heading, 1 - exp(-1.2 * dt))
	hidden_for = 0.0 if chase.visible else hidden_for + dt
	if talking():
		return
	if not air_over and elapsed > AIR_OVER_AFTER:
		air_over = true
		street = "" if not in_sight else street
		report("air_over")
	elif in_sight and hidden_for > LOST_FOR:
		in_sight = false
		street = "" # so that it is said again
		guide_in = 0
		report("lost_air_over" if air_over else "lost")
	elif not in_sight and chase.visible:
		in_sight = true
		street = ""
		heading = suspect.heading
		report("found")
	elif not in_sight:
		guide_in -= dt
		if air_over and guide_in <= 0 and here != street and book.streets.nine_nine.has(here):
			guide_in = GUIDE_EVERY
			street = here
			say([book.streets.nine_nine[here]])
	elif chase.rams > rams and since_ram > BETWEEN_RAMS and not suspect.spinning: # the officer waits to see if it goes on
		since_ram = 0
		report("rammed")
	elif suspect.damage > 0.5 and not slowing:
		slowing = true
		report("slowing")
	elif not eased and not chase.getaway and suspect.push < 0.62 and suspect.spell == "easing" and elapsed > 8:
		eased = true
		report("easing")
	elif eased and suspect.push > 0.75:
		eased = false
		report("off_again")
	elif told < story.more.size() and elapsed > TELL_AT[told]:
		say(story.more[told])
		told += 1
	elif here != street and now_on_for > ON_STREET_FOR and book.streets.four_seven.has(here):
		var turned := angle_difference(heading, suspect.heading)
		var clips := [book.streets.four_seven[here]]
		if street and absf(turned) > TURN and absf(turned) < PI - TURN:
			var ways: Array = book.events["left" if turned > 0 else "right"]
			clips.push_front(ways.pick_random()[0])
		street = here
		heading = suspect.heading
		say(clips)
	elif quiet_for > FILL_AFTER:
		var tens := clampi(roundi(suspect.speed * 2.23694 / 10), 0, 5) * 10
		report("speed_%d" % tens if tens >= 30 and randf() < 0.5 else "filler")
	if not suspect.spinning:
		rams = chase.rams
