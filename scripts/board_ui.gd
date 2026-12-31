class_name BoardUI
extends Control
## The security desk's screen: speakers, doors and a floor plan.
## Around the working parts, a dying system mutters to itself.
var game: Game
var board: SecurityBoard
var note := ""
var log_lines: Array[String] = []
var typing := "" ## line still being printed
var typed := 0.0
var story := 0 ## which chatter comes next
var opened := 0.0
var popup := "" ## an error box over the status column
var popup_left := 0.0
var popup_in := 2.0

## How the screen is divided up.
const FULL := Vector2(1060, 588)
const IN := 16.0 ## from the edge of the screen
const BETWEEN := 10.0 ## two windows
const TOP := 46.0 ## under the title
const TALL := 384.0 ## the three windows side by side
const LEFT := 276.0 ## how wide they are; the plan has the rest
const RIGHT := 206.0
const LOG := 112.0

const TEAL := Color(0.5, 0.9, 0.85)
const RED := Color(1.0, 0.36, 0.26)
const AMBER := Color(1.0, 0.75, 0.25)
const GREY := Color(0.4, 0.42, 0.42)
const LETTERS := "ABCDEFGHIJ"
const CHATTER: Array[String] = [
	"Attempting to transmit distress call...", "    no carrier. Retry in 30 s.",
	"Polling surface relay 1 ... timeout", "Polling surface relay 2 ... timeout",
	"Personnel check-in overdue: 41 of 41", "    supervisor notified. Supervisor overdue.",
	"Containment chamber: door position UNKNOWN", "    last contact with occupant 03:12:44",
	"Attempting to transmit distress call...", "    channel busy: repeating audio on all frequencies",
	"Audio matches: STAFF, 7 voices. Location: chamber.", "    chamber reports 0 occupants",
	"Restraint telemetry: collar 98 bpm ... 0 bpm ... 0 bpm", "Disk 2 read error at sector 0x3F1C",
	"Evacuation order 3 not acknowledged", "Attempting to transmit distress call...",
	"    transmission sent. Reply received.", "    reply is this transmission, 4 seconds early",
	"Camera 06: signal lost", "Camera 11: signal lost", "Camera 14: lens obstructed from inside",
	"Purge of lower level refused: life signs present", "    life signs do not match any record",
]
const ERRORS: Array[String] = [
	"0x1F  PROCESS NOT RESPONDING", "MEMORY PARITY FAULT", "SURFACE LINK LOST", "CAMERA BUS: NO DEVICES",
	"CLOCK DRIFT  +00:14:07", "OCCUPANT RECORD CORRUPT", "BACKUP POWER  LOW", "UNKNOWN USER LOGGED IN",
]

func _ready() -> void:
	visible = false

func open(b: SecurityBoard) -> void:
	board = b
	note = ""
	opened = 0.0
	Sfx.play("flicker", -20.0, 1.6)
	visible = true

func close() -> void:
	if visible:
		visible = false
		if game.player:
			game.player.busy = false

func _process(dt: float) -> void:
	if not visible:
		return
	opened += dt
	# The log types itself out
	if typed >= typing.length() + 14:
		if typing != "":
			log_lines.append(typing)
		if log_lines.size() > 6:
			log_lines.pop_front()
		typing = CHATTER[story % CHATTER.size()]
		story += 1
		typed = 0.0
	var before := int(typed)
	typed += dt * 26.0
	if int(typed) != before and int(typed) < typing.length() and int(typed) % 3 == 0:
		Sfx.play("key", -34.0, randf_range(0.9, 1.2))
	popup_left -= dt
	popup_in -= dt
	if popup_in <= 0.0:
		popup = ERRORS.pick_random()
		popup_left = 1.7
		popup_in = randf_range(4.0, 8.0)
		Sfx.play("buzzer", -36.0, 2.0)
	queue_redraw()

## [name, reading, how bad: 0 fine, 1 worrying, 2 failed]. The first six are real.
func systems() -> Array:
	var b := game.broken
	var doors_bad: int = b.get("doors", 0)
	return [
		["LOCKDOWN", "%d PANEL%s UP" % [game.panels_left, "" if game.panels_left == 1 else "S"] if game.panels_left > 0 else "LIFTED", 1 if game.panels_left > 0 else 0],
		["DOOR CONTROL", "FAULT LVL %d" % doors_bad if doors_bad else "NOMINAL", 2 if doors_bad else 0],
		["VENTILATION", "ERROR" if b.has("ventilation") else "NOMINAL", 2 if b.has("ventilation") else 0],
		["SPRINKLERS", "ERROR" if b.has("sprinklers") else "ARMED", 2 if b.has("sprinklers") else 0],
		["EMERG. LIGHTS", "ERROR" if b.has("lights") else "STANDBY", 2 if b.has("lights") else 0],
		["AIRLOCKS", "CYCLING" if not game.cycling.is_empty() else "SEALED", 1 if not game.cycling.is_empty() else 0],
		["MAIN POWER", "OFFLINE", 2],
		["AUX POWER", "%d%%" % (31 + int(3.0 * sin(Time.get_ticks_msec() * 0.0007))), 1],
		["CONTAINMENT", "BREACH", 2],
		["SURFACE LINK", "ERROR", 2],
	]

