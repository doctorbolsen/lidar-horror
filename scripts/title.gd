class_name Title
extends Control
## The title screen: the way out, seen from the side you are trying to reach.

const TITLE_SIZE := Vector2(1000, 170)
const ITEMS := ["PLAY", "HOST CO-OP", "JOIN CO-OP", "CONTROLS", "QUIT"]
const NOTES := ["Alone, in a new facility", "Up to four players, on your network", "Enter a friend's address", "", ""]
const CYCLE := 26.0 ## seconds between the lamp failing

var game: Game
var backdrop: Node3D
var outside: Outside
var cam: Camera3D
var guest: EntityBody ## something on the roof
var music: AudioStreamPlayer
var letters := ColorRect.new()
var choice := 0
var controls := false
var age := 0.0
var _mouse := Vector2.ZERO

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	music = Sfx.loop("title", self, -13.0)
	# The words are drawn once off screen, and the shader turns them into dots
	var page := SubViewport.new()
	page.size = Vector2i(TITLE_SIZE)
	page.transparent_bg = true
	page.render_target_update_mode = SubViewport.UPDATE_ONCE
	add_child(page)
	var face := FontVariation.new()
	face.base_font = get_theme_default_font()
	face.variation_embolden = 0.9
	face.spacing_glyph = 9
	var words := Label.new()
	words.text = "LIDAR HORROR"
	words.add_theme_font_override("font", face)
	words.add_theme_font_size_override("font_size", 112)
	words.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	words.size = TITLE_SIZE
	page.add_child(words)
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/title.gdshader")
	mat.set_shader_parameter("words", page.get_texture())
	mat.set_shader_parameter("extent", TITLE_SIZE)
	letters.material = mat
	letters.size = TITLE_SIZE
	letters.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(letters)

## Called every frame, and whenever the state changes.
func sync() -> void:
	var want := game.state in [Game.State.MENU, Game.State.LOBBY]
	visible = want
	if want == (backdrop != null):
		return
	if not want:
		backdrop.queue_free()
		backdrop = null
		outside = null
		guest = null
		music.stop()
		return
	age = 0.0
	choice = 0
	controls = false
	music.play()
	backdrop = Node3D.new()
	game.add_child(backdrop)
	outside = Outside.new()
	outside.title = true
	outside.moon_dir = Vector3(0.70, 0.31, -0.72).normalized()
	backdrop.add_child(outside)
	Outside.hatch(backdrop, Vector3.ZERO)
	var perch := StaticBody3D.new()
	backdrop.add_child(perch)
	perch.position = Vector3(-1.2, 4.66, Outside.TUNNEL + 0.1)
	perch.rotation.y = PI - 0.35
	guest = EntityBody.new()
	perch.add_child(guest)
	guest.setup(perch)
	perch.visible = false
	cam = Camera3D.new()
	cam.fov = 50.0
	backdrop.add_child(cam)
	cam.make_current()

func _process(dt: float) -> void:
	if backdrop == null:
		return
	age += dt
	letters.position = Vector2(maxf(40.0, size.x * 0.055), size.y * 0.10)
	var beat := fmod(age, CYCLE)
	letters.material.set_shader_parameter("age", age)
	letters.material.set_shader_parameter("glitch", 1.0 if beat > CYCLE - 1.55 and beat < CYCLE - 1.35 else 0.0)
	# A slow drift, as if somebody were standing there
	cam.position = Vector3(-5.2 + 0.5 * sin(age * 0.11), 1.75 + 0.12 * sin(age * 0.17), 17.5 + 0.6 * sin(age * 0.07))
	cam.look_at(Vector3(-2.6 + 0.2 * sin(age * 0.09), 3.35, 4.0))
	# The lamp fails now and then. The second time it comes back, look at the roof.
	var level := 1.0 + 0.05 * sin(age * 31.0)
	var fail := beat - (CYCLE - 1.9)
	if fail > 0.0:
		level = 0.0 if fail < 0.35 or (fail > 0.42 and fail < 0.55) or (fail > 1.05 and fail < 1.5) else 1.0
		if fail < dt or (fail > 1.05 and fail < 1.05 + dt):
			Sfx.play("flicker", -16.0)
	outside.lamp.light_energy = 2.2 * level
	(guest.get_parent() as Node3D).visible = fail > 0.36 and fail < 1.1
	if fail > 0.36 and fail < 1.1:
		guest.walk(0.0, dt, false, false)
	# Choosing by mouse
	if get_local_mouse_position() != _mouse:
		_mouse = get_local_mouse_position()
		for i in ITEMS.size():
			if _row(i).has_point(_mouse) and i != choice and not controls and game.state == Game.State.MENU:
				_move_to(i)
	queue_redraw()

