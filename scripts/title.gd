class_name Title
extends Control
## The title screen: the way out, seen from the side you are trying to reach.

const TITLE_SIZE := Vector2(1000, 170)
## What is on the plates. Three of the first ones open a sheet of their own, and PLAY goes on
## from MODE to LEVEL, and from there to WANTS or CUSTOM if there is anything left to choose.
enum Sheet { MAIN, LEVEL, TUTORIAL, CO_OP, MODE, WANTS, CUSTOM }
const ITEMS := ["PLAY", "TUTORIAL", "CO-OP", "ACHIEVEMENTS", "CUSTOMISE", "OPTIONS", "CONTROLS", "QUIT"]
const NOTES := ["One person", "Induction", "Up to eight, anywhere", "Your record", "Who you are", "", "", ""]
const MODES := ["ESCAPE", "CONTRACTED", "PRACTICE"] ## as in Game.Mode
const MODE_NOTES := ["Just get out", "Get out with more", "Nothing counts"]
const WANTS := ["VALUABLES", "CONTRACTS", "CHALLENGES"] ## as in Game.WANTS, and in that order
const WANT_NOTES := ["Something to steal", "A job to pick", "A rule to keep"]
const START := "START"
const CHANGE := "CHANGE" ## the custom building
const LESSONS := ["BASIC", "ADVANCED"]
const LESSON_NOTES := ["Start here", "The rest of the site"]
const WAYS := ["HOST", "JOIN"]
const WAY_NOTES := ["Hand out a code", "Type in a code"]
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
var sheet := Sheet.MAIN
var _last := 0 ## the plate that led to the latest run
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
	var want := game.state in [Game.State.MENU, Game.State.LOBBY, Game.State.BRIEF]
	visible = want
	if want == (backdrop != null):
		return
	if not want:
		_last = ITEMS.find("TUTORIAL" if game.tutorial else ("CO-OP" if game.together else "PLAY"))
		backdrop.queue_free()
		backdrop = null
		outside = null
		guest = null
		music.stop()
		return
	age = 0.0
	sheet = Sheet.MAIN
	choice = _last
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
			if _row(i).has_point(_mouse) and i != choice and not covered() and not game.address.visible and game.state == Game.State.MENU:
				_move_to(i)
	queue_redraw()

func _row(i: int) -> Rect2:
	return Rect2(MenuRows.left(size), floorf(size.y * 0.45) + i * (ROW.y + Style.GAP), ROW.x, ROW.y)

## What the rows say at the moment, and what is on the tape beside them.
func items() -> Array:
	match sheet:
		Sheet.MODE: return MODES + [BACK]
		Sheet.LEVEL: return Levels.NAMES + [Levels.name_of(Levels.CUSTOM), BACK]
		Sheet.WANTS: return WANTS + ([CHANGE] if game.level == Levels.CUSTOM else []) + [START, BACK]
		Sheet.CUSTOM: return [START, CHANGE, BACK]
		Sheet.TUTORIAL: return LESSONS + [BACK]
		Sheet.CO_OP: return WAYS + [BACK]
	return ITEMS

func notes() -> Array:
	match sheet:
		Sheet.MAIN: return NOTES
		Sheet.TUTORIAL: return LESSON_NOTES + [""]
		Sheet.CO_OP: return WAY_NOTES + [""]
		Sheet.MODE: return MODE_NOTES + [""]
		Sheet.WANTS: return WANT_NOTES + (["Your building"] if game.level == Levels.CUSTOM else []) + ["", ""]
		Sheet.CUSTOM: return ["", "Your building", ""]
	return range(Levels.CUSTOM + 1).map(func(i: int) -> String:
		var best := best_of(game, i, false)
		return Levels.note_of(i) + ("     best " + Levels.clock(best) if best > 0.0 else "")) + [""]

## The best time to show beside a level; 0 if there is none, or if it would not count.
static func best_of(g: Game, level: int, together: bool) -> float:
	return 0.0 if g.mode == Game.Mode.PRACTICE or level >= Levels.ALL.size() else Settings.best_time(level, together)

func open(which: Sheet) -> void:
	sheet = which
	game.menu_note = "" # old news by now
	match which:
		Sheet.MODE: choice = Settings.mode
		Sheet.LEVEL: choice = Settings.level
		Sheet.WANTS, Sheet.CUSTOM: choice = items().find(START) # what was asked for last time will often do
		_: choice = 0

## To the plate that opened this sheet.
func back() -> void:
	if sheet in [Sheet.WANTS, Sheet.CUSTOM]:
		open(Sheet.LEVEL)
		return
	if sheet == Sheet.LEVEL:
		open(Sheet.MODE)
		return
	var from := {Sheet.MODE: "PLAY", Sheet.TUTORIAL: "TUTORIAL", Sheet.CO_OP: "CO-OP"}
	choice = maxi(0, ITEMS.find(from.get(sheet, "PLAY")))
	sheet = Sheet.MAIN

func _move_to(i: int) -> void:
	choice = posmod(i, items().size())
	MenuRows.tick(self)

