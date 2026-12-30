class_name Battery
extends StaticBody3D
var index := 0

func _ready() -> void:
	add_to_group("interactable")
	Furniture.dress(self, "battery")

func prompt() -> String:
	return "[E] Take battery"

func interact(game: Game) -> void:
	game.request_battery(index)
