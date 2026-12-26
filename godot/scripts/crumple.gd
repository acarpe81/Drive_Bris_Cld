class_name Crumple
## How the bodywork of one car has been knocked out of shape. A loose grid of points fills the car, and each
## remembers how far it has been pushed and how badly the paint there has suffered. The shaders move every part
## of the car along with the grid (shaders/crumple.gdshaderinc), so all of it bends together.
##
## How deep a dent is follows the rule that crash investigators use (Campbell, 1974): above a speed that the
## bumper takes by itself, the depth of the crush grows evenly with the speed lost.

signal changed

const ACROSS := 11 # points of the grid
const UP := 6
const LONG := 25
const LAYERS := 24 # how many damaged cars there can be at once, less one
const LEAST := 1.5 # m/s that leave no mark
const DEPTH := 0.042 # metres of crush for each m/s above that
const SIDE_DEPTH := 0.022 # doors have hard sills and beams in them, and a cabin behind
const HARM := 0.045 # share of a car written off for each m/s above that
const ROUND := 0.28 # metres by which the corners of a car stand back from its bumper

## Called with this, the place on the map, the height of the road there and the speed lost, for what flies off.
static var spill := Callable()

static var _picture: Texture2DArray
static var _owners: Array[WeakRef] = []
static var _claims := 0

var half := 2.3 # the car's size
var wide := 0.95
var high := 1.7
var soft := Vector2(1.3, 0.8) # metres in front of the cabin, and behind it, that can fold up
var layer := 0 # of the picture that the shaders read. 0 is a car without a scratch.
var moved := PackedVector3Array()
var worn := PackedFloat32Array()
## Metres the car has lost at the front and at the back.
var nose := 0.0
var tail := 0.0
## How far its four corners have been pushed in: front left, front right, back left, back right.
var corners := PackedFloat32Array([0, 0, 0, 0])
var harm := 0.0 # 0 is untouched, 1 a write-off
var paint := Color(0.5, 0.5, 0.5) # for the pieces that come off

var _keeps := false
var _turn := 0 # when it took its layer
var _low: Vector3
var _step: Vector3


func _init(half_long: float, half_wide: float, tall: float, folds: Vector2) -> void:
	half = half_long
	wide = half_wide
	high = tall
	soft = folds
	_low = Vector3(-wide * 1.05, 0, -half * 1.02)
	_step = Vector3(wide * 2.1 / (ACROSS - 1), high / (UP - 1), half * 2.04 / (LONG - 1))
	moved.resize(ACROSS * UP * LONG)
	worn.resize(moved.size())


## The picture with every damaged car in it, a layer for each.
static func picture() -> Texture2DArray:
	if _picture == null:
		var blank := Image.create_empty(ACROSS, UP * LONG, false, Image.FORMAT_RGBAH)
		var all: Array[Image] = []
		for i in LAYERS:
			all.append(blank)
			_owners.append(null)
		_picture = Texture2DArray.new()
		_picture.create_from_images(all)
	return _picture


## Tells a material of this car where to find its dents. Those of the traffic choose their layer car by car.
func dress(material: ShaderMaterial) -> void:
	material.set_shader_parameter("crumpled", picture())
	material.set_shader_parameter("crumple_low", _low)
	material.set_shader_parameter("crumple_size", _step * Vector3(ACROSS - 1, UP - 1, LONG - 1))
	material.set_shader_parameter("crumple_layer", float(layer))


## Takes a layer of the picture. When all are in use, the car that was damaged longest ago looks whole again.
## `for_good` is for the cars that matter most, which never lose theirs.
func claim(for_good := false) -> void:
	if layer:
		return
	_keeps = for_good
	picture()
	var oldest: Crumple = null
	for i in range(1, LAYERS):
		var owner: Crumple = _owners[i].get_ref() if _owners[i] else null
		if owner == null:
			layer = i
			break
		if not owner._keeps and (oldest == null or owner._turn < oldest._turn):
			oldest = owner
	if layer == 0:
		layer = oldest.layer
		oldest.layer = 0
	_owners[layer] = weakref(self)
	_claims += 1
	_turn = _claims


func mend() -> void:
	moved.fill(Vector3.ZERO)
	worn.fill(0)
	harm = 0
	_measure()
	_show()


