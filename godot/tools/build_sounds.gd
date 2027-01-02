extends SceneTree
## Works out every sound in the game from sums, so that there are no recordings to license:
##   godot --headless --path godot --script res://tools/build_sounds.gd

const RATE := 44100
const FOLDER := "res://assets/built/"

var chance := RandomNumberGenerator.new()


func _init() -> void:
	chance.seed = 12
	DirAccess.make_dir_recursive_absolute(FOLDER)
	# The four tones that UK police siren amplifiers carry: wail, yelp, two-tone and pulsar. The wail and the
	# yelp follow a recording of a British police car (freesound.org/s/706296): how the pitch curves, how
	# long it takes, and how strong each overtone is. A police car recorded in Mill Hill, London
	# (freesound.org/s/69644) has a wail of the same shape. The two-tone and the pulsar's speed were
	# measured from samples by Haztec, a siren maker (haztec.uk/pages/siren-tones).
	# Each takes a share of the way through its repeat, 0 to 1, and gives a pitch in hertz.
	save("siren_wail", siren(4.63, func(t: float) -> float: return lerpf(765, 1620, climb(t))))
	save("siren_yelp", siren(0.3335, func(t: float) -> float: return lerpf(765, 1620, climb(t))))
	save("siren_twotone", siren(1.09, func(t: float) -> float: return 665.0 if t < 0.5 else 1085.0))
	save("siren_pulsar", siren(0.083, func(t: float) -> float: return lerpf(765, 1620, climb(t))))
	# The ambulance has a wail and a yelp of its own, the two-tone above and a bullhorn. That is what the siren of Bristol's
	# Sprinters, a Whelen 295, is listed with: wail, yelp and hi-lo (youtube.com/watch?v=ZahdTZ5aoZs, WX67 ECW in Bristol, 2018). A film of
	# others there has the bullhorn (youtube.com/watch?v=haJHU1zI78I). The two pitches of its hi-lo are Haztec's here.
	save("bullhorn", bullhorn())
	# Its wail and yelp follow recordings made at a Whelen siren box (freesound.org/s/157867 and 157866, no rights reserved).
	save("ambulance_wail", siren(5.05, func(t: float) -> float: return along(AMBULANCE_WAIL, t * 5.05), SOFTER))
	save("ambulance_yelp", siren(0.379, func(t: float) -> float: return along(AMBULANCE_YELP, t * 0.379), SOFTER))
	# A fire engine's wail and yelp, from a recording of a Buckinghamshire one on its way to a call (freesound.org/s/546509):
	# higher and slower than the police car's. The two-tone is from another British one (freesound.org/s/706295).
	save("fire_wail", siren(5.35, func(t: float) -> float: return along(FIRE_WAIL, t * 5.35)))
	save("fire_yelp", siren(0.36, func(t: float) -> float: return lerpf(845, 1670, climb(t * 0.483 / 0.36 if t < 0.36 else 0.483 + (t - 0.36) * 0.517 / 0.64))))
	save("fire_twotone", siren(0.96, func(t: float) -> float: return 420.0 if t < 0.5 else 469.0))
	save("air_horn", air_horn(), true, AIR_HORN_STARTS)
	save("horn", car_horn())
	for kind: String in ENGINES:
		for pace in 3:
			for pulling: bool in [false, true]:
				save("engine_%s_%d_%s" % [kind, pace, "pull" if pulling else "roll"], engine(kind, pace, pulling))
	save("turbo", turbo())
	chance.state = AFTER_HORNS # the engines have luck of their own, so what follows is as it was before they changed
	save("helicopter", helicopter())
	save("tyres", tyres())
	save("road", band(band(noise(3.0), 900, 0.5), 1500, 0.4))
	save("scrape", scrape())
	for i in 3:
		save("crash_%d" % i, crash(), false)
		save("step_%d" % i, footstep(), false)
	save("car_door", car_door(), false)
	save("baton", baton(), false)
	save("glass", breaking_glass(), false)
	save("thud", thud(), false)
	save("cuffs", handcuffs(), false)
	save("fire", fire())
	save("hose", hose())
	save("steam", steam(), false)
	save("alarm", alarm(), false)
	save("shutter", shutter())
	save("air_brake", air_brake(), false)
	quit()


