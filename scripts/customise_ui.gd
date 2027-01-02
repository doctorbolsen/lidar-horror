class_name CustomiseUI
extends Control
## A player's own name, its colour and effect, and the trail on the map at the end. Opened from
## the title. What they chose is in Settings: called, hue, guise and trail. What there is to choose
## from, and what is still locked, is in Profiles.

enum Part { NAME, HUE, GUISE, TRAIL, BACK }

const WIDE := 520.0
const HEADING := 24.0 ## room for the word above each part
const FIELD := Vector2(300, 38) ## for the name
const ACROSS := 6 ## swatches in a row, and effects
const APART := 8.0
const SWATCH := Vector2((WIDE - APART * (ACROSS - 1)) / ACROSS, 30)
const PLATE := Vector2(WIDE, 34) ## the trail
const GLASS := Vector2(WIDE, 66) ## and the picture of it
const BETWEEN := 16.0
const BACK := Vector2(160, 28)
## What a controller can spell with, and in this order.
const WHEEL := "abcdefghijklmnopqrstuvwxyz0123456789 -_.'!"

var game: Game
var part := Part.NAME
var look := 0 ## which of them you are looking at, in the part you are in. It may be one that is locked
var line := LineEdit.new()
var glass := ColorRect.new()
var _mouse := Vector2.ZERO

func _ready() -> void:
	visible = false
	Style.entry(line)
	for id: String in ["normal", "focus", "read_only"]: # as tall as FIELD
		var well: StyleBoxFlat = line.get_theme_stylebox(id).duplicate()
		well.set_content_margin_all(3)
		well.content_margin_left = 10
		line.add_theme_stylebox_override(id, well)
	line.context_menu_enabled = false
	line.visible = false
	line.text_changed.connect(_typed)
	add_child(line)
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/trail_sample.gdshader")
	mat.set_shader_parameter("extent", GLASS)
	glass.material = mat
	glass.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(glass)

func open() -> void:
	visible = true
	part = Part.NAME
	look = 0
	_mouse = MenuRows.pointer

func close() -> void:
	if typing():
		_done(true)
	visible = false

# --- The name ---

## The name is being written: the keys are letters now.
func typing() -> bool:
	return visible and line.visible

func _write() -> void:
	_go(Part.NAME)
	line.text = Profiles.clean(Settings.called)
	line.visible = true
	line.edit()
	line.caret_column = line.text.length()
	MenuRows.tick(self, "key")

func _done(keep: bool) -> void:
	line.visible = false
	line.release_focus()
	if keep:
		_choose("called", Profiles.clean(line.text))

## Only what can be shown, and no more than there is room for.
func _typed(text: String) -> void:
	var left := Profiles.clean(text.left(line.caret_column), false).length()
	var good := Profiles.clean(text, false)
	if good != text:
		line.text = good
		line.caret_column = left

func _put(text: String) -> void:
	line.text = Profiles.clean(text, false)
	line.caret_column = line.text.length()
	MenuRows.tick(self)

## With a controller, like a join code: up and down change the last letter, right goes on
## to the next, left takes it away.
func spell(k: Key) -> void:
	var text := line.text
	var last := text.right(1)
	if k == KEY_LEFT:
		_put(text.left(-1))
	elif k == KEY_RIGHT:
		if text.length() < Profiles.LONGEST:
			var big := last in ["", " "] or text.length() > 1 and text.right(2) == text.right(2).to_upper() and text.right(2) != text.right(2).to_lower()
			_put(text + ("A" if big else "a"))
	elif text == "":
		_put("A")
	else:
		var at := WHEEL.find(last.to_lower())
		var next := WHEEL[posmod(at + (1 if k == KEY_DOWN else -1), WHEEL.length())] if at >= 0 else WHEEL[0]
		var small := last != last.to_upper()
		# After a figure or a space nothing is left to tell by, but the letter before it
		if last == last.to_lower() and not small:
			small = text.length() > 1 and text[-2] != " "
		_put(text.left(-1) + (next if small else next.to_upper()))

## The other two buttons: a capital or not, and a space.
func extra(capital: bool) -> void:
	var last := line.text.right(1)
	if capital:
		_put(line.text.left(-1) + (last.to_lower() if last != last.to_lower() else last.to_upper()))
	elif last not in ["", " "]:
		_put(line.text + " ")

# --- Choosing ---

func _list() -> Array[Array]:
	return Profiles.hues if part == Part.HUE else Profiles.guises if part == Part.GUISE else Profiles.trails

## What it is called in Settings, and in a profile.
func _what() -> String:
	return "hue" if part == Part.HUE else "guise" if part == Part.GUISE else "trail"

