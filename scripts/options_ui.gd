class_name OptionsUI
extends Control
## The options, and the controls with their keys. Opened from the title and the pause menu.

enum Page { NONE, OPTIONS, CONTROLS, SOUND }

const GROUPS := [["MOVING", 7], ["TOOLS", 11]] ## heading, and how many of ACTIONS go under it
const ACTIONS := [
	["forward", "Forward"], ["back", "Back"], ["left", "Left"], ["right", "Right"],
	["sprint", "Sprint", "loud"], ["crouch", "Crouch", "silent"], ["interact", "Interact", "hold for blast doors"],
	["tool_lidar", "Lidar"], ["tool_radar", "Radar"], ["tool_flash", "Emergency bypass board"], ["tool_tracker", "Tracker", "once found"], ["tool_pinger", "Pinger", "co-op"], ["tool_swap", "Next tool"],
	["use_tool", "Use tool", "hold"], ["crank", "Crank lidar or bypass", "hold, noisy"], ["smack", "Beat ice off a tool", "hold, loud"], ["spread_up", "Wider beam"], ["spread_down", "Narrower beam"],
]

const ROW := Vector2(560, 36) ## a line of the options
const SET := 224.0 ## where what you set begins, along a line
const KEY_ROW := Vector2(424, 28) ## a line of the controls
const KEY_CAP := 23.0 ## how tall those are
const KEYS := 296.0 ## where its keys begin
const HEADINGS := 32.0 ## room for MOVING and TOOLS
const FOOT := 30.0 ## room for the small print, and under the last line

var game: Game
var page := Page.NONE
var root := Page.NONE ## the page it was opened on: Back from there closes it
var choice := 0
var taking := "" ## the action waiting for its new key
var note := ""
var dragging := false
var _mouse := Vector2.ZERO
## What can be turned up and down, [id, name] each. With more than one they get a page.
var channels: Array = Settings.get_script().get_script_constant_map().get("CHANNELS", [["master", "Master volume"]])

## The lines of the page that is open: what each does, its name, and a note.
func lines() -> Array:
	if page == Page.SOUND:
		var out := channels.map(func(c: Array) -> Array: return ["volume:" + c[0], c[1], ""])
		out.append(["back", "Back", ""])
		return out
	var sound: Array = ["sound", "Sound", ""] if channels.size() > 1 else ["volume:master", "Master volume", ""]
	return [["fullscreen", "Fullscreen", "[F11]"], sound, ["mouse", "Mouse sensitivity", ""],
		["tips", "Equipment cards", "At the start of a run"], ["controls", "Controls", ""], ["back", "Back", ""]]

func _line(i: int) -> String:
	return "" if page == Page.CONTROLS or i >= rows() else lines()[i][0]

## Where a slider stands, 0 to 1.
func level(id: String) -> float:
	if id == "mouse":
		return inverse_lerp(Settings.MOUSE_RANGE.x, Settings.MOUSE_RANGE.y, Settings.mouse)
	var all: Variant = Settings.get("volumes")
	return all.get(id.get_slice(":", 1), 1.0) if all is Dictionary else Settings.get("volume")

func set_level(id: String, v: float) -> void:
	v = clampf(v, 0.0, 1.0)
	if id == "mouse":
		Settings.mouse = snappedf(lerpf(Settings.MOUSE_RANGE.x, Settings.MOUSE_RANGE.y, v), 0.05)
		return
	var all: Variant = Settings.get("volumes")
	if all is Dictionary:
		all[id.get_slice(":", 1)] = snappedf(v, 0.01)
	elif id == "volume:master":
		Settings.set("volume", snappedf(v, 0.01))

static func slides(id: String) -> bool:
	return id == "mouse" or id.begins_with("volume:")

func open(p: Page) -> void:
	root = p
	_go(p)
	visible = true

func close() -> void:
	page = Page.NONE
	taking = ""
	dragging = false
	visible = false

func _ready() -> void:
	visible = false

func _go(p: Page) -> void:
	var from := page
	page = p
	choice = 0
	if p == Page.OPTIONS and from in [Page.CONTROLS, Page.SOUND]:
		choice = 4 if from == Page.CONTROLS else 1
	note = ""
	taking = ""
	_mouse = MenuRows.pointer

func back() -> void:
	if page == root:
		close()
	else:
		_go(root)

func _process(_dt: float) -> void:
	if page == Page.NONE:
		return
	if game.state != Game.State.MENU and not game.paused:
		close() # the run ended behind it
		return
	if taking == "" and MenuRows.pointer != _mouse:
		_mouse = MenuRows.pointer
		if dragging:
			_slide_to(_mouse.x)
		else:
			for i in rows():
				if _row(i).has_point(_mouse) and i != choice:
					_move_to(i)
	queue_redraw()

