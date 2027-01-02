class_name TipsUI
extends Control
## Cards at the start of a run, one for each tool, and one about the objectives if there are any. Solo, the world waits for you to
## read them. In co-op it cannot, so they are small, in a corner, and turn themselves.

const CARDS := [
	["tool_lidar", "LIDAR", "Hold {use_tool}: scan. Every return is marked where it lands.", "Runs down, and overheats. Hold {crank} to wind. Audible.", Color(0.92, 0.95, 1.0)],
	["tool_radar", "RADAR", "Hold {use_tool} and point it: 32 m. Finds whatever has a pulse or a motor.", "Faster ticks are closer, higher ones are coming. Takes wall batteries.", Color(1.0, 0.4, 0.35)],
	["tool_flash", "EMERGENCY BYPASS BOARD", "Press {use_tool}: all lamps and sirens, 5 seconds. Stuns the occupant.", "Provokes it afterwards. Hold {crank} to rewind: 25 seconds, loud.", Color(1.0, 0.65, 0.25)],
	["tool_tracker", "TRACKER", "Kept in the containment chamber. Press {use_tool}: sounds the occupant's collar for 5 seconds.", "Three charges. Provokes it.", Color(0.62, 0.95, 0.35)],
	["breath", "HOLD YOUR BREATH", "You will hear the occupant before it can find you. Stand by a wall and hold {breath}: it passes.", "9 seconds at most. Sprinting leaves you none. Crouching is quiet, but a wall is still a wall.", Color(0.75, 0.82, 0.85)],
	["tool_pinger", "PINGER", "Press {use_tool}: marks the rest of your crew, alive or dead.", "Every unit sounds at once. Audible.", Color(0.45, 0.7, 1.0)],
]
## Only in a CONTRACTED run. {objectives} is the key that puts the list away: see JobUI.
const OBJECTIVES := ["objectives", "OBJECTIVES", "Each one is worth a star. {objectives}: the list goes away, or comes back.", "You can get out without them.", Color(0.95, 0.78, 0.35)]
const VALUABLES := "Your lidar shows valuables in amber. Take them with {interact}. Whoever is caught drops them." ## in place of the last, if they are asked for
const CO_OP_TIME := 14.0 ## seconds a card stays up in co-op

var game: Game
var at := -1 ## the card on show; below 0 for none
var age := 0.0

func _ready() -> void:
	visible = false

func start() -> void:
	if not Settings.tips or game.tutorial:
		return
	at = 0
	age = 0.0
	visible = true
	game.freeze()

func close() -> void:
	at = -1
	visible = false
	game.freeze()

## The world stands still behind them.
func holding() -> bool:
	return at >= 0 and not game.co_op()

## The ones for this run. The objectives come last, right before the list itself slides in; in
## co-op that is there from the start and the cards take a while, so there they come first.
func cards() -> Array:
	var all: Array = CARDS.slice(0, CARDS.size() if game.co_op() else CARDS.size() - 1)
	if game.job.any():
		var card := OBJECTIVES.duplicate()
		if not game.loot.goal.is_empty():
			card[3] = VALUABLES
		all.insert(0 if game.co_op() else all.size(), card)
	return all

func count() -> int:
	return cards().size()

## The key on a card, by itself.
static func _cap(action: String) -> String:
	if action != "objectives":
		return Settings.key(action)
	return Pad.name_of(JOY_BUTTON_BACK) if Pad.active else "Tab"

## What a card says, with the keys in it.
static func words(text: String) -> String:
	var keys := Settings.names()
	keys.objectives = ("Hold [%s]" if Pad.active else "Press [%s]") % _cap("objectives")
	return text.format(keys)

func next() -> void:
	at += 1
	age = 0.0
	if at >= count():
		close()

func _process(dt: float) -> void:
	if at < 0 or game.paused:
		visible = false
		return
	if game.state != Game.State.PLAY or not game.player.alive or game.player.escaped:
		close()
		return
	visible = not game.player.busy
	age += dt
	if game.co_op() and age > CO_OP_TIME:
		next()
	queue_redraw()

