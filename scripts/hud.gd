class_name Hud
extends Control
var game: Game
var end_time := 0.0
var font: Font

const CONTROLS := [
	"WASD  move          Shift  sprint (loud)          Ctrl / C  crouch (silent)",
	"1  lidar     2  radar     3  pinger (co-op)     4  emergency lighting     5  tracker (if found)     Q  swap",
	"Hold left mouse  use tool          Hold R  crank the lidar or the lighting (noisy)          Mouse wheel  beam spread",
	"E  interact (hold to crank blast doors)          Esc  pause          F1  god mode (testing)",
]

func _ready() -> void:
	font = get_theme_default_font()

func _process(dt: float) -> void:
	end_time += dt
	queue_redraw()

func _text(s: String, y: float, px: int, col: Color) -> void:
	draw_string_outline(font, Vector2(0, y), s, HORIZONTAL_ALIGNMENT_CENTER, size.x, px, 10, Color(0, 0, 0, col.a))
	draw_string(font, Vector2(0, y), s, HORIZONTAL_ALIGNMENT_CENTER, size.x, px, col)

func _bar(p: Vector2, label: String, v: float, col: Color) -> void:
	draw_string(font, p + Vector2(0, -6), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(0.6, 0.6, 0.6))
	draw_rect(Rect2(p, Vector2(170, 7)), Color(0.13, 0.13, 0.13))
	draw_rect(Rect2(p, Vector2(170 * clampf(v, 0, 1), 7)), col)

func _draw() -> void:
	match game.state:
		Game.State.MENU:
			if game.title.controls:
				_text("CONTROLS", size.y * 0.27, 40, Color.WHITE)
				_controls(size.y * 0.42)
				_text("Esc to go back", size.y * 0.8, 18, Color(0.7, 0.7, 0.7))
		Game.State.INTRO:
			_draw_opening()
		Game.State.LOBBY:
			_text("CO-OP", size.y * 0.27, 40, Color.WHITE)
			if game.multiplayer.is_server():
				_text("%d of %d players here" % [game.lobby_size(), Game.MAX_PLAYERS], size.y * 0.4, 22, Color.WHITE)
				_text("Friends join with one of these addresses:", size.y * 0.5, 16, Color(0.6, 0.6, 0.6))
				_text("     ".join(_addresses()), size.y * 0.56, 22, Color(0.5, 0.9, 0.85))
				_text("Enter to start     Esc to cancel", size.y * 0.8, 18, Color(0.9, 0.3, 0.25))
			else:
				_text(game.menu_note, size.y * 0.45, 20, Color.WHITE)
				_text("Esc to leave", size.y * 0.8, 18, Color(0.7, 0.7, 0.7))
		Game.State.PLAY:
			if not game.player.alive or game.player.escaped:
				_draw_spectator()
			else:
				_draw_play()
			if game.paused:
				draw_rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0, 0.85))
				_text("PAUSED" if not game.co_op() else "MENU (the game is still running)", size.y * 0.27, 40, Color.WHITE)
				_controls(size.y * 0.42)
				_text("Esc to resume     X to leave", size.y * 0.8, 18, Color(0.7, 0.7, 0.7))
		Game.State.DEAD:
			draw_rect(Rect2(Vector2.ZERO, size), _death_black())
			if end_time > (Tuning.KILL_TIME if _dying() else 1.6):
				_text("IT FOUND YOU" if not game.co_op() else "IT FOUND ALL OF YOU", size.y * 0.42, 48, Color(0.8, 0.1, 0.08))
				_text(_again(), size.y * 0.58, 18, Color(0.7, 0.7, 0.7))
		Game.State.WON:
			var soft := clampf((end_time - 3.0) / 1.5, 0.0, 1.0)
			_text("YOU GOT OUT", size.y * 0.72, 48, Color(1, 1, 1, soft))
			_text("%d:%02d     %s" % [int(game.run_time) / 60, int(game.run_time) % 60, _again()], size.y * 0.81, 18, Color(0.75, 0.82, 0.92, soft))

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
		draw_string(font, Vector2(size.x - 170, size.y - bar * 0.42), "[Enter]  skip", HORIZONTAL_ALIGNMENT_RIGHT, 140, 14, Color(0.6, 0.6, 0.6, 0.8 * clampf(6.0 - t, 0.0, 1.0)))