func rows() -> int:
	return ACTIONS.size() + 2 if page == Page.CONTROLS else lines().size()

func _move_to(i: int) -> void:
	choice = posmod(i, rows())
	MenuRows.tick(self)

## The sheet the page is on: as big as what is on it.
func _sheet() -> Rect2:
	var inner := Vector2(ROW.x, MenuRows.HEAD_TALL + 14 + rows() * (ROW.y + Style.GAP) + FOOT)
	if page == Page.CONTROLS:
		inner = Vector2(KEY_ROW.x * 2 + Style.PAD, MenuRows.HEAD_TALL + HEADINGS + GROUPS[1][1] * (KEY_ROW.y + 5) + FOOT + Style.LINE + 4)
	return MenuRows.sheet(size, MenuRows.left(size), inner)

func _row(i: int) -> Rect2:
	var at := _sheet().position + Vector2.ONE * Style.PAD + Vector2(0, MenuRows.HEAD_TALL)
	if page != Page.CONTROLS:
		return Rect2(at + Vector2(0, 14 + i * (ROW.y + Style.GAP)), ROW)
	var pitch := KEY_ROW.y + 5
	at.y += HEADINGS
	var first := 0
	for g in GROUPS.size():
		if i < first + GROUPS[g][1]:
			return Rect2(at + Vector2(g * (KEY_ROW.x + Style.PAD), (i - first) * pitch), KEY_ROW)
		first += GROUPS[g][1]
	# The last two stand at the foot of the shorter column
	return Rect2(at + Vector2(0, (GROUPS[1][1] - 2 + i - first) * pitch), Vector2(220, KEY_ROW.y))

## The bar of a slider on the options page.
func _track(i: int) -> Rect2:
	return Rect2(_row(i).position + Vector2(SET, _row(i).size.y / 2 + 4), Vector2(236, 5))

## Before anything else sees the key: the next one pressed is the new binding.
func _input(e: InputEvent) -> void:
	if e is InputEventMouse:
		MenuRows.pointer = e.position
	if taking == "" or not (e is InputEventKey or e is InputEventMouseButton):
		return
	get_viewport().set_input_as_handled()
	if not e.pressed or e.is_echo():
		return
	var code: int = -(e as InputEventMouseButton).button_index if e is InputEventMouseButton else ((e as InputEventKey).physical_keycode if e.physical_keycode != KEY_NONE else e.keycode)
	if code == KEY_ESCAPE:
		taking = ""
		note = ""
	elif not Settings.bindable(code):
		note = "%s is taken by the game itself. Press another." % Settings.code_name(code)
	else:
		var other := Settings.bind(taking, code)
		note = "" if other == "" else "%s was on that key. The two have swapped." % _title(other)
		taking = ""
		MenuRows.tick(self, "key")

func _title(action: String) -> String:
	for a: Array in ACTIONS:
		if a[0] == action:
			return a[1]
	return action

func _unhandled_input(e: InputEvent) -> void:
	if page == Page.NONE:
		return
	if e is InputEventMouseButton and not e.pressed and dragging:
		dragging = false
		Settings.save()
	if not (e is InputEventKey or e is InputEventMouseButton):
		return
	get_viewport().set_input_as_handled() # nothing behind this page hears of it
	var d := MenuRows.way(e)
	if e.is_action_pressed("pause"):
		MenuRows.tick(self, "key")
		back()
	elif MenuRows.click(e):
		_mouse = MenuRows.pointer
		for i in rows():
			if _row(i).has_point(_mouse):
				choice = i
				if slides(_line(i)):
					dragging = _track(i).grow_individual(14, 19, 14, 19).has_point(_mouse)
					if dragging:
						_slide_to(_mouse.x)
				else:
					choose()
				break
	elif MenuRows.enter(e):
		choose()
	elif d.y != 0:
		_move_to(choice + d.y)
	elif d.x != 0:
		_sideways(d.x)

func _sideways(x: int) -> void:
	if page == Page.CONTROLS: # across to the other column, level with this row
		if choice < ACTIONS.size():
			var here := _row(choice)
			var best := choice
			var gap := INF
			for i in ACTIONS.size():
				var r := _row(i)
				if signf(r.position.x - here.position.x) == x and absf(r.position.y - here.position.y) < gap:
					gap = absf(r.position.y - here.position.y)
					best = i
			if best != choice:
				_move_to(best)
		return
	var id := _line(choice)
	if slides(id):
		if id == "mouse":
			Settings.mouse = clampf(snappedf(Settings.mouse + x * 0.1, 0.1), Settings.MOUSE_RANGE.x, Settings.MOUSE_RANGE.y)
		else:
			set_level(id, snappedf(level(id) + x * 0.05, 0.05))
		Settings.save()
		MenuRows.tick(self)
	elif id in ["fullscreen", "tips"]:
		choose()