## The options, or the achievements, are open in front of it.
func covered() -> bool:
	return game.options.page != OptionsUI.Page.NONE or game.feats.visible or game.custom_ui.visible or game.customise.visible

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
	elif game.address.visible: # the keys are for the code
		return
	elif sheet != Sheet.MAIN and e.is_action_pressed("pause"):
		get_viewport().set_input_as_handled()
		MenuRows.tick(self)
		back()
	elif MenuRows.enter(e):
		get_viewport().set_input_as_handled()
		choose()
	elif MenuRows.way(e).y != 0:
		get_viewport().set_input_as_handled()
		_move_to(choice + MenuRows.way(e).y)
	elif MenuRows.way(e).x != 0 and _switch(choice):
		get_viewport().set_input_as_handled()
		if game.wants[_switch(choice)] != (MenuRows.way(e).x > 0):
			flip(_switch(choice))

## Which of the optional objectives this plate switches; "" if it is no switch.
func _switch(i: int) -> String:
	return Game.WANTS.keys()[i] if sheet == Sheet.WANTS and i < WANTS.size() else ""

func flip(id: String) -> void:
	MenuRows.tick(self, "key")
	var to := game.wants.duplicate()
	to[id] = not to[id]
	game.choose_wants(to)

func choose() -> void:
	if _switch(choice):
		flip(_switch(choice))
		return
	MenuRows.tick(self, "key")
	if sheet == Sheet.MODE and choice < MODES.size():
		game.choose_mode(choice)
		open(Sheet.LEVEL)
		return
	if sheet == Sheet.LEVEL and choice <= Levels.CUSTOM:
		_build(choice)
		return
	match items()[choice]:
		BACK: back()
		START: game.start()
		CHANGE: game.custom_ui.open()
		"PLAY": open(Sheet.MODE)
		"TUTORIAL": open(Sheet.TUTORIAL)
		"CO-OP": open(Sheet.CO_OP)
		"BASIC": game.start_tutorial()
		"ADVANCED": game.start_tutorial(true)
		"HOST": game.host_game()
		"JOIN": game.ask_address()
		"ACHIEVEMENTS": game.feats.open()
		"CUSTOMISE": game.customise.open()
		"OPTIONS": game.options.open(OptionsUI.Page.OPTIONS)
		"CONTROLS": game.options.open(OptionsUI.Page.CONTROLS)
		"QUIT": get_tree().quit()

## How hard it is has been chosen: begin, unless there is more to ask.
func _build(how_hard: int) -> void:
	game.choose_level(how_hard)
	if game.mode == Game.Mode.CONTRACTED:
		open(Sheet.WANTS)
	elif how_hard == Levels.CUSTOM:
		open(Sheet.CUSTOM)
	else:
		game.start()
	if how_hard == Levels.CUSTOM:
		game.custom_ui.open()

func _keys() -> String:
	if game.address.visible and Pad.active:
		return Pad.says("D-pad up, down: letter     right: next     left: delete     [C] paste     [Enter] join     [Esc] back")
	return Pad.says("Arrows or mouse to choose     [Enter] select" + ("" if sheet == Sheet.MAIN or game.address.visible else "     [Esc] back"))

func _draw() -> void:
	# Darker on the left, where the words are
	var ink := Color(0.0, 0.005, 0.015)
	var clear := Color(ink, 0.0)
	draw_polygon([Vector2.ZERO, Vector2(size.x * 0.72, 0), Vector2(size.x * 0.52, size.y), Vector2(0, size.y)], [Color(ink, 0.88), clear, clear, Color(ink, 0.92)])
	draw_rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0, clampf(1.0 - age / 1.8, 0.0, 1.0)))
	letters.visible = game.state == Game.State.MENU and not covered()
	if game.state != Game.State.MENU:
		draw_rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0, 0.6)) # the lobby, or the briefing, is drawn over this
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
			if _switch(i):
				MenuRows.switch(self, r, game.wants[_switch(i)], i == choice)
	MenuRows.words(self, Vector2(left, size.y - Style.MARGIN - 4), _keys(), Style.SMALL, MenuRows.PALE)
	draw_string(Style.DIAL, Vector2(size.x - Style.MARGIN - 200, size.y - Style.MARGIN - 4), "v" + Reach.VERSION, HORIZONTAL_ALIGNMENT_RIGHT, 200, Style.SMALL, MenuRows.PALE)
	if game.menu_note != "":
		Style.tape(self, Vector2(left + ROW.x + Style.ASIDE, _row(items().size() - 1).position.y + 3), game.menu_note, 16)
	if game.address.visible:
		var r := game.address.get_rect()
		var near := game.reach.nearby
		Style.panel(self, r.grow_individual(Style.PAD, 60, Style.PAD, Style.PAD + 34 + (near.size() * 44 if near else 0)))
		Style.stencil(self, r.position + Vector2(0, -16), "JOIN CO-OP", 26)
		MenuRows.words(self, r.position + Vector2(0, r.size.y + 28), "On this network:" if near else "The host's code, or an address", Style.SMALL, MenuRows.PALE)
		for i in near.size():
			var on := _near(i).has_point(MenuRows.pointer) or i == 0 and game.address.text == ""
			MenuRows.row(self, _near(i), "%d / %d" % [near[i].count, Game.MAX_PLAYERS], on, near[i].ip, 120.0, 18)

## A game found on this network, below the place to type a code.
func _near(i: int) -> Rect2:
	var r := game.address.get_rect()
	return Rect2(r.position.x, r.end.y + 40 + i * 44, r.size.x, 38)
