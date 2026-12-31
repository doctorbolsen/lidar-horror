class_name Title
extends Control
## The title screen: the way out, seen from the side you are trying to reach.

const TITLE_SIZE := Vector2(1000, 170)
const ITEMS := ["PLAY", "TUTORIAL", "ADVANCED TUTORIAL", "HOST CO-OP", "JOIN CO-OP", "OPTIONS", "CONTROLS", "QUIT"]
const NOTES := ["One person", "Induction", "The rest of the site", "Up to four, anywhere", "With a code", "", "", ""]
const BACK := "BACK"
const ROW := Vector2(268, 32)
const CYCLE := 26.0 ## seconds between the lamp failing

var game: Game
var backdrop: Node3D
var outside: Outside
var cam: Camera3D
var guest: EntityBody ## something on the roof
var music: AudioStreamPlayer
var letters := ColorRect.new()
var choice := 0
var picking := false ## PLAY was chosen: now for how hard
var age := 0.0
var _mouse := Vector2.ZERO
var _starts: Array[float] = []
var _out := -1 ## the letter that has gone dark
var _out_for := 7.0 ## until that changes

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
	face.base_font = Style.HEAD
	face.spacing_glyph = 10
	var words := Label.new()
	words.text = "DETECTION"
	words.add_theme_font_override("font", face)
	words.add_theme_font_size_override("font_size", 142)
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
	for i in words.text.length() + 1: # where each letter begins, to put one out
		_starts.append((face.get_string_size(words.text.left(i), HORIZONTAL_ALIGNMENT_LEFT, -1, 142).x - 4.0) / TITLE_SIZE.x)
	Style.entry(game.address)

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
	picking = false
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
	if game.warning.visible: # nothing begins until that has been read
		return
	if not music.playing:
		music.play()
	age += dt
	letters.position = Vector2(MenuRows.left(size), size.y * 0.10)
	var beat := fmod(age, CYCLE)
	letters.material.set_shader_parameter("age", age)
	letters.material.set_shader_parameter("glitch", 1.0 if beat > CYCLE - 1.55 and beat < CYCLE - 1.35 else 0.0)
	_out_for -= dt # now and then one letter drops out, and comes back
	if _out_for < 0.0:
		_out = -1 if _out >= 0 else randi() % 9
		_out_for = randf_range(0.25, 1.1) if _out >= 0 else randf_range(6.0, 19.0)
	letters.material.set_shader_parameter("dark", Vector2(_starts[_out], _starts[_out + 1]) if _out >= 0 else Vector2(-1, -1))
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
	if MenuRows.pointer != _mouse:
		_mouse = MenuRows.pointer
		for i in items().size():
			if _row(i).has_point(_mouse) and i != choice and not covered() and game.state == Game.State.MENU:
				_move_to(i)
	queue_redraw()

func _row(i: int) -> Rect2:
	return Rect2(MenuRows.left(size), floorf(size.y * 0.45) + i * (ROW.y + Style.GAP), ROW.x, ROW.y)

## What the rows say at the moment, and what is on the tape beside them.
func items() -> Array:
	return Levels.NAMES + [BACK] if picking else ITEMS

func notes() -> Array:
	if not picking:
		return NOTES
	return range(Levels.NOTES.size()).map(func(i: int) -> String:
		var best := Settings.best_time(i, false)
		return Levels.NOTES[i] + ("     best " + Levels.clock(best) if best > 0.0 else "")) + [""]

func _pick(on: bool) -> void:
	picking = on
	choice = Settings.level if on else 0

func _move_to(i: int) -> void:
	choice = posmod(i, items().size())
	MenuRows.tick(self)

## The options are open in front of it.
func covered() -> bool:
	return game.options.page != OptionsUI.Page.NONE