func _slide_to(x: float) -> void:
	var t := _track(choice)
	set_level(_line(choice), (x - t.position.x) / t.size.x)
	Settings.apply()

func choose() -> void:
	MenuRows.tick(self, "key")
	if page == Page.CONTROLS:
		if choice < ACTIONS.size():
			taking = ACTIONS[choice][0]
			note = ""
		elif choice == ACTIONS.size():
			Settings.keys = {}
			Settings.save()
			note = "Every key is back to its default."
		else:
			back()
		return
	match _line(choice):
		"fullscreen":
			Settings.fullscreen = not Settings.fullscreen
			Settings.save()
		"tips":
			Settings.tips = not Settings.tips
			Settings.save()
		"sound":
			_go(Page.SOUND)
		"controls":
			_go(Page.CONTROLS)
		"back":
			back()

func _draw() -> void:
	if page == Page.NONE:
		return
	var on := _sheet()
	MenuRows.door(self, size, on, ["", "OPTIONS", "CONTROLS", "SOUND"][page])
	if page != Page.CONTROLS:
		for i in rows():
			_draw_option(i)
		MenuRows.foot(self, on, ["Arrows or mouse to choose and change     [Enter] select     [Esc] back"])
		return
	var first := 0
	for g: Array in GROUPS:
		MenuRows.words(self, _row(first).position + Vector2(1, -9), g[0], 17, MenuRows.RED, Style.HEAD)
		first += g[1]
	for i in ACTIONS.size():
		var r := _row(i)
		var a: Array = ACTIONS[i]
		var lit := i == choice
		MenuRows.row(self, r, a[1], lit, "", -1.0, 17)
		if a.size() > 2:
			MenuRows.etched(self, r.position + Vector2(MenuRows.IN + (MenuRows.IN_LIT if lit else 0.0) + MenuRows.width(a[1], 17, Style.HEAD) + 10, r.size.y / 2 + 5), a[2], Style.SMALL, lit)
		var at := r.position + Vector2(KEYS, (r.size.y - KEY_CAP) / 2 + 1)
		if taking == a[0]:
			Style.keycap(self, at, "press a key...", KEY_CAP, 15, Color(0.95, 0.8, 0.7), 0.0 if Time.get_ticks_msec() % 900 < 450 else 0.3)
		else:
			var names := Settings.codes(a[0]).map(func(code: int) -> String: return Settings.code_name(code))
			var px := 15 # long names must stay on the plate
			while px > 10 and names.reduce(func(w: float, s: String) -> float: return w + Style.keycap_wide(s, KEY_CAP, px) + 6.0, 0.0) > r.end.x - at.x - 2.0:
				px -= 1
			for s: String in names:
				at.x += Style.keycap(self, at, s, KEY_CAP, px) + 6
	MenuRows.row(self, _row(ACTIONS.size()), "Reset to defaults", choice == ACTIONS.size(), "", -1.0, 17)
	MenuRows.row(self, _row(ACTIONS.size() + 1), "Back", choice == ACTIONS.size() + 1, "", -1.0, 17)
	MenuRows.words(self, Vector2(on.position.x + Style.PAD, on.end.y - Style.PAD - Style.LINE), note, 16, MenuRows.AMBER)
	MenuRows.foot(self, on, ["[Esc] cancel" if taking != "" else "[Enter] or click a line to change its key     [Esc] back     Always:  [Esc] pause   [F11] fullscreen   [F1] god mode, for testing"])

func _draw_option(i: int) -> void:
	var r := _row(i)
	var line: Array = lines()[i]
	var id: String = line[0]
	var lit := i == choice
	var middle := r.size.y / 2
	MenuRows.row(self, r, line[1], lit, line[2], SET + 84 + Style.ASIDE if id in ["fullscreen", "tips"] else SET, 20)
	if id in ["fullscreen", "tips"]:
		Style.breaker(self, Rect2(r.position + Vector2(SET, middle - 13), Vector2(84, 26)), Settings.get(id), lit)
	elif slides(id):
		Style.fader(self, _track(i), level(id), lit)
		MenuRows.etched(self, r.position + Vector2(SET + 236 + Style.PAD, middle + 7), "%.2fx" % Settings.mouse if id == "mouse" else "%d%%" % roundi(level(id) * 100), 20, lit, Style.DIAL)