## Saves a sound at the same loudness as the others, whatever its peaks.
## `starts` is how many seconds are heard only once, before the part that repeats.
func save(name: String, sound: PackedFloat32Array, loops := true, starts := 0.0) -> void:
	var most := 0.0
	var power := 0.0
	for value in sound:
		most = maxf(most, absf(value))
		power += value * value
	var gain := minf(0.95 / most, 0.25 / sqrt(power / sound.size())) if loops else 0.95 / most
	var bytes := PackedByteArray()
	bytes.resize(sound.size() * 2)
	for i in sound.size():
		bytes.encode_s16(i * 2, int(sound[i] * gain * 32767))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = RATE
	wav.data = bytes
	if loops:
		wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
		wav.loop_begin = int(starts * RATE)
		wav.loop_end = sound.size()
	var problem := ResourceSaver.save(wav, FOLDER + name + ".res", ResourceSaver.FLAG_COMPRESS)
	print("%s: %.2f s, %s" % [name, float(sound.size()) / RATE, error_string(problem)])


func silence(seconds: float) -> PackedFloat32Array:
	var sound := PackedFloat32Array()
	sound.resize(int(seconds * RATE))
	return sound


func noise(seconds: float) -> PackedFloat32Array:
	var sound := silence(seconds)
	for i in sound.size():
		sound[i] = chance.randf_range(-1, 1)
	return sound


## Up and down once, from 0 to 1 and back. The pitch shoots up and levels off, then drops quickly and
## levels off again.
func climb(t: float) -> float:
	const RISE := 0.483 # share of the time spent going up
	if t < RISE:
		return (1 - exp(-2.8 * t / RISE)) / (1 - exp(-2.8))
	return (exp(-1.96 * (t - RISE) / (1 - RISE)) - exp(-1.96)) / (1 - exp(-1.96))


## Keeps the part of a sound near a pitch. It goes round twice, so that a loop's ends still meet.
func band(sound: PackedFloat32Array, pitch: float, sharp: float, rate := float(RATE)) -> PackedFloat32Array:
	var w := TAU * pitch / rate
	var alpha := sin(w) / (2 * sharp)
	var b := alpha / (1 + alpha)
	var a1 := -2 * cos(w) / (1 + alpha)
	var a2 := (1 - alpha) / (1 + alpha)
	var made := PackedFloat32Array()
	made.resize(sound.size())
	var x1 := 0.0
	var x2 := 0.0
	var y1 := 0.0
	var y2 := 0.0
	for turn in 2:
		for i in sound.size():
			var x := sound[i]
			var y := b * (x - x2) - a1 * y1 - a2 * y2
			x2 = x1
			x1 = x
			y2 = y1
			y1 = y
			made[i] = y
	return made


## Takes away what is too deep for most loudspeakers, which would only use up loudness. Twice round, as above.
func above(sound: PackedFloat32Array, pitch: float, rate: float) -> PackedFloat32Array:
	var made := PackedFloat32Array()
	made.resize(sound.size())
	var keep := exp(-TAU * pitch / rate)
	var deep := 0.0
	for turn in 2:
		for i in sound.size():
			deep = sound[i] + (deep - sound[i]) * keep
			made[i] = sound[i] - deep
	return made


## The pitch of a fire engine's wail: seconds and hertz, by turns.
const FIRE_WAIL := [0.0, 840, 0.2, 1017, 0.4, 1200, 0.6, 1322, 0.8, 1403, 1.0, 1479, 1.2, 1542, 1.4, 1601, 1.6, 1655, 1.8, 1705, 2.0, 1740,
	2.2, 1659, 2.4, 1561, 2.6, 1469, 2.8, 1388, 3.0, 1322, 3.2, 1257, 3.4, 1203, 3.6, 1150, 3.8, 1103, 4.0, 1058, 4.2, 1018, 4.4, 978, 4.6, 945, 4.8, 915, 5.0, 885, 5.2, 858, 5.35, 840]


## And those of an ambulance's wail and yelp.
const AMBULANCE_WAIL := [0.0, 764, 0.1, 844, 0.2, 1052, 0.3, 1132, 0.4, 1184, 0.5, 1226, 0.61, 1260, 0.81, 1320,
	1.01, 1364, 1.21, 1408, 1.41, 1444, 1.62, 1480, 1.82, 1516, 2.02, 1536, 2.22, 1576, 2.32, 1564, 2.52, 1456,
	2.73, 1356, 2.93, 1268, 3.13, 1192, 3.33, 1128, 3.53, 1064, 3.74, 1016, 3.94, 964, 4.14, 924, 4.34, 884, 4.54, 844,
	4.75, 812, 4.95, 780, 5.05, 764]
const AMBULANCE_YELP := [0.0, 768, 0.01, 870, 0.02, 990, 0.03, 1085, 0.04, 1150, 0.06, 1240, 0.08, 1305, 0.1, 1355,
	0.12, 1410, 0.14, 1450, 0.16, 1505, 0.18, 1545, 0.192, 1560, 0.2, 1480, 0.21, 1410, 0.22, 1325, 0.24, 1215,
	0.26, 1105, 0.28, 1010, 0.3, 945, 0.32, 890, 0.34, 830, 0.36, 792, 0.379, 768]


