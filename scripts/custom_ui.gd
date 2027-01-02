class_name CustomUI
extends Control
## Where the custom difficulty is put together. Opened from the title and, by the host, from
## the lobby. Changes go through Game.choose_custom, which keeps and shares them. PLAY on it
## starts the run. Saving what is set, and taking it out again, is PresetUI's.
##
## Every choice is a row of notches: the lit ones are what there is, and those without a hole
## are more than this building has room for.

## The choices, in two columns: where the second begins, and the headings over them.
const ROWS := [["size", "Size"], ["panels", "Panels"], ["offices", "Security offices"], ["bays", "Coolant bays"], ["measured", "Lidar test rooms"], ["silent", "Acoustic rooms"], ["crawl", "Maintenance tunnels"],
	["temper", "Aggression"], ["wits", "Cunning"], ["rain", "Sprinklers"], ["batteries", "Batteries"], ["speakers", "Extra speakers"], ["doors", "Blast doors"]]
const HALF := 7
const ENTITY := 2 ## lines of the second column about it; the others have a heading of their own
const FROM := 0 ## the first line: take over one of the four buildings
const ENDS := ["play", "save", "load", "back"] ## the plates side by side along the bottom
const END_TALL := 44.0
const ROW := Vector2(520, 34)
const HEADING := 32.0
const NOTCHES := 214.0 ## where they begin, along a line
const LONG := 176.0 ## and how far they go
const TALL := 16.0
const PLATE := Vector2(146, 28) ## the names of the four buildings
const PLATES := 250.0
const SHOWN := 192.0 ## the window with the name of the preset

var game: Game
var choice := 0
var dragging := false
var presets := PresetUI.new()
var named := "" ## the preset that was loaded or saved last, whatever was changed since
## What was asked for. Some of it may not fit for now, and comes back once there is room.
var _asked := {}
var _mouse := Vector2.ZERO

func _init() -> void:
	presets.page = self
	add_child(presets)

func _ready() -> void:
	visible = false

func open() -> void:
	if not _allowed():
		return
	_asked = game.custom.duplicate()
	presets.close()
	# What was set last time will often do. From the lobby you come to change something
	choice = lines().find("play") if game.state == Game.State.MENU else FROM
	dragging = false
	_mouse = MenuRows.pointer
	visible = true
	queue_redraw()

func close() -> void:
	visible = false
	presets.close()
	dragging = false

## Alone, or as the host before a run.
func _allowed() -> bool:
	return game.state == Game.State.MENU or game.state == Game.State.LOBBY and game.multiplayer.is_server() and game.reach.way != Reach.Way.NONE

## Everything that can be chosen, from the top down: the optional objectives only if there are any.
func lines() -> Array:
	return [""] + ROWS.map(func(r: Array) -> String: return r[0]) + _wants() + ENDS

func _wants() -> Array:
	return Game.WANTS.keys() if game.mode == Game.Mode.CONTRACTED else []

func rows() -> int:
	return lines().size()

## The choice on this line; empty for all the others.
func id_of(i: int) -> String:
	return ROWS[i - 1][0] if i > FROM and i <= ROWS.size() else ""

## The plates this one is side by side with; empty if it is on a line of its own.
func _band(i: int) -> Array:
	var id: String = lines()[i]
	return ENDS if id in ENDS else _wants() if id in _wants() else []

## Which preset this is, unchanged, or -1.
func kept() -> int:
	var at := PresetUI.find(named)
	if at >= 0 and Settings.presets[at][1] == game.custom:
		return at
	return Settings.presets.find_custom(func(p: Array) -> bool: return p[1] == game.custom)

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
	named = ""
	_asked = CustomRules.like(l)
	game.choose_custom(_asked)
	MenuRows.tick(self)

## Take over one that was saved. What is left to do then is to play it.
func take(preset: Array) -> void:
	named = preset[0]
	_asked = preset[1].duplicate()
	game.choose_custom(_asked)
	choice = lines().find("play")

func play() -> void:
	game.title.by_page = game.state == Game.State.MENU
	close()
	game.start()

func _process(_dt: float) -> void:
	if not visible:
		return
	if not _allowed():
		close() # a run has begun, or the lobby is gone
		return
	if presets.visible:
		_mouse = MenuRows.pointer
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
	var asks := HEADING + ROW.y + Style.GAP if _wants() else 0.0
	var inner := Vector2(ROW.x * 2 + Style.PAD, MenuRows.HEAD_TALL + 10 + (HALF + 1) * (ROW.y + Style.GAP) + HEADING + asks + 8 + END_TALL + 54)
	return MenuRows.sheet(size, MenuRows.left(size), inner)

func _row(i: int) -> Rect2:
	var pitch := ROW.y + Style.GAP
	var at := _sheet().position + Vector2.ONE * Style.PAD + Vector2(0, MenuRows.HEAD_TALL + 10)
	var across := ROW.x * 2 + Style.PAD
	if i == FROM:
		return Rect2(at, Vector2(across, ROW.y))
	at.y += pitch + HEADING
	if i > ROWS.size():
		at.y += HALF * pitch
		var wants := _wants().size()
		var j := i - 1 - ROWS.size()
		if j < wants:
			var wide := (across - Style.GAP * (wants - 1)) / wants
			return Rect2(at + Vector2(j * (wide + Style.GAP), HEADING), Vector2(wide, ROW.y))
		j -= wants
		at.y += 8 + (HEADING + pitch if wants else 0.0)
		if j == 0: # PLAY is as wide as what is above it, and the others share the rest
			return Rect2(at, Vector2(ROW.x, END_TALL))
		var small := (ROW.x - Style.GAP * 2) / 3
		return Rect2(at + Vector2(ROW.x + Style.PAD + (j - 1) * (small + Style.GAP), 0), Vector2(small, END_TALL))
	if i <= HALF:
		return Rect2(at + Vector2(0, (i - 1) * pitch), ROW)
	var down := i - 1 - HALF
	return Rect2(at + Vector2(ROW.x + Style.PAD, (down + (1 if down >= ENTITY else 0)) * pitch), ROW)

