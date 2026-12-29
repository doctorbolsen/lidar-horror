class_name HackUI
extends Control
## Stop the needle inside the lit zone. One miss, or running out of time, fails.
var game: Game
var panel: Panel3D
var lock := 0
var phase := 0.0
var zone := 0.5
var left := 0.0

func _ready() -> void:
	visible = false

func open(p: Panel3D) -> void:
	panel = p
	lock = 0
	left = Tuning.HACK_TIME
	_next_lock()
	visible = true

func close() -> void:
	if visible:
		visible = false
		panel = null
		if game.player:
			game.player.busy = false

func _next_lock() -> void:
	phase = 0.0
	zone = randf_range(0.2, 0.85)

func zone_half() -> float:
	return 0.085 - lock * 0.015

func needle() -> float:
	return pingpong(phase, 1.0)

func _process(dt: float) -> void:
	if not visible or (game.state != Game.State.PLAY or game.paused):
		return
	if panel.dead: # the entity got to it first
		close()
		return
	left -= dt
	phase += dt * (0.7 + lock * 0.25)
	if left <= 0.0:
		_fail()
	queue_redraw()

func _unhandled_input(e: InputEvent) -> void:
	if not visible or (game.state != Game.State.PLAY or game.paused):
		return
	if e.is_action_pressed("pause"):
		get_viewport().set_input_as_handled()
		close()
	elif (e is InputEventKey and e.pressed and not e.echo and e.keycode == KEY_SPACE) or e.is_action_pressed("use_tool"):
		get_viewport().set_input_as_handled()
		press()

func press() -> void:
	if absf(needle() - zone) > zone_half():
		_fail()
		return
	Sfx.play("pickup", -10.0, 1.0 + lock * 0.2)
	lock += 1
	if lock >= Tuning.HACK_LOCKS:
		var p := panel
		close()
		game.report_hack(p.index, true)
	else:
		_next_lock()

func _fail() -> void:
	var p := panel
	close()
	game.report_hack(p.index, false)
	game.say("It heard that. Panel locked for %d seconds." % int(Tuning.HACK_COOLDOWN))

func _draw() -> void:
	var c := size / 2
	var font := get_theme_default_font()
	var green := Color(0.4, 1.0, 0.6)
	draw_rect(Rect2(c - Vector2(280, 110), Vector2(560, 220)), Color(0.02, 0.05, 0.04, 0.95))
	draw_rect(Rect2(c - Vector2(280, 110), Vector2(560, 220)), green * 0.5, false, 2.0)
	draw_string(font, c + Vector2(-250, -70), "LOCK %d / %d" % [mini(lock + 1, Tuning.HACK_LOCKS), Tuning.HACK_LOCKS], HORIZONTAL_ALIGNMENT_LEFT, -1, 22, green)
	draw_string(font, c + Vector2(150, -70), "%.1f s" % maxf(0.0, left), HORIZONTAL_ALIGNMENT_RIGHT, 100, 22, Color(1, 0.4, 0.3) if left < 4.0 else green)
	var bar := Rect2(c + Vector2(-250, -30), Vector2(500, 50))
	draw_rect(bar, Color(0.1, 0.16, 0.13))
	draw_rect(Rect2(bar.position + Vector2((zone - zone_half()) * 500, 0), Vector2(zone_half() * 1000, 50)), green * 0.6)
	draw_rect(Rect2(bar.position + Vector2(needle() * 500 - 2, -8), Vector2(4, 66)), Color.WHITE)
	draw_string(font, c + Vector2(-250, 80), "[Space] or click: stop the needle in the zone     [Esc] back away", HORIZONTAL_ALIGNMENT_LEFT, -1, 15, green * 0.8)
