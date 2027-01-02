class_name Hud
extends Control
var game: Game
var end_time := 0.0
var font: Font
var gauges := Gauges.new() ## the instruments, drawn over this

func _ready() -> void:
	font = get_theme_default_font()
	gauges.game = game
	add_child(gauges)

func _process(dt: float) -> void:
	end_time += dt
	queue_redraw()

func _text(s: String, y: float, px: int, col: Color) -> void:
	draw_string_outline(font, Vector2(0, y), s, HORIZONTAL_ALIGNMENT_CENTER, size.x, px, 10, Color(0, 0, 0, col.a))
	draw_string(font, Vector2(0, y), s, HORIZONTAL_ALIGNMENT_CENTER, size.x, px, col)

func _draw() -> void:
	match game.state:
		Game.State.INTRO:
			_draw_opening()
		Game.State.PLAY:
			_water()
			if not game.player.alive or game.player.escaped:
				_draw_spectator()
			elif not game.paused or game.kill_clock >= 0.0:
				_draw_play()
		Game.State.DEAD:
			draw_rect(Rect2(Vector2.ZERO, size), _death_black())
			_water()
			if end_time > (Tuning.KILL_TIME if _dying() else Tuning.DROWN_TIME if game.drown_clock >= 0.0 else 1.6):
				Style.banner(self, size.y * 0.45, size.x, "NO PULSE" if not game.co_op() else "NO SURVIVORS", 84, Color(0.60, 0.07, 0.05))
				Style.typed(self, size.y * 0.58, size.x, _again(), 19, MenuRows.PALE)
		Game.State.WON when game.tutorial:
			pass # the lesson has its own ending
		Game.State.WON:
			var soft := clampf((end_time - 3.0) / 1.5, 0.0, 1.0)
			Style.banner(self, size.y * 0.73, size.x, "YOU GOT OUT", 72, Color(0.86, 0.85, 0.80, soft), Color(0.05, 0.06, 0.09))
			Style.typed(self, size.y * 0.81, size.x, "%s   %s%s     %s" % [Levels.name_of(game.level), Levels.clock(game.run_time), _best(), _again()], 19, Color(0.80, 0.80, 0.76, soft))

## Black bars, like a film.
func _draw_opening() -> void:
	if game.intro == null:
		return
	var t := game.intro.clock
	var bar := size.y * 0.11 * (1.0 - smoothstep(Intro.END - 0.6, Intro.END, t))
	draw_rect(Rect2(0, 0, size.x, bar), Color.BLACK)
	draw_rect(Rect2(0, size.y - bar, size.x, bar), Color.BLACK)
	draw_rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0, clampf(1.0 - t / 1.4, 0.0, 1.0)))
	if t < 6.0 and game.multiplayer.is_server():
		draw_string(font, Vector2(size.x - 170, size.y - bar * 0.42), Pad.says("[Enter]  skip"), HORIZONTAL_ALIGNMENT_RIGHT, 140, 14, Color(0.6, 0.6, 0.6, 0.8 * clampf(6.0 - t, 0.0, 1.0)))

## True while the kill scene on this screen is what ended the run.
func _dying() -> bool:
	return game.kill_clock >= 0.0 and game.kill_clock - end_time < 0.5

func _death_black() -> Color:
	var cut := 1.0 if KillScene.black(game.kill_clock, game.kill_slow) else 0.0
	return Color(0, 0, 0, cut if _dying() else game.drowned() if game.drown_clock >= 0.0 else clampf(end_time - 0.3, 0, 1))

func _best() -> String:
	var best := Settings.best_time(game.level, game.together)
	return "   NEW BEST" if game.new_best else ("   best " + Levels.clock(best) if best > 0.0 else "")

func _again() -> String:
	var stats := "" if game.recap.clock < 0.0 else ("     [Tab] Back" if game.recap.visible else "     [Tab] Stats")
	return Pad.says(("[Enter] Again" if game.multiplayer.is_server() else "Waiting for the host") + stats + "     [Esc] Menu")

## Coming to in the tank: dark, then murk, then the room.
func _draw_waking() -> void:
	var t := game.wake_clock
	var murk := 0.80 * (1.0 - smoothstep(1.0, Tuning.WAKE_OPEN, t))
	draw_rect(Rect2(Vector2.ZERO, size), Color(CloneLab.MURK * Color(0.35, 0.35, 0.35), murk))
	draw_rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0, 1.0 - smoothstep(0.3, 1.5, t)))

