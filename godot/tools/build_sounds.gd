extends SceneTree
## Works out every sound in the game from sums, so that there are no recordings to license:
##   godot --headless --path godot --script res://tools/build_sounds.gd

const RATE := 44100
const FOLDER := "res://assets/built/"

var chance := RandomNumberGenerator.new()


func _init() -> void:
	chance.seed = 12
	DirAccess.make_dir_recursive_absolute(FOLDER)
	# The four tones that UK police siren amplifiers carry. The Metropolitan Police fit RSG's MCS32, whose
	# tones are wail, yelp, two-tone and pulsar. RSG does not publish pitches, so these come from:
	#   wail and two-tone: Catchpole and McKeown, "A framework for the design of ambulance sirens"
	#     (500 to 1800 Hz, 11 a minute; 670 and 1100 Hz, 55 a minute);
	#   yelp: the wail's range every 0.32 s, Howard and others, Acoustics Australia 39(2);
	#   pulsar: nothing published, so its speed is a guess.
	# Each takes a share of the way through its repeat, 0 to 1, and gives a pitch in hertz.
	save("siren_wail", siren(60.0 / 11, func(t: float) -> float: return lerpf(500, 1800, climb(t, 0.42))))
	save("siren_yelp", siren(0.32, func(t: float) -> float: return lerpf(500, 1800, climb(t, 0.51))))
	save("siren_twotone", siren(60.0 / 55, func(t: float) -> float: return lerpf(670, 1100, clampf((0.5 - absf(t - 0.5) - 0.24) * 80, 0, 1))))
	save("siren_pulsar", siren(0.07, func(t: float) -> float: return lerpf(700, 1800, climb(t, 0.5))))
	save("horn", siren(0.5, func(_t: float) -> float: return 236, 900))
	for rpm in [800, 1700, 3200]:
		save("engine_%d" % rpm, engine(rpm))
	save("tyres", tyres())
	save("road", band(band(noise(3.0), 900, 0.5), 1500, 0.4))
	save("scrape", scrape())
	for i in 3:
		save("crash_%d" % i, crash(), false)
	quit()


## Saves a sound at the same loudness as the others, whatever its peaks.
func save(name: String, sound: PackedFloat32Array, loops := true) -> void:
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


## Up and down once, from 0 to 1 and back. As in real amplifiers, the pitch shoots up and then levels
## off, and comes down in nearly a straight line. `rise` is the share of the time spent going up.
func climb(t: float, rise: float) -> float:
	if t < rise:
		return (1 - exp(-2.4 * t / rise)) / (1 - exp(-2.4))
	return 1 - (t - rise) / (1 - rise)


## Keeps the part of a sound near a pitch. It goes round twice, so that a loop's ends still meet.
func band(sound: PackedFloat32Array, pitch: float, sharp: float) -> PackedFloat32Array:
	var w := TAU * pitch / RATE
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


## A nearly square wave, which is what a siren amplifier makes, through a horn speaker: no bass, loudest
## near `horn` hertz, and driven hard.
func siren(seconds: float, pitch: Callable, horn := 1700.0) -> PackedFloat32Array:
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
		var p := pitches[i] * tune
		phase = fposmod(phase + p / RATE, 1)
		var value := 0.0
		for n in range(1, mini(18, int(16000 / p)) + 1):
			var f := p * n
			# How much of each overtone gets through.
			var through := 1 / sqrt((1 + (horn * 0.5 / f) ** 4) * (1 + (f / (horn * 2.2)) ** 4))
			value += sin(PI * n * 0.46) * cos(TAU * n * phase) / n * through
		sound[i] = tanh(1.8 * value)
	return sound


## A straight six diesel at a steady speed: six thumps for every two turns, each a little different,
## ringing in the block and the exhaust, with the clatter of the injectors on top.
func engine(rpm: float) -> PackedFloat32Array:
	var cycles := int(2.2 * rpm / 120)
	var sound := silence(cycles * 120 / rpm)
	var count := sound.size()
	var clatter := silence(cycles * 120 / rpm)
	var gap := float(count) / (cycles * 6)
	var strength := [1.0, 0.86, 0.95, 0.82, 1.04, 0.9]
	for n in cycles * 6:
		var start := int(n * gap + chance.randf_range(-0.012, 0.012) * gap)
		var force: float = strength[n % 6] * chance.randf_range(0.93, 1.07)
		var wide := int(gap * 0.45)
		for i in wide:
			sound[posmod(start + i, count)] += force * sin(PI * i / wide) ** 2
		for i in int(0.004 * RATE):
			clatter[posmod(start + i, count)] += force * chance.randf_range(-1, 1) * exp(-i / (0.0011 * RATE))
	var low := band(sound, 75, 0.7)
	var block := band(sound, 190, 1.2)
	var pipe := band(sound, 420, 1.4)
	var hiss := band(clatter, 2300, 0.8)
	for i in count:
		var value := low[i] + 0.9 * block[i] + 0.6 * pipe[i] + (0.32 if rpm < 1200 else 0.2) * hiss[i]
		sound[i] = tanh(value * 2.2)
	return sound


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
