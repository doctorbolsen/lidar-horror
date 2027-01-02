class_name FeatsUI
extends Control
## Everything there is to achieve, in two columns, with what you have lit up. Opened from
## the title. It scrolls by whole rows if there are more than fit.

const CELL := Vector2(524, 48)
const PITCH := 54.0
const ICON := 40.0
const TEXT := 58.0 ## where the words begin on a plate
const COLUMNS := 2
const BELOW := 74.0 ## for what the game says about it, and the last row
const BACK := Vector2(160, 28)
const BAR := 8.0 ## the scroll bar

var game: Game
var choice := 0
var top := 0 ## the first row that shows
var _mouse := Vector2.ZERO

func _ready() -> void:
	visible = false

func open() -> void:
	visible = true
	choice = 0
	top = 0
	_mouse = MenuRows.pointer

func close() -> void:
	visible = false

## How many rows there are, and how many of them fit.
static func rows() -> int:
	return ceili(Achievements.ALL.size() / float(COLUMNS))

func shown() -> int:
	return clampi(int((size.y - Style.MARGIN * 2 - Style.PAD * 2 - MenuRows.HEAD_TALL - 14 - BELOW) / PITCH), 1, rows())

func _sheet() -> Rect2:
	return MenuRows.sheet(size, MenuRows.left(size), Vector2(CELL.x * COLUMNS + Style.GAP * 2 + (BAR + Style.GAP if shown() < rows() else 0.0), MenuRows.HEAD_TALL + 14 + shown() * PITCH + BELOW))

func _is_back(i: int) -> bool:
	return i == Achievements.ALL.size()

## Where a plate is; with no size while it is scrolled away.
func _row(i: int) -> Rect2:
	var on := _sheet()
	if _is_back(i):
		return Rect2(Vector2(on.position.x + Style.PAD, on.end.y - Style.PAD - BACK.y + 4), BACK)
	var at := i / COLUMNS - top
	if at < 0 or at >= shown():
		return Rect2()
	return Rect2(on.position + Vector2(Style.PAD + i % COLUMNS * (CELL.x + Style.GAP * 2), Style.PAD + MenuRows.HEAD_TALL + 14 + at * PITCH), CELL)

func _process(_dt: float) -> void:
	if not visible:
		return
	if game.state != Game.State.MENU:
		close()
		return
	if MenuRows.pointer != _mouse:
		_mouse = MenuRows.pointer
		_point()
	queue_redraw()

func _point() -> void:
	for i in Achievements.ALL.size() + 1:
		if _row(i).has_point(_mouse) and i != choice:
			_move_to(i)

func _move_to(i: int) -> void:
	if i == choice:
		return
	choice = i
	if not _is_back(i):
		top = clampi(top, i / COLUMNS - shown() + 1, i / COLUMNS)
	MenuRows.tick(self)

func _step(d: Vector2i) -> void:
	var n := Achievements.ALL.size()
	if d.x != 0:
		var across := choice % COLUMNS + d.x
		if not _is_back(choice) and across >= 0 and across < COLUMNS and choice + d.x < n:
			_move_to(choice + d.x)
	elif _is_back(choice):
		_move_to(0 if d.y > 0 else (rows() - 1) * COLUMNS)
	elif choice + d.y * COLUMNS < 0:
		_move_to(n)
	elif choice / COLUMNS + d.y >= rows():
		_move_to(n)
	else:
		_move_to(mini(choice + d.y * COLUMNS, n - 1))

func _scroll(by: int) -> void:
	top = clampi(top + by, 0, rows() - shown())
	_mouse = MenuRows.pointer
	_point()

func _unhandled_input(e: InputEvent) -> void:
	if not visible or not (e is InputEventKey or e is InputEventMouseButton):
		return
	get_viewport().set_input_as_handled() # nothing behind this page hears of it
	if e is InputEventMouseButton and e.pressed and e.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		_scroll(1 if e.button_index == MOUSE_BUTTON_WHEEL_DOWN else -1)
	elif e.is_action_pressed("pause") or MenuRows.enter(e) and _is_back(choice) or MenuRows.click(e) and _row(Achievements.ALL.size()).has_point(MenuRows.pointer):
		MenuRows.tick(self, "key")
		close()
	elif MenuRows.way(e) != Vector2i.ZERO:
		_step(MenuRows.way(e))

func _draw() -> void:
	var on := _sheet()
	MenuRows.door(self, size, on, "ACHIEVEMENTS")
	var n := Achievements.ALL.size()
	var tally := "%d / %d" % [Feats.count(), n]
	MenuRows.words(self, Vector2(on.end.x - Style.PAD - MenuRows.width(tally, 28, Style.DIAL), on.position.y + Style.PAD + 32), tally, 28, MenuRows.PALE, Style.DIAL)
	for i in n:
		if _row(i).has_area():
			_cell(_row(i), i)
	if shown() < rows():
		var bar := Rect2(on.end.x - Style.PAD - BAR, _row(top * COLUMNS).position.y, BAR, shown() * PITCH - Style.GAP)
		draw_rect(bar, Color(0.02, 0.02, 0.02))
		Style.bevel(self, bar, true, 1.0)
		Style.plate(self, Rect2(bar.position + Vector2(0, bar.size.y * top / rows()), Vector2(BAR, bar.size.y * shown() / rows())), 0.8, 2)
	var back := _row(n)
	if not _is_back(choice):
		var id: String = Achievements.ALL[choice][0]
		var said: String = Achievements.ALL[choice][3]
		if Feats.has(id):
			said += "     " + Time.get_date_string_from_unix_time(Feats.done[id])
		MenuRows.words(self, Vector2(on.position.x + Style.PAD + 2, back.position.y - 13), said, 17, MenuRows.AMBER if Feats.has(id) else MenuRows.PALE)
	MenuRows.row(self, back, "Back", _is_back(choice), "", -1.0, 17)
	MenuRows.words(self, Vector2(back.end.x + Style.PAD, back.end.y - 9), Pad.says("Arrows or mouse to look     [Esc] back"), Style.SMALL, MenuRows.NOTE)

## One that you have is bare steel with its lamp lit. The others are still in the dark.
func _cell(r: Rect2, i: int) -> void:
	var a := Achievements.ALL[i]
	var mine := Feats.has(a[0])
	var lit := i == choice
	Style.plate(self, r, 0.30 if lit else 0.79 if mine else 0.34, i * 5 + 1, lit)
	if lit:
		draw_rect(Rect2(r.position, Vector2(3, r.size.y)), Style.BLOOD * 1.4)
	FeatIcons.well(self, Rect2(r.position + Vector2(8, (r.size.y - ICON) / 2), Vector2.ONE * ICON), a[0], mine)
	var bright := lit or not mine
	Style.stencil(self, r.position + Vector2(TEXT, 21), a[1], 17, (Style.BONE if mine or lit else MenuRows.DIM) if bright else Color(0.03, 0.03, 0.03), Color(0.14, 0.13, 0.12) if bright else Color(0.5, 0.51, 0.52), i)
	if bright:
		MenuRows.words(self, r.position + Vector2(TEXT, 39), a[2], Style.SMALL, MenuRows.PALE if lit else MenuRows.DIM)
	else:
		MenuRows.etched(self, r.position + Vector2(TEXT, 39), a[2], Style.SMALL, false)
	Style.lamp(self, Vector2(r.end.x - 16, r.position.y + 15), 1.0 if mine else 0.0, 4.5, Color(0.25, 0.5, 0.2))
