class_name PresetUI
extends Control
## In front of the custom page: giving what is set there a name to keep it by, and the list
## of what was kept. They are in Settings.presets, [name, choices] each, oldest first.

enum Sheet { SAVE, LOAD }

const LINE := Vector2(620, 32) ## one of the list
const BIN := Vector2(96, 32) ## and the plate that deletes it
const PITCH := 37.0
const FACTS := [88.0, 96.0, 118.0] ## how wide the windows with the size, the panels and the aggression are
const FIELD := Vector2(440, 40)
const PLATE := Vector2(150, 34)
const ASK := Vector2(470, 138)

var page: CustomUI
var sheet := Sheet.LOAD
var choice := 0 ## a line of the list; the one after them is Back
var bin := false ## on the plate beside it
var line := NameLine.new()
var question := "" ## that has to be answered first
var deed := "" ## what Yes is called
var yes := false ## the answer that is lit
var _do := Callable()
var _mouse := Vector2.ZERO

func _init() -> void:
	add_child(line)

func _ready() -> void:
	visible = false
	mouse_filter = MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)

func open(which: Sheet) -> void:
	sheet = which
	question = ""
	bin = false
	_mouse = MenuRows.pointer
	visible = true
	if sheet == Sheet.SAVE:
		line.begin(page.named if find(page.named) >= 0 else CustomRules.propose(page.game.custom, Settings.presets))
	else:
		choice = maxi(0, page.kept())
	queue_redraw()

func close() -> void:
	visible = false
	question = ""
	line.stop()

## The name is being written: the keys are letters now.
func typing() -> bool:
	return visible and line.visible

static func find(called: String) -> int:
	return Settings.presets.find_custom(func(p: Array) -> bool: return p[0] == called)

# --- What they do ---

func save() -> void:
	var called := Profiles.clean(line.text)
	var at := find(called)
	MenuRows.tick(self, "key")
	if called == "" or at < 0 and Settings.presets.size() >= CustomRules.PRESETS:
		return # the note under it says why
	if at >= 0 and Settings.presets[at][1] != page.game.custom:
		line.stop()
		_ask("Replace \"%s\"?" % called, "Replace", _keep.bind(called))
	else:
		_keep(called)

func _keep(called: String) -> void:
	var entry := [called, page.game.custom.duplicate()]
	var at := find(called)
	if at >= 0:
		Settings.presets[at] = entry
	else:
		Settings.presets.append(entry)
	Settings.save()
	page.named = called
	close()

func _take(i: int) -> void:
	page.take(Settings.presets[i])
	close()

func _delete(i: int) -> void:
	Settings.presets.remove_at(i)
	Settings.save()
	bin = false
	choice = mini(choice, Settings.presets.size())

func _ask(what: String, doing: String, then: Callable) -> void:
	question = what
	deed = doing
	yes = false
	_do = then

func _answer(to: bool) -> void:
	MenuRows.tick(self, "key")
	question = ""
	if to:
		_do.call()
	elif sheet == Sheet.SAVE:
		line.begin(line.text)

## Enter, or a click on what is lit.
func _choose() -> void:
	MenuRows.tick(self, "key")
	if choice >= Settings.presets.size():
		close()
	elif bin:
		_ask("Delete \"%s\"?" % Settings.presets[choice][0], "Delete", _delete.bind(choice))
	else:
		_take(choice)

# --- Where things are ---

func _sheet() -> Rect2:
	var inner := Vector2(FIELD.x, MenuRows.HEAD_TALL + 18 + FIELD.y + 42 + PLATE.y + 34)
	if sheet == Sheet.LOAD:
		inner = Vector2(LINE.x + Style.GAP + BIN.x, MenuRows.HEAD_TALL + 12 + maxi(2, Settings.presets.size()) * PITCH + 6 + PLATE.y + 34)
	return _centred(inner + Vector2.ONE * Style.PAD * 2)

## In the middle of the page behind it.
func _centred(px: Vector2) -> Rect2:
	return Rect2((page._sheet().get_center() - px / 2).floor(), px)

func _inside() -> Vector2:
	return _sheet().position + Vector2(Style.PAD, Style.PAD + MenuRows.HEAD_TALL)

