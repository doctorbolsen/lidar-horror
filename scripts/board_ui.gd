class_name BoardUI
extends Control
## Speaker switchboard with a floor plan of the facility.
var game: Game
var board: SecurityBoard

func _ready() -> void:
	visible = false

func open(b: SecurityBoard) -> void:
	board = b
	visible = true

func close() -> void:
	if visible:
		visible = false
		if game.player:
			game.player.busy = false

func _process(_dt: float) -> void:
	if visible:
		queue_redraw()

func toggle(i: int) -> void:
	if i >= 0 and i < board.speakers.size():
		game.request_speaker(board.speakers[i].index, not board.speakers[i].on)
		Sfx.play("swap", -8.0)

func _unhandled_input(e: InputEvent) -> void:
	if not visible or (game.state != Game.State.PLAY or game.paused):
		return
	if e.is_action_pressed("pause") or e.is_action_pressed("interact"):
		get_viewport().set_input_as_handled()
		close()
	elif e is InputEventKey and e.pressed and not e.echo and e.physical_keycode >= KEY_1 and e.physical_keycode <= KEY_9:
		get_viewport().set_input_as_handled()
		toggle(e.physical_keycode - KEY_1)

func _draw() -> void:
	if board == null:
		return
	var font := get_theme_default_font()
	var c := size / 2
	var teal := Color(0.5, 0.9, 0.85)
	draw_rect(Rect2(c - Vector2(380, 200), Vector2(760, 400)), Color(0.02, 0.04, 0.05, 0.95))
	draw_rect(Rect2(c - Vector2(380, 200), Vector2(760, 400)), teal * 0.5, false, 2.0)
	draw_string(font, c + Vector2(-350, -160), "PUBLIC ADDRESS SYSTEM", HORIZONTAL_ALIGNMENT_LEFT, -1, 20, teal)
	var map := Rect2(c + Vector2(40, -150), Vector2(300, 300))
	draw_rect(map, Color(0.05, 0.09, 0.1))
	var fac := game.facility
	var area := fac.bounds()
	var px := 280.0 / maxi(area.size.x, area.size.y) # pixels per cell
	var k := px / Facility.CELL
	var origin := map.position + (map.size - Vector2(area.size) * px) / 2 - Vector2(area.position) * px
	for cell in fac.cells:
		var room: int = fac.room_of[cell]
		var fill := Color(0.12, 0.2, 0.21) if room < 0 else (Color(0.1, 0.32, 0.31) if fac.rooms[room].kind == Facility.Kind.SECURITY else Color(0.08, 0.14, 0.15))
		draw_rect(Rect2(origin + Vector2(cell) * px, Vector2(px, px)), fill)
	for cell in fac.cells:
		for d in fac.wall_dirs(cell):
			var mid := origin + (Vector2(cell) + Vector2(0.5, 0.5) + Vector2(d) * 0.5) * px
			var half := Vector2(d.y, d.x) * px * 0.5
			draw_line(mid - half, mid + half, teal * 0.6, 1.0)
	var here := origin + Vector2(board.global_position.x, board.global_position.z) * k
	var exit := origin + (Vector2(fac.exit_cell) + Vector2(0.5, 0.5)) * px
	draw_string(font, exit + Vector2(px * 0.7, 4), "EXIT", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, teal)
	draw_circle(here, 5, Color.WHITE)
	draw_string(font, here + Vector2(8, 4), "you", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color.WHITE)
	for i in board.speakers.size():
		var s := board.speakers[i]
		var col := Color(0.4, 0.4, 0.4) if s.dead else (Color(1, 0.4, 0.3) if s.on else teal)
		var status := "DESTROYED" if s.dead else ("ON" if s.on else "off")
		var y := -110 + i * 55
		draw_string(font, c + Vector2(-350, y), "[%d]  %s   %s" % [i + 1, s.label, status], HORIZONTAL_ALIGNMENT_LEFT, -1, 20, col)
		if s.near_panel:
			draw_string(font, c + Vector2(-310, y + 20), "beside a lockdown panel", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, col * 0.8)
		var p := origin + Vector2(s.global_position.x, s.global_position.z) * k
		draw_rect(Rect2(p - Vector2(5, 5), Vector2(10, 10)), col)
		draw_string(font, p + Vector2(8, 5), str(i + 1), HORIZONTAL_ALIGNMENT_LEFT, -1, 14, col)
	draw_string(font, c + Vector2(-350, 180), "Number keys toggle speakers     [E] or [Esc] step away", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, teal * 0.8)