## The value at a place in a list like that.
func along(line: Array, at: float) -> float:
	for i in range(2, line.size(), 2):
		if at <= line[i]:
			return lerpf(line[i - 1], line[i + 1], inverse_lerp(line[i - 2], line[i], at))
	return line[-1]


## How loud each overtone of a siren is, in decibels, at pitches from 750 Hz in steps of 150 Hz.
const OVERTONES := [
	[31, 39, 32, 33, 28, 25, 20, 19],
	[37, 36, 35, 30, 24, 22, 19, 18],
	[41, 30, 34, 27, 25, 21, 19, 17],
	[42, 32, 32, 26, 21, 20, 18, 18],
	[37, 40, 31, 24, 21, 19, 18, 16],
	[37, 40, 28, 23, 23, 22, 17, 14],
	[40, 39, 34, 28, 26, 24, 16, 13],
]


## The same for the ambulance: halfway between those and what comes out of the Whelen box itself. Chosen by ear.
const SOFTER := [
	[35.5, 34.5, 30.0, 26.5, 25.5, 16.5, 15.5, 10.5],
	[38.5, 34.5, 34.0, 21.5, 22.5, 14.5, 15.0, 10.5],
	[40.5, 25.5, 26.5, 17.5, 18.0, 10.5, 11.5, 5.0],
	[41.0, 22.0, 25.5, 15.5, 15.0, 11.0, 7.5, 4.0],
	[38.5, 31.0, 26.0, 12.0, 11.0, 5.5, 4.5, -1.5],
	[38.5, 29.0, 22.5, 12.5, 13.0, 4.5, 1.0, -5.0],
	[40.0, 24.5, 19.5, 12.0, 15.5, 6.0, -4.0, -10.5],
]


## A siren's tone, with the overtones of a real one heard through its horn speaker.
func siren(seconds: float, pitch: Callable, overtones := OVERTONES) -> PackedFloat32Array:
	# Short ones are repeated, so that a loop is never shorter than half a second.
	var repeats := ceili(0.5 / seconds)
	var sound := silence(seconds * repeats)
	var count := sound.size()
	var pitches := PackedFloat32Array()
	pitches.resize(count)
	var turns := 0.0
	for i in count:
		pitches[i] = pitch.call(fposmod(float(i) * repeats / count, 1))
		turns += pitches[i] / RATE
	var tune := roundf(turns) / turns # a whole number of waves, so that the ends meet
	var phase := 0.0
	for i in count:
		phase = fposmod(phase + pitches[i] * tune / RATE, 1)
		var place := clampf((pitches[i] - 750) / 150, 0, overtones.size() - 1.001)
		var row := int(place)
		for n in 8:
			var loudness := lerpf(overtones[row][n], overtones[row + 1][n], place - row)
			sound[i] += db_to_linear(loudness - 40) * sin(TAU * (n + 1) * phase)
	return sound


## The car's own horn, as British police cars have: two notes at once, 410 and 510 Hz, which is what makers of horns
## for the XC60 give. The overtones are halfway between those of a Mercedes and an Alfa Romeo with the same two notes
## (freesound.org/s/505322 and 457425).
func car_horn() -> PackedFloat32Array:
	# How loud each overtone is, in decibels, from the note itself upwards.
	var notes := {410: [-10, -12, -7, -13, -10, -12, -15, -16, -22, -14, -24, -26], 510: [-8, 0, -8, -11, -16, -17, -20, -20, -24, -26]}
	var sound := silence(2) # whole waves of both, so that the ends meet
	for pitch: int in notes:
		for n in notes[pitch].size():
			var loudness := db_to_linear(notes[pitch][n])
			var start := float(n * n) # spreads the waves out, so that they do not all peak together
			for i in sound.size():
				sound[i] += loudness * sin(start + TAU * pitch * (n + 1) * i / RATE)
	return sound


## Two trumpets blown by compressed air, as on lorries and fire engines. The notes and how loud each overtone is lie
## halfway between two recordings of a lorry's (freesound.org/s/667749 and 570603: 333 with 403 Hz, and 320 with 386 Hz).
## They start with a cough of air, a little sharp, and turn brassy as the pressure comes up. What follows the first
## AIR_HORN_STARTS seconds repeats for as long as the button is held.
const AIR_HORN_STARTS := 0.4
const AIR_HORN_REPEATS := 3.0