func _unhandled_input(e: InputEvent) -> void:
	if game.state != Game.State.MENU or backdrop == null or covered():
		return
	if MenuRows.click(e):
		for i in game.reach.nearby.size() if game.address.visible else 0:
			if _near(i).has_point(MenuRows.pointer):
				get_viewport().set_input_as_handled()
				game.join_near(game.reach.nearby[i])
				return
		for i in items().size():
			if _row(i).has_point(MenuRows.pointer) and not game.address.visible:
				get_viewport().set_input_as_handled()
				choice = i
				choose()
				break
	elif picking and e.is_action_pressed("pause"):
		get_viewport().set_input_as_handled()
		_pick(false)
	elif MenuRows.enter(e):
		get_viewport().set_input_as_handled()
		choose()
	elif MenuRows.way(e).y != 0:
		get_viewport().set_input_as_handled()
		_move_to(choice + MenuRows.way(e).y)

func choose() -> void:
	MenuRows.tick(self, "key")
	if picking:
		if choice < Levels.NAMES.size():
			game.choose_level(choice)
			game.start()
		else:
			_pick(false)
		return
	match choice:
		0: _pick(true)
		1: game.start_tutorial()
		2: game.start_tutorial(true)
		3: game.host_game()
		4: game.ask_address()
		5: game.options.open(OptionsUI.Page.OPTIONS)
		6: game.options.open(OptionsUI.Page.CONTROLS)
		7: get_tree().quit()

func _draw() -> void:
	# Darker on the left, where the words are
	var ink := Color(0.0, 0.005, 0.015)
	var clear := Color(ink, 0.0)
	draw_polygon([Vector2.ZERO, Vector2(size.x * 0.72, 0), Vector2(size.x * 0.52, size.y), Vector2(0, size.y)], [Color(ink, 0.88), clear, clear, Color(ink, 0.92)])
	draw_rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0, clampf(1.0 - age / 1.8, 0.0, 1.0)))
	letters.visible = game.state == Game.State.MENU and not covered()
	if game.state != Game.State.MENU:
		draw_rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0, 0.6)) # the lobby is drawn over this
		return
	if covered():
		return
	var left := _row(0).position.x
	for i in 2: # the angle iron they are bolted to
		var last := _row(items().size() - 1).end.y
		Style.plate(self, Rect2(left + 26 + i * (ROW.x - 68), _row(0).position.y - 11, 16, last - _row(0).position.y + 22), 0.34, 8 + i)
	for i in items().size():
		var drop := (age - 0.9 - i * 0.06) / 0.07 # they are slammed on one after another
		if drop > 0.0:
			var r := _row(i)
			r.position.y -= 10.0 * (1.0 - minf(1.0, drop))
			MenuRows.row(self, r, items()[i], i == choice, "" if game.address.visible else notes()[i], -1.0, 21)
	MenuRows.words(self, Vector2(left, size.y - Style.MARGIN - 4), "Arrows or mouse to choose     [Enter] select", Style.SMALL, MenuRows.PALE)
	if game.menu_note != "":
		Style.tape(self, Vector2(left + ROW.x + Style.ASIDE, _row(items().size() - 1).position.y + 3), game.menu_note, 16)
	if game.address.visible:
		var r := game.address.get_rect()
		var near := game.reach.nearby
		Style.panel(self, r.grow_individual(Style.PAD, 60, Style.PAD, Style.PAD + 34 + (near.size() * 44 if near else 0)))
		Style.stencil(self, r.position + Vector2(0, -16), ITEMS[4], 26)
		MenuRows.words(self, r.position + Vector2(0, r.size.y + 28), "On this network:" if near else "The host's code, or an address", Style.SMALL, MenuRows.PALE)
		for i in near.size():
			var on := _near(i).has_point(MenuRows.pointer) or i == 0 and game.address.text == ""
			MenuRows.row(self, _near(i), "%d / %d" % [near[i].count, Game.MAX_PLAYERS], on, near[i].ip, 120.0, 18)

## A game found on this network, below the place to type a code.
func _near(i: int) -> Rect2:
	var r := game.address.get_rect()
	return Rect2(r.position.x, r.end.y + 40 + i * 44, r.size.x, 38)