## Speakers come first, then blast doors, numbered straight through.
func toggle(i: int) -> void:
	note = ""
	var door := i - board.speakers.size()
	if i >= 0 and door < 0:
		game.request_speaker(board.speakers[i].index, not board.speakers[i].on)
	elif door >= 0 and door < board.doors.size():
		game.request_door(board.doors[door].index, not board.doors[door].closed)
	else:
		return
	Sfx.play("swap", -8.0)
	game.player.make_noise(Tuning.NOISE_BOARD)

func _unhandled_input(e: InputEvent) -> void:
	if not visible or (game.state != Game.State.PLAY or game.paused):
		return
	if e.is_action_pressed("pause") or e.is_action_pressed("interact"):
		get_viewport().set_input_as_handled()
		close()
	elif e is InputEventKey and e.pressed and not e.echo and e.physical_keycode >= KEY_1 and e.physical_keycode <= KEY_9:
		get_viewport().set_input_as_handled()
		toggle(e.physical_keycode - KEY_1)

## How far down the middle of the log is: the tutorial lays its page over it.
static func log_middle(screen: Vector2) -> float:
	return floorf((screen.y - FULL.y) / 2 + TOP + TALL + BETWEEN + LOG / 2)

func _write(p: Vector2, text: String, px := 14, col := TEAL) -> void:
	draw_string(Style.DIAL, p, text, HORIZONTAL_ALIGNMENT_LEFT, -1, px, col)

## The same, ending at p.
func _write_right(p: Vector2, text: String, px := 14, col := TEAL) -> void:
	_write(p - Vector2(Style.wide_of(text, px, Style.DIAL), 0), text, px, col)

func _box(r: Rect2, title: String) -> void:
	draw_rect(r, Color(0.03, 0.06, 0.065))
	draw_rect(r, TEAL * Color(1, 1, 1, 0.3), false, 1.0)
	draw_rect(Rect2(r.position, Vector2(r.size.x, 19)), TEAL * Color(1, 1, 1, 0.13))
	_write(r.position + Vector2(7, 14), title, 12, TEAL * 0.85)

func _draw() -> void:
	if board == null:
		return
	var blink := Time.get_ticks_msec() % 900 < 500
	var jump := Vector2(randf_range(-3, 3), 0) if randf() < 0.015 else Vector2.ZERO # a bad cable
	var full := Rect2((size / 2 - FULL / 2).floor(), FULL)
	Style.housing(self, full)
	draw_set_transform(jump)
	var o := full.position
	draw_rect(full, Color(0.012, 0.028, 0.03))
	if opened < 0.22: # warming up
		var h := full.size.y * opened / 0.22
		draw_rect(Rect2(o.x, full.get_center().y - h / 2, full.size.x, maxf(3.0, h)), TEAL * Color(1, 1, 1, 0.25))
		draw_set_transform(Vector2.ZERO)
		return
	_write(o + Vector2(IN, 29), "SITE SECURITY  //  STATION %d" % (game.facility.boards.find(board) + 1), 20)
	var secs := int(game.run_time)
	_write_right(o + Vector2(FULL.x - IN, 29), "EMERGENCY POWER   T+%02d:%02d   USER: --none--" % [secs / 60, secs % 60], 14, AMBER if blink else AMBER * 0.6)
	draw_line(o + Vector2(IN, 38), o + Vector2(FULL.x - IN, 38), TEAL * 0.4, 1.0)
	_draw_controls(o + Vector2(IN, TOP))
	_draw_map(Rect2(o + Vector2(IN + LEFT + BETWEEN, TOP), Vector2(FULL.x - IN * 2 - LEFT - RIGHT - BETWEEN * 2, TALL)), blink)
	_draw_status(o + Vector2(FULL.x - IN - RIGHT, TOP), blink)
	var term := Rect2(o + Vector2(IN, TOP + TALL + BETWEEN), Vector2(FULL.x - IN * 2, LOG))
	_box(term, "SYSTEM LOG")
	var lines := log_lines.slice(-5) + [typing.left(int(typed)) + ("_" if blink else "")]
	for i in lines.size():
		var line: String = lines[i]
		_write(term.position + Vector2(10, 33 + i * 15), ("> " if not line.begins_with(" ") else "  ") + line, 13, TEAL * (0.66 + 0.06 * i))
	_write(o + Vector2(IN, FULL.y - 13), "[1]-[9]  SWITCH.  CAUTION: AUDIBLE SWITCHGEAR     {interact} / [Esc]  STEP AWAY".format(Settings.names()), 14, TEAL * 0.8)
	if note != "":
		_write_right(o + Vector2(FULL.x - IN, FULL.y - 13), note, 14, RED)
	# Scan lines, and a band rolling down the glass
	for y in range(0, int(full.size.y), 3):
		draw_line(o + Vector2(0, y), o + Vector2(full.size.x, y), Color(0, 0, 0, 0.22), 1.0)
	var roll := fmod(Time.get_ticks_msec() * 0.09, full.size.y + 120.0) - 120.0
	var band := Rect2(o + Vector2(0, roll), Vector2(full.size.x, 90)).intersection(full)
	draw_rect(band, Color(0.6, 1.0, 0.95, 0.022))
	draw_set_transform(Vector2.ZERO)

