class_name PauseUI
extends Control
## The pause menu. Solo, the world waits behind it; in co-op it does not.

const ITEMS := ["RESUME", "OPTIONS", "CONTROLS", "LEAVE TO MENU", "QUIT GAME"]
const NOTES := ["", "", "", "Ends the run", "Ends the run"]

var game: Game
var choice := 0
var _mouse := Vector2.ZERO

func _ready() -> void:
	visible = false

func open() -> void:
	choice = 0
	_mouse = MenuRows.pointer

## Is this the screen that listens to the keyboard right now?
func active() -> bool:
	return game.paused and game.state == Game.State.PLAY and game.options.page == OptionsUI.Page.NONE

func _process(_dt: float) -> void:
	visible = active()
	if not visible:
		return
	if MenuRows.pointer != _mouse:
		_mouse = MenuRows.pointer
		for i in ITEMS.size():
			if _row(i).has_point(_mouse) and i != choice:
				_move_to(i)
	queue_redraw()

func _row(i: int) -> Rect2:
	return Rect2(maxf(40.0, size.x * 0.055), size.y * 0.36 + i * 52, 330, 46)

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
			if _row(i).has_point(MenuRows.pointer):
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
	var x := _row(0).position.x
	MenuRows.door(self, size, x, 640.0, 0.5)
	Style.stencil(self, Vector2(x, size.y * 0.2), "PAUSED" if not game.co_op() else "MENU", 58, Style.BONE, Color(0.2, 0.2, 0.19))
	if game.co_op():
		MenuRows.words(self, Vector2(x + 3, size.y * 0.2 + 36), "NOT PAUSED", 18, MenuRows.AMBER)
	else:
		var left := "Main lock open" if game.escaping else "Panels  %d" % game.panels_left
		MenuRows.words(self, Vector2(x + 3, size.y * 0.2 + 36), "%s     %d:%02d" % [left, int(game.run_time) / 60, int(game.run_time) % 60], 18, MenuRows.PALE, Style.DIAL)
	for i in ITEMS.size():
		var note: String = NOTES[i]
		if note != "" and game.co_op():
			note = "Ends the run for everyone" if multiplayer.is_server() else "The others stay in"
		MenuRows.row(self, _row(i), ITEMS[i], i == choice, note)
	MenuRows.words(self, Vector2(x, size.y - 46), "Arrows or mouse to choose     [Enter] select     [Esc] resume", 14)
