class_name OptionsUI
extends Control
## The options, and the controls with their keys. Opened from the title and the pause menu.

enum Page { NONE, OPTIONS, CONTROLS, SOUND, GRAPHICS }

const GROUPS := [["MOVING", 8], ["TOOLS", 11]] ## heading, and how many of ACTIONS go under it
const ACTIONS := [
	["forward", "Forward"], ["back", "Back"], ["left", "Left"], ["right", "Right"],
	["sprint", "Sprint", "loud"], ["crouch", "Crouch", "quiet"], ["breath", "Hold your breath", "keeps you still"], ["interact", "Interact", "hold for blast doors"],
	["tool_lidar", "Lidar"], ["tool_radar", "Radar"], ["tool_flash", "Emergency bypass board"], ["tool_tracker", "Tracker", "once found"], ["tool_pinger", "Pinger", "co-op"], ["tool_swap", "Next tool"],
	["use_tool", "Use tool", "hold"], ["crank", "Crank lidar or bypass", "hold, noisy"], ["smack", "Beat ice off a tool", "hold, loud"], ["spread_up", "Wider beam"], ["spread_down", "Narrower beam"],
]

## The lines of the graphics page that are on or off, and those of Settings.gfx.
const SWITCHES := [["soft", "Soft shadows"], ["haze", "Haze"], ["shading", "Corner shading"], ["mirrors", "Puddle reflections"]]
const PRESET := Vector2(104, 28) ## LOW, MEDIUM and HIGH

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
	if page == Page.GRAPHICS:
		return [["quality", "Quality", ""], ["scale", "Resolution", ""]] + SWITCHES.map(func(s: Array) -> Array: return ["gfx:" + s[0], s[1], ""]) + [["vsync", "V-sync", ""], ["back", "Back", ""]]
	var sound: Array = ["sound", "Sound", ""] if channels.size() > 1 else ["volume:master", "Master volume", ""]
	return [["fullscreen", "Fullscreen", "[F11]"], ["graphics", "Graphics", ""], sound, ["stick", "Stick sensitivity", ""] if Pad.active else ["mouse", "Mouse sensitivity", ""],
		["tips", "Equipment cards", "At the start of a run"], ["controls", "Controls", ""], ["back", "Back", ""]]

func _line(i: int) -> String:
	return "" if page == Page.CONTROLS or i >= rows() else lines()[i][0]

## Where a slider stands, 0 to 1.
func level(id: String) -> float:
	if id in ["mouse", "stick"]:
		return inverse_lerp(Settings.MOUSE_RANGE.x, Settings.MOUSE_RANGE.y, Settings.get(id))
	if id == "scale":
		return inverse_lerp(Graphics.LEAST, 1.0, Settings.gfx.scale)
	var all: Variant = Settings.get("volumes")
	return all.get(id.get_slice(":", 1), 1.0) if all is Dictionary else Settings.get("volume")

func set_level(id: String, v: float) -> void:
	v = clampf(v, 0.0, 1.0)
	if id in ["mouse", "stick"]:
		Settings.set(id, snappedf(lerpf(Settings.MOUSE_RANGE.x, Settings.MOUSE_RANGE.y, v), 0.05))
		return
	if id == "scale":
		Settings.gfx.scale = snappedf(lerpf(Graphics.LEAST, 1.0, v), 0.01)
		return
	var all: Variant = Settings.get("volumes")
	if all is Dictionary:
		all[id.get_slice(":", 1)] = snappedf(v, 0.01)
	elif id == "volume:master":
		Settings.set("volume", snappedf(v, 0.01))

## The breakers: on or off.
static func switches(id: String) -> bool:
	return id in ["fullscreen", "tips", "vsync"] or id.begins_with("gfx:")

static func is_on(id: String) -> bool:
	return Settings.gfx[id.get_slice(":", 1)] if id.begins_with("gfx:") else Settings.get(id)

static func slides(id: String) -> bool:
	return id in ["mouse", "stick", "scale"] or id.begins_with("volume:")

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
	if p == Page.OPTIONS and from in [Page.CONTROLS, Page.SOUND, Page.GRAPHICS]:
		choice = {Page.CONTROLS: 5, Page.SOUND: 2, Page.GRAPHICS: 1}[from]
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
	if taking != "" and Pad.active and (e is InputEventJoypadButton or e is InputEventJoypadMotion):
		_take_button(e)
		return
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

## The same on a controller: a button, or a trigger pulled right in.
func _take_button(e: InputEvent) -> void:
	get_viewport().set_input_as_handled()
	var code := 0
	if e is InputEventJoypadMotion:
		if not Pad.TRIGGERS.has(e.axis) or e.axis_value < 0.7:
			return
		code = Settings.trigger(e.axis)
	elif e.pressed:
		code = Settings.button(e.button_index)
	else:
		return
	if code == Settings.button(JOY_BUTTON_START):
		taking = ""
		note = ""
	elif not Settings.pad_bindable(code):
		note = "That button is taken by the game itself. Press another."
	else:
		var other := Settings.bind_pad(taking, code)
		note = "" if other == "" else "%s was on that button. The two have swapped." % _title(other)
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
				if _line(i) == "quality":
					for q in Graphics.NAMES.size():
						if _preset(i, q).has_point(_mouse):
							set_quality(q)
				elif slides(_line(i)):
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
		if id in ["mouse", "stick"]:
			Settings.set(id, clampf(snappedf(Settings.get(id) + x * 0.1, 0.1), Settings.MOUSE_RANGE.x, Settings.MOUSE_RANGE.y))
		else:
			set_level(id, snappedf(level(id) + x * 0.05, 0.05))
		Settings.save()
		MenuRows.tick(self)
	elif id == "quality":
		var now := Graphics.preset(Settings.gfx)
		set_quality(clampi(now + x, 0, Graphics.NAMES.size() - 1) if now >= 0 else (0 if x < 0 else Graphics.NAMES.size() - 1))
	elif switches(id):
		choose()

