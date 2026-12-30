class_name OptionsUI
extends Control
## The options, and the controls with their keys. Opened from the title and the pause menu.

enum Page { NONE, OPTIONS, CONTROLS }

const OPTIONS := ["Fullscreen", "Master volume", "Mouse sensitivity", "Tool tips", "Controls", "Back"]
const OPTION_NOTES := ["[F11] at any time", "", "", "Explain each tool when a run begins", "See and change the keys", ""]
const GROUPS := [["MOVING", 7], ["TOOLS", 10]] ## heading, and how many of ACTIONS go under it
const ACTIONS := [
	["forward", "Forward"], ["back", "Back"], ["left", "Left"], ["right", "Right"],
	["sprint", "Sprint", "loud"], ["crouch", "Crouch", "silent"], ["interact", "Interact", "hold for blast doors"],
	["tool_lidar", "Lidar"], ["tool_radar", "Radar"], ["tool_flash", "Emergency bypass board"], ["tool_tracker", "Tracker", "once found"], ["tool_pinger", "Pinger", "co-op"], ["tool_swap", "Next tool"],
	["use_tool", "Use tool", "hold"], ["crank", "Crank lidar or bypass", "hold, noisy"], ["spread_up", "Wider beam"], ["spread_down", "Narrower beam"],
]

var game: Game
var page := Page.NONE
var root := Page.NONE ## the page it was opened on: Back from there closes it
var choice := 0
var taking := "" ## the action waiting for its new key
var note := ""
var dragging := false
var _mouse := Vector2.ZERO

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
	choice = OPTIONS.size() - 2 if page == Page.CONTROLS else 0
	page = p
	note = ""
	taking = ""
	_mouse = get_local_mouse_position()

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
	if taking == "" and get_local_mouse_position() != _mouse:
		_mouse = get_local_mouse_position()
		if dragging:
			_slide_to(_mouse.x)
		else:
			for i in rows():
				if _row(i).has_point(_mouse) and i != choice:
					_move_to(i)
	queue_redraw()

func rows() -> int:
	return OPTIONS.size() if page == Page.OPTIONS else ACTIONS.size() + 2

func _move_to(i: int) -> void:
	choice = posmod(i, rows())
	MenuRows.tick(self)

func _left() -> float:
	return maxf(40.0, size.x * 0.055)

func _row(i: int) -> Rect2:
	if page == Page.OPTIONS:
		return Rect2(_left(), size.y * 0.30 + i * 52, 720, 44)
	var top := size.y * 0.25
	var first := 0
	for g in GROUPS.size():
		if i < first + GROUPS[g][1]:
			return Rect2(_left() + g * 580, top + (i - first) * 38, 540, 34)
		first += GROUPS[g][1]
	return Rect2(_left(), size.y * 0.25 + (i - first) * 44 + 300, 540, 40)

## The bar of a slider on the options page.
func _track(i: int) -> Rect2:
	return Rect2(_row(i).position + Vector2(300, 19), Vector2(240, 6))

## Before anything else sees the key: the next one pressed is the new binding.
func _input(e: InputEvent) -> void:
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
		_mouse = get_local_mouse_position()
		for i in rows():
			if _row(i).has_point(_mouse):
				choice = i
				if page == Page.OPTIONS and i in [1, 2]:
					dragging = _track(i).grow(14).has_point(_mouse)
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
	match choice:
		0, 3:
			choose()
		1:
			Settings.volume = clampf(snappedf(Settings.volume + x * 0.05, 0.05), 0.0, 1.0)
			Settings.save()
			MenuRows.tick(self)
		2:
			Settings.mouse = clampf(snappedf(Settings.mouse + x * 0.1, 0.1), Settings.MOUSE_RANGE.x, Settings.MOUSE_RANGE.y)
			Settings.save()
			MenuRows.tick(self)

func _slide_to(x: float) -> void:
	var t := _track(choice)
	var v := clampf((x - t.position.x) / t.size.x, 0.0, 1.0)
	if choice == 1:
		Settings.volume = snappedf(v, 0.01)
	else:
		Settings.mouse = snappedf(lerpf(Settings.MOUSE_RANGE.x, Settings.MOUSE_RANGE.y, v), 0.05)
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
	match choice:
		0:
			Settings.fullscreen = not Settings.fullscreen
			Settings.save()
		3:
			Settings.tips = not Settings.tips
			Settings.save()
		4:
			_go(Page.CONTROLS)
		5:
			back()