## Is there something to choose here with left and right?
func _choosing() -> bool:
	return part in [Part.HUE, Part.GUISE, Part.TRAIL]

func _chosen() -> int:
	var id: String = Profiles.mine()[_what()]
	if id == "" and part == Part.HUE:
		id = Profiles.HUE
	for i in _list().size():
		if _list()[i][0] == id:
			return i
	return 0

func _choose(what: String, to: String) -> void:
	if Settings.get(what) != to:
		Settings.set(what, to)
		Settings.save()

func _go(to: Part) -> void:
	if typing():
		_done(true)
	if to == part:
		return
	part = to
	look = _chosen() if _choosing() else 0
	MenuRows.tick(self)

## Look at one. If it is not locked, it is yours.
func _look_at(i: int) -> void:
	i = posmod(i, _list().size())
	if i != look:
		MenuRows.tick(self)
	look = i
	if Profiles.open_to_me(_list()[i]):
		_choose(_what(), _list()[i][0])

## Up and down go from part to part, past both rows of colours: looking at one takes it, so
## on the way to something else you would lose your own.
func _step(d: Vector2i) -> void:
	if d.y != 0:
		_go(posmod(part + d.y, Part.size()) as Part)
	elif _choosing():
		_look_at(look + d.x)

# --- Where things are ---

## How tall so many of them are, in rows.
static func _rows(many: int) -> float:
	return ceili(many / float(ACROSS)) * (SWATCH.y + Style.GAP) - Style.GAP

func _sheet() -> Rect2:
	var tall := MenuRows.HEAD_TALL + 14 + HEADING * 4 + FIELD.y + _rows(Profiles.hues.size()) + _rows(Profiles.guises.size()) + BETWEEN * 3 + PLATE.y + Style.GAP + GLASS.y + 52 + BACK.y
	return MenuRows.sheet(size, MenuRows.left(size), Vector2(WIDE, tall))

func _field() -> Rect2:
	var on := _sheet()
	return Rect2(on.position + Vector2(Style.PAD, Style.PAD + MenuRows.HEAD_TALL + 14 + HEADING), FIELD)

func _swatch(i: int) -> Rect2:
	return _cell(_field().end.y, i)

func _guise(i: int) -> Rect2:
	return _cell(_swatch(Profiles.hues.size() - 1).end.y, i)

## One of a row or two of them, in the part that comes below `y`.
func _cell(y: float, i: int) -> Rect2:
	return Rect2(Vector2(_field().position.x + i % ACROSS * (SWATCH.x + APART), y + BETWEEN + HEADING + i / ACROSS * (SWATCH.y + Style.GAP)), SWATCH)

func _plate() -> Rect2:
	return Rect2(Vector2(_field().position.x, _guise(Profiles.guises.size() - 1).end.y + BETWEEN + HEADING), PLATE)

func _back() -> Rect2:
	var on := _sheet()
	return Rect2(Vector2(on.position.x + Style.PAD, on.end.y - Style.PAD - BACK.y + 4), BACK)

# --- What comes in ---

func _process(_dt: float) -> void:
	if not visible:
		return
	if game.state != Game.State.MENU:
		close()
		return
	line.position = _field().position
	line.size = _field().size
	glass.position = Vector2(_plate().position.x, _plate().end.y + Style.GAP)
	glass.size = GLASS
	var me := Profiles.mine()
	glass.material.set_shader_parameter("ink", _ink(me))
	glass.material.set_shader_parameter("breath", NameTag.breath())
	glass.material.set_shader_parameter("effect", place(Profiles.trails[look][0] if part == Part.TRAIL else me.trail)) # locked ones may be looked at
	if MenuRows.pointer != _mouse:
		_mouse = MenuRows.pointer
		if not typing():
			for a: Array in [[_field(), Part.NAME], [_plate(), Part.TRAIL], [_back(), Part.BACK]]:
				if a[0].has_point(_mouse):
					_go(a[1])
	queue_redraw()

## The colour to show everything in: yours, or the one you are looking at, locked or not.
func _ink(me: Dictionary) -> Color:
	return Profiles.hues[look][2] if part == Part.HUE else Profiles.hue(me.hue)

## The number the shaders know an effect by.
static func place(id: String) -> int:
	for i in Profiles.trails.size():
		if Profiles.trails[i][0] == id:
			return i
	return 0