## Presses the car in at `at`, metres to the right of its middle and behind it, the way that `push` points.
## `lost` is the speed that the blow took from the car, and `sharp` how concentrated it was.
func press(at: Vector2, push: Vector2, lost: float, sharp: float, place: Vector2, heading: float, road: float) -> void:
	push = push.normalized()
	var sideways := push.x * push.x
	var depth := (lost - LEAST) * lerpf(DEPTH, SIDE_DEPTH, sideways) * sharp
	if depth <= 0:
		return
	harm = minf(1, harm + (lost - LEAST) * HARM)
	var along := Vector2(-push.y, push.x)
	var reach := wide / (sharp * sharp) if sharp > 1.01 else 9.0
	if sideways > 0.5 and sharp <= 1.01:
		reach = 0.8
	# Where the car's skin begins, seen from what hit it.
	var skin := INF
	for p in _outline():
		if absf((p - at).dot(along)) < reach + 0.15:
			skin = minf(skin, p.dot(push))
	if skin == INF:
		skin = at.dot(push)
	var fold := depth * 0.6 + 0.01
	var i := 0
	for k in LONG:
		for j in UP:
			var tall := _step.y * j
			var firm := 1.0 - 0.55 * smoothstep(0.95, 1.6, tall) # the roof is not what gets hit
			for n in ACROSS:
				var rest := _low + _step * Vector3(n, j, k)
				var now := rest + moved[i]
				var flat := Vector2(now.x, now.z)
				var beside := 1.0 - smoothstep(reach, reach + 0.4, absf((flat - at).dot(along)))
				var deep := flat.dot(push) - skin
				if beside > 0 and deep < depth * 4 + 0.05:
					# Flat against what hit it, and folding up less and less behind that.
					var by := fold * log(1 + exp(minf((depth - deep) / fold, 40))) * beside * firm
					var shift := push * by
					var rough := 0.10 * by
					var up := 0.0
					if tall > 0.6 and push.y * rest.z < 0:
						# The bonnet or the boot lid buckles upwards.
						var room := soft.x if rest.z < 0 else soft.y
						var part := clampf((absf(rest.z) - (half - room)) / room, 0, 1)
						up = depth * 0.42 * sin(PI * part) * absf(push.y) * beside * smoothstep(0.6, 0.95, tall) * (1 - smoothstep(1.05, 1.4, tall))
					var to := moved[i] + Vector3(shift.x + randf_range(-rough, rough), up + randf_range(-rough, rough) * 0.6, shift.y + randf_range(-rough, rough))
					var most := _most(rest.z)
					to.y = clampf(to.y, -0.08, 0.26)
					moved[i] = to.limit_length(most)
					worn[i] = minf(1, worn[i] + by * 0.7 + 0.45 * beside * firm * clampf(depth * 5, 0, 1) * clampf(1 - deep / 0.22, 0, 1))
				i += 1
	_measure()
	_show()
	if spill.is_valid():
		spill.call(self, place + Vector2(cos(heading), -sin(heading)) * at.x - CarState.facing(heading) * at.y, road, lost)


## Rubs the paint off where the car slides along something.
func scrape(at: Vector2, much: float) -> void:
	var touched := false
	var i := 0
	for k in LONG:
		for j in UP:
			var height := _step.y * j
			for n in ACROSS:
				var rest := _low + _step * Vector3(n, j, k)
				var far := Vector2(rest.x - at.x, (rest.z - at.y) * 0.7).length()
				if far < 0.42 and height > 0.2 and height < 1.0 and worn[i] < 0.75:
					worn[i] = minf(0.75, worn[i] + much * (1 - far / 0.42))
					touched = true
				i += 1
	if touched:
		_show()


## How far a point of the car has been pushed.
func shift_at(p: Vector3) -> Vector3:
	var g := ((p - _low) / _step).clamp(Vector3.ZERO, Vector3(ACROSS - 1.001, UP - 1.001, LONG - 1.001))
	var c := g.floor()
	var f := g - c
	var i := int(c.x) + ACROSS * (int(c.y) + UP * int(c.z))
	var slice := ACROSS * UP
	var near := moved[i].lerp(moved[i + 1], f.x).lerp(moved[i + ACROSS].lerp(moved[i + ACROSS + 1], f.x), f.y)
	i += slice
	return near.lerp(moved[i].lerp(moved[i + 1], f.x).lerp(moved[i + ACROSS].lerp(moved[i + ACROSS + 1], f.x), f.y), f.z)


## The most that a part of the car can be pushed: the ends fold up, the cabin holds.
func _most(z: float) -> float:
	var room := soft.x if z < 0 else soft.y
	var part := clampf((absf(z) - (half - room)) / room, 0, 1)
	return lerpf(minf(0.17, room * 0.35), room * 0.6, part)


## The car's skin at the height of its bumpers as it is now: metres to the right, and behind.
func _outline() -> PackedVector2Array:
	var made := PackedVector2Array()
	for n in 11:
		var x := (n / 5.0 - 1) * wide
		var z := half - ROUND * (x / wide) ** 4
		for end: float in [-z, z]:
			var by := shift_at(Vector3(x, 0.55, end))
			made.append(Vector2(x + by.x, end + by.z))
	for n in 11:
		var z := (n / 5.0 - 1) * (half - ROUND)
		for side: float in [-wide, wide]:
			var by := shift_at(Vector3(side, 0.6, z))
			made.append(Vector2(side + by.x, z + by.z))
	return made


func _measure() -> void:
	var front := -INF
	var back := -INF
	for p in _outline():
		front = maxf(front, -p.y)
		back = maxf(back, p.y)
	nose = half - front if half - front > 0.002 else 0.0
	tail = half - back if half - back > 0.002 else 0.0
	for i in 4:
		var x := (-0.78 if i % 2 == 0 else 0.78) * wide
		var end := -1.0 if i < 2 else 1.0
		corners[i] = maxf(0, -end * shift_at(Vector3(x, 0.6, end * (half - 0.2))).z)


func _show() -> void:
	if layer == 0:
		return
	var values := PackedFloat32Array()
	values.resize(moved.size() * 4)
	for i in moved.size():
		var by := moved[i]
		values[i * 4] = by.x
		values[i * 4 + 1] = by.y
		values[i * 4 + 2] = by.z
		values[i * 4 + 3] = worn[i]
	var image := Image.create_from_data(ACROSS, UP * LONG, false, Image.FORMAT_RGBAF, values.to_byte_array())
	image.convert(Image.FORMAT_RGBAH)
	_picture.update_layer(image, layer)
	changed.emit()