func air_horn() -> PackedFloat32Array:
	var trumpets := {
		326: [-3, -7, -9, -12, -13, -17, -16, -20, -22, -24, -25, -27, -28, -30, -31, -33],
		394: [-1, -9, -5, -10, -17, -17, -20, -21, -23, -25, -26, -28, -30, -31, -33, -35],
	}
	var sound := silence(AIR_HORN_STARTS + AIR_HORN_REPEATS)
	var steady := silence(AIR_HORN_REPEATS)
	# The pressure is never quite even. Each waver fits a whole number of times into what repeats.
	var waver := func(t: float, set_off: float) -> float:
		var sum := 0.0
		for k: int in [7, 16, 31, 52]:
			sum += sin(TAU * k * t / AIR_HORN_REPEATS + set_off * k)
		return sum / 4
	for pitch: int in trumpets:
		var loud: Array = trumpets[pitch].map(func(d: float) -> float: return db_to_linear(d))
		for i in sound.size():
			var t := float(i) / RATE - AIR_HORN_STARTS
			var since := t + AIR_HORN_STARTS - 0.03
			if since <= 0:
				continue
			var blown := 1 - exp(-since / 0.028)
			var phase: float = pitch * t + 0.022 * waver.call(t, pitch) - pitch * 0.03 * 0.03 * exp(-since / 0.03)
			var sum := 0.0
			for n in loud.size():
				sum += loud[n] * pow(blown, 1 + n * 0.35) * sin(TAU * (n + 1) * phase)
			sound[i] += sum * (1 + 0.10 * waver.call(t, pitch * 2.0))
	# The rush of air, loudest before the trumpets speak.
	for i in steady.size():
		steady[i] = chance.randf_range(-1, 1)
	var air := band(steady, 2600, 0.6)
	for i in sound.size():
		var t := float(i) / RATE
		var rush := minf(1, t / 0.008) * (0.05 + 0.5 * exp(-maxf(0, t - 0.02) / 0.03))
		sound[i] = tanh(0.75 * sound[i]) + rush * air[posmod(i - int(AIR_HORN_STARTS * RATE), air.size())]
	# What comes back from the houses.
	var heard := sound.duplicate()
	for echo: Array in [[0.023, 0.22], [0.057, 0.16], [0.094, 0.12], [0.150, 0.09]]:
		for i in range(int(echo[0] * RATE), sound.size()):
			heard[i] += echo[1] * sound[i - int(echo[0] * RATE)]
	return heard


## The harsh blare that a siren's loudspeaker makes in place of an air horn. Its overtones are 113 Hz apart and
## crowd round 1074 Hz, measured from Haztec's sample.
func bullhorn() -> PackedFloat32Array:
	const LOW := 56.5
	# How loud each odd overtone is, in decibels, from the seventh upwards.
	var loud := [-32, -27, -23, -12, -10, -9, 0, -7, -17, -19, -21, -25, -23, -27, -33, -33, -33, -32, -31, -31, -29, -29, -31]
	var sound := silence(2) # whole waves of all of them, so that the ends meet
	for n in loud.size():
		var strength := db_to_linear(loud[n])
		for i in sound.size():
			sound[i] += strength * sin(TAU * LOW * (7 + 2 * n) * i / RATE)
	return sound