func _draw_controls(o: Vector2) -> void:
	# Three speakers have all the room they like. More have to move up, and the doors down.
	var step := 42.0 if board.speakers.size() <= 3 else 33.0
	var tall := 160.0 if board.speakers.size() <= 3 else 28.0 + step * board.speakers.size()
	_box(Rect2(o, Vector2(LEFT, tall)), "PUBLIC ADDRESS")
	for i in board.speakers.size():
		var s := board.speakers[i]
		var col := GREY if s.dead else (RED if s.on else TEAL)
		var y := (42.0 if step > 40.0 else 38.0) + i * step
		_write(o + Vector2(12, y), "[%d]  %s" % [i + 1, s.label], 18, col)
		_write(o + Vector2(160, y), "DESTROYED" if s.dead else ("BROADCASTING" if s.on else "STANDBY"), 15, col)
		if s.near_panel:
			_write(o + Vector2(46, y + (17 if step > 40.0 else 14)), "PANEL ADJACENT", 12, col * 0.8)
	o.y += tall + BETWEEN
	_box(Rect2(o, Vector2(LEFT, TALL - tall - BETWEEN)), "BLAST DOORS")
	if board.doors.is_empty():
		_write(o + Vector2(12, 44), "NO CIRCUIT AT THIS STATION", 14, RED * 0.8)
		_write(o + Vector2(12, 66), "SEE OTHER STATION", 13, TEAL * 0.6)
	for i in board.doors.size():
		var d := board.doors[i]
		var col := GREY if d.broken else (RED if d.closed else AMBER)
		_write(o + Vector2(12, 44 + i * 27), "[%d]  DOOR %s" % [board.speakers.size() + i + 1, LETTERS[d.index % 10]], 18, col)
		_write(o + Vector2(160, 44 + i * 27), "WRECKED" if d.broken else ("CLOSED" if d.closed else "OPEN"), 15, col)

func _draw_status(o: Vector2, blink: bool) -> void:
	var list := systems()
	_box(Rect2(o, Vector2(RIGHT, TALL)), "SYSTEMS")
	for i in list.size():
		var r := Rect2(o + Vector2(7, 26 + i * 35.6), Vector2(RIGHT - 14, 31))
		var bad: int = list[i][2]
		var col: Color = [TEAL * 0.8, AMBER, RED][bad]
		# Failed systems flash, not quite in step with each other
		var flash := bad == 2 and (Time.get_ticks_msec() + i * 170) % 1100 < 550
		draw_rect(r, col * Color(1, 1, 1, 0.38 if flash else 0.08))
		draw_rect(r, col * Color(1, 1, 1, 0.6), false, 1.0)
		_write(r.position + Vector2(8, 20), list[i][0], 12, TEAL * 0.8)
		_write(r.position + Vector2(104, 20), list[i][1], 13, Color.WHITE if flash else col)
	if popup_left > 0.0:
		var r := Rect2(o + Vector2(RIGHT - 262 - 12, TALL + BETWEEN + 32), Vector2(262, 66)) # over the log
		draw_rect(r, Color(0.16, 0.02, 0.015, 0.97))
		draw_rect(r, RED if blink else RED * 0.5, false, 2.0)
		draw_rect(Rect2(r.position, Vector2(r.size.x, 22)), RED * Color(1, 1, 1, 0.8 if blink else 0.4))
		_write(r.position + Vector2(8, 16), "ERROR", 14, Color.WHITE)
		_write(r.position + Vector2(8, 46), popup, 13, RED)