func _unhandled_input(e: InputEvent) -> void:
	if not visible or not (e is InputEventKey and e.pressed and not e.echo) or age < 0.15:
		return
	if e.keycode in [KEY_ENTER, KEY_KP_ENTER] or (e.keycode == KEY_SPACE and holding()):
		MenuRows.tick(self, "key")
		next()
	elif e.keycode == KEY_BACKSPACE:
		close()
	elif e.keycode == KEY_N:
		Settings.tips = false
		Settings.save()
		close()
	else:
		return
	get_viewport().set_input_as_handled()

func _draw() -> void:
	if at < 0:
		return
	var small := game.co_op()
	var card: Array = cards()[at]
	var font := Style.BODY
	var wide := 356.0 if small else 580.0
	var px := 16 if small else 19
	var pad := 20.0 if small else 30.0
	var top := 70.0 if small else 94.0 # room for the heading
	var said: Array = [words(card[2]), words(card[3])]
	var tall: Array = said.map(func(w: String) -> float: return font.get_multiline_string_size(w, HORIZONTAL_ALIGNMENT_LEFT, wide - pad * 2, px).y)
	var box := Rect2(0, 0, wide, top + tall[0] + 12 + tall[1] + (44 if small else 60))
	if small:
		box.position = Vector2(size.x - wide - Style.MARGIN, Style.MARGIN)
	else:
		box.position = ((size - box.size) / 2).floor()
		draw_rect(Rect2(Vector2.ZERO, size), Color(MenuRows.INK, 0.6))
	box.position.y -= 14.0 * (1.0 - clampf(age / 0.08, 0.0, 1.0)) # dropped into place
	var col: Color = card[4].lerp(Color(0.3, 0.3, 0.28), 0.35) # paint of its colour, long ago
	Style.panel(self, box, 0.42, at + 6)
	# A band of it across the top, and the key that brings the tool out
	var band := Rect2(box.position + Vector2(9, 16 if small else 24), Vector2(wide - 18, 40 if small else 52))
	Style.plate(self, band, 0.0, 1, true)
	draw_rect(band, Color(col, 0.20))
	draw_rect(Rect2(band.position, Vector2(band.size.x, 3)), Color(col, 0.75))
	draw_rect(Rect2(band.position.x, band.end.y - 3, band.size.x, 3), Color(col, 0.75))
	var cap := 30.0 if small else 40.0
	var w := Style.keycap(self, Vector2(box.position.x + pad, band.get_center().y - cap / 2 + 1), _cap(card[0]), cap, 19 if small else 25)
	Style.stencil(self, Vector2(box.position.x + pad + w + Style.ASIDE, band.get_center().y + (8 if small else 10)), card[1], 22 if small else 28, col.lerp(Color.WHITE, 0.25), Color(0.08, 0.08, 0.08), at)
	var count_text := "%d / %d" % [at + 1, count()]
	MenuRows.words(self, Vector2(box.end.x - pad - MenuRows.width(count_text, 16, Style.DIAL), band.get_center().y + 6), count_text, 16, MenuRows.PALE, Style.DIAL)
	var p := box.position + Vector2(pad, top)
	for i in 2:
		draw_multiline_string(font, p + Vector2(0, font.get_ascent(px)), said[i], HORIZONTAL_ALIGNMENT_LEFT, wide - pad * 2, px, -1, Color(0.88, 0.86, 0.79) if i == 0 else MenuRows.PALE)
		p.y += tall[i] + 12
	var last := at + 1 >= count()
	if small and Pad.active: # its buttons are needed for other things, and the cards turn themselves
		return
	MenuRows.words(self, Vector2(box.position.x + pad, box.end.y - (18 if small else 26)), Pad.says("[Enter] %s   [Backspace] skip all   [N] never again" if small else "[Enter] %s     [Backspace] skip all     [N] never again") % ("done" if last else "next"), 12 if small else Style.SMALL, MenuRows.NOTE)
