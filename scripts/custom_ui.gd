class_name CustomUI
extends Control
## Where the custom difficulty is put together. Opened from the title and, by the host, from
## the lobby. Changes go through Game.choose_custom, which keeps and shares them.
##
## Every choice is a row of notches: the lit ones are what there is, and those without a hole
## are more than this building has room for.

## The choices, in two columns: where the second begins, and the headings over them.
const ROWS := [["size", "Size"], ["panels", "Panels"], ["offices", "Security offices"], ["bays", "Coolant bays"], ["measured", "Lidar test rooms"], ["silent", "Acoustic rooms"], ["crawl", "Maintenance tunnels"],
	["temper", "Aggression"], ["wits", "Cunning"], ["rain", "Sprinklers"], ["batteries", "Batteries"], ["speakers", "Extra speakers"], ["doors", "Blast doors"]]
const HALF := 7
const ENTITY := 2 ## lines of the second column about it; the others have a heading of their own
const LOAD := 0 ## the first line: take over one of the four buildings
const ROW := Vector2(520, 34)
const HEADING := 32.0
const NOTCHES := 214.0 ## where they begin, along a line
const LONG := 176.0 ## and how far they go
const TALL := 16.0
const PLATE := Vector2(146, 28) ## the names of the four buildings
const PLATES := 250.0

var game: Game
var choice := 0
var dragging := false
## What was asked for. Some of it may not fit for now, and comes back once there is room.
var _asked := {}
var _mouse := Vector2.ZERO

func _ready() -> void:
	visible = false

func open() -> void:
	if not _allowed():
		return
	_asked = game.custom.duplicate()
	choice = 0
	dragging = false
	_mouse = MenuRows.pointer
	visible = true
	queue_redraw()

func close() -> void:
	visible = false
	dragging = false

## Alone, or as the host before a run.
func _allowed() -> bool:
	return game.state == Game.State.MENU or game.state == Game.State.LOBBY and game.multiplayer.is_server() and game.reach.way != Reach.Way.NONE

func rows() -> int:
	return ROWS.size() + 2

## The choice on this line; empty for the first and the last.
func id_of(i: int) -> String:
	return ROWS[i - 1][0] if i > LOAD and i <= ROWS.size() else ""

## Which of the four buildings this is just like, or -1.
func same() -> int:
	return range(Levels.ALL.size()).find_custom(func(l: int) -> bool: return CustomRules.like(l) == game.custom)

func set_value(id: String, v: int) -> void:
	var within := CustomRules.limits(id, game.custom)
	v = clampi(v, within.x, within.y)
	if v == game.custom[id]:
		return
	_asked[id] = v
	game.choose_custom(_asked)
	MenuRows.tick(self)

func load_level(l: int) -> void:
	_asked = CustomRules.like(l)
	game.choose_custom(_asked)
	MenuRows.tick(self)

func _process(_dt: float) -> void:
	if not visible:
		return
	if not _allowed():
		close() # a run has begun, or the lobby is gone
		return
	if MenuRows.pointer != _mouse:
		_mouse = MenuRows.pointer
		if dragging:
			_slide_to(_mouse.x)
		else:
			for i in rows():
				if _row(i).has_point(_mouse) and i != choice:
					_move_to(i)
	queue_redraw()

func _move_to(i: int) -> void:
	choice = posmod(i, rows())
	MenuRows.tick(self)

# --- Where things are ---

func _sheet() -> Rect2:
	var inner := Vector2(ROW.x * 2 + Style.PAD, MenuRows.HEAD_TALL + 10 + (HALF + 2) * (ROW.y + Style.GAP) + HEADING + 2 * Style.LINE + 10)
	return MenuRows.sheet(size, MenuRows.left(size), inner)

func _row(i: int) -> Rect2:
	var pitch := ROW.y + Style.GAP
	var at := _sheet().position + Vector2.ONE * Style.PAD + Vector2(0, MenuRows.HEAD_TALL + 10)
	if i == LOAD:
		return Rect2(at, Vector2(ROW.x * 2 + Style.PAD, ROW.y))
	at.y += pitch + HEADING
	if i > ROWS.size():
		return Rect2(at + Vector2(0, HALF * pitch + 6), Vector2(220, ROW.y))
	if i <= HALF:
		return Rect2(at + Vector2(0, (i - 1) * pitch), ROW)
	var down := i - 1 - HALF
	return Rect2(at + Vector2(ROW.x + Style.PAD, (down + (1 if down >= ENTITY else 0)) * pitch), ROW)

func _plate(l: int) -> Rect2:
	var r := _row(LOAD)
	return Rect2(r.position + Vector2(PLATES + l * (PLATE.x + Style.GAP), (r.size.y - PLATE.y) / 2), PLATE)

func _notches(i: int) -> Rect2:
	var r := _row(i)
	return Rect2(r.position + Vector2(NOTCHES, (r.size.y - TALL) / 2), Vector2(LONG, TALL))

## Is its first value something, and not none of it?
static func _listed(id: String) -> bool:
	return id in ["size", "temper", "wits"]

static func _holes(id: String) -> int:
	return CustomRules.most(id) + (1 if _listed(id) else 0)

func _slide_to(x: float) -> void:
	var id := id_of(choice)
	var n := _notches(choice)
	var at := (x - n.position.x) / n.size.x * _holes(id)
	set_value(id, floori(at) if _listed(id) else ceili(at))

# --- What comes in ---

