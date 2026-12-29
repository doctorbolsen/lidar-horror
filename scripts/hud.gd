class_name Hud
extends Control
var game: Game
var end_time := 0.0
var font: Font

const CONTROLS := [
	"WASD  move          Shift  sprint (loud)          Ctrl / C  crouch (silent)",
	"1  lidar     2  radar     Q  swap          Hold left mouse  use tool",
	"Hold R  crank the lidar (noisy)          Mouse wheel  beam spread",
	"E  interact          Esc  pause",
]

func _ready() -> void:
	font = get_theme_default_font()

func _process(dt: float) -> void:
	end_time += dt
	queue_redraw()

func _text(s: String, y: float, px: int, col: Color) -> void:
	draw_string_outline(font, Vector2(0, y), s, HORIZONTAL_ALIGNMENT_CENTER, size.x, px, 10, Color(0, 0, 0, col.a if game.state != Game.State.WON else 0.0))
	draw_string(font, Vector2(0, y), s, HORIZONTAL_ALIGNMENT_CENTER, size.x, px, col)

func _bar(p: Vector2, label: String, v: float, col: Color) -> void:
	draw_string(font, p + Vector2(0, -6), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(0.6, 0.6, 0.6))
	draw_rect(Rect2(p, Vector2(170, 7)), Color(0.13, 0.13, 0.13))
	draw_rect(Rect2(p, Vector2(170 * clampf(v, 0, 1), 7)), col)

func _draw() -> void:
	match game.state:
		Game.State.MENU:
			draw_rect(Rect2(Vector2.ZERO, size), Color.BLACK)
			_text("LIDAR HORROR", size.y * 0.27, 54, Color.WHITE)
			_text("Break the lockdown panels, then get out. It hunts by sound.", size.y * 0.35, 18, Color(0.65, 0.65, 0.65))
			_controls(size.y * 0.48)
			_text("Enter to begin     Esc to quit", size.y * 0.85, 20, Color(0.9, 0.3, 0.25))
		Game.State.PLAY:
			_draw_play()
		Game.State.PAUSED:
			draw_rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0, 0.85))
			_text("PAUSED", size.y * 0.27, 40, Color.WHITE)
			_controls(size.y * 0.42)
			_text("Esc to resume     X to quit", size.y * 0.8, 18, Color(0.7, 0.7, 0.7))
		Game.State.DEAD:
			draw_rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0, clampf(end_time - 0.9, 0, 1)))
			if end_time > 1.6:
				_text("IT FOUND YOU", size.y * 0.42, 48, Color(0.8, 0.1, 0.08))
				_text("Enter for a new facility     Esc to quit", size.y * 0.58, 18, Color(0.7, 0.7, 0.7))
		Game.State.WON:
			draw_rect(Rect2(Vector2.ZERO, size), Color(1, 1, 1, clampf(end_time, 0, 1)))
			_text("YOU GOT OUT", size.y * 0.42, 48, Color.BLACK)
			_text("%d:%02d   Enter to go again     Esc to quit" % [int(game.run_time) / 60, int(game.run_time) % 60], size.y * 0.58, 18, Color(0.2, 0.2, 0.2))

func _controls(y: float) -> void:
	for i in CONTROLS.size():
		_text(CONTROLS[i], y + i * 32, 17, Color(0.75, 0.75, 0.75))

func _draw_play() -> void:
	var p := game.player
	var c := size / 2
	for contact in p.radar.contacts:
		var fade: float = 1.0 - contact.age / Tuning.RADAR_DOT_LIFE
		_marker(contact.pos, Color(1, 0.25, 0.2, fade), "%d m" % int(p.global_position.distance_to(contact.pos)))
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

func _marker(world_pos: Vector3, col: Color, label: String) -> void:
	var cam := game.player.cam
	if cam.is_position_behind(world_pos):
		return
	var s := cam.unproject_position(world_pos)
	draw_circle(s, 9, Color(0, 0, 0, col.a))
	draw_circle(s, 6, col)
	draw_string_outline(font, s + Vector2(10, 5), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, 8, Color(0, 0, 0, col.a))
	draw_string(font, s + Vector2(10, 5), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, col)