func _plate(l: int) -> Rect2:
	var r := _row(FROM)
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
			if i == FROM:
				for l in Levels.ALL.size():
					if _plate(l).has_point(_mouse):
						load_level(l)
			elif id_of(i) == "":
				choose()
			elif _notches(i).grow_individual(16, 9, 6, 9).has_point(_mouse):
				dragging = true
				_slide_to(_mouse.x)
			break
	elif MenuRows.enter(e):
		choose()
	elif d.y != 0:
		_up_or_down(d.y)
	elif d.x != 0:
		_sideways(d.x)

## Plates side by side are one line of it.
func _up_or_down(y: int) -> void:
	var beside := _band(choice)
	if beside:
		choice = lines().find(beside[0 if y < 0 else -1])
	_move_to(choice + y)
	var to := _band(choice)
	if to and y < 0:
		choice = lines().find(to[0])

## Enter: one more, and round to the least again.
func choose() -> void:
	var line: String = lines()[choice]
	if choice == FROM:
		load_level((same() + 1) % Levels.ALL.size())
	elif id_of(choice):
		var within := CustomRules.limits(line, game.custom)
		set_value(line, within.x if game.custom[line] >= within.y else game.custom[line] + 1)
	else:
		MenuRows.tick(self, "key")
		match line:
			"play": play()
			"save": presets.open(PresetUI.Sheet.SAVE)
			"load": presets.open(PresetUI.Sheet.LOAD)
			"back": close()
			_:
				var to := game.wants.duplicate()
				to[line] = not to[line]
				game.choose_wants(to)

func _sideways(x: int) -> void:
	var id := id_of(choice)
	if choice == FROM:
		var now := same()
		load_level(clampi(now + x, 0, Levels.ALL.size() - 1) if now >= 0 else (0 if x < 0 else Levels.ALL.size() - 1))
	elif id:
		set_value(id, game.custom[id] + x)
	else:
		var beside := _band(choice)
		_move_to(lines().find(beside[posmod(beside.find(lines()[choice]) + x, beside.size())]))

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
	var first := _row(FROM)
	MenuRows.row(self, first, "Start from", choice == FROM, "", -1.0, 18)
	var like := same()
	for l in Levels.ALL.size():
		var plate := _plate(l)
		Style.plate(self, plate, 0.30 if l == like else 0.9, l, l == like)
		var wide := MenuRows.width(Levels.NAMES[l], 17, Style.HEAD)
		MenuRows.words(self, plate.position + Vector2((plate.size.x - wide) / 2, 20), Levels.NAMES[l], 17, MenuRows.ink(l == like), Style.HEAD)
	var saved := kept()
	if saved >= 0:
		window(self, Rect2(first.end.x - SHOWN - 6, first.position.y + 5, SHOWN, first.size.y - 10), Settings.presets[saved][0], true)
	for h: Array in [[1, "BUILDING"], [HALF + 1, "ENTITY"], [HALF + ENTITY + 1, "EQUIPMENT"]]:
		MenuRows.words(self, _row(h[0]).position + Vector2(1, -9), h[1], 17, MenuRows.RED, Style.HEAD)
	for i in range(1, ROWS.size() + 1):
		_draw_choice(i)
	var wants := _wants()
	for i in wants.size():
		var at := ROWS.size() + 1 + i
		if i == 0:
			MenuRows.words(self, _row(at).position + Vector2(1, -9), "OBJECTIVES", 17, MenuRows.RED, Style.HEAD)
		MenuRows.row(self, _row(at), Title.WANTS[i].capitalize(), choice == at, "", -1.0, 17)
		MenuRows.switch(self, _row(at), game.wants[wants[i]], choice == at)
	var play_at := lines().find("play")
	for i in ENDS.size():
		MenuRows.row(self, _row(play_at + i), ["PLAY", "Save preset", "Load preset", "Back"][i], choice == play_at + i, "", -1.0, 28 if i == 0 else 18)
	var note := _note()
	MenuRows.words(self, _row(play_at).position + Vector2(1, END_TALL + 27), note if note else "No achievements and no best times in here.", 16, MenuRows.AMBER if note else MenuRows.PALE)
	MenuRows.foot(self, on, ["Arrows or mouse to choose and change     [Enter] select     [Esc] back"])

## A dark pane with something to read in it.
static func window(on: CanvasItem, glass: Rect2, text: String, lit: bool, px := 17) -> void:
	on.draw_rect(glass, Color(0.02, 0.022, 0.02))
	Style.bevel(on, glass, true, 1.0)
	on.draw_string(Style.DIAL, glass.position + Vector2(0, glass.size.y / 2 + px * 0.35), text, HORIZONTAL_ALIGNMENT_CENTER, glass.size.x, px, Style.BONE if lit else MenuRows.PALE * Color(0.85, 0.85, 0.85))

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
	window(self, Rect2(n.end.x + 8, r.position.y + 5, r.end.x - n.end.x - 14, r.size.y - 10), CustomRules.words(id, game.custom[id]), lit)