func _draw_map(map: Rect2, blink: bool) -> void:
	_box(map, "FLOOR PLAN")
	var fac := game.facility
	var area := fac.bounds()
	var px := minf((map.size.x - 24) / area.size.x, (map.size.y - 44) / area.size.y) # pixels per cell
	var k := px / Facility.CELL
	var origin := map.position + Vector2(0, 10) + (map.size - Vector2(area.size) * px) / 2 - Vector2(area.position) * px
	for cell: Vector2i in fac.voids: # open air around the catwalks
		draw_rect(Rect2(origin + Vector2(cell) * px, Vector2(px, px)), Color(0.02, 0.035, 0.04))
	for cell in fac.cells:
		var room: int = fac.room_of[cell]
		var fill := Color(0.1, 0.17, 0.18)
		if room >= 0:
			fill = Color(0.06, 0.11, 0.12)
			match fac.rooms[room].kind:
				Facility.Kind.SECURITY: fill = Color(0.08, 0.3, 0.29)
				Facility.Kind.SHAFT, Facility.Kind.GENERATOR: fill = Color(0.02, 0.035, 0.04)
				Facility.Kind.COOLANT: fill = Color(0.03, 0.20, 0.24)
				Facility.Kind.CONTAINMENT: fill = Color(0.30, 0.05, 0.04) if blink else Color(0.15, 0.03, 0.03)
		var at := origin + Vector2(cell) * px
		draw_rect(Rect2(at, Vector2(px, px)), fill)
	for cell in fac.cells:
		if fac.is_catwalk(fac.kind_at(cell)):
			var mid := origin + (Vector2(cell) + Vector2(0.5, 0.5)) * px
			for n in fac.ways(cell):
				draw_line(mid, mid + Vector2(n - cell) * px / 2, Color(0.24, 0.36, 0.36), px * 0.4)
	for cell in fac.cells:
		for d in fac.wall_dirs(cell):
			var mid := origin + (Vector2(cell) + Vector2(0.5, 0.5) + Vector2(d) * 0.5) * px
			var half := Vector2(d.y, d.x) * px * 0.5
			draw_line(mid - half, mid + half, TEAL * 0.6, 1.0)
	for room in fac.rooms:
		var c := origin + (Vector2(room.rect.position) + Vector2(room.rect.size) / 2) * px
		var label := Facility.KIND_NAMES[room.kind]
		_write(c - Vector2(Style.wide_of(label, 10, Style.DIAL) / 2, -3), label, 10, RED if room.kind == Facility.Kind.CONTAINMENT else TEAL * 0.5)
	for a in fac.airlocks:
		var c := origin + (Vector2(a[0]) + Vector2(0.5, 0.5)) * px
		_write(c - Vector2(7, -4), "AL", 10, AMBER * 0.8)
		for d: BlastDoor in [a[1], a[2]]:
			_door_mark(d, origin, k, px, AMBER * (0.9 if d.closed else 0.35))
	for panel in fac.panels: # only the ones that are down: the rest are yours to find
		if panel.dead:
			var p := origin + Vector2(panel.global_position.x, panel.global_position.z) * k
			var col := GREY if panel.smashed else Panel3D.HACKED
			draw_line(p - Vector2(5, 5), p + Vector2(5, 5), col, 2.0)
			draw_line(p - Vector2(5, -5), p + Vector2(5, -5), col, 2.0)
			_write(p + Vector2(8 if p.x < map.end.x - 65 else -56, 4), "SMASHED" if panel.smashed else "HACKED", 10, col)
	for i in board.speakers.size():
		var s := board.speakers[i]
		var col := GREY if s.dead else (RED if s.on else TEAL)
		var p := origin + Vector2(s.global_position.x, s.global_position.z) * k
		draw_rect(Rect2(p - Vector2(5, 5), Vector2(10, 10)), col)
		_write(p + Vector2(8, 5), str(i + 1), 14, col)
		if s.on: # rings of sound
			draw_arc(p, 8.0 + fmod(Time.get_ticks_msec() * 0.03, 22.0), 0, TAU, 24, col * Color(1, 1, 1, 0.5), 1.0)
	for i in board.doors.size():
		var d := board.doors[i]
		var col := GREY if d.broken else (RED if d.closed else AMBER)
		var p := _door_mark(d, origin, k, px, col)
		_write(p + Vector2(5, -5), str(board.speakers.size() + i + 1), 14, col)
	var exit := origin + (Vector2(fac.exit_cell) + Vector2(0.5, 0.5)) * px
	_write(exit + Vector2(px * 0.7, 4), "EXIT", 12)
	var here := origin + Vector2(board.global_position.x, board.global_position.z) * k
	draw_circle(here, 5, Color.WHITE)
	_write(here + Vector2(8, 4), "HERE", 12, Color.WHITE)

func _door_mark(d: BlastDoor, origin: Vector2, k: float, px: float, col: Color) -> Vector2:
	var p := origin + Vector2(d.global_position.x, d.global_position.z) * k
	var half := (Vector2(0, 1) if d.cells[0].y == d.cells[1].y else Vector2(1, 0)) * px * 0.6
	draw_line(p - half, p + half, col, 4.0)
	return p