func field() -> Rect2:
	return Rect2(_inside() + Vector2(0, 18), FIELD)

func save_plate() -> Rect2:
	return Rect2(field().position + Vector2(0, FIELD.y + 42), PLATE)

func back_plate() -> Rect2:
	if sheet == Sheet.SAVE:
		return Rect2(save_plate().position + Vector2(PLATE.x + Style.GAP, 0), PLATE)
	return Rect2(_inside() + Vector2(0, 18 + maxi(2, Settings.presets.size()) * PITCH), PLATE)

func line_at(i: int) -> Rect2:
	return Rect2(_inside() + Vector2(0, 12 + i * PITCH), LINE)

func bin_at(i: int) -> Rect2:
	return Rect2(line_at(i).position + Vector2(LINE.x + Style.GAP, 0), BIN)

func _asking() -> Rect2:
	return _centred(ASK)

func answer_plate(to: bool) -> Rect2:
	return Rect2(_asking().position + Vector2(Style.PAD + (0.0 if to else PLATE.x + Style.GAP), ASK.y - Style.PAD - PLATE.y), PLATE)

# --- What comes in ---

func _process(_dt: float) -> void:
	if not visible:
		return
	line.position = field().position
	line.size = FIELD
	if MenuRows.pointer != _mouse:
		_mouse = MenuRows.pointer
		if question:
			for to: bool in [true, false]:
				if answer_plate(to).has_point(_mouse) and yes != to:
					yes = to
					MenuRows.tick(self)
		elif sheet == Sheet.LOAD:
			_point(_mouse)
	queue_redraw()

## Whether there is anything to choose there. If so it is lit now.
func _point(at: Vector2) -> bool:
	for i in Settings.presets.size():
		if line_at(i).has_point(at) or bin_at(i).has_point(at):
			_go(i, bin_at(i).has_point(at))
			return true
	if back_plate().has_point(at):
		_go(Settings.presets.size(), false)
		return true
	return false

func _go(i: int, on_bin: bool) -> void:
	on_bin = on_bin and i < Settings.presets.size()
	if i != choice or on_bin != bin:
		choice = i
		bin = on_bin
		MenuRows.tick(self)

## While the name is written, the line hears everything but these.
func _input(e: InputEvent) -> void:
	if not typing() or not (e is InputEventKey and e.pressed):
		return
	if e.keycode in [KEY_ENTER, KEY_KP_ENTER]:
		if not e.echo:
			save()
	elif e.keycode == KEY_ESCAPE:
		MenuRows.tick(self, "key")
		close()
	elif e.keycode != KEY_TAB:
		return
	get_viewport().set_input_as_handled()

func _unhandled_input(e: InputEvent) -> void:
	if not visible or not (e is InputEventKey or e is InputEventMouseButton):
		return
	get_viewport().set_input_as_handled() # the page behind it waits
	var at := MenuRows.pointer
	var d := MenuRows.way(e)
	if question:
		if MenuRows.click(e):
			for to: bool in [true, false]:
				if answer_plate(to).has_point(at):
					_answer(to)
					break
		elif e.is_action_pressed("pause"):
			_answer(false)
		elif MenuRows.enter(e):
			_answer(yes)
		elif d != Vector2i.ZERO:
			yes = not yes
			MenuRows.tick(self)
	elif sheet == Sheet.SAVE:
		if MenuRows.click(e) and save_plate().has_point(at):
			save()
		elif MenuRows.click(e) and back_plate().has_point(at):
			MenuRows.tick(self, "key")
			close()
	elif MenuRows.click(e):
		if _point(at):
			_choose()
	elif e.is_action_pressed("pause"):
		MenuRows.tick(self, "key")
		close()
	elif MenuRows.enter(e):
		_choose()
	elif d.y != 0:
		_go(posmod(choice + d.y, Settings.presets.size() + 1), bin)
	elif d.x != 0:
		_go(choice, d.x > 0)

# --- What it looks like ---

