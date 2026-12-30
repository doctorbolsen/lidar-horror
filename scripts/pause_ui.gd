class_name PauseUI
extends Control
## The pause menu. Solo, the world waits behind it; in co-op it does not.

const ITEMS := ["RESUME", "OPTIONS", "CONTROLS", "LEAVE TO MENU", "QUIT GAME"]
const NOTES := ["", "", "", "This run is lost", "This run is lost"]

var game: Game
var choice := 0
var _mouse := Vector2.ZERO

func _ready() -> void:
	visible = false

func open() -> void:
	choice = 0
	_mouse = get_local_mouse_position()

## Is this the screen that listens to the keyboard right now?
func active() -> bool:
	return game.paused and game.state == Game.State.PLAY and game.options.page == OptionsUI.Page.NONE

func _process(_dt: float) -> void:
	visible = active()
	if not visible:
		return
	if get_local_mouse_position() != _mouse:
		_mouse = get_local_mouse_position()
		for i in ITEMS.size():
			if _row(i).has_point(_mouse) and i != choice:
				_move_to(i)
	queue_redraw()

func _row(i: int) -> Rect2:
	return Rect2(maxf(40.0, size.x * 0.055), size.y * 0.36 + i * 50, 480, 44)

func _move_to(i: int) -> void:
	choice = posmod(i, ITEMS.size())
	MenuRows.tick(self)

func _unhandled_input(e: InputEvent) -> void:
	if not active():
		return
	var d := MenuRows.way(e)
	if MenuRows.click(e):
		get_viewport().set_input_as_handled()
		for i in ITEMS.size():
			if _row(i).has_point(get_local_mouse_position()):
				choice = i
				choose()
				break
	elif MenuRows.enter(e):
		get_viewport().set_input_as_handled()
		choose()
	elif d.y != 0:
		get_viewport().set_input_as_handled()
		_move_to(choice + d.y)

func choose() -> void:
	MenuRows.tick(self, "key")
	match choice:
		0: game.set_paused(false)
		1: game.options.open(OptionsUI.Page.OPTIONS)
		2: game.options.open(OptionsUI.Page.CONTROLS)
		3: game.to_menu()
		4: get_tree().quit()

func _draw() -> void:
	MenuRows.shade(self, size, 0.95, 0.55)
	var x := _row(0).position.x + 6
	MenuRows.words(self, Vector2(x, size.y * 0.2), "PAUSED" if not game.co_op() else "MENU", 44, Color.WHITE)
	if game.co_op():
		MenuRows.words(self, Vector2(x, size.y * 0.2 + 34), "The game is still running, and you are standing in it.", 18, Color(1.0, 0.75, 0.4))
	else:
		var left := "Get to the exit" if game.escaping else "Panels left: %d" % game.panels_left
		MenuRows.words(self, Vector2(x, size.y * 0.2 + 34), "%s     %d:%02d" % [left, int(game.run_time) / 60, int(game.run_time) % 60], 18, MenuRows.PALE)
	for i in ITEMS.size():
		var note: String = NOTES[i]
		if note != "" and game.co_op():
			note = "Ends the run for everyone" if multiplayer.is_server() else "The others play on without you"
		MenuRows.row(self, _row(i), ITEMS[i], i == choice, note, 1.0, 270.0)
	MenuRows.words(self, Vector2(x, size.y - 34), "Arrows or mouse to choose     [Enter] select     [Esc] resume", 14)
