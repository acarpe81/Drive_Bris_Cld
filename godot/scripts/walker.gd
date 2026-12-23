class_name Walker
extends CarState
## One person on foot. A CarState too, so that the traffic can see and stop for them.

enum Doing { WALKING, STANDING, WAITING, CROSSING, DODGING, SHAKEN, FALLING, LYING, RISING }

var who := 0 # in people.json
var seed := 0
var doing := Doing.WALKING
var lasting := 0.0 # seconds spent doing it
var until := 0.0 # seconds to go on doing it
var pace := 1.0 # a little faster or slower than others
var speed := 0.0
var from := 0 # the points of the pavement they walk between
var to := 0
var side := 0.0 # how far to the right of the middle they like to walk, -1 to 1
var look := 0.0 # the heading they turn to while standing
var pose := "idle" # how they stand
var phone := false
var nerve := 0.25 # seconds before they notice a car coming
var alarm := 0.0 # seconds since they could have noticed one
var watched := false # has already stopped to watch this siren go by
var friend: Walker # walks beside this person
var beside := 1.0


func _init() -> void:
	circles = PackedFloat32Array([0])
	half = 0.3


func begin(what: Doing, seconds := INF) -> void:
	doing = what
	lasting = 0
	until = seconds


func on_feet() -> bool:
	return doing < Doing.FALLING


## Whether cars have to look out for them.
func on_road() -> bool:
	return doing == Doing.CROSSING or doing >= Doing.DODGING
