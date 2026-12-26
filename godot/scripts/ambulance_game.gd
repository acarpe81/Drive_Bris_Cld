class_name AmbulanceGame
extends GameMode
## The ambulance game. For now it only drives.


func _init() -> void:
	name = "AmbulanceGame"
	vehicle = PoliceCar.new()


func message() -> String:
	return "Ambulance"