func _slide_to(x: float) -> void:
	var t := _track(choice)
	set_level(_line(choice), (x - t.position.x) / t.size.x)
	Settings.apply()
	if _line(choice) == "scale":
		game.graphics.apply()

func set_quality(q: int) -> void:
	Settings.gfx = Graphics.PRESETS[q].duplicate()
	Settings.save()
	MenuRows.tick(self)

func _preset(i: int, q: int) -> Rect2:
	var r := _row(i)
	return Rect2(r.position + Vector2(SET + q * (PRESET.x + Style.GAP), (r.size.y - PRESET.y) / 2), PRESET)

func choose() -> void:
	MenuRows.tick(self, "key")
	if page == Page.CONTROLS:
		if choice < ACTIONS.size():
			if Pad.active and Settings.WALK.has(ACTIONS[choice][0]):
				note = "You always walk with the left stick, and look with the right one."
				return
			taking = ACTIONS[choice][0]
			note = ""
		elif choice == ACTIONS.size():
			Settings.set("pads" if Pad.active else "keys", {})
			Settings.save()
			note = "Every %s is back to its default." % ("button" if Pad.active else "key")
		else:
			back()
		return
	match _line(choice):
		"quality": # round to the next
			set_quality((Graphics.preset(Settings.gfx) + 1) % Graphics.NAMES.size())
		var id when switches(id):
			if id.begins_with("gfx:"):
				Settings.gfx[id.get_slice(":", 1)] = not is_on(id)
			else:
				Settings.set(id, not is_on(id))
			Settings.save()
		"graphics":
			_go(Page.GRAPHICS)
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
	MenuRows.door(self, size, on, ["", "OPTIONS", "CONTROLS", "SOUND", "GRAPHICS"][page], 0.3 if page == Page.GRAPHICS else 0.72) # to see what changes
	if page != Page.CONTROLS:
		if page == Page.GRAPHICS: # what it comes to
			MenuRows.words(self, Vector2(on.end.x - Style.PAD - 74, on.position.y + Style.PAD + 34), "%3d fps" % Engine.get_frames_per_second(), 20, MenuRows.PALE, Style.DIAL)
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
			Style.keycap(self, at, "press a button..." if Pad.active else "press a key...", KEY_CAP, 15, Color(0.95, 0.8, 0.7), 0.0 if Time.get_ticks_msec() % 900 < 450 else 0.3)
		else:
			var names: Array = [Settings.pad_name(a[0])] if Pad.active else Settings.codes(a[0]).map(func(code: int) -> String: return Settings.code_name(code))
			var px := 15 # long names must stay on the plate
			while px > 10 and names.reduce(func(w: float, s: String) -> float: return w + Style.keycap_wide(s, KEY_CAP, px) + 6.0, 0.0) > r.end.x - at.x - 2.0:
				px -= 1
			for s: String in names:
				at.x += Style.keycap(self, at, s, KEY_CAP, px) + 6
	MenuRows.row(self, _row(ACTIONS.size()), "Reset to defaults", choice == ACTIONS.size(), "", -1.0, 17)
	MenuRows.row(self, _row(ACTIONS.size() + 1), "Back", choice == ACTIONS.size() + 1, "", -1.0, 17)
	MenuRows.words(self, Vector2(on.position.x + Style.PAD, on.end.y - Style.PAD - Style.LINE), note, 16, MenuRows.AMBER)
	MenuRows.foot(self, on, ["[%s] cancel" % Pad.name_of(JOY_BUTTON_START) if taking != "" and Pad.active else "[Esc] cancel" if taking != "" else "[Enter] on a line to change its button     [Esc] back     Tap to crouch or sprint     Always:  [%s] pause" % Pad.name_of(JOY_BUTTON_START) if Pad.active else "[Enter] or click a line to change its key     [Esc] back     Always:  [Esc] pause   [F11] fullscreen   [F1] god mode, for testing"])

func _draw_option(i: int) -> void:
	var r := _row(i)
	var line: Array = lines()[i]
	var id: String = line[0]
	var lit := i == choice
	var middle := r.size.y / 2
	MenuRows.row(self, r, line[1], lit, line[2], SET + 84 + Style.ASIDE if switches(id) else SET, 20)
	if id == "quality":
		for q in Graphics.NAMES.size():
			var plate := _preset(i, q)
			var on := q == Graphics.preset(Settings.gfx)
			Style.plate(self, plate, 0.30 if on else 0.9, q, on)
			var wide := MenuRows.width(Graphics.NAMES[q], 17, Style.HEAD)
			MenuRows.words(self, plate.position + Vector2((plate.size.x - wide) / 2, 20), Graphics.NAMES[q], 17, MenuRows.ink(on), Style.HEAD)
	elif switches(id):
		Style.breaker(self, Rect2(r.position + Vector2(SET, middle - 13), Vector2(84, 26)), is_on(id), lit)
	elif slides(id):
		Style.fader(self, _track(i), level(id), lit)
		MenuRows.etched(self, r.position + Vector2(SET + 236 + Style.PAD, middle + 7), "%.2fx" % Settings.get(id) if id in ["mouse", "stick"] else "%d%%" % roundi((Settings.gfx.scale if id == "scale" else level(id)) * 100), 20, lit, Style.DIAL)