## True while the kill scene on this screen is what ended the run.
func _dying() -> bool:
	return game.kill_clock >= 0.0 and game.kill_clock - end_time < 0.5

func _death_black() -> Color:
	var cut := 1.0 if game.kill_clock > Tuning.KILL_BITE + 0.14 else 0.0
	return Color(0, 0, 0, cut if _dying() else clampf(end_time - 0.3, 0, 1))

func _again() -> String:
	return "Enter for a new facility     Esc for menu" if game.multiplayer.is_server() else "Waiting for the host     Esc for menu"

## Addresses other computers are likely to be able to reach.
func _addresses() -> PackedStringArray:
	var out := PackedStringArray()
	for a in IP.get_local_addresses():
		if a.count(".") == 3 and not a.begins_with("127.") and not a.begins_with("169.254."):
			out.append(a)
	return out

func _draw_spectator() -> void:
	var who := game.watching()
	if game.dead_for < Tuning.KILL_TIME + 0.6 and not game.player.escaped:
		draw_rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0, 1.0 if game.dead_for > Tuning.KILL_BITE + 0.14 else 0.0))
		return
	_text("YOU ESCAPED" if game.player.escaped else "YOU ARE DEAD", size.y * 0.1, 26, Color(0.8, 0.8, 0.8))
	if who:
		_text("Watching player %d" % who.number, size.y * 0.15, 16, Color(0.6, 0.6, 0.6))
	if game.message_left > 0.0:
		_text(game.message, size.y * 0.2, 22, Color(1, 1, 1, minf(1.0, game.message_left)))

func _controls(y: float) -> void:
	for i in CONTROLS.size():
		_text(CONTROLS[i], y + i * 32, 17, Color(0.75, 0.75, 0.75))