## The engines. `fires` is when each cylinder fires, as shares of the two turns that they all take, and `force` how hard:
## no two are alike, which gives the slow throb under the note. `turns` are the speeds of the three loops, in turns a
## minute; sounds.gd has the same. `pipe` is how long the exhaust is, in metres, and `ring` how much comes back from its end.
## `tone` is how strong the exhaust is round each pitch of TONES, rolling and then pulling. `knock` is the clatter of a diesel,
## `roar` the rush of gas through the exhaust and the air filter. The tones were set so that the loops are as deep as
## recordings of real ones, measured an octave at a time: an Audi 2.0 TDI (freesound.org/s/425397), a five-cylinder Volvo
## (644879), a Mercedes Sprinter (873236), a lorry (208765) and a Golf GTI (268623). No recording is used here.
const TONES := [63.0, 125.0, 250.0, 500.0, 1000.0, 2000.0, 4000.0]
const ENGINES := {
	# Five cylinders, as in the Volvos that British police drove for years.
	"police": {"fires": [0.0, 0.2, 0.4, 0.6, 0.8], "force": [1.0, 0.8, 1.06, 0.86, 0.94], "turns": [800, 1700, 3200], "pipe": 3.1, "ring": 0.5,
		"tone": [[0.99, 0.7, 1.3, 1.86, 0.94, 1.23, 0.05], [1.51, 0.62, 1.38, 1.75, 1.23, 2.14, 0.05]], "knock": 0.5, "roar": 0.5, "drive": 1.6},
	# A small petrol four with a loud exhaust.
	"hatchback": {"fires": [0.0, 0.25, 0.5, 0.75], "force": [1.0, 0.86, 1.04, 0.9], "turns": [1000, 2600, 4800], "pipe": 2.2, "ring": 0.35,
		"tone": [[0.58, 0.81, 1.19, 3.0, 3.0, 0.84, 0.05], [0.6, 1.23, 0.77, 3.0, 3.0, 1.29, 0.05]], "knock": 0.0, "roar": 0.7, "drive": 1.8},
	# The three-litre V6 diesel of a Sprinter 519. Its two banks fire into pipes of different lengths.
	"van": {"fires": [0.0, 0.161, 0.333, 0.494, 0.667, 0.828], "force": [1.0, 0.72, 1.02, 0.78, 0.96, 0.7], "turns": [700, 1500, 2800], "pipe": 3.6, "ring": 0.5,
		"tone": [[3.0, 0.5, 1.5, 2.21, 3.0, 1.68, 0.05], [3.0, 0.5, 1.5, 1.89, 3.0, 3.0, 0.24]], "knock": 0.7, "roar": 0.5, "drive": 1.6},
	# The straight six of a Volvo FL: nearly eight litres, and slow.
	"lorry": {"fires": [0.0, 0.1667, 0.3333, 0.5, 0.6667, 0.8333], "force": [1.0, 0.8, 0.98, 0.76, 1.06, 0.84], "turns": [600, 1150, 2000], "pipe": 4.2, "ring": 0.55,
		"tone": [[2.97, 0.5, 1.55, 3.0, 3.0, 0.1, 0.05], [3.0, 0.5, 1.51, 3.0, 3.0, 0.25, 0.05]], "knock": 0.8, "roar": 0.6, "drive": 1.9},
}
const ENGINE_CYCLES := 36 # of two turns each, in every loop
const AFTER_HORNS := -947409050598813522


## An engine at a steady speed, rolling along or pulling. All the loops of an engine are equally long, with the same cylinder
## firing at the same moment, so that they can play side by side without thinning each other out. They are therefore not
## saved at their own speeds but at that of the middle one.
func engine(kind: String, pace: int, pulling: bool) -> PackedFloat32Array:
	var make: Dictionary = ENGINES[kind]
	var luck := RandomNumberGenerator.new()
	luck.seed = hash("%s%d%s" % [kind, pace, pulling])
	var count := int(ENGINE_CYCLES * 120.0 / make.turns[1] * RATE)
	var rate: float = RATE * make.turns[pace] / float(make.turns[1]) # samples in a real second
	var cycle := float(count) / ENGINE_CYCLES
	var puffs := PackedFloat32Array()
	var knocks := PackedFloat32Array()
	var gas := PackedFloat32Array()
	for list: PackedFloat32Array in [puffs, knocks, gas]:
		list.resize(count)
	var uneven := 0.08 if pulling else 0.14
	var wide := int(cycle * (0.075 if pulling else 0.1)) # of each puff: short ones have more overtones
	for n in ENGINE_CYCLES:
		for k in make.fires.size():
			var start := int((n + make.fires[k] + luck.randf_range(-0.003, 0.003)) * cycle)
			var force: float = make.force[k] * luck.randf_range(1 - uneven, 1 + uneven)
			for i in wide:
				var x := float(i) / wide
				var puff := force * (sin(PI * x / 0.4) if x < 0.2 else 0.5 + 0.5 * cos(PI * (x - 0.2) / 0.8))
				var at := posmod(start + i, count)
				puffs[at] += puff
				gas[at] += puff * luck.randf_range(-1, 1)
			for i in int(0.006 * rate):
				knocks[posmod(start + i, count)] += force * luck.randf_range(-1, 1) * exp(-i / (0.0014 * rate))
	# The pipe: each puff runs to its open end and comes back upside down and duller. Three times round, so that the ends meet.
	var back := int(2 * make.pipe / 430 * rate) # sound is faster in hot gas
	var piped := PackedFloat32Array()
	piped.resize(count)
	var dull := 0.0
	var soften := 1 - exp(-TAU * 1200 / rate)
	for turn in 3:
		for i in count:
			dull += (piped[posmod(i - back, count)] - dull) * soften
			piped[i] = puffs[i] - make.ring * dull
	var middle := 0.0
	for value in piped:
		middle += value / count
	var drive: float = make.drive * (1.4 if pulling else 1.0)
	var roar: float = make.roar * (1.0 if pulling else 0.5)
	for i in count:
		piped[i] = tanh(drive * (piped[i] - middle + roar * gas[i]))
	# The silencer and the bodywork let some pitches through better than others.
	var sound := PackedFloat32Array()
	sound.resize(count)
	var tone: Array = make.tone[int(pulling)]
	for t in TONES.size():
		var part := band(piped, TONES[t], 1.0, rate)
		for i in count:
			sound[i] += tone[t] * part[i]
	var knock := band(knocks, 1900, 0.8, rate)
	for i in count:
		sound[i] += make.knock * knock[i]
	sound = above(above(sound, 55, rate), 55, rate)
	# Presses the peaks down a little, which makes it fuller at the same loudness.
	var power := 0.0
	for value in sound:
		power += value * value / count
	for i in count:
		sound[i] = tanh(sound[i] / (2.4 * sqrt(power)))
	return sound


