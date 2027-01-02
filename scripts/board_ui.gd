class_name BoardUI
extends Control
## The security desk's screen: speakers, doors and a floor plan.
## The rest of the building has been shut down, and hardly anything on it moves.
var game: Game
var board: SecurityBoard
var note := ""
var picked := 0 ## the switch that a controller is on
var opened := 0.0
## What this run has added to the log: [when, words]. The rest of it only depends on the
## time, so every office says the same, and opening one changes nothing.
var happened: Array[Array] = []
var _run := 0 ## the world that is about
var _lifted := INF ## when the way out opened: no more calls after that
var _panels := 0 ## as they were a moment ago
var _broken := {}
var _wrecked := {}
var _sample := 0 ## what the cloning tank was doing: see Game.Sample
## What the sensors under the floor have made of the entity: [when, where], where being the
## middle of a cell. Worked out on every computer, from what it knows anyway.
var felt: Array[Array] = []
var _last_felt := Vector3.INF ## where it was at the last reading
var _reading := -1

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
const LETTERS := "ABCDEFGHIJKLMNOP"
const GONE := Color(0.62, 0.68, 0.67) ## shut down on purpose: no fault, and no colour
const ROWS := 6 ## lines in each half of the log
const TYPING := 26.0 ## letters a second
const NAME := "########" ## somebody has blacked it out
const HOUR := 3600.0
## From before the run (below 0), and its first moments.
const EARLIER: Array[Array] = [
	[-31.2 * HOUR, "USER " + NAME + "  OVERRIDE: CONTAINMENT LOCK"],
	[-31.1 * HOUR, "USER " + NAME + "  OVERRIDE: SURFACE LINK"],
	[0.0, "LOCKDOWN. SOURCE: DEVICES"],
	[2.0, "CONTAINMENT LOCK RELEASED"],
	[5.0, "SURFACE LINK CUT"],
]
const CALLS: Array[float] = [40.0, 210.0, 540.0] ## the desk calls for help by itself, then gives up
const NO_REPLY := 15.0 ## how long it waits for an answer
const FAULTS := {"doors": "DOOR SYSTEM FAULT", "ventilation": "VENTILATION FAULT", "sprinklers": "SPRINKLERS RELEASED", "lights": "EMERGENCY LIGHTING FAULT"}

func _ready() -> void:
	visible = false

func open(b: SecurityBoard) -> void:
	board = b
	picked = 0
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
	_watch()
	if not visible:
		return
	opened += dt
	for e in reports():
		if e[0] < dt:
			Sfx.play("radar_tick", -22.0, 0.7)
	# Only a line that has just come in types itself out
	var last: Array = entries().back()
	var typed: float = (game.run_time - last[0]) * TYPING
	if typed < last[1].length() and int(typed) != int(typed - dt * TYPING) and int(typed) % 3 == 0:
		Sfx.play("key", -34.0, randf_range(0.9, 1.2))
	queue_redraw()

## Notes down what goes wrong, whether anybody is at a desk or not.
func _watch() -> void:
	if game.state != Game.State.PLAY:
		return
	if _run != game.world.get_instance_id():
		_run = game.world.get_instance_id()
		_lifted = INF
		happened.clear()
		_panels = game.facility.panels.size()
		_broken = {}
		_wrecked = {}
		_sample = 0
		felt.clear()
		_last_felt = Vector3.INF
		_reading = -1
	_feel()
	if game.panels_left < _panels:
		_panels = game.panels_left
		_note("LOCKDOWN PANEL LOST. %d LEFT" % _panels if _panels > 0 else "LOCKDOWN LIFTED")
		if _panels <= 0:
			_lifted = game.run_time
	for kind: String in game.broken:
		if game.broken[kind] != _broken.get(kind, 0):
			if not _broken.has(kind): # the column beside it keeps count
				_note(FAULTS[kind])
			_broken[kind] = game.broken[kind]
	for d in game.facility.blast_doors:
		if d.broken and not _wrecked.has(d.index):
			_wrecked[d.index] = true
			_note("AIRLOCK DOOR WRECKED" if d.airlock >= 0 else "DOOR %s WRECKED" % LETTERS[d.index % LETTERS.length()])

	if game.sample != _sample:
		_sample = game.sample
		_note(["", "TANK 00 STARTED. NO OPERATOR", "TANK 00: SUBJECT VIABLE", "TANK 00 OPENED FROM INSIDE"][_sample])
