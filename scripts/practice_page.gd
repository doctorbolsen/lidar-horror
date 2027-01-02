class_name PracticePage
extends Control
## The switches of practice as a page behind the pause menu, for whoever has no function
## keys: a controller, or a laptop that wants them for itself. Guests can only look.

const ROW := Vector2(420, 31)
const TOP := MenuRows.HEAD_TALL + 14.0
const KEYS := 266.0 ## where the key cap goes on a plate
const SET := 326.0 ## and the breaker

var game: Game
var shown := false
var choice := 0
var _mouse := Vector2.ZERO

func _ready() -> void:
	visible = false

func open() -> void:
	shown = true
	choice = 0
	_mouse = MenuRows.pointer

func close() -> void:
	shown = false
	visible = false

func active() -> bool:
	return shown and game.paused and game.state == Game.State.PLAY and game.practice.active()

## The nine switches, the strip on the screen, and the way back.
func rows() -> int:
	return Practice.NAMES.size() + 2

func _process(_dt: float) -> void:
	visible = active()
	if not visible:
		shown = false
		return
	if MenuRows.pointer != _mouse:
		_mouse = MenuRows.pointer
		for i in rows():
			if _row(i).has_point(_mouse) and i != choice:
				_move_to(i)
	queue_redraw()

func _sheet() -> Rect2:
	return MenuRows.sheet(size, MenuRows.left(size), Vector2(ROW.x, TOP + rows() * (ROW.y + Style.GAP) + 12 + Style.LINE))

func _row(i: int) -> Rect2:
	return Rect2(_sheet().position + Vector2(Style.PAD, Style.PAD + TOP + i * (ROW.y + Style.GAP)), ROW)

func _move_to(i: int) -> void:
	choice = posmod(i, rows())
	MenuRows.tick(self)

func _unhandled_input(e: InputEvent) -> void:
	if not active() or not (e is InputEventKey or e is InputEventMouseButton):
		return
	if e is InputEventKey and (e.keycode in Practice.KEYS or e.keycode == Practice.FOLD):
		return # those do what they always do
	get_viewport().set_input_as_handled()
	var d := MenuRows.way(e)
	if e.is_action_pressed("pause"):
		MenuRows.tick(self, "key")
		close()
	elif MenuRows.click(e):
		for i in rows():
			if _row(i).has_point(MenuRows.pointer):
				choice = i
				choose()
				break
	elif MenuRows.enter(e) or d.x != 0 and choice < rows() - 1:
		choose()
	elif d.y != 0:
		_move_to(choice + d.y)

func choose() -> void:
	if choice == rows() - 1:
		MenuRows.tick(self, "key")
		close()
	else:
		game.practice.key(Practice.FOLD if choice == rows() - 2 else Practice.KEYS[choice])

func _draw() -> void:
	var on := _sheet()
	MenuRows.door(self, size, on, "PRACTICE", 0.5)
	var host := multiplayer.is_server()
	for i in rows():
		var r := _row(i)
		var lit := i == choice
		var last := i == rows() - 1
		MenuRows.row(self, r, "BACK" if last else "KEYS ON SCREEN" if i == rows() - 2 else Practice.NAMES[i], lit, "", -1.0, 18)
		if last:
			continue
		var mine := host or i == rows() - 2
		if not Pad.active and mine:
			Style.keycap(self, r.position + Vector2(KEYS, 4), "F%d" % (i + 1), 24.0, 14)
		Style.breaker(self, Rect2(r.position + Vector2(SET, (r.size.y - 24) / 2), Vector2(84, 24)), not game.practice.folded if i == rows() - 2 else game.practice.is_on(i), lit and mine)
	MenuRows.foot(self, on, ["Arrows or mouse to choose     [Enter] switch     [Esc] back" if host else "The host's switches count for everybody     [Esc] back"])