## In the tunnels: dark between one end of a hatch and the other, and as the last of the air
## goes, for you or whoever you watch. What the water itself looks like is up to Crawlways.
func _water() -> void:
	var who := game._seeing()
	if who == null:
		return
	var murk := 0.45 if game.drown_clock >= 0.0 else 0.0
	if who.under():
		murk = 0.45 * (1.0 - who.air)
	var all := Rect2(Vector2.ZERO, size)
	if murk > 0.0:
		draw_rect(all, Color(0.012, 0.028, 0.026, murk))
	if who.blind() > 0.0:
		draw_rect(all, Color(0, 0, 0, who.blind()))

func _draw_spectator() -> void:
	if game.wake_clock >= 0.0:
		_draw_waking()
		return
	var who := game.watching()
	if game.drown_clock >= 0.0:
		draw_rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0, game.drowned()))
		return
	if game.dead_for < Tuning.KILL_TIME + 0.6 and not game.player.escaped:
		draw_rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0, 1.0 if KillScene.black(game.dead_for, game.kill_slow) else 0.0))
		return
	if who == null: # somebody is always being watched, but for the first moment
		return
	var caught := not who.alive or who.escaped
	var tag := game.profiles.name_of(who.peer_id).to_upper()
	if caught:
		tag += "  OUT" if who.escaped else "  DOWN"
	_stamp(tag, 46.0, 24, Style.BLOOD.lightened(0.15) if caught and not who.escaped else game.profiles.colour_of(who.peer_id))
	if game.in_tank == game.player.peer_id:
		_growing()
	else:
		_stamp("OUT" if game.player.escaped else "NO PULSE", 68.0, 13, Style.FADED)
	if game.living().size() > 1:
		var key := Settings.key("tool_swap")
		var wide := Gauges.cap_width(key, 12)
		Gauges.cap(self, Vector2((size.x - wide) / 2 - 34, size.y - 44), key, 12, 0.8)
		draw_string(Style.HEAD, Vector2((size.x + wide) / 2 - 24, size.y - 30), "NEXT", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Style.FADED)
	if game.message_left > 0.0:
		_message()

## Being made again: a pulse that comes back, and how long it will be.
func _growing() -> void:
	var share := 1.0 - game.tank_left / game.tank_whole
	var wide := 120.0
	var left := Vector2((size.x - wide) / 2 - 24, 66)
	var beat := game.run_time * lerpf(0.5, 1.1, share)
	var trace := PackedVector2Array()
	for i in 61:
		var x := i / 60.0
		trace.append(left + Vector2(x * wide, -Gauges._heart(beat - (1.0 - x) * 2.0) * lerpf(1.5, 11.0, share)))
	draw_polyline(trace, Color(0, 0, 0, 0.8), 5.0, true)
	draw_polyline(trace, Color(Style.BONE, 0.75), 1.5, true)
	var secs := ceili(game.tank_left)
	var at := left + Vector2(wide + 12, 6)
	draw_string_outline(Style.DIAL, at, "%d:%02d" % [secs / 60, secs % 60], HORIZONTAL_ALIGNMENT_LEFT, -1, 17, 8, Color.BLACK)
	draw_string(Style.DIAL, at, "%d:%02d" % [secs / 60, secs % 60], HORIZONTAL_ALIGNMENT_LEFT, -1, 17, Color(Style.BONE, 0.9))

## Stencilled across the top of the picture.
func _stamp(s: String, y: float, px: int, col: Color) -> void:
	draw_string_outline(Style.HEAD, Vector2(0, y), s, HORIZONTAL_ALIGNMENT_CENTER, size.x, px, 8, Color.BLACK)
	draw_string(Style.HEAD, Vector2(0, y), s, HORIZONTAL_ALIGNMENT_CENTER, size.x, px, Color(col, 0.9))

