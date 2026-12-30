class_name LockSign
extends Node3D
## A worn plate hung in front of the way out, with a lamp for every panel that
## still holds it. It is all anybody is told about what to do.

const LIT := Color(0.8, 0.07, 0.04)

var game: Game
var lamps: Array[StandardMaterial3D] = []
var words := Label3D.new()

func _ready() -> void:
	var k := Kit.new()
	k.box(Vector3.ZERO, Vector3(1.7, 0.34, 0.04), Looks.paint(Color(0.12, 0.12, 0.115), 0.7), false, Basis(), 0.006)
	for x: float in [-0.7, 0.7]: # hung from the ceiling
		k.pipe(Vector3(x, 0.17, 0), Vector3(x, 0.4, 0), 0.008, Looks.paint(Color(0.3, 0.3, 0.29), 0.6, 0.6))
	var plate := MeshInstance3D.new()
	plate.mesh = k.mesh()
	add_child(plate)
	words.text = "EXIT HELD BY LOCKDOWN PANELS"
	words.font = Style.HEAD
	words.font_size = 48
	words.pixel_size = 0.0019
	words.modulate = Color(0.36, 0.34, 0.30) # enough to read close to, not to see by
	words.outline_size = 0
	words.position = Vector3(0, 0.07, 0.023)
	add_child(words)
	var n := game.facility.panels.size()
	for i in n:
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		lamps.append(m)
		Props.mesh(self, Vector3((i - (n - 1) / 2.0) * 0.16, -0.08, 0.025), Vector3(0.07, 0.07, 0.02), m)
	show_left(n)

func show_left(n: int) -> void:
	for i in lamps.size():
		lamps[i].albedo_color = LIT if i < n else Color(0.02, 0.02, 0.02)
	words.visible = n > 0