func _unhandled_input(e: InputEvent) -> void:
	if not visible:
		return
	if e is InputEventMouseButton and not e.pressed:
		dragging = false
	if not (e is InputEventKey or e is InputEventMouseButton):
		return
	get_viewport().set_input_as_handled() # nothing behind this page hears of it
	var d := MenuRows.way(e)
	if e.is_action_pressed("pause"):
		MenuRows.tick(self, "key")
		close()
	elif MenuRows.click(e):
		_mouse = MenuRows.pointer
		for i in rows():
			if not _row(i).has_point(_mouse):
				continue
			choice = i
			if i == LOAD:
				for l in Levels.ALL.size():
					if _plate(l).has_point(_mouse):
						load_level(l)
			elif i == rows() - 1:
				choose()
			elif _notches(i).grow_individual(16, 9, 6, 9).has_point(_mouse):
				dragging = true
				_slide_to(_mouse.x)
			break
	elif MenuRows.enter(e):
		choose()
	elif d.y != 0:
		_move_to(choice + d.y)
	elif d.x != 0:
		_sideways(d.x)

## Enter: one more, and round to the least again.
func choose() -> void:
	var id := id_of(choice)
	if choice == rows() - 1:
		MenuRows.tick(self, "key")
		close()
	elif id == "":
		load_level((same() + 1) % Levels.ALL.size())
	else:
		var within := CustomRules.limits(id, game.custom)
		set_value(id, within.x if game.custom[id] >= within.y else game.custom[id] + 1)

func _sideways(x: int) -> void:
	var id := id_of(choice)
	if choice == LOAD:
		var now := same()
		load_level(clampi(now + x, 0, Levels.ALL.size() - 1) if now >= 0 else (0 if x < 0 else Levels.ALL.size() - 1))
	elif id:
		set_value(id, game.custom[id] + x)

# --- What it looks like ---

## Why there cannot be more of it, if there cannot.
func _note() -> String:
	var id := id_of(choice)
	if id == "" or id == "rain" or game.custom[id] < CustomRules.limits(id, game.custom).y or game.custom[id] >= CustomRules.most(id):
		return ""
	if id == "speakers" and game.custom.offices == 0:
		return "There is no office to switch them from."
	if id in ["speakers", "doors"] and game.custom[id] < CustomRules.MOST[id][game.custom.size]:
		return "An office has %d switches, for speakers and doors together." % CustomRules.KEYS
	return "A building of this size has room for no more."

func _draw() -> void:
	if not visible:
		return
	var on := _sheet()
	MenuRows.door(self, size, on, "CUSTOM")
	var first := _row(LOAD)
	MenuRows.row(self, first, "Start from", choice == LOAD, "", -1.0, 18)
	var like := same()
	for l in Levels.ALL.size():
		var plate := _plate(l)
		Style.plate(self, plate, 0.30 if l == like else 0.9, l, l == like)
		var wide := MenuRows.width(Levels.NAMES[l], 17, Style.HEAD)
		MenuRows.words(self, plate.position + Vector2((plate.size.x - wide) / 2, 20), Levels.NAMES[l], 17, MenuRows.ink(l == like), Style.HEAD)
	for h: Array in [[1, "BUILDING"], [HALF + 1, "ENTITY"], [HALF + ENTITY + 1, "EQUIPMENT"]]:
		MenuRows.words(self, _row(h[0]).position + Vector2(1, -9), h[1], 17, MenuRows.RED, Style.HEAD)
	for i in range(1, ROWS.size() + 1):
		_draw_choice(i)
	var last := _row(rows() - 1)
	MenuRows.row(self, last, "Back", choice == rows() - 1, "", -1.0, 18)
	var note := _note()
	MenuRows.words(self, last.position + Vector2(last.size.x + Style.PAD, 22), note if note else "No achievements and no best times in here.", 16, MenuRows.AMBER if note else MenuRows.PALE)
	MenuRows.foot(self, on, ["Arrows or mouse to choose and change     [Esc] back"])

func _draw_choice(i: int) -> void:
	var r := _row(i)
	var id := id_of(i)
	var lit := i == choice
	MenuRows.row(self, r, ROWS[i - 1][1], lit, "", -1.0, 17)
	var n := _notches(i)
	var holes := _holes(id)
	var extra := 1 if _listed(id) else 0
	var room := CustomRules.limits(id, game.custom).y + extra
	var has: int = game.custom[id] + extra
	var step := n.size.x / holes
	var wide := minf(step - 2.0, 22.0)
	for j in holes:
		var hole := Rect2(n.position + Vector2(j * step + (step - wide) / 2, 0), Vector2(wide, n.size.y))
		if j >= room: # only a scratch where one could have been
			draw_rect(Rect2(hole.get_center() - Vector2(wide / 2, 0.75), Vector2(wide, 1.5)), Color(0.03, 0.03, 0.03, 0.55) if not lit else Color(Style.BONE, 0.25))
			continue
		draw_rect(hole, Color(0.02, 0.02, 0.02))
		var rim := 2.0 if wide > 9.0 else 1.0
		if rim > 1.0:
			Style.bevel(self, hole, true, 1.0)
		if j < has:
			draw_rect(hole.grow(-rim), Style.BLOOD * 1.5 if lit else Color(0.50, 0.11, 0.07))
			draw_rect(Rect2(hole.position + Vector2(rim, rim), Vector2(wide - rim * 2, 2)), Color(1, 0.75, 0.65, 0.35))
	var glass := Rect2(n.end.x + 8, r.position.y + 5, r.end.x - n.end.x - 14, r.size.y - 10)
	draw_rect(glass, Color(0.02, 0.022, 0.02))
	Style.bevel(self, glass, true, 1.0)
	draw_string(Style.DIAL, glass.position + Vector2(0, 18), CustomRules.words(id, game.custom[id]), HORIZONTAL_ALIGNMENT_CENTER, glass.size.x, 17, Style.BONE if lit else MenuRows.PALE * Color(0.85, 0.85, 0.85))