## The whistle of a turbocharger and the air it gulps, heard faintly over an engine that is pulling.
func turbo() -> PackedFloat32Array:
	var sound := noise(3.0)
	var air := band(sound, 2400, 0.8)
	var whistle := band(band(sound, 3100, 25), 3100, 25)
	for i in sound.size():
		sound[i] = 0.5 * air[i] + 4 * whistle[i]
	return sound


## A light helicopter overhead: the thump of four blades at 400 turns a minute, the wash of air that each one
## drives down, the whine of the ten small blades inside its fin, and the hiss of its engines.
func helicopter() -> PackedFloat32Array:
	const SECONDS := 3.0
	const BLADES := 80 # that pass in that time
	var thumps := silence(SECONDS)
	var slaps := silence(SECONDS)
	var wash := noise(SECONDS)
	var fin := noise(SECONDS)
	var count := thumps.size()
	var gap := float(count) / BLADES
	var strength := [1.0, 0.84, 0.95, 0.78] # no two blades are quite alike, which gives the slower throb
	var swell := silence(SECONDS)
	for n in BLADES:
		var start := int(n * gap + chance.randf_range(-0.01, 0.01) * gap)
		var force: float = strength[n % 4] * chance.randf_range(0.94, 1.06)
		var wide := int(gap * 0.3)
		for i in wide:
			thumps[posmod(start + i, count)] += force * sin(TAU * i / wide) * (1 - float(i) / wide)
		for i in int(0.0022 * RATE):
			slaps[posmod(start + i, count)] += force * sin(TAU * i / (0.0022 * RATE))
		for i in int(gap):
			swell[posmod(start + i, count)] += force * exp(-5.0 * i / gap) * minf(1, i / (gap * 0.06))
	for i in count:
		wash[i] *= swell[i] ** 1.5
		fin[i] *= 0.6 + 0.4 * swell[i]
	var low := band(thumps, 62, 0.8)
	var middle := band(thumps, 170, 0.9)
	var slap := band(slaps, 480, 0.7)
	var air := band(wash, 650, 0.45)
	var whine := band(band(fin, 600, 9), 600, 9)
	var hiss := band(fin, 4200, 0.7)
	for i in count:
		var t := float(i) / RATE
		var beat := 0.55 * low[i] + 1.2 * middle[i] + 1.3 * slap[i]
		var tone := 0.02 * sin(TAU * 600 * t) + 0.007 * sin(TAU * 1200 * t + 1)
		thumps[i] = tanh(1.6 * (beat + 1.7 * air[i] + 0.45 * whine[i] + tone * (0.6 + 0.4 * swell[i]) + 0.05 * hiss[i]))
	return thumps


## Rubber sliding on a wet road: more hiss than squeal.
func tyres() -> PackedFloat32Array:
	var source := noise(2.5)
	var hiss := band(source, 2100, 0.6)
	var squeal := band(band(source, 930, 14), 930, 14)
	var second := band(band(source, 1270, 16), 1270, 16)
	for i in source.size():
		source[i] = 0.5 * hiss[i] + 3.5 * squeal[i] + 2.2 * second[i]
	return source


## Metal along stone.
func scrape() -> PackedFloat32Array:
	var source := noise(2.0)
	var grit := noise(2.0)
	var rough := 0.0
	for i in source.size():
		if i % 90 == 0:
			rough = absf(grit[i]) ** 3
		source[i] *= 0.25 + rough
	var body := band(source, 520, 1.5)
	var bright := band(source, 2600, 2.0)
	for i in source.size():
		source[i] = body[i] + 0.7 * bright[i]
	return source