## What there is to say about the name that stands there now, and whether it is in the way.
func note() -> Array:
	var called := Profiles.clean(line.text)
	if called == "":
		return ["It needs a name.", true]
	if find(called) >= 0:
		return ["There is one of this name.", false] if Settings.presets[find(called)][1] != page.game.custom else ["Saved.", false]
	if Settings.presets.size() >= CustomRules.PRESETS:
		return ["Full. Use the name of an old one, or delete one.", true]
	return ["", false]

func _draw() -> void:
	if not visible:
		return
	var on := _sheet()
	MenuRows.door(self, size, on, "SAVE PRESET" if sheet == Sheet.SAVE else "LOAD PRESET", 0.66)
	draw_string(Style.DIAL, on.position + Vector2(on.size.x - Style.PAD - 100, Style.PAD + 28), "%d / %d" % [Settings.presets.size(), CustomRules.PRESETS], HORIZONTAL_ALIGNMENT_RIGHT, 100, 20, Style.BONE)
	if sheet == Sheet.SAVE:
		_draw_save()
	else:
		_draw_list()
	if question:
		_draw_question()

func _draw_save() -> void:
	var well := field()
	draw_rect(well, Color(0.02, 0.022, 0.02))
	if not line.visible:
		MenuRows.words(self, well.position + Vector2(10, 27), line.text, 20, Style.BONE, Style.DIAL)
	draw_rect(well.grow(2.0), Style.BLOOD * 1.4, false, 2.0)
	var said := note()
	MenuRows.words(self, well.position + Vector2(1, FIELD.y + 25), said[0], 16, MenuRows.AMBER if said[1] else MenuRows.PALE)
	var at := _mouse if question == "" else Vector2(-1, -1)
	MenuRows.row(self, save_plate(), "Save", save_plate().has_point(at), "", -1.0, 18)
	MenuRows.row(self, back_plate(), "Back", back_plate().has_point(at), "", -1.0, 18)
	var keys := Pad.says("[Enter] save     [Esc] back")
	if Pad.active: # X and Y have other jobs here than anywhere else
		keys = "D-pad: letters   [%s] A/a   [%s] space   " % [Pad.name_of(JOY_BUTTON_X), Pad.name_of(JOY_BUTTON_Y)] + Pad.says("[Enter] save   [Esc] back")
	MenuRows.words(self, Vector2(well.position.x, _sheet().end.y - Style.PAD + 4), keys, Style.SMALL, MenuRows.NOTE)

func _draw_list() -> void:
	var many := Settings.presets.size()
	if many == 0:
		MenuRows.words(self, _inside() + Vector2(1, 52), "Nothing saved yet.", 20, Style.BONE)
	for i in many:
		var r := line_at(i)
		var lit := i == choice and not bin
		var called: String = Settings.presets[i][0]
		var c: Dictionary = Settings.presets[i][1]
		MenuRows.row(self, r, called, lit, "", -1.0, fitting(called, 18, 246, Style.HEAD))
		var x := r.end.x - 6
		for j in [2, 1, 0]:
			x -= FACTS[j]
			var words: String = [CustomRules.words("size", c.size), "%d PANEL%s" % [c.panels, "" if c.panels == 1 else "S"], CustomRules.words("temper", c.temper)][j]
			CustomUI.window(self, Rect2(x, r.position.y + 5, FACTS[j], r.size.y - 10), words, lit, 16)
			x -= 5
		MenuRows.row(self, bin_at(i), "Delete", i == choice and bin, "", -1.0, 15)
	MenuRows.row(self, back_plate(), "Back", choice >= many, "", -1.0, 18)
	MenuRows.foot(self, _sheet(), ["Arrows or mouse to choose     [Enter] select     [Esc] back"])

func _draw_question() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0, 0.6))
	var r := _asking()
	Style.panel(self, r)
	MenuRows.words(self, r.position + Vector2(Style.PAD, Style.PAD + 20), question, fitting(question, 20, ASK.x - Style.PAD * 2, Style.BODY), Style.BONE)
	MenuRows.row(self, answer_plate(true), deed, yes, "", -1.0, 18)
	MenuRows.row(self, answer_plate(false), "Keep", not yes, "", -1.0, 18)

## How big it can be written in so much room.
static func fitting(text: String, px: int, wide: float, font: Font) -> int:
	while px > 11 and Style.wide_of(text, px, font) > wide:
		px -= 1
	return px
