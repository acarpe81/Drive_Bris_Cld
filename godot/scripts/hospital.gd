class_name Hospital
extends Node3D
## The way in to one of the two hospitals, for ambulances: lit glass doors against the building, a canopy, and a
## sign that says which one it is. `ALL` holds where they are. Both stand by the drive that the map shows closest to
## the emergency department.

## `wall` is a place at the foot of the building's wall, and `out` the way it faces. The ambulance stands at `bay`,
## with its back towards the doors or beside them.
const ALL: Dictionary[String, Dictionary] = {
	"bri": {"name": "Bristol Royal Infirmary", "short": "the BRI", "wall": Vector2(353.1, -931.8), "out": Vector2(0.772, 0.635),
		"bay": Vector2(351.5, -924.1), "heading": 2.453},
	"southmead": {"name": "Southmead Hospital", "short": "Southmead Hospital", "wall": Vector2(678.0, -4828.3), "out": Vector2(0.31, 0.951),
		"bay": Vector2(681.1, -4818.8), "heading": -2.826},
}
const WIDE := 4.6 # metres
const HIGH := 2.7

var place: Dictionary


func _init(which: String) -> void:
	place = ALL[which]
	name = which.capitalize()


func _ready() -> void:
	var out: Vector2 = place.out
	position = Terrain.at(place.wall, 1000)
	rotation.y = CarState.heading_to(Vector2.ZERO, -out) # its own +Z is out of the wall
	var frame := _plain(Color(0.05, 0.055, 0.06), 0.4)
	var white := _plain(Color(0.55, 0.56, 0.57), 0.6)
	var red := _plain(Color(0.42, 0.012, 0.016), 0.5)
	red.emission_enabled = true
	red.emission = Color(0.9, 0.02, 0.03)
	red.emission_energy_multiplier = 0.16
	var glass := _plain(Color(0.6, 0.64, 0.62), 0.1)
	glass.emission_enabled = true
	glass.emission = Color(0.86, 0.95, 0.92)
	glass.emission_energy_multiplier = 0.42
	# From below the ground, as the street may slope.
	_box(white, Vector3(WIDE + 0.7, HIGH + 2.3, 0.35), Vector3(0, HIGH / 2 - 0.45, 0.1))
	_box(glass, Vector3(WIDE, HIGH, 0.04), Vector3(0, HIGH / 2, 0.29))
	for x: float in [-WIDE / 2, -WIDE / 4, 0, WIDE / 4, WIDE / 2]:
		_box(frame, Vector3(0.07, HIGH, 0.08), Vector3(x, HIGH / 2, 0.31))
	_box(frame, Vector3(WIDE, 0.07, 0.08), Vector3(0, 2.15, 0.31))
	_box(white, Vector3(WIDE + 1.6, 0.16, 2.1), Vector3(0, HIGH + 0.16, 1.1)) # the canopy
	_box(red, Vector3(WIDE + 1.6, 0.72, 0.1), Vector3(0, HIGH + 0.60, 2.1))
	_words("Accident & Emergency", 0.0052, Vector3(0, HIGH + 0.61, 2.16))
	_box(frame, Vector3(6.6, 0.8, 0.08), Vector3(0, HIGH + 2.0, 0.14))
	_words(place.name, 0.0050, Vector3(0, HIGH + 2.0, 0.19))
	var light := OmniLight3D.new()
	light.position = Vector3(0, HIGH - 0.2, 1.7)
	light.light_color = Color(0.93, 1, 0.97)
	light.light_energy = 1.0
	light.omni_range = 11
	light.light_specular = 0.2
	light.distance_fade_enabled = true
	light.distance_fade_begin = 90
	add_child(light)


## Where the stretcher goes in, for Rescue.
func entrance() -> Dictionary:
	return {"at": place.wall + place.out * 0.4, "out": place.out}


static func _plain(colour: Color, rough: float) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = colour
	material.roughness = rough
	return material


func _box(material: Material, size: Vector3, at: Vector3) -> void:
	var box := BoxMesh.new()
	box.size = size
	box.material = material
	var mesh := MeshInstance3D.new()
	mesh.mesh = box
	mesh.position = at
	mesh.visibility_range_end = 400
	add_child(mesh)


func _words(what: String, size: float, at: Vector3) -> void:
	var words := Label3D.new()
	words.text = what
	words.font_size = 96
	words.pixel_size = size
	words.outline_size = 0
	words.modulate = Color(0.8, 0.8, 0.8)
	words.position = at
	words.visibility_range_end = 200
	add_child(words)
