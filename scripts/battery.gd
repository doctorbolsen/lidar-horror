class_name Battery
extends StaticBody3D
var index := 0

func _ready() -> void:
	add_to_group("interactable")
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.2, 0.3, 0.2)
	Props.box(self, Vector3.ZERO, Vector3(0.3, 0.22, 0.18), mat)
	var glow := StandardMaterial3D.new()
	glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glow.albedo_color = Color(0.1, 0.55, 0.15)
	Props.mesh(self, Vector3(0, 0.12, 0), Vector3(0.05, 0.03, 0.05), glow)

func prompt() -> String:
	return "[E] Take battery"

func interact(game: Game) -> void:
	game.request_battery(index)