func _row(i: int) -> Rect2:
	return Rect2(Vector2(maxf(40.0, size.x * 0.055), size.y * 0.47 + i * 50), Vector2(380, 44))

func _move_to(i: int) -> void:
	choice = posmod(i, ITEMS.size())
	Sfx.play("tick", -16.0, 0.8)

func _unhandled_input(e: InputEvent) -> void:
	if game.state != Game.State.MENU or backdrop == null:
		return
	var click: bool = e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT
	if controls:
		if click or (e is InputEventKey and e.pressed and not e.echo and e.keycode in [KEY_ESCAPE, KEY_ENTER, KEY_KP_ENTER, KEY_SPACE]):
			controls = false
			get_viewport().set_input_as_handled()
	elif click and _row(choice).has_point(_mouse):
		get_viewport().set_input_as_handled()
		choose()
	elif e is InputEventKey and e.pressed:
		if e.is_action_pressed("forward"):
			_move_to(choice - 1)
		elif e.is_action_pressed("back"):
			_move_to(choice + 1)
		elif not e.echo and e.keycode in [KEY_ENTER, KEY_KP_ENTER, KEY_SPACE]:
			get_viewport().set_input_as_handled()
			choose()

func choose() -> void:
	Sfx.play("key", -8.0)
	match choice:
		0: game.start()
		1: game.host_game()
		2: game.ask_address()
		3: controls = true
		4: get_tree().quit()

func _draw() -> void:
	var font := get_theme_default_font()
	# Darker on the left, where the words are
	var ink := Color(0.0, 0.005, 0.015)
	var clear := Color(ink, 0.0)
	draw_polygon([Vector2.ZERO, Vector2(size.x * 0.72, 0), Vector2(size.x * 0.52, size.y), Vector2(0, size.y)], [Color(ink, 0.88), clear, clear, Color(ink, 0.92)])
	draw_rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0, clampf(1.0 - age / 1.8, 0.0, 1.0)))
	letters.visible = game.state == Game.State.MENU and not controls
	if game.state != Game.State.MENU:
		draw_rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0, 0.6)) # the lobby is drawn over this
		return
	if controls:
		draw_rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0, 0.72))
		return
	var soft := clampf(age - 1.2, 0.0, 1.0)
	var left := _row(0).position.x
	draw_string(font, Vector2(left + 6, size.y * 0.10 + 190), "It is blind.  When it clicks, keep still.", HORIZONTAL_ALIGNMENT_LEFT, -1, 19, Color(0.68, 0.76, 0.86, soft))
	for i in ITEMS.size():
		var r := _row(i)
		var on := i == choice
		if on:
			draw_polygon([r.position, r.position + Vector2(r.size.x, 0), r.end, r.position + Vector2(0, r.size.y)], [Color(0.75, 0.1, 0.07, 0.42 * soft), Color(0.75, 0.1, 0.07, 0), Color(0.75, 0.1, 0.07, 0), Color(0.75, 0.1, 0.07, 0.42 * soft)])
			draw_rect(Rect2(r.position, Vector2(4, r.size.y)), Color(1.0, 0.28, 0.2, soft))
			draw_string(font, r.position + Vector2(230, 29), NOTES[i], HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color(0.75, 0.8, 0.88, 0.85 * soft))
		draw_string(font, r.position + Vector2(20 if on else 12, 32), ITEMS[i], HORIZONTAL_ALIGNMENT_LEFT, -1, 26, Color(1, 1, 1, soft) if on else Color(0.62, 0.69, 0.78, soft))
	draw_string(font, Vector2(left + 6, size.y - 34), "[W] [S] or mouse to choose     [Enter] select", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(0.5, 0.56, 0.64, soft))
	if game.menu_note != "":
		draw_string(font, Vector2(left + 6, size.y - 62), game.menu_note, HORIZONTAL_ALIGNMENT_LEFT, -1, 17, Color(1.0, 0.75, 0.4))