func _draw_play() -> void:
	var p := game.player
	if game.kill_clock >= 0.0: # god mode: the scene plays, then lets you go
		if game.kill_clock > Tuning.KILL_BITE + 0.14:
			draw_rect(Rect2(Vector2.ZERO, size), Color.BLACK)
		return
	if game.god:
		_draw_god()
	var c := size / 2
	for contact in p.radar.contacts:
		var fade: float = 1.0 - contact.age / contact.life
		_marker(contact.pos, Color(contact.color, fade), "%s %d m" % [contact.label, int(p.global_position.distance_to(contact.pos))])
	if game.escaping:
		_marker(game.facility.cell_pos(game.facility.exit_cell) + Vector3(0, 1.5, 2), Color(0.5, 1, 0.6), "EXIT")
	draw_circle(c, 1.5, Color(1, 1, 1, 0.5))
	# Tool readout
	var base := Vector2(30, size.y - 60)
	if p.swap_left > 0.0:
		draw_string(font, base, "switching...", HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color(0.6, 0.6, 0.6))
	elif p.tool == Player.Tool.LIDAR:
		draw_string(font, base + Vector2(0, -30), "LIDAR", HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color.WHITE)
		_bar(base, "charge" if p.lidar.charge > 0.0 else "charge: hold R to crank", p.lidar.charge, Color.WHITE)
		var hot := p.lidar.heat > Tuning.LIDAR_CORRUPT_HEAT
		_bar(base + Vector2(0, 32), "OVERHEATING: SCAN DATA CORRUPTING" if p.lidar.glitching else "heat", p.lidar.heat, Color(1, 0.35, 0.2) if hot else Color(0.7, 0.55, 0.3))
	elif p.tool == Player.Tool.FLASH:
		var amber := Color(1.0, 0.65, 0.25)
		draw_string(font, base + Vector2(0, -30), "EMERGENCY LIGHTING", HORIZONTAL_ALIGNMENT_LEFT, -1, 18, amber)
		var reads := "ready: overload the building" if p.flash_charge >= 1.0 else "spent: hold R to crank"
		if game.escaping:
			reads = "no use: the alarm has the circuit"
		elif game.overload_left > 0.0:
			reads = "OVERLOADING"
		_bar(base, reads, p.flash_charge, amber)
	elif p.tool == Player.Tool.TRACKER:
		var green := Color(0.62, 0.95, 0.35)
		var left := game.tracker_uses
		var dead := left <= 0 and game.tracker_left <= 0.0
		draw_string(font, base + Vector2(0, -30), "TRACKER", HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color(0.5, 0.5, 0.5) if dead else green)
		var reads := "SIGNAL LOST" if dead else ("SOUNDING" if game.tracker_left > 0.0 else "collar signals left: %d" % left)
		_bar(base, reads, float(left) / Tuning.TRACKER_USES, green)
	elif p.tool == Player.Tool.PINGER:
		draw_string(font, base + Vector2(0, -30), "PINGER", HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color(0.45, 0.7, 1.0))
		_bar(base, "ready: everyone's device will chirp" if p.ping_cool <= 0.0 else "recharging", 1.0 - p.ping_cool / Tuning.PINGER_COOLDOWN, Color(0.45, 0.7, 1.0))
	else:
		draw_string(font, base + Vector2(0, -30), "RADAR", HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color(1, 0.4, 0.35))
		_bar(base, "battery" if p.radar.battery > 0.0 else "battery: empty", p.radar.battery, Color(0.4, 0.9, 0.5))
		var o := base + Vector2(230, -10)
		draw_arc(o, 32, 0, TAU, 40, Color(1, 0.3, 0.25, 0.4), 1.5)
		if p.radar.active: # up on the dial is where you are facing
			var a := p.radar.angle + p.rotation.y - PI / 2
			draw_line(o, o + Vector2(cos(a), sin(a)) * 32, Color(1, 0.4, 0.3), 2.0)
	var right := Vector2(size.x - 200, size.y - 60)
	_bar(right, "noise", p.loudness / 25.0, Color(1, 0.4, 0.3) if p.loudness > 11.0 else Color(0.8, 0.8, 0.5))
	_bar(right + Vector2(0, 32), "stamina", p.stamina, Color(0.5, 0.3, 0.3) if p.winded else Color(0.5, 0.7, 0.9))
	draw_string(font, Vector2(30, 40), "ESCAPE" if game.escaping else "Panels left: %d" % game.panels_left, HORIZONTAL_ALIGNMENT_LEFT, -1, 17, Color(0.7, 0.7, 0.7))
	if game.message_left > 0.0:
		_text(game.message, size.y * 0.2, 22, Color(1, 1, 1, minf(1.0, game.message_left)))
	if not p.busy:
		var target := p.find_interactable()
		if target:
			_text(target.call("prompt"), size.y * 0.62, 20, Color.WHITE)

func _draw_god() -> void:
	var m := game.monster
	var yellow := Color(1, 0.9, 0.3)
	draw_string(font, Vector2(30, 70), "GOD MODE     [F1] off     [F2] lights %s     [F3] unseen %s" % ["on" if game.bright else "off", "on" if game.unseen else "off"], HORIZONTAL_ALIGNMENT_LEFT, -1, 15, yellow)
	draw_string(font, Vector2(30, 92), "Entity: %s   %.0f m   aggression %.2f   next stalk %.0f s   dread %.2f   %d fps" % [Monster.S.keys()[m.state], game.player.global_position.distance_to(m.global_position), m.aggression, maxf(0.0, m.stalk_rest), game.dread, Engine.get_frames_per_second()], HORIZONTAL_ALIGNMENT_LEFT, -1, 15, yellow)
	_marker(m.global_position + Vector3.UP * 2.9, yellow, "entity")

func _marker(world_pos: Vector3, col: Color, label: String) -> void:
	var cam := game.player.cam
	if cam.is_position_behind(world_pos):
		return
	var s := cam.unproject_position(world_pos)
	draw_circle(s, 9, Color(0, 0, 0, col.a))
	draw_circle(s, 6, col)
	draw_string_outline(font, s + Vector2(10, 5), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, 8, Color(0, 0, 0, col.a))
	draw_string(font, s + Vector2(10, 5), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, col)
