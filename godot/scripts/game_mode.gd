class_name GameMode
extends Node3D
## One way to play that brings a vehicle and rules of its own, such as the ambulance. Those there are, are listed in
## StartMenu.CARS with their script. `main` moves the traffic and the people, and asks this for everything else.
## The two police games came first and live in `main`, `chase` and `pursuit`.
##
## An extension makes its `vehicle` in _init, and changes whichever of the functions below it needs. The vehicle is
## added to the scene, shown and hidden by `main`.

enum Tone { PLAIN, GOOD, BAD }

const PLAN_EVERY := 1.5 # seconds between working out the way again
const ON_THE_WAY := 25.0 # metres: this near to a point of the way, it counts as passed

var main: Node3D
var vehicle: DrivenCar
var way := PackedVector2Array() # drawn on the small map; see `guide`
var _to := Vector2.INF
var _plan_in := 0.0


## The player is at the start with a mended vehicle, for the first time or because they asked to go back there.
func begin() -> void:
	pass


## The player asked for something new to do, with N or B.
func again() -> void:
	begin()


## The player chose another game.
func leave() -> void:
	pass


## Where to start: {at, heading}. By default the area that the player chose.
func spot(area: int) -> Dictionary:
	return Areas.spot(main.street, area)


## Before the vehicle moves, for one step of the physics.
func before_step(_dt: float) -> void:
	pass


## After the vehicle, the traffic and the people have moved.
func step(_dt: float) -> void:
	pass


## Once for each picture.
func frame(_dt: float) -> void:
	pass


## Takes the camera over. Returns whether it did. `ahead` is what to add, in seconds, to the last step's places.
func film(_camera: Camera3D, _dt: float, _ahead: float) -> bool:
	return false


## Whether most of the display is out of the way, for a film.
func filming() -> bool:
	return false


## A key or a gamepad's button, before the game acts on it. Returns whether it was used.
func take_input(_event: InputEvent) -> bool:
	return false


## Things in the road that everyday cars must stop for.
func obstacles() -> Array[CarState]:
	return []


## Whether the music is that of a chase. When it stops, `tone` says which ending is played.
func urgent() -> bool:
	return false


## The line at the top of the screen, and whether it is good or bad news.
func message() -> String:
	return ""


func tone() -> Tone:
	return Tone.PLAIN


## Up to two bars under it: [[name, how full from 0 to 1], ...].
func bars() -> Array[Array]:
	return []


## Dots on the small map: [[place, colour], ...]. Those too far off are held at its edge.
func marks() -> Array[Array]:
	return []


## The keys to list, from those for the police car.
func keys(words: String) -> String:
	return words


## Shows the way to a place on the small map, by the streets. Call it at each step for as long as it is wanted;
## Vector2.INF takes it away. Returns how many metres it still is, or INF.
func guide(to: Vector2, dt: float) -> float:
	_plan_in -= dt
	if to == Vector2.INF:
		way.clear()
		_to = to
		return INF
	var at := vehicle.handling.pos
	if to != _to or _plan_in <= 0:
		_plan_in = PLAN_EVERY
		_to = to
		var routes: Routes = main.routes()
		way = routes.between(routes.near(at, vehicle.handling.y), routes.near(to, Terrain.ground(to)))
		way.append(to)
		# The nearest point may lie behind.
		while way.size() > 1 and (at.distance_to(way[0]) < 3 or (way[0] - at).dot(way[1] - way[0]) < 0 and at.distance_to(way[0]) < ON_THE_WAY):
			way.remove_at(0)
	var left := at.distance_to(way[0])
	for i in range(1, way.size()):
		left += way[i].distance_to(way[i - 1])
	return left