func _draw_play() -> void:
	var p := game.player
	if game.kill_clock >= 0.0: # god mode: the scene plays, then lets you go
		if KillScene.black(game.kill_clock, game.kill_slow):
			draw_rect(Rect2(Vector2.ZERO, size), Color.BLACK)
		return
	if game.god:
		_draw_god()
	var c := size / 2
	for contact in p.radar.contacts:
		var fade: float = 1.0 - contact.age / contact.life
		_marker(contact.pos, Color(contact.color, fade), "%s %dM" % [contact.label, int(p.global_position.distance_to(contact.pos))])
	if game.escaping:
		_marker(game.facility.cell_pos(game.facility.exit_cell) + Vector3(0, 1.5, 2), Color(0.5, 1, 0.6), "EXIT")
	draw_circle(c, 1.5, Color(1, 1, 1, 0.5))
	if game.message_left > 0.0 and not game.tips.holding():
		_message()
	if not p.busy:
		var target := p.find_interactable()
		if target:
			_prompt(target.call("prompt"), size.y * 0.62)

func _message() -> void:
	var soft := minf(1.0, game.message_left)
	draw_string_outline(Style.BODY, Vector2(0, size.y * 0.2), game.message, HORIZONTAL_ALIGNMENT_CENTER, size.x, 20, 8, Color(0, 0, 0, soft))
	draw_string(Style.BODY, Vector2(0, size.y * 0.2), game.message, HORIZONTAL_ALIGNMENT_CENTER, size.x, 20, Color(Style.BONE, soft))

## "[E] Open the thing": the key as a key, and the rest typed beside it.
func _prompt(text: String, y: float) -> void:
	var key := ""
	if text.begins_with("[") and text.contains("]"):
		key = text.substr(1, text.find("]") - 1)
		text = text.substr(text.find("]") + 1).strip_edges()
	var wide := Style.BODY.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x
	if key != "":
		var cap := Gauges.cap_width(key, 12)
		var x := ((size.x - wide - cap - 9) / 2)
		Gauges.cap(self, Vector2(x, y - 14), key, 12, 0.9)
		draw_string_outline(Style.BODY, Vector2(x + cap + 9, y), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, 6, Color.BLACK)
		draw_string(Style.BODY, Vector2(x + cap + 9, y), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color(Style.BONE, 0.9))
	else:
		draw_string_outline(Style.BODY, Vector2(0, y), text, HORIZONTAL_ALIGNMENT_CENTER, size.x, 15, 6, Color.BLACK)
		draw_string(Style.BODY, Vector2(0, y), text, HORIZONTAL_ALIGNMENT_CENTER, size.x, 15, Color(Style.BONE, 0.9))

func _draw_god() -> void:
	var m := game.monster
	var yellow := Color(1, 0.9, 0.3)
	draw_string(font, Vector2(Style.MARGIN, 66), "GOD MODE     [F1] off     [F2] lights %s     [F3] unseen %s" % ["on" if game.bright else "off", "on" if game.unseen else "off"], HORIZONTAL_ALIGNMENT_LEFT, -1, 15, yellow)
	draw_string(font, Vector2(Style.MARGIN, 88), "Entity: %s   %.0f m   aggression %.2f   next stalk %.0f s   dread %.2f   %d fps" % [Monster.S.keys()[m.state], game.player.global_position.distance_to(m.global_position), m.aggression, maxf(0.0, m.stalk_rest), game.dread, Engine.get_frames_per_second()], HORIZONTAL_ALIGNMENT_LEFT, -1, 15, yellow)
	_marker(m.global_position + Vector3.UP * 2.9, yellow, "entity")

func _marker(world_pos: Vector3, col: Color, label: String) -> void:
	var cam := game.player.cam
	if cam.is_position_behind(world_pos):
		return
	fix(self, cam.unproject_position(world_pos), col, label)

## A bracketed fix with a scored label, like something stamped on the glass.
static func fix(on: CanvasItem, s: Vector2, col: Color, label: String) -> void:
	var k := 7.0
	for corner: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
		var arms := PackedVector2Array([s + Vector2(corner.x * k, corner.y * 2.5), s + corner * k, s + Vector2(corner.x * 2.5, corner.y * k)])
		on.draw_polyline(arms, Color(0, 0, 0, col.a), 4.0)
		on.draw_polyline(arms, col, 1.5)
	on.draw_rect(Rect2(s - Vector2.ONE * 2.5, Vector2.ONE * 5), Color(0, 0, 0, col.a))
	on.draw_rect(Rect2(s - Vector2.ONE * 1.5, Vector2.ONE * 3), col)
	label = label.strip_edges().to_upper()
	on.draw_string_outline(Style.DIAL, s + Vector2(13, 5), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, 6, Color(0, 0, 0, col.a))
	on.draw_string(Style.DIAL, s + Vector2(13, 5), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, col)
