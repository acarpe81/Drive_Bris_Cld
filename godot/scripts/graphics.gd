class_name Graphics
## How richly the evening is drawn: levels for a computer, and others for a Steam Deck's small screen and chip.

const SETTINGS := "user://graphics.cfg"

## What a level has unless it says otherwise.
## `scale` is the share of the screen's width that is really drawn, and `ssr` the steps of the reflections, 0 for none.
## `lamp_shadows` and `lamp_light` are metres from the camera; `soft` is the quality of the shadows' edges.
## `sun_reach` is how far away the evening sun casts shadows, in `sun_parts` parts. With `plain_cars`, the detailed cars
## throw the shadows of boxes.
const FULL := {
	"scale": 1.0, "gi": true, "fog": true, "ssr": 96, "ssao": true, "people": 72, "cars": 44,
	"lamp_shadows": 45, "lamp_light": 120, "soft": 3, "sun_soft": 4, "atlas": 8192, "sun": 4096, "trees": 75.0, "lawn": 60.0,
	"sun_reach": 140, "sun_parts": DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS, "plain_cars": false,
}

## Best looking first. The game steps down by itself if it runs slowly.
const COMPUTER := [
	{"name": "Best"},
	{"name": "High", "scale": 0.77, "ssr": 64},
	{"name": "Medium", "scale": 0.67, "gi": false, "ssr": 48, "people": 56},
	{"name": "Fast", "scale": 0.5, "gi": false, "fog": false, "ssr": 24, "people": 36},
]
const DECK := [
	{"name": "Deck, best looking", "scale": 0.77, "gi": false, "ssr": 32, "people": 48, "cars": 36,
		"lamp_shadows": 30, "lamp_light": 90, "soft": 1, "sun_soft": 1, "atlas": 4096, "sun": 2048, "trees": 50.0, "lawn": 40.0,
		"sun_reach": 100, "sun_parts": DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS, "plain_cars": true},
	{"name": "Deck, balanced", "scale": 0.67, "gi": false, "fog": false, "ssr": 20, "people": 36, "cars": 32,
		"lamp_shadows": 22, "lamp_light": 75, "soft": 1, "sun_soft": 1, "atlas": 4096, "sun": 2048, "trees": 45.0, "lawn": 32.0,
		"sun_reach": 70, "sun_parts": DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS, "plain_cars": true},
	{"name": "Deck, smooth", "scale": 0.59, "gi": false, "fog": false, "ssr": 0, "ssao": false, "people": 28, "cars": 28,
		"lamp_shadows": 14, "lamp_light": 60, "soft": 0, "sun_soft": 0, "atlas": 2048, "sun": 2048, "trees": 32.0, "lawn": 24.0,
		"sun_reach": 50, "sun_parts": DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS, "plain_cars": true},
	{"name": "Deck, fastest", "scale": 0.5, "gi": false, "fog": false, "ssr": 0, "ssao": false, "people": 20, "cars": 22,
		"lamp_shadows": 0, "lamp_light": 45, "soft": 0, "sun_soft": 0, "atlas": 2048, "sun": 1024, "trees": 0.0, "lawn": 14.0,
		"sun_reach": 35, "sun_parts": DirectionalLight3D.SHADOW_ORTHOGONAL, "plain_cars": true},
]


static func levels() -> Array:
	return DECK if Deck.here() else COMPUTER


static func level(which: int) -> Dictionary:
	return levels()[which].merged(FULL)


## The level that the player or the speed test chose before, or -1.
static func remembered() -> int:
	var saved := ConfigFile.new()
	if saved.load(SETTINGS) != OK:
		return -1
	var name: String = saved.get_value("graphics", "level", "")
	return levels().find_custom(func(l: Dictionary) -> bool: return l.name == name)


static func remember(which: int) -> void:
	var saved := ConfigFile.new()
	saved.set_value("graphics", "level", levels()[which].name)
	saved.save(SETTINGS)


## Puts a level into effect, apart from the cars and people, who are main.gd's.
static func apply(which: int, screen: Viewport, environment: Environment, sun: DirectionalLight3D) -> Dictionary:
	var l := level(which)
	screen.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR2
	screen.scaling_3d_scale = l.scale
	screen.positional_shadow_atlas_size = l.atlas
	environment.sdfgi_enabled = l.gi
	environment.volumetric_fog_enabled = l.fog
	environment.ssr_enabled = l.ssr > 0
	environment.ssr_max_steps = maxi(l.ssr, 1)
	environment.ssao_enabled = l.ssao
	sun.directional_shadow_max_distance = l.sun_reach
	sun.directional_shadow_mode = l.sun_parts
	RenderingServer.directional_shadow_atlas_set_size(l.sun, true)
	RenderingServer.directional_soft_shadow_filter_set_quality(l.sun_soft)
	RenderingServer.positional_soft_shadow_filter_set_quality(l.soft)
	return l