## A thump, the ring of bent panels, and bits of glass and trim falling after it.
func crash() -> PackedFloat32Array:
	var sound := silence(1.1)
	var crunch := band(noise(1.1), chance.randf_range(500, 800), 0.6)
	var glass := band(noise(1.1), 5200, 1.0)
	var rings := []
	for i in 7:
		rings.append([chance.randf_range(180, 1900), chance.randf_range(8, 26), chance.randf_range(0.08, 0.2), chance.randf() * TAU])
	var bits := []
	for i in 14:
		bits.append([chance.randf_range(0.06, 0.6), chance.randf_range(0.2, 1)])
	var drop := chance.randf_range(62, 80)
	for i in sound.size():
		var t := float(i) / RATE
		var value := 1.1 * sin(TAU * drop * t * (1 - 0.35 * t)) * exp(-t * 13) + 2.6 * crunch[i] * exp(-t * 11)
		for ring: Array in rings:
			value += ring[2] * sin(TAU * ring[0] * t + ring[3]) * exp(-t * ring[1])
		var falling := exp(-t * 9)
		for bit: Array in bits:
			if t > bit[0]:
				falling += bit[1] * exp(-(t - bit[0]) * 70) * (1 - bit[0])
		sound[i] = tanh(1.5 * (value + 0.9 * glass[i] * falling)) * minf(1, t * 900) * minf(1, (1.1 - t) * 20)
	return sound


## Rings and thumps that all start at once: each is a pitch, how loud, and how fast it dies away.
func struck(sound: PackedFloat32Array, start: float, tones: Array) -> void:
	for tone: Array in tones:
		var phase := chance.randf() * TAU
		for i in range(int(start * RATE), sound.size()):
			var t := float(i) / RATE - start
			if t * tone[2] > 9:
				break
			sound[i] += tone[1] * sin(phase + TAU * tone[0] * t) * exp(-t * tone[2]) * minf(1, t * 3000)


## A short burst of noise near a pitch, dying away.
func burst(sound: PackedFloat32Array, start: float, seconds: float, pitch: float, sharp: float, loud: float, fade: float) -> void:
	var made := band(noise(seconds), pitch, sharp)
	var at := int(start * RATE)
	for i in mini(made.size(), sound.size() - at):
		var t := float(i) / RATE
		sound[at + i] += loud * made[i] * exp(-t * fade) * minf(1, t * 2000)


## A boot on a wet road: the heel, then the sole.
func footstep() -> PackedFloat32Array:
	var sound := silence(0.22)
	struck(sound, 0, [[chance.randf_range(85, 110), 0.9, 60]])
	burst(sound, 0, 0.1, chance.randf_range(700, 1000), 0.8, 2.0, 70)
	burst(sound, 0.035, 0.18, chance.randf_range(2200, 3200), 0.7, 1.1, 32)
	return sound


## The latch, and then the check strap and the hinges as it swings.
func car_door() -> PackedFloat32Array:
	var sound := silence(0.75)
	for at: float in [0.0, 0.05]:
		struck(sound, at, [[310, 0.5, 55], [1240, 0.35, 90], [2150, 0.2, 120], [120, 0.7, 45]])
		burst(sound, at, 0.05, 2600, 1.0, 1.5, 120)
	burst(sound, 0.12, 0.45, 480, 2.0, 0.5, 5)
	struck(sound, 0.55, [[95, 0.8, 32], [230, 0.4, 45]])
	return sound


## Steel on a car's window that holds.
func baton() -> PackedFloat32Array:
	var sound := silence(0.4)
	struck(sound, 0, [[140, 1.0, 38], [410, 0.6, 45], [1130, 0.35, 60], [2890, 0.3, 50], [4350, 0.18, 45]])
	burst(sound, 0, 0.06, 1800, 0.7, 2.5, 110)
	return sound


## Toughened glass goes all at once, into thousands of small pieces, which then patter down.
func breaking_glass() -> PackedFloat32Array:
	var sound := silence(1.5)
	struck(sound, 0, [[125, 1.0, 30], [360, 0.5, 40]])
	burst(sound, 0, 0.35, 3200, 0.5, 3.0, 17)
	burst(sound, 0, 0.6, 6800, 0.7, 3.0, 8)
	for i in 170:
		var at := 0.02 + 1.2 * chance.randf() ** 1.8
		struck(sound, at, [[chance.randf_range(3200, 9500), chance.randf_range(0.03, 0.22) * (1.25 - at), chance.randf_range(60, 190)]])
	return sound


## Somebody landing on the road.
func thud() -> PackedFloat32Array:
	var sound := silence(0.5)
	struck(sound, 0, [[58, 1.0, 17], [92, 0.7, 24]])
	burst(sound, 0, 0.3, 380, 0.7, 2.4, 20)
	burst(sound, 0.09, 0.3, 1500, 0.6, 0.8, 16)
	struck(sound, 0.12, [[75, 0.5, 28]])
	return sound


