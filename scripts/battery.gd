class_name Battery
extends StaticBody3D
var index := 0

func _ready() -> void:
	add_to_group("interactable")
	Furniture.dress(self, "battery")

func prompt() -> String:
	return "[%s] Take battery" % Settings.key("interact")

func interact(game: Game) -> void:
	game.request_battery(index)