## While the name is written, the field hears everything but these.
func _input(e: InputEvent) -> void:
	if not typing() or not (e is InputEventKey and e.pressed):
		return
	if e.keycode in [KEY_ENTER, KEY_KP_ENTER, KEY_TAB]:
		MenuRows.tick(self, "key")
		_done(true)
	elif e.keycode == KEY_ESCAPE:
		MenuRows.tick(self, "key")
		_done(false)
	elif e.keycode in [KEY_UP, KEY_DOWN]:
		_done(true)
		_step(Vector2i(0, 1 if e.keycode == KEY_DOWN else -1))
	else:
		return
	get_viewport().set_input_as_handled()

func _unhandled_input(e: InputEvent) -> void:
	if not visible or not (e is InputEventKey or e is InputEventMouseButton):
		return
	get_viewport().set_input_as_handled() # nothing behind this page hears of it
	if MenuRows.click(e):
		_click(MenuRows.pointer)
	elif typing():
		return
	elif e.is_action_pressed("pause") or MenuRows.enter(e) and part == Part.BACK:
		MenuRows.tick(self, "key")
		close()
	elif MenuRows.enter(e) and part == Part.NAME:
		_write()
	elif MenuRows.way(e) != Vector2i.ZERO:
		_step(MenuRows.way(e))

func _click(at: Vector2) -> void:
	if _back().has_point(at):
		MenuRows.tick(self, "key")
		close()
	elif _field().has_point(at):
		if not typing():
			_write()
	elif _plate().has_point(at):
		_go(Part.TRAIL)
		_look_at(look + (-1 if at.x < _plate().get_center().x else 1))
	else:
		for i in Profiles.hues.size():
			if _swatch(i).has_point(at):
				_go(Part.HUE)
				_look_at(i)
				return
		for i in Profiles.guises.size():
			if _guise(i).has_point(at):
				_go(Part.GUISE)
				_look_at(i)
				return
		if typing():
			_done(true)

# --- What it looks like ---

func _draw() -> void:
	var on := _sheet()
	MenuRows.door(self, size, on, "CUSTOMISE")
	var me := Profiles.mine()
	var ink := _ink(me)
	var guise: String = Profiles.guises[look][0] if part == Part.GUISE else me.guise
	# The name, and how the pinger shows it
	var field := _field()
	_heading(field.position, "NAME", part == Part.NAME)
	draw_rect(field, Color(0.02, 0.022, 0.02))
	Style.bevel(self, field, true, 1.5)
	if not typing():
		MenuRows.words(self, field.position + Vector2(10, 26), me.called if me.called else "Player 1", 20, Style.BONE if me.called else Style.FADED, Style.DIAL)
	if part == Part.NAME:
		draw_rect(field.grow(2.0), Style.BLOOD * 1.4, false, 2.0)
	var shown := Rect2(field.end.x + 14, field.position.y, WIDE - FIELD.x - 14, FIELD.y)
	draw_rect(shown, Color(0.008, 0.010, 0.012))
	Style.bevel(self, shown, true, 1.0)
	var said := Profiles.clean(line.text) if typing() else str(me.called)
	Hud.fix(self, shown.position + Vector2(20, 19), ink, said if said else "Player 1", guise)
	# Its colour, and what that is called
	_heading(_swatch(0).position, "COLOUR", part == Part.HUE)
	var shade: String = (Profiles.hues[look] if part == Part.HUE else Profiles._find(Profiles.hues, me.hue if me.hue else Profiles.HUE))[1]
	MenuRows.words(self, Vector2(field.position.x + WIDE - Style.wide_of(shade, 13, Style.HEAD), _swatch(0).position.y - 8), shade, 13, MenuRows.DIM, Style.HEAD)
	for i in Profiles.hues.size():
		_paint(_swatch(i), Profiles.hues[i], Profiles.hues[i][0] == me.hue, part == Part.HUE and look == i)
	# Its effect: each is written the way it looks
	_heading(_guise(0).position, "NAME EFFECT", part == Part.GUISE)
	for i in Profiles.guises.size():
		_sample(_guise(i), Profiles.guises[i], ink, Profiles.guises[i][0] == me.guise, part == Part.GUISE and look == i)
	# The trail
	var plate := _plate()
	_heading(plate.position, "TRAIL", part == Part.TRAIL)
	var trail := Profiles.trails[look if part == Part.TRAIL else place(me.trail)]
	var lit := part == Part.TRAIL
	Style.plate(self, plate, 0.30 if lit else 0.79, 23, lit)
	var px := 20
	var at := plate.position + Vector2((WIDE - Style.wide_of(trail[1], px, Style.HEAD)) / 2, 24)
	Style.stencil(self, at, trail[1], px, Color(0.86, 0.84, 0.77) if lit else Color(0.03, 0.03, 0.03), Color(0.14, 0.13, 0.12) if lit else Color(0.5, 0.51, 0.52))
	if Profiles.trails.size() > 1:
		for side: float in [-1.0, 1.0]:
			var tip := Vector2(plate.get_center().x + side * (WIDE / 2 - 16), plate.get_center().y)
			draw_colored_polygon([tip, tip + Vector2(-side * 9, -7), tip + Vector2(-side * 9, 7)], MenuRows.ink(lit))
	if not Profiles.open_to_me(trail):
		padlock(self, at + Vector2(-22, -7), MenuRows.ink(lit))
	Style.bevel(self, Rect2(glass.position, GLASS).grow(2.0), true, 2.0)
	# What is locked says what opens it
	var back := _back()
	var seen: Array = _list()[look] if _choosing() else []
	if seen and not Profiles.open_to_me(seen):
		var y := back.position.y - 13
		padlock(self, Vector2(back.position.x + 8, y - 6), MenuRows.AMBER)
		MenuRows.words(self, Vector2(back.position.x + 24, y), Achievements.title(seen[-1]), 17, MenuRows.AMBER)
	MenuRows.row(self, back, "Back", part == Part.BACK, "", -1.0, 17)
	MenuRows.words(self, Vector2(back.end.x + 18, back.end.y - 9), _keys(), Style.SMALL, MenuRows.NOTE)

