class_name SecurityBoard
extends StaticBody3D
var speakers: Array[Speaker] = []
var doors: Array[BlastDoor] = [] ## empty on boards without door control

func _ready() -> void:
	add_to_group("interactable")
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.35, 0.38, 0.4)
	Props.box(self, Vector3.ZERO, Vector3(1.3, 1.1, 0.2), mat)
	var glow := StandardMaterial3D.new()
	glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glow.albedo_color = Color(0.1, 0.35, 0.3)
	for i in 4:
		Props.mesh(self, Vector3(-0.4 + i * 0.27, 0.2, 0.12), Vector3(0.12, 0.05, 0.03), glow)

func prompt() -> String:
	return "[E] Use speaker board"

func interact(game: Game) -> void:
	game.open_board(self)
