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

func _left() -> float:
	return maxf(40.0, size.x * 0.055)

func _row(i: int) -> Rect2:
	if page != Page.CONTROLS:
		var gap := minf(56.0, (size.y * 0.88 - size.y * 0.27) / maxi(rows(), 1))
		return Rect2(_left(), size.y * 0.27 + i * gap, 740, gap - 8.0)
	var top := size.y * 0.25
	var first := 0
	for g in GROUPS.size():
		if i < first + GROUPS[g][1]:
			return Rect2(_left() + g * 580, top + (i - first) * 38, 540, 34)
		first += GROUPS[g][1]
	return Rect2(_left(), size.y * 0.25 + (i - first) * 42 + 296, 300, 37)

## The bar of a slider on the options page.
func _track(i: int) -> Rect2:
	return Rect2(_row(i).position + Vector2(320, _row(i).size.y / 2 + 1), Vector2(270, 6))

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
	var x := _left()
	MenuRows.door(self, size, x, 1120.0 if page == Page.CONTROLS else 740.0)
	Style.stencil(self, Vector2(x, size.y * 0.15), ["", "OPTIONS", "CONTROLS", "SOUND"][page], 54, Style.BONE, Color(0.2, 0.2, 0.19))
	if page != Page.CONTROLS:
		for i in rows():
			_draw_option(i)
		MenuRows.words(self, Vector2(x, size.y - 46), "Arrows or mouse to choose and change     [Enter] select     [Esc] back", 14)
		return
	var first := 0
	for g: Array in GROUPS:
		MenuRows.words(self, _row(first).position + Vector2(2, -9), g[0], 17, MenuRows.RED, Style.HEAD)
		first += g[1]
	for i in ACTIONS.size():
		var r := _row(i)
		var a: Array = ACTIONS[i]
		var lit := i == choice
		MenuRows.row(self, r, a[1], lit, "", -1.0, 18)
		if a.size() > 2:
			MenuRows.words(self, r.position + Vector2((38 if lit else 20) + MenuRows.width(a[1], 18, Style.HEAD) + 12, r.size.y / 2 + 5), a[2], 14, MenuRows.ink(lit))
		var at := r.position + Vector2(350, (r.size.y - 26) / 2)
		if taking == a[0]:
			Style.keycap(self, at, "press a key...", 26.0, 15, Color(0.95, 0.8, 0.7), 0.0 if Time.get_ticks_msec() % 900 < 450 else 0.3)
		else:
			for code: int in Settings.codes(a[0]):
				at.x += Style.keycap(self, at, Settings.code_name(code), 26.0, 15) + 6
	MenuRows.row(self, _row(ACTIONS.size()), "Reset to defaults", choice == ACTIONS.size(), "", -1.0, 18)
	MenuRows.row(self, _row(ACTIONS.size() + 1), "Back", choice == ACTIONS.size() + 1, "", -1.0, 18)
	MenuRows.words(self, Vector2(x, size.y - 70), note, 16, MenuRows.AMBER)
	MenuRows.words(self, Vector2(x, size.y - 46), "[Esc] cancel" if taking != "" else "[Enter] or click a line to change its key     [Esc] back     Always:  [Esc] pause   [F11] fullscreen   [F1] god mode, for testing", 14)

func _draw_option(i: int) -> void:
	var r := _row(i)
	var line: Array = lines()[i]
	var id: String = line[0]
	var lit := i == choice
	var middle := r.size.y / 2
	MenuRows.row(self, r, line[1], lit, line[2], 430.0 if id in ["fullscreen", "tips"] else 320.0, 21)
	if id in ["fullscreen", "tips"]:
		Style.breaker(self, Rect2(r.position + Vector2(315, middle - 15), Vector2(96, 30)), Settings.get(id), lit)
	elif slides(id):
		Style.fader(self, _track(i), level(id), lit)
		MenuRows.words(self, r.position + Vector2(626, middle + 8), "%.2fx" % Settings.mouse if id == "mouse" else "%d%%" % roundi(level(id) * 100), 21, MenuRows.ink(lit), Style.DIAL)