func _draw() -> void:
	if page == Page.NONE:
		return
	MenuRows.shade(self, size, 0.97, 0.88)
	var x := _left() + 6
	MenuRows.words(self, Vector2(x, size.y * 0.15), "OPTIONS" if page == Page.OPTIONS else "CONTROLS", 44, Color.WHITE)
	if page == Page.OPTIONS:
		for i in OPTIONS.size():
			_draw_option(i)
		MenuRows.words(self, Vector2(x, size.y - 34), "Arrows or mouse to choose and change     [Enter] select     [Esc] back", 14)
		return
	var first := 0
	for g: Array in GROUPS:
		MenuRows.words(self, _row(first).position + Vector2(12, -14), g[0], 14, MenuRows.RED)
		first += g[1]
	for i in ACTIONS.size():
		var r := _row(i)
		var a: Array = ACTIONS[i]
		MenuRows.row(self, r, a[1], i == choice, "", 1.0, 0.0, 19)
		if a.size() > 2:
			MenuRows.words(self, r.position + Vector2((20 if i == choice else 12) + MenuRows.width(a[1], 19) + 10, 23), a[2], 13)
		if taking == a[0]:
			_key(r.position + Vector2(350, 3), "press a key...", MenuRows.RED)
		else:
			var at := r.position + Vector2(350, 3)
			for code: int in Settings.codes(a[0]):
				at.x += _key(at, Settings.code_name(code), Color.WHITE if i == choice else MenuRows.NOTE) + 6
	MenuRows.row(self, _row(ACTIONS.size()), "Reset to defaults", choice == ACTIONS.size(), "", 1.0, 0.0, 20)
	MenuRows.row(self, _row(ACTIONS.size() + 1), "Back", choice == ACTIONS.size() + 1, "", 1.0, 0.0, 20)
	MenuRows.words(self, Vector2(x, size.y - 62), note, 16, Color(1.0, 0.75, 0.4))
	MenuRows.words(self, Vector2(x, size.y - 34), "[Esc] cancel" if taking != "" else "[Enter] or click a line to change its key     [Esc] back     Always:  [Esc] pause   [F11] fullscreen   [F1] god mode, for testing", 14)

func _draw_option(i: int) -> void:
	var r := _row(i)
	MenuRows.row(self, r, OPTIONS[i], i == choice, OPTION_NOTES[i], 1.0, 400.0 if i < 4 else 300.0, 22)
	var col := Color.WHITE if i == choice else MenuRows.NOTE
	match i:
		0, 3:
			var on: bool = [Settings.fullscreen, false, false, Settings.tips][i]
			MenuRows.words(self, r.position + Vector2(300, 30), "ON" if on else "OFF", 20, col if on else MenuRows.DIM)
		1, 2:
			var t := _track(i)
			var v: float = Settings.volume if i == 1 else inverse_lerp(Settings.MOUSE_RANGE.x, Settings.MOUSE_RANGE.y, Settings.mouse)
			draw_rect(t, Color(1, 1, 1, 0.14))
			draw_rect(Rect2(t.position, Vector2(t.size.x * v, t.size.y)), MenuRows.RED if i == choice else MenuRows.PALE)
			draw_rect(Rect2(t.position + Vector2(t.size.x * v - 4, -7), Vector2(8, 20)), col)
			MenuRows.words(self, r.position + Vector2(562, 30), "%d%%" % roundi(Settings.volume * 100) if i == 1 else "%.2fx" % Settings.mouse, 18, col)

## A key cap with its name in it. Returns how wide it came out.
func _key(p: Vector2, text: String, col: Color) -> float:
	var w := maxf(28.0, MenuRows.width(text, 15) + 18)
	draw_rect(Rect2(p, Vector2(w, 28)), Color(1, 1, 1, 0.07))
	draw_rect(Rect2(p, Vector2(w, 28)), Color(col, 0.45), false, 1.0)
	draw_string(ThemeDB.fallback_font, p + Vector2(0, 19), text, HORIZONTAL_ALIGNMENT_CENTER, w, 15, col)
	return w