## Every few seconds they notice what has moved over them. Not what keeps still, and not in
## the echo test chamber, whose floor hangs free.
func _feel() -> void:
	var now := int(game.run_time / Tuning.FEED_EVERY)
	if now == _reading:
		return
	_reading = now
	var under := Crawlways.inside(game.monster.global_position)
	felt = felt.filter(func(e: Array) -> bool: return game.run_time - e[0] < Tuning.FEED_LAG + Tuning.FEED_LIFE)
	var at := game.monster.global_position * Vector3(1, 0, 1)
	var moved := _last_felt != Vector3.INF and at.distance_to(_last_felt) > Tuning.FEED_MOVED
	_last_felt = at if not under else Vector3.INF # the tunnels run below those floors
	if moved and not under and not game.facility.dead_air(at):
		felt.append([game.run_time, game.facility.cell_pos(game.facility.cell_of(at))])

## What has got as far as the screen: [how old it looks, where].
func reports() -> Array[Array]:
	var out: Array[Array] = []
	for e in felt:
		var age: float = game.run_time - e[0] - Tuning.FEED_LAG
		if age >= 0.0 and age < Tuning.FEED_LIFE:
			out.append([age, e[1]])
	return out

func _note(words: String) -> void:
	happened.append([game.run_time, words])

## The whole log so far, oldest first: [when, words].
func entries() -> Array[Array]:
	var now := game.run_time
	var out: Array[Array] = EARLIER.filter(func(e: Array) -> bool: return e[0] <= now)
	for i in CALLS.size():
		if CALLS[i] > minf(now, _lifted):
			break
		out.append([CALLS[i], "DISTRESS CALL %d OF %d ... %s" % [i + 1, CALLS.size(), "NOT ACKNOWLEDGED" if CALLS[i] + NO_REPLY <= now else ""]])
	out.append_array(happened)
	out.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	return out

static func stamp(when: float) -> String:
	var secs := int(absf(when))
	if when < 0.0:
		return "T-%02d:%02d:%02d" % [secs / 3600, secs / 60 % 60, secs % 60]
	return "T+%02d:%02d" % [secs / 60, secs % 60]

