class_name TipsUI
extends Control
## Cards at the start of a run, one for each tool. Solo, the world waits for you to
## read them. In co-op it cannot, so they are small, in a corner, and turn themselves.

const CARDS := [
	["tool_lidar", "LIDAR", "Hold {use_tool} to scan. Every dot stays where the beam landed, and that is all you will ever see.", "It runs flat and overheats. Hold {crank} to crank it, which is noisy.", Color(0.92, 0.95, 1.0)],
	["tool_radar", "RADAR", "Hold {use_tool} to sweep. It is the only sure way to know where the entity is.", "It marks machinery just the same, so watch what moves. Batteries on the walls refill it.", Color(1.0, 0.4, 0.35)],
	["tool_flash", "EMERGENCY BYPASS BOARD", "Press {use_tool} to overload every light and speaker in the building. The entity is stunned for five seconds.", "Then it is furious. Cranking the board up again with {crank} is slow and loud.", Color(1.0, 0.65, 0.25)],
	["tool_tracker", "TRACKER", "Not yours yet: it lies in the entity's own chamber. It sets off the collar round its neck, so you hear where it is.", "Three uses, and each one enrages it.", Color(0.62, 0.95, 0.35)],
	["tool_pinger", "PINGER", "Press {use_tool} to mark every teammate on your screen.", "Everyone's device chirps, and it can hear them all.", Color(0.45, 0.7, 1.0)],
]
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

func count() -> int:
	return CARDS.size() if game.co_op() else CARDS.size() - 1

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
		game.say("No more tips. The options turn them back on.")
	else:
		return
	get_viewport().set_input_as_handled()

func _draw() -> void:
	if at < 0:
		return
	var small := game.co_op()
	var card: Array = CARDS[at]
	var font := ThemeDB.fallback_font
	var wide := 400.0 if small else 700.0
	var px := 15 if small else 19
	var pad := 16.0 if small else 28.0
	var top := 78.0 if small else 104.0 # room for the heading
	var words: Array = [card[2].format(Settings.names()), card[3].format(Settings.names())]
	var tall: Array = words.map(func(w: String) -> float: return font.get_multiline_string_size(w, HORIZONTAL_ALIGNMENT_LEFT, wide - pad * 2, px).y)
	var box := Rect2(0, 0, wide, top + tall[0] + 12 + tall[1] + (44 if small else 60))
	if small:
		box.position = Vector2(size.x - wide - 24, 24)
	else:
		box.position = ((size - box.size) / 2).floor()
		draw_rect(Rect2(Vector2.ZERO, size), Color(MenuRows.INK, 0.6))
	var col: Color = card[4]
	draw_rect(box, Color(MenuRows.INK, 0.9 if small else 0.94))
	draw_rect(box, Color(col, 0.22), false, 1.0)
	draw_rect(Rect2(box.position, Vector2(4, box.size.y)), col)
	# The key that brings it out
	var cap := Rect2(box.position + Vector2(pad, pad), Vector2.ONE * (44 if small else 56))
	var key: String = Settings.key(card[0])
	cap.size.x = maxf(cap.size.x, MenuRows.width(key, 26) + 20)
	draw_rect(cap, Color(col, 0.12))
	draw_rect(cap, Color(col, 0.7), false, 1.5)
	draw_string(font, cap.position + Vector2(0, cap.size.y / 2 + 9), key, HORIZONTAL_ALIGNMENT_CENTER, cap.size.x, 26, col)
	MenuRows.words(self, Vector2(cap.end.x + 18, cap.position.y + cap.size.y / 2 + 9), card[1], 22 if small else 30, Color.WHITE)
	var count_text := "%d / %d" % [at + 1, count()]
	MenuRows.words(self, Vector2(box.end.x - pad - MenuRows.width(count_text, 14), box.position.y + pad + 12), count_text, 14)
	var p := box.position + Vector2(pad, top)
	for i in 2:
		draw_multiline_string(font, p + Vector2(0, font.get_ascent(px)), words[i], HORIZONTAL_ALIGNMENT_LEFT, wide - pad * 2, px, -1, Color(0.9, 0.94, 1.0) if i == 0 else MenuRows.PALE)
		p.y += tall[i] + 12
	var last := at + 1 >= count()
	MenuRows.words(self, Vector2(box.position.x + pad, box.end.y - (14 if small else 22)), "[Enter] %s     [Backspace] skip all     [N] never show these again" % ("done" if last else "next"), 12 if small else 15, MenuRows.DIM)