## The ratchet of a handcuff, closing fast and then slower.
func handcuffs() -> PackedFloat32Array:
	var sound := silence(0.65)
	var at := 0.02
	for i in 9:
		struck(sound, at, [[3150, 0.5, 130], [4720, 0.4, 150], [7300, 0.3, 190]])
		burst(sound, at, 0.02, 4200, 1.0, 1.0, 300)
		at += 0.024 + 0.006 * i
	struck(sound, at, [[1900, 0.5, 60], [3150, 0.6, 50], [5300, 0.4, 55]])
	return sound


## A house on fire: a low, uneven roar, with wood that cracks.
func fire() -> PackedFloat32Array:
	var seconds := 6.0
	var roar := band(band(noise(seconds), 95, 0.5), 140, 0.4)
	var rush := band(noise(seconds), 620, 0.4)
	var hiss := band(noise(seconds), 4200, 0.6)
	var sound := silence(seconds)
	for i in sound.size():
		var t := float(i) / sound.size() * TAU # whole waves, so that the ends of the loop meet
		var swell := 1 + 0.35 * sin(t * 5 + 1) + 0.25 * sin(t * 13) + 0.15 * sin(t * 29 + 2)
		sound[i] = 5.0 * roar[i] * swell + 0.7 * rush[i] * swell * swell + 0.12 * hiss[i]
	for i in 150:
		var at := chance.randf() * (seconds - 0.12)
		var loud := chance.randf() ** 3
		burst(sound, at, 0.05, chance.randf_range(900, 4200), 1.2, 0.6 + 3.2 * loud, chance.randf_range(90, 260))
	for i in 9:
		var at := chance.randf() * (seconds - 0.5)
		struck(sound, at, [[chance.randf_range(90, 170), 0.5, 30], [chance.randf_range(300, 700), 0.25, 60]])
		burst(sound, at, 0.12, 1300, 0.6, 2.2, 45)
	return sound


## Water under pressure leaving the branch.
func hose() -> PackedFloat32Array:
	var seconds := 3.0
	var low := band(noise(seconds), 480, 0.5)
	var high := band(noise(seconds), 2600, 0.45)
	var sound := silence(seconds)
	for i in sound.size():
		var t := float(i) / sound.size() * TAU
		sound[i] = low[i] * (1 + 0.2 * sin(t * 47)) + 0.8 * high[i] * (1 + 0.12 * sin(t * 19))
	return sound


## A fire going out: it spits, and then sighs.
func steam() -> PackedFloat32Array:
	var sound := silence(2.2)
	burst(sound, 0, 2.1, 5200, 0.5, 2.2, 1.8)
	burst(sound, 0, 1.6, 2300, 0.6, 1.4, 2.6)
	for i in 30:
		burst(sound, chance.randf() ** 1.6 * 1.6, 0.05, chance.randf_range(2500, 6000), 1.5, 1.6, 120)
	return sound


## The station's call-out tones: up and down three times, and then a long one.
func alarm() -> PackedFloat32Array:
	var sound := silence(3.2)
	var phase := 0.0
	for i in sound.size():
		var t := float(i) / RATE
		var step := int(t / 0.32)
		var pitch := 880.0 if step >= 6 else 988.0 if step % 2 else 740.0
		phase += pitch / RATE
		var within := fposmod(t, 0.32) if step < 6 else t - 1.92
		var loud := minf(1, within * 120) * (exp(-within * 1.6) if step < 6 else exp(-within * 2.4))
		sound[i] = loud * (sin(TAU * phase) + 0.45 * sin(TAU * 2 * phase) + 0.22 * sin(TAU * 3 * phase) + 0.1 * sin(TAU * 5 * phase))
	return sound


## A big door rolling up: a motor, and slats that knock past the guides.
func shutter() -> PackedFloat32Array:
	var seconds := 2.0
	var sound := silence(seconds)
	var rumble := band(noise(seconds), 210, 0.6)
	for i in sound.size():
		var t := float(i) / RATE
		sound[i] = 1.6 * rumble[i] + 0.16 * sin(TAU * 100 * t) + 0.1 * sin(TAU * 200 * t) + 0.05 * sin(TAU * 450 * t)
	for i in 16:
		var at := i * seconds / 16
		struck(sound, at, [[330, 0.22, 60], [870, 0.14, 80], [140, 0.3, 45]])
		burst(sound, at, 0.05, 1900, 0.9, 0.8, 110)
	return sound


## The air that a lorry's brakes let go.
func air_brake() -> PackedFloat32Array:
	var sound := silence(0.9)
	burst(sound, 0, 0.8, 3400, 0.5, 2.4, 6)
	burst(sound, 0, 0.5, 1200, 0.6, 1.2, 11)
	return sound