func _keys() -> String:
	if typing():
		if Pad.active: # X and Y have other jobs here than anywhere else
			return "D-pad: letters   [%s] A/a   [%s] space   " % [Pad.name_of(JOY_BUTTON_X), Pad.name_of(JOY_BUTTON_Y)] + Pad.says("[Enter] done")
		return "[Enter] done     [Esc] leave it as it was"
	return Pad.says({Part.NAME: "[Enter] write     ", Part.HUE: "Left, right: choose     ", Part.GUISE: "Left, right: choose     ", Part.TRAIL: "Left, right: choose     "}.get(part, "") + "[Esc] back")

func _heading(under: Vector2, text: String, lit: bool) -> void:
	MenuRows.words(self, under + Vector2(1, -8), text, 15, Style.BONE if lit else MenuRows.DIM, Style.HEAD)

## A chip of paint. The one you have is ringed, and one that is locked is dark with a padlock on it.
func _paint(r: Rect2, entry: Array, mine: bool, lit: bool) -> void:
	var col: Color = entry[2]
	var free := Profiles.open_to_me(entry)
	draw_rect(r, Color(0.02, 0.02, 0.02))
	var chip := r.grow(-3.0)
	draw_rect(chip, col * Color(0.86, 0.86, 0.86) if free else col * Color(0.20, 0.20, 0.20))
	Style.bevel(self, chip)
	if not free:
		padlock(self, chip.get_center(), col * Color(0.8, 0.8, 0.8))
	_frame(r, mine, lit)
	if mine:
		var c := r.get_center()
		draw_polyline([c + Vector2(-7, 0), c + Vector2(-2, 6), c + Vector2(8, -6)], Color(0.03, 0.03, 0.03), 3.0, true)

## A little window with the name of an effect in it, looking like that. Those that are locked are dim.
func _sample(r: Rect2, entry: Array, ink: Color, mine: bool, lit: bool) -> void:
	var free := Profiles.open_to_me(entry)
	draw_rect(r, Color(0.008, 0.010, 0.012))
	Style.bevel(self, r, true, 1.0)
	var px := 14
	var room := 0.0 if free else 15.0
	var at := Vector2(r.position.x + (r.size.x + room - Style.wide_of(entry[1], px, Style.DIAL)) / 2, r.get_center().y + 5)
	NameTag.write(self, Style.DIAL, at, entry[1], px, Color(ink, 1.0 if free or lit else 0.55), entry[0])
	if not free:
		padlock(self, Vector2(r.position.x + 10, r.get_center().y - 1), Color(0.5, 0.5, 0.47))
	_frame(r, mine, lit)

## A ring round the one you have, and another round the one you are looking at.
func _frame(r: Rect2, mine: bool, lit: bool) -> void:
	if mine:
		draw_rect(r.grow(1.0), Style.BONE, false, 2.0)
	if lit:
		draw_rect(r.grow(4.0), Style.BLOOD * 1.4, false, 2.0)

static func padlock(on: CanvasItem, c: Vector2, col: Color) -> void:
	on.draw_arc(c + Vector2(0, -2), 4.0, PI, TAU, 10, col, 2.0, true)
	on.draw_rect(Rect2(c + Vector2(-6, -2), Vector2(12, 9)), col)
