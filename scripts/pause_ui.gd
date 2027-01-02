class_name PauseUI
extends Control
## The pause menu. Solo, the world waits behind it; in co-op it does not.

const ITEMS := ["RESUME", "OPTIONS", "CONTROLS", "LEAVE TO MENU", "QUIT GAME"]
const NOTES := ["", "", "", "Ends the run", "Ends the run"]

const ROW := Vector2(260, 36)
const TOP := MenuRows.HEAD_TALL + 40.0 ## the heading and the line under it

var game: Game
var choice := 0
var _mouse := Vector2.ZERO

func _ready() -> void:
	visible = false

func open() -> void:
	choice = 0
	game.practice_page.close()
	_mouse = MenuRows.pointer

## With the switches among them, in practice.
func items() -> Array:
	return ["RESUME", "PRACTICE"] + ITEMS.slice(1) if game.practice.active() else ITEMS

## Is this the screen that listens to the keyboard right now?
func active() -> bool:
	return game.paused and game.state == Game.State.PLAY and game.options.page == OptionsUI.Page.NONE and not game.practice_page.shown

func _process(_dt: float) -> void:
	visible = active()
	if not visible:
		return
	if MenuRows.pointer != _mouse:
		_mouse = MenuRows.pointer
		for i in items().size():
			if _row(i).has_point(_mouse) and i != choice:
				_move_to(i)
	queue_redraw()

func _row(i: int) -> Rect2:
	var on := _sheet()
	return Rect2(on.position + Vector2(Style.PAD, Style.PAD + TOP + i * (ROW.y + Style.GAP)), ROW)

func _sheet() -> Rect2:
	return MenuRows.sheet(size, MenuRows.left(size), Vector2(ROW.x, TOP + items().size() * (ROW.y + Style.GAP) + 12 + Style.LINE * 2))

func _move_to(i: int) -> void:
	choice = posmod(i, items().size())
	MenuRows.tick(self)

func _unhandled_input(e: InputEvent) -> void:
	if not active():
		return
	var d := MenuRows.way(e)
	if MenuRows.click(e):
		get_viewport().set_input_as_handled()
		for i in items().size():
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
	match items()[choice]:
		"RESUME": game.set_paused(false)
		"PRACTICE": game.practice_page.open()
		"OPTIONS": game.options.open(OptionsUI.Page.OPTIONS)
		"CONTROLS": game.options.open(OptionsUI.Page.CONTROLS)
		"LEAVE TO MENU": game.to_menu()
		"QUIT GAME": get_tree().quit()

func _draw() -> void:
	var on := _sheet()
	MenuRows.door(self, size, on, "PAUSED" if not game.co_op() else "MENU", 0.5)
	var under := on.position + Vector2(Style.PAD + 1, Style.PAD + MenuRows.HEAD_TALL + 14)
	if game.co_op():
		MenuRows.words(self, under, "NOT PAUSED", 18, MenuRows.AMBER)
	else:
		var left := "Main lock open" if game.lifted() else "Panels  %d" % game.panels_left
		MenuRows.words(self, under, "%s     %d:%02d" % [left, int(game.run_time) / 60, int(game.run_time) % 60], 18, MenuRows.PALE, Style.DIAL)
	for i in items().size():
		var called: String = items()[i]
		var note: String = NOTES[ITEMS.find(called)] if called in ITEMS else ""
		if note != "" and game.co_op():
			note = "Ends the run for everyone" if multiplayer.is_server() else "The others stay in"
		MenuRows.row(self, _row(i), called, i == choice, note, -1.0, 22, Style.PAD + Style.ASIDE) # past the edge of the sheet
	MenuRows.foot(self, on, ["Arrows or mouse to choose", "[Enter] select     [Esc] resume"])
