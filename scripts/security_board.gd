class_name SecurityBoard
extends StaticBody3D
## A control desk against an office wall: monitors, switches and dead cables.
var speakers: Array[Speaker] = []
var doors: Array[BlastDoor] = [] ## empty on boards without door control
var lamps: Array[StandardMaterial3D] = []
var screens_lit: Array[Node3D] = []
var powered := true

func _ready() -> void:
	add_to_group("interactable")
	var steel := Looks.metal(Color(0.26, 0.29, 0.29))
	var dark := Looks.metal(Color(0.09, 0.1, 0.1))
	var k := Kit.new()
	var number := absi(int(global_position.x * 7.0 + global_position.z * 13.0))
	k.box(Vector3(0, 0.1, 0), Vector3(1.9, 1.15, 0.16), steel, true) # back plate
	k.box(Vector3(0, -0.52, 0.26), Vector3(1.9, 0.10, 0.62), steel, true) # desk
	for x: float in [-0.88, 0.88]:
		k.box(Vector3(x, -0.98, 0.24), Vector3(0.08, 0.84, 0.5), steel, true)
	k.box(Vector3(-0.45, -0.95, 0.2), Vector3(0.6, 0.78, 0.42), dark, true) # cabinet
	# Monitors: one wide, two small, each in a hood
	var screens := [[Vector3(-0.38, 0.22, 0.16), Vector2(0.78, 0.56)], [Vector3(0.36, 0.34, 0.16), Vector2(0.44, 0.34)], [Vector3(0.36, -0.08, 0.16), Vector2(0.44, 0.34)]]
	for i in screens.size():
		var at: Vector3 = screens[i][0]
		var s: Vector2 = screens[i][1]
		k.box(at, Vector3(s.x + 0.07, s.y + 0.07, 0.2), dark, true)
		k.box(at + Vector3(0, s.y / 2 + 0.045, 0.13), Vector3(s.x + 0.07, 0.02, 0.1), dark)
		var glass := ShaderMaterial.new()
		glass.shader = load("res://shaders/crt.gdshader")
		glass.set_shader_parameter("seed", float(number % 97 + i * 31))
		if i == 2:
			glass.set_shader_parameter("ink", Color(0.8, 0.5, 0.15))
			glass.set_shader_parameter("alarm", 1.0)
		screens_lit.append(Props.mesh(self, at + Vector3(0, 0, 0.105), Vector3(s.x, s.y, 0.004), glass))
	# Speaker grille and a strip of status lamps
	for i in 6:
		k.box(Vector3(0.78, 0.5 - i * 0.045, 0.085), Vector3(0.2, 0.014, 0.02), dark)
	for i in 8:
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		lamps.append(m)
		Props.mesh(self, Vector3(0.71 + (i % 4) * 0.05, 0.12 - (i / 4) * 0.06, 0.085), Vector3(0.022, 0.022, 0.02), m)
	# Keys, two big switches and a handset on the desk
	for row in 4:
		for col in 12:
			if (row * 12 + col + number) % 11 != 0: # a few keys are missing
				k.box(Vector3(-0.68 + col * 0.05, -0.455, 0.30 + row * 0.05), Vector3(0.038, 0.022, 0.038), dark if (row + col) % 5 else steel)
	for i in 5:
		k.box(Vector3(0.12 + i * 0.09, -0.44, 0.22), Vector3(0.05, 0.06, 0.05), steel)
		k.box(Vector3(0.12 + i * 0.09, -0.40, 0.22 + 0.015 * (i % 2)), Vector3(0.014, 0.07, 0.014), dark)
	k.box(Vector3(0.7, -0.44, 0.34), Vector3(0.09, 0.05, 0.26), dark)
	# Cables up into the ceiling
	for x: float in [-0.7, -0.62, 0.55]:
		k.box(Vector3(x, 1.12, 0.02), Vector3(0.035, 0.95, 0.035), dark)
	for x: float in [-0.91, 0.91]: # bolts down both sides
		for i in 5:
			k.cyl(Vector3(x, -0.36 + i * 0.24, 0.085), 0.014, 0.02, steel, false, Basis(Vector3.RIGHT, PI / 2), -1.0, 6)
	k.box(Vector3(-0.45, -0.93, 0.415), Vector3(0.5, 0.62, 0.012), steel) # cabinet door
	for i in 6:
		k.box(Vector3(-0.45, -1.12 + i * 0.03, 0.424), Vector3(0.34, 0.012, 0.012), dark, false, Basis(), 0.002)
	k.box(Vector3(0, -0.52, 0.575), Vector3(1.9, 0.06, 0.012), Looks.metal(Color(0.30, 0.21, 0.05), -100.0, 0.0))
	Kit.fit(self, k.mesh(), k.solids)

func _process(_dt: float) -> void:
	# The lockdown has put everything out but one
	for i in lamps.size():
		var on := powered and i == 0 and Time.get_ticks_msec() % 3000 < 400
		var col := Color(0.5, 0.06, 0.03) if i % 3 == 0 else Color(0.08, 0.4, 0.3)
		lamps[i].albedo_color = col if on else col * 0.12

func power(on: bool) -> void:
	powered = on
	for s in screens_lit:
		s.visible = on

func prompt() -> String:
	return "[%s] Use" % Settings.key("interact")

func interact(game: Game) -> void:
	game.open_board(self)