## [name, reading, how bad: 0 fine, 1 worrying, 2 failed, 3 shut down]. The first six are real.
func systems() -> Array:
	var b := game.broken
	var doors_bad: int = b.get("doors", 0)
	# An airlock is only shut on both sides while it cycles. Guests can see that too.
	var cycling := game.facility.airlocks.any(func(a: Array) -> bool: return a[1].closed and a[2].closed)
	return [
		["LOCKDOWN", "%d PANEL%s UP" % [game.panels_left, "" if game.panels_left == 1 else "S"] if game.panels_left > 0 else "LIFTED", 1 if game.panels_left > 0 else 0],
		["DOOR CONTROL", "FAULT LVL %d" % doors_bad if doors_bad else "STANDBY", 2 if doors_bad else 0],
		["VENTILATION", "FAULT" if b.has("ventilation") else "MINIMUM", 2 if b.has("ventilation") else 0],
		["SPRINKLERS", "OPEN" if b.has("sprinklers") else "ARMED", 1 if b.has("sprinklers") else 0],
		["EMERG. LIGHTS", "FAULT" if b.has("lights") else "LOW", 2 if b.has("lights") else 0],
		["AIRLOCKS", "CYCLING" if cycling else "SEALED", 1 if cycling else 0],
		["MAIN POWER", "SHUT DOWN", 3],
		["SITE ACTIVITY", "1%", 3],
		["SURFACE LINK", "CUT", 3],
		["CONTAINMENT", "RELEASED", 2],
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
	if Pad.active and MenuRows.way(e).y != 0:
		get_viewport().set_input_as_handled()
		picked = posmod(picked + MenuRows.way(e).y, board.speakers.size() + board.doors.size())
		MenuRows.tick(self)
	elif Pad.active and MenuRows.enter(e):
		get_viewport().set_input_as_handled()
		toggle(picked)
	elif e.is_action_pressed("pause") or e.is_action_pressed("interact"):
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
	var full := Rect2((size / 2 - FULL / 2).floor(), FULL)
	Style.housing(self, full)
	var o := full.position
	draw_rect(full, Color(0.012, 0.028, 0.03))
	if opened < 0.22: # warming up
		var h := full.size.y * opened / 0.22
		draw_rect(Rect2(o.x, full.get_center().y - h / 2, full.size.x, maxf(3.0, h)), TEAL * Color(1, 1, 1, 0.25))
		return
	_write(o + Vector2(IN, 29), "SITE SECURITY  //  STATION %d" % (game.facility.boards.find(board) + 1), 20)
	var secs := int(game.run_time)
	_write_right(o + Vector2(FULL.x - IN, 29), "EMERGENCY POWER   T+%02d:%02d   USER: --none--" % [secs / 60, secs % 60], 14, AMBER * 0.8)
	draw_line(o + Vector2(IN, 38), o + Vector2(FULL.x - IN, 38), TEAL * 0.4, 1.0)
	_draw_controls(o + Vector2(IN, TOP))
	_draw_map(Rect2(o + Vector2(IN + LEFT + BETWEEN, TOP), Vector2(FULL.x - IN * 2 - LEFT - RIGHT - BETWEEN * 2, TALL)))
	_draw_status(o + Vector2(FULL.x - IN - RIGHT, TOP))
	var term := Rect2(o + Vector2(IN, TOP + TALL + BETWEEN), Vector2(FULL.x - IN * 2, LOG))
	_draw_log(term, blink)
	_write(o + Vector2(IN, FULL.y - 13), Pad.says("D-pad  CHOOSE   [Enter]  SWITCH.  CAUTION: AUDIBLE SWITCHGEAR     [Esc]  STEP AWAY" if Pad.active else "[1]-[9]  SWITCH.  CAUTION: AUDIBLE SWITCHGEAR     {interact} / [Esc]  STEP AWAY".format(Settings.names())), 14, TEAL * 0.8)
	if note != "":
		_write_right(o + Vector2(FULL.x - IN, FULL.y - 13), note, 14, RED)
	# Scan lines, and a band rolling down the glass
	for y in range(0, int(full.size.y), 3):
		draw_line(o + Vector2(0, y), o + Vector2(full.size.x, y), Color(0, 0, 0, 0.22), 1.0)
	var roll := fmod(Time.get_ticks_msec() * 0.03, full.size.y + 120.0) - 120.0
	var band := Rect2(o + Vector2(0, roll), Vector2(full.size.x, 90)).intersection(full)
	draw_rect(band, Color(0.6, 1.0, 0.95, 0.022))

## The first lines stay in the left half. Whatever follows goes by in the right.
func _draw_log(term: Rect2, blink: bool) -> void:
	_box(term, "SYSTEM LOG")
	var all := entries()
	var half := term.size.x / 2
	draw_line(term.position + Vector2(half, 25), term.position + Vector2(half, LOG - 6), TEAL * Color(1, 1, 1, 0.15), 1.0)
	var wide := func(text: String) -> float: return Style.wide_of(text, 13, Style.DIAL)
	for i in all.size():
		var row := i
		if i >= ROWS:
			row = i - maxi(ROWS, all.size() - ROWS)
			if row < 0: # gone by
				continue
		var at := term.position + Vector2(10 + (half if i >= ROWS else 0.0), 33 + row * 15)
		var words: String = all[i][1]
		var typed := int((game.run_time - all[i][0]) * TYPING) if i == all.size() - 1 else words.length()
		_write(at, stamp(all[i][0]), 13, TEAL * 0.65)
		at.x += wide.call("T-00:00:00   ")
		_write(at, words.left(typed).replace("#", " "), 13, TEAL * 0.9)
		var name_at := words.find(NAME)
		if name_at >= 0:
			draw_rect(Rect2(at + Vector2(wide.call(words.left(name_at)), -10), Vector2(wide.call(NAME), 12)), TEAL * 0.6)
		if i == all.size() - 1 and blink: # the only thing here that is still alive
			_write(at + Vector2(wide.call(words.left(typed)), 0), "_", 13)

func _draw_controls(o: Vector2) -> void:
	# Three speakers have all the room they like. More have to move up, and the doors down.
	var step := 42.0 if board.speakers.size() <= 3 else 33.0
	var tall := 160.0 if board.speakers.size() <= 3 else 28.0 + step * board.speakers.size()
	_box(Rect2(o, Vector2(LEFT, tall)), "PUBLIC ADDRESS")
	for i in board.speakers.size():
		var s := board.speakers[i]
		var col := GREY if s.dead else (RED if s.on else TEAL)
		var y := (42.0 if step > 40.0 else 38.0) + i * step
		_pick(o + Vector2(6, y), i)
		_write(o + Vector2(12, y), "[%d]  %s" % [i + 1, s.label], 18, col)
		_write(o + Vector2(160, y), "DESTROYED" if s.dead else ("BROADCASTING" if s.on else "STANDBY"), 15, col)
		if s.near_panel:
			_write(o + Vector2(46, y + (17 if step > 40.0 else 14)), "PANEL ADJACENT", 12, col * 0.8)
	o.y += tall + BETWEEN
	_box(Rect2(o, Vector2(LEFT, TALL - tall - BETWEEN)), "BLAST DOORS")
	if board.doors.is_empty():
		_write(o + Vector2(12, 44), "NO CIRCUIT AT THIS STATION", 14, RED * 0.8)
		if game.facility.boards.any(func(b: SecurityBoard) -> bool: return not b.doors.is_empty()):
			_write(o + Vector2(12, 66), "SEE OTHER STATION", 13, TEAL * 0.6)
	for i in board.doors.size():
		var d := board.doors[i]
		var col := GREY if d.broken else (RED if d.closed else AMBER)
		_pick(o + Vector2(6, 44 + i * 27), board.speakers.size() + i)
		_write(o + Vector2(12, 44 + i * 27), "[%d]  DOOR %s" % [board.speakers.size() + i + 1, LETTERS[d.index % LETTERS.length()]], 18, col)
		_write(o + Vector2(160, 44 + i * 27), "WRECKED" if d.broken else ("CLOSED" if d.closed else "OPEN"), 15, col)

## The switch that a controller is on.
func _pick(at: Vector2, i: int) -> void:
	if Pad.active and i == picked:
		draw_rect(Rect2(at - Vector2(0, 17), Vector2(LEFT - 12, 23)), TEAL * Color(1, 1, 1, 0.22))
		draw_rect(Rect2(at - Vector2(0, 17), Vector2(3, 23)), AMBER)

func _draw_status(o: Vector2) -> void:
	var list := systems()
	_box(Rect2(o, Vector2(RIGHT, TALL)), "SYSTEMS")
	for i in list.size():
		var r := Rect2(o + Vector2(7, 26 + i * 35.6), Vector2(RIGHT - 14, 31))
		var bad: int = list[i][2]
		var col: Color = [TEAL * 0.8, AMBER, RED, GONE * 0.85][bad]
		draw_rect(r, col * Color(1, 1, 1, 0.2 if bad == 2 else 0.08))
		draw_rect(r, col * Color(1, 1, 1, 0.6), false, 1.0)
		_write(r.position + Vector2(8, 20), list[i][0], 12, TEAL * (0.6 if bad == 3 else 0.8))
		_write(r.position + Vector2(104, 20), list[i][1], 13, col)

func _draw_map(map: Rect2) -> void:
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
				Facility.Kind.CONTAINMENT: fill = Color(0.24, 0.04, 0.035)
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
	for i in fac.rooms.size():
		var room := fac.rooms[i]
		var c := origin + (Vector2(room.rect.position) + Vector2(room.rect.size) / 2) * px
		var label := Facility.KIND_NAMES[room.kind] + fac.number_of(i)
		var lines := PackedStringArray([label])
		if " " in label and Style.wide_of(label, 10, Style.DIAL) > room.rect.size.x * px + 12: # or it runs into the next one
			lines = PackedStringArray([label.get_slice(" ", 0), label.substr(label.find(" ") + 1)])
		for l in lines.size():
			_write(c - Vector2(Style.wide_of(lines[l], 10, Style.DIAL) / 2, 5 * lines.size() - 8 - l * 10), lines[l], 10, RED if room.kind == Facility.Kind.CONTAINMENT else TEAL * 0.5)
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
	for e in reports(): # a smudge where the floor gave a little
		var p := origin + Vector2(e[1].x, e[1].z) * k
		var left: float = 1.0 - e[0] / Tuning.FEED_LIFE
		for i in 5:
			draw_circle(p, px * (0.35 + i * 0.22), Color(RED, 0.20 * left * left), true, -1.0, true)
		if e[0] < 0.8:
			draw_arc(p, px * (0.5 + e[0] * 2.2), 0, TAU, 28, Color(RED, 0.8 * (1.0 - e[0] / 0.8)), 1.5, true)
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
