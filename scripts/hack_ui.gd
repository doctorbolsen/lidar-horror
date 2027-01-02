class_name HackUI
extends Control
## Breaking into a panel. Every panel has one of six locks, each with its own
## clock. Run out of time (or miss the needle) and the panel screams.
enum Kind { NEEDLE, MEMORY, SIGNAL, TUMBLER, CIRCUIT, PRESSURE }

const TITLES := ["ROTARY LOCK", "SEQUENCE KEY", "CARRIER SIGNAL", "TUMBLER LOCK", "BYPASS CIRCUIT", "PRESSURE SEAL"]
const HELP := [
	"[Space] / click   STOP IN THE MARK",
	"{forward} {left} {back} {right}   REPEAT THE SEQUENCE",
	"{left} {right} LENGTH   {forward} {back} HEIGHT   MATCH THE CARRIER AND HOLD",
	"{left} {right} / mouse   TURN SLOWLY     [Space] / click   WHERE THE TRACE CROSSES",
	"{forward} {left} {back} {right} SELECT   [Space] TURN     CLOSE THE CIRCUIT, LEFT TO RIGHT",
	"Hold [Space] / click   PUMP     KEEP THE MARK IN THE BAND",
]
const HELP_PAD := [ ## the same with a controller
	"[Space]   STOP IN THE MARK",
	"D-pad or L stick   REPEAT THE SEQUENCE",
	"L stick   LENGTH AND HEIGHT   MATCH THE CARRIER AND HOLD",
	"L stick   TURN SLOWLY     [Space]   WHERE THE TRACE CROSSES",
	"D-pad or L stick SELECT   [Space] TURN     CLOSE THE CIRCUIT, LEFT TO RIGHT",
	"Hold [Space]   PUMP     KEEP THE MARK IN THE BAND",
]
const STEPS := [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]
const GRID := Vector2i(5, 3)
const GREEN := Color(0.4, 1.0, 0.6)
const RED := Color(1, 0.4, 0.3)

var game: Game
var panel: Panel3D
var kind := Kind.NEEDLE
var lock := 0
var left := 0.0
var clock := 0.0
var slip := 0.0 ## the red flash after a mistake
# Needle
var phase := 0.0
var zone := 0.5
# Memory: directions 0-3, as in STEPS
var sequence: Array[int] = []
var entered := 0
var showing := 0.0 ## time into the demonstration; below 0 once it is your turn
# Signal: stretch and height, 0 to 1
var wanted := Vector2.ZERO
var mine := Vector2.ZERO
var steady := 0.0
# Tumbler: a dial of 100 marks, felt through a needle. See reading()
var dial := 0.0
var gate := 0.0 ## where this wheel drops
var worn := -1.0 ## a worn spot that shakes a little too; below 0 if there is none
var spin := 0.0 ## marks per second, smoothed
var held := 0.0 ## how long a key has been turning it
var pull := 0.0 ## marks the mouse still has to turn it
var tick_wait := 0.0
var rattle := 0.0
var trace := PackedFloat32Array() ## the needle's last moves, newest at the end; 0 to 1
var _ink_wait := 0.0
# Circuit: which sides of each tile conduct, as bits in the order of STEPS
var tiles: Array[int] = []
var solution: Array[int] = []
var at := Vector2i.ZERO
var rows := Vector2i.ZERO ## where the power comes in, and has to go out
# Pressure
var level := 0.0
var rise := 0.0
var filled := 0.0

func _ready() -> void:
	visible = false

func open(p: Panel3D) -> void:
	panel = p
	kind = p.puzzle
	lock = 0
	clock = 0.0
	slip = 0.0
	left = Tuning.HACK_TIMES[kind]
	_next_lock()
	visible = true

func close() -> void:
	if visible:
		visible = false
		panel = null
		if game.player:
			game.player.busy = false

func locks() -> int:
	return [Tuning.HACK_LOCKS, 3, 2, 3, 1, 1][kind]

func _next_lock() -> void:
	match kind:
		Kind.NEEDLE:
			phase = 0.0
			zone = randf_range(0.2, 0.85)
		Kind.MEMORY:
			sequence.clear()
			for i in 3 + lock:
				sequence.append(randi() % 4)
			_show_again()
		Kind.SIGNAL:
			steady = 0.0
			mine = Vector2(0.5, 0.5)
			wanted = mine
			while absf(wanted.x - 0.5) < 0.2 or absf(wanted.y - 0.5) < 0.15:
				wanted = Vector2(randf_range(0.08, 0.92), randf_range(0.15, 0.95))
		Kind.TUMBLER:
			if lock == 0:
				dial = randf() * 100.0
				trace.resize(TRACE)
				trace.fill(0.0)
			spin = 0.0
			held = 0.0
			pull = 0.0
			gate = fposmod(dial + randf_range(22.0, 78.0), 100.0)
			worn = -1.0 if lock == 0 else fposmod(gate + randf_range(32.0, 68.0), 100.0)
		Kind.CIRCUIT:
			_lay_circuit()
		Kind.PRESSURE:
			level = 0.0
			rise = 0.0
			filled = 0.0

func _show_again() -> void:
	entered = 0
	showing = 0.0

## A random path through the grid, padded out with junk, everything turned.
func _lay_circuit() -> void:
	at = Vector2i.ZERO
	while true:
		var c := Vector2i(0, randi() % GRID.y)
		var path: Array[Vector2i] = [c]
		while c.x < GRID.x - 1 or randf() < 0.4:
			var open_to := STEPS.filter(func(d: Vector2i) -> bool: return Rect2i(Vector2i.ZERO, GRID).has_point(c + d) and not path.has(c + d))
			if open_to.is_empty():
				break
			c += open_to.pick_random()
			path.append(c)
		if c.x < GRID.x - 1:
			continue
		rows = Vector2i(path[0].y, c.y)
		solution.clear()
		for i in GRID.x * GRID.y:
			solution.append([5, 3, 3, 7].pick_random())
		for i in path.size():
			var came := Vector2i.LEFT if i == 0 else path[i - 1] - path[i]
			var goes := Vector2i.RIGHT if i == path.size() - 1 else path[i + 1] - path[i]
			solution[_tile(path[i])] = (1 << STEPS.find(came)) | (1 << STEPS.find(goes))
		tiles = solution.duplicate()
		for i in tiles.size():
			for k in randi_range(0, 3):
				tiles[i] = _turned(tiles[i])
		if not _powered().has(Vector2i(GRID.x, rows.y)):
			return

func _tile(c: Vector2i) -> int:
	return c.y * GRID.x + c.x

func _turned(t: int) -> int:
	return ((t << 1) | (t >> 3)) & 15

## Every tile the power reaches; includes the cell past the right edge if it is through.
func _powered() -> Dictionary:
	var seen := {}
	var queue: Array[Vector2i] = []
	if tiles[_tile(Vector2i(0, rows.x))] & 8:
		queue.append(Vector2i(0, rows.x))
	while not queue.is_empty():
		var c: Vector2i = queue.pop_back()
		seen[c] = true
		for i in 4:
			if not tiles[_tile(c)] & (1 << i):
				continue
			var n: Vector2i = c + STEPS[i]
			if n == Vector2i(GRID.x, rows.y):
				seen[n] = true
			elif Rect2i(Vector2i.ZERO, GRID).has_point(n) and not seen.has(n) and tiles[_tile(n)] & (1 << ((i + 2) % 4)):
				queue.append(n)
	return seen

func zone_half() -> float:
	return 0.085 - lock * 0.015

func needle() -> float:
	return pingpong(phase, 1.0)

## Middle of the pressure band. It wanders.
func band() -> float:
	return 0.55 + 0.22 * sin(clock * 0.9) + 0.09 * sin(clock * 2.3)

const BAND_HALF := 0.115

const TRACE := 130 ## needle moves kept on the paper
const GATE_HALF := 2.4 ## marks either side of the gate where the wheel will drop
const BREAKS := 0.8 ## only the gate itself pushes the needle past this

func _marks_from(a: float) -> float:
	return absf(wrapf(dial - a, -50.0, 50.0))

func too_fast() -> bool:
	return absf(spin) > Tuning.TUMBLER_FEEL

## How hard the needle shakes, 0 to 1. It grows as the gate comes near and leaps
## when it is there. A worn spot shakes it too, but never past the lines. Turned
## too fast, the dial only rattles and tells you nothing.
func reading() -> float:
	if too_fast():
		return 0.62
	if _marks_from(gate) < GATE_HALF:
		return 1.0
	var near := 0.68 * pow(clampf(1.0 - _marks_from(gate) / 16.0, 0.0, 1.0), 1.4)
	if worn >= 0.0:
		near = maxf(near, 0.46 * pow(clampf(1.0 - _marks_from(worn) / 11.0, 0.0, 1.0), 1.4))
	return maxf(near, 0.04)

func _turn_dial(dt: float) -> void:
	var way := Input.get_axis("left", "right")
	held = held + dt if way else 0.0
	# A tap moves it by a hair; held down, it settles into a steady turn
	var by_key := way * (Tuning.TUMBLER_FAST if Input.is_action_pressed("sprint") or Pad.held(JOY_BUTTON_LEFT_SHOULDER) else lerpf(4.0, Tuning.TUMBLER_SLOW, minf(1.0, held / 0.35)))
	var moved := by_key * dt + pull
	pull = 0.0
	dial = fposmod(dial + moved, 100.0)
	spin = lerpf(spin, moved / maxf(dt, 0.001), minf(1.0, dt * 14.0))
	var shake := reading()
	_ink_wait -= dt
	while _ink_wait <= 0.0:
		_ink_wait += 1.0 / 60.0
		trace.remove_at(0)
		trace.append(shake * randf_range(0.82, 1.0) * -signf(trace[-1] + 0.0001) * (1.0 if shake == 1.0 or randf() < 0.6 else randf_range(0.2, 0.7)))
	tick_wait -= dt
	if tick_wait <= 0.0 and shake > 0.1:
		tick_wait = lerpf(0.32, 0.055, shake)
		Sfx.play("tick", lerpf(-26.0, -8.0, shake), 0.7 if shake == 1.0 else 1.1)
	rattle -= dt
	if too_fast() and rattle <= 0.0: # and something else may hear that
		rattle = 0.4
		game.player.make_noise(Tuning.NOISE_TUMBLER)

func _process(dt: float) -> void:
	if not visible or (game.state != Game.State.PLAY or game.paused):
		return
	if panel.dead: # the entity got to it first
		close()
		return
	left -= dt
	clock += dt
	slip = maxf(0.0, slip - dt)
	match kind:
		Kind.NEEDLE:
			phase += dt * (0.7 + lock * 0.25)
		Kind.MEMORY:
			if showing >= 0.0:
				var before := int(showing / 0.5)
				showing += dt
				if int(showing / 0.5) != before and int(showing / 0.5) <= sequence.size():
					_tone(sequence[int(showing / 0.5) - 1])
				if showing > 0.5 * (sequence.size() + 1):
					showing = -1.0
		Kind.SIGNAL:
			mine += Input.get_vector("left", "right", "back", "forward") * dt * 0.42
			mine = mine.clamp(Vector2.ZERO, Vector2.ONE)
			steady = steady + dt if absf(mine.x - wanted.x) < 0.035 and absf(mine.y - wanted.y) < 0.07 else 0.0
			if steady > 0.7:
				_unlock()
		Kind.TUMBLER:
			_turn_dial(dt)
		Kind.PRESSURE:
			var pump := Input.is_action_pressed("use_tool") or Input.is_physical_key_pressed(KEY_SPACE) or Pad.held(JOY_BUTTON_A)
			rise = clampf(rise + (1.9 if pump else -1.7) * dt, -0.7, 0.7)
			level = clampf(level + rise * dt, 0.0, 1.0)
			if level in [0.0, 1.0]:
				rise = 0.0
			filled += dt / 4.5 if absf(level - band()) < BAND_HALF else -dt / 9.0
			filled = maxf(filled, 0.0)
			if filled >= 1.0:
				_unlock()
	if visible and left <= 0.0:
		_fail()
	queue_redraw()

func _unhandled_input(e: InputEvent) -> void:
	if not visible or (game.state != Game.State.PLAY or game.paused):
		return
	if e.is_action_pressed("pause"):
		get_viewport().set_input_as_handled()
		close()
		return
	if kind == Kind.TUMBLER:
		if e is InputEventMouseMotion:
			pull += e.relative.x * Tuning.TUMBLER_MOUSE
			get_viewport().set_input_as_handled()
			return
		for w: Array in [["spread_up", 0.7], ["spread_down", -0.7]]:
			if e.is_action_pressed(w[0]):
				pull += w[1]
				get_viewport().set_input_as_handled()
				return
	var k := (e as InputEventKey).keycode if e is InputEventKey and e.pressed and not e.echo else KEY_NONE
	if k == KEY_SPACE or e.is_action_pressed("use_tool"):
		get_viewport().set_input_as_handled()
		press()
	else:
		var names := ["forward", "right", "back", "left"]
		var arrows := [KEY_UP, KEY_RIGHT, KEY_DOWN, KEY_LEFT]
		for i in 4:
			if k != KEY_NONE and (e.is_action_pressed(names[i]) or k == arrows[i]):
				get_viewport().set_input_as_handled()
				steer(i)
				return

## Space, or a click.
func press() -> void:
	if kind == Kind.NEEDLE:
		if absf(needle() - zone) > zone_half():
			_fail()
		else:
			_unlock()
	elif kind == Kind.TUMBLER:
		if _marks_from(gate) < GATE_HALF and not too_fast():
			_unlock()
		else:
			_slip()
	elif kind == Kind.CIRCUIT:
		tiles[_tile(at)] = _turned(tiles[_tile(at)])
		Sfx.play("key", -8.0)
		if _powered().has(Vector2i(GRID.x, rows.y)):
			_unlock()

func steer(way: int) -> void:
	if kind == Kind.TUMBLER and Pad.active and way % 2: # the D-pad nudges the dial
		pull += 0.7 if way == 1 else -0.7
	if kind == Kind.CIRCUIT:
		at = (at + STEPS[way]).clamp(Vector2i.ZERO, GRID - Vector2i.ONE)
		Sfx.play("tick", -14.0)
	elif kind == Kind.MEMORY and showing < 0.0:
		if way != sequence[entered]:
			_slip()
			_show_again()
			return
		_tone(way)
		entered += 1
		if entered == sequence.size():
			_unlock()

func _tone(way: int) -> void:
	Sfx.play("ping", -16.0, [1.0, 1.25, 0.75, 0.6][way])

func _slip() -> void:
	left -= Tuning.HACK_SLIP
	slip = 0.4
	Sfx.play("glitch", -14.0)

func _unlock() -> void:
	Sfx.play("pickup", -10.0, 1.0 + lock * 0.2)
	lock += 1
	if lock >= locks():
		var p := panel
		close()
		game.report_hack(p.index, true)
	else:
		_next_lock()

func _fail() -> void:
	var p := panel
	close()
	game.report_hack(p.index, false)

# --- Looks ---

const SMALLER := 0.84 ## what follows is laid out on a screen of 600 by 340

func _draw() -> void:
	var c := size / 2
	Style.housing(self, Rect2(c - Vector2(300, 170) * SMALLER, Vector2(600, 340) * SMALLER))
	draw_set_transform(c * (1.0 - SMALLER), 0.0, Vector2.ONE * SMALLER)
	var font := Style.DIAL
	var box := Rect2(c - Vector2(300, 170), Vector2(600, 340))
	var ink := GREEN.lerp(RED, slip / 0.4)
	draw_rect(box, Color(0.012, 0.035, 0.028))
	for y in range(0, int(box.size.y), 4): # scan lines
		draw_rect(Rect2(box.position + Vector2(0, y), Vector2(box.size.x, 1)), Color(0, 0, 0, 0.35))
	draw_rect(box, ink * Color(0.5, 0.5, 0.5), false, 2.0)
	draw_string(font, c + Vector2(-275, -132), TITLES[kind], HORIZONTAL_ALIGNMENT_LEFT, -1, 24, ink)
	for i in locks():
		draw_rect(Rect2(c + Vector2(-20 + i * 24, -147), Vector2(16, 16)), ink, i < lock, -1.0 if i < lock else 1.5)
	var hurry := left < 4.0
	draw_string(font, c + Vector2(175, -132), "%.1f s" % maxf(0.0, left), HORIZONTAL_ALIGNMENT_RIGHT, 100, 24, RED if hurry else ink)
	draw_rect(Rect2(c + Vector2(-275, -118), Vector2(550 * clampf(left / Tuning.HACK_TIMES[kind], 0.0, 1.0), 3)), RED if hurry else ink * Color(0.6, 0.6, 0.6))
	var help: String = Pad.says(HELP_PAD[kind]) if Pad.active else HELP[kind].format(Settings.names())
	if Style.wide_of(help, 14, font) > 550.0: # the last of it goes under the rest, opposite the way out
		var cut := help.rfind("     ") if help.contains("     ") else help.rfind("   ")
		draw_string(font, c + Vector2(-275, 158), help.substr(cut).strip_edges(), HORIZONTAL_ALIGNMENT_RIGHT, 550, 15, GREEN * Color(0.75, 0.75, 0.75))
		help = help.left(cut)
	var px := mini(16, int(16 * 550.0 / Style.wide_of(help, 16, font))) # long key names must fit too
	draw_string(font, c + Vector2(-275, 138), help, HORIZONTAL_ALIGNMENT_LEFT, -1, px, GREEN * Color(0.75, 0.75, 0.75))
	draw_string(font, c + Vector2(-275, 158), Pad.says("[Esc] STEP AWAY"), HORIZONTAL_ALIGNMENT_LEFT, 550, 15, GREEN * Color(0.6, 0.6, 0.6))
	match kind:
		Kind.NEEDLE: _draw_needle(c)
		Kind.MEMORY: _draw_memory(c)
		Kind.SIGNAL: _draw_signal(c)
		Kind.TUMBLER: _draw_tumbler(c, font)
		Kind.CIRCUIT: _draw_circuit(c)
		Kind.PRESSURE: _draw_pressure(c)

const DIM := Color(0.08, 0.17, 0.13)

func _draw_needle(c: Vector2) -> void:
	# A dial, swept from left to right over the top
	var hub := c + Vector2(0, 95)
	var turn := func(v: float) -> float: return PI + v * PI
	draw_arc(hub, 160, PI, TAU, 64, DIM, 34)
	draw_arc(hub, 160, turn.call(zone - zone_half()), turn.call(zone + zone_half()), 24, GREEN * Color(0.6, 0.6, 0.6), 34)
	for i in 21:
		var d := Vector2.from_angle(turn.call(i / 20.0))
		draw_line(hub + d * 181, hub + d * (192 if i % 5 else 199), GREEN * Color(0.5, 0.5, 0.5), 1.5)
	var way := Vector2.from_angle(turn.call(needle()))
	draw_line(hub + way * 30, hub + way * 184, Color.WHITE, 3.0, true)
	draw_circle(hub, 14, GREEN * Color(0.5, 0.5, 0.5))

func _draw_memory(c: Vector2) -> void:
	var lit := -1
	if showing >= 0.5 and fmod(showing, 0.5) < 0.36:
		lit = sequence[mini(int(showing / 0.5) - 1, sequence.size() - 1)]
	for i in 4:
		var p := c + Vector2(0, -6) + Vector2(STEPS[i]) * Vector2(82, 62)
		var on := lit == i
		draw_colored_polygon(_arrow(p, i, 34), GREEN if on else DIM)
		draw_polyline(_arrow(p, i, 34), GREEN * Color(0.6, 0.6, 0.6), 1.5)
	for i in sequence.size():
		draw_circle(c + Vector2((i - (sequence.size() - 1) / 2.0) * 22, 109), 6, GREEN if i < entered else DIM)
	draw_string(Style.DIAL, c + Vector2(130, -70), "OBSERVE" if showing >= 0.0 else "REPEAT", HORIZONTAL_ALIGNMENT_RIGHT, 145, 16, GREEN if showing < 0.0 else Color(1, 0.7, 0.3))

func _arrow(p: Vector2, way: int, r: float) -> PackedVector2Array:
	var d := Vector2(STEPS[way])
	var side := d.orthogonal()
	return PackedVector2Array([p + d * r, p + side * r * 0.85 - d * r * 0.6, p - side * r * 0.85 - d * r * 0.6, p + d * r])

func _wave(c: Vector2, v: Vector2, jitter: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in 141:
		var x := i / 140.0
		var y := sin(x * TAU * lerpf(1.5, 7.0, v.x) + clock * 3.0) * lerpf(12, 85, v.y)
		out.append(c + Vector2(-270 + x * 540, 8 + y + randf_range(-jitter, jitter)))
	return out

func _draw_signal(c: Vector2) -> void:
	for i in 11:
		draw_line(c + Vector2(-270 + i * 54, -90), c + Vector2(-270 + i * 54, 106), DIM, 1.0)
	for i in 5:
		draw_line(c + Vector2(-270, -90 + i * 49), c + Vector2(270, -90 + i * 49), DIM, 1.0)
	draw_polyline(_wave(c, wanted, 2.5), Color(1, 0.6, 0.2, 0.75), 5.0)
	draw_polyline(_wave(c, mine, 0.0), Color.WHITE if steady > 0.0 else GREEN, 2.0, true)
	draw_rect(Rect2(c + Vector2(-270, 116), Vector2(540 * clampf(steady / 0.7, 0, 1), 5)), GREEN)

func _draw_tumbler(c: Vector2, font: Font) -> void:
	var shake := reading()
	var hub := c + Vector2(-172, 12) + Vector2(randf_range(-1, 1), randf_range(-1, 1)) * 2.2 * shake * shake
	var soft := GREEN * Color(0.5, 0.5, 0.5)
	# The dial turns under a fixed mark at the top
	draw_circle(hub, 96, DIM)
	for i in 50:
		var d := Vector2.from_angle(-PI / 2 + (i * 2 - dial) / 100.0 * TAU)
		var ten := i % 5 == 0
		draw_line(hub + d * (78 if ten else 86), hub + d * 94, GREEN if ten else soft, 2.0 if ten else 1.0, true)
		if ten:
			draw_string(font, hub + d * 65 + Vector2(-12, 5), str(i * 2), HORIZONTAL_ALIGNMENT_CENTER, 24, 12, GREEN * Color(0.75, 0.75, 0.75))
	# Three wheels inside: each stops with its notch at the top once it has dropped
	for i in locks():
		var r := 48.0 - i * 13.0
		var down := i < lock
		var notch := -PI / 2 if down else -PI / 2 + (dial * (1.0 + i * 0.37) + 31.0 * (i + 1)) / 100.0 * TAU
		draw_arc(hub, r, notch + 0.35, notch + TAU - 0.35, 40, GREEN if down else (soft if i == lock else soft * Color(0.6, 0.6, 0.6)), 7)
	draw_colored_polygon(PackedVector2Array([hub + Vector2(0, -92), hub + Vector2(-8, -108), hub + Vector2(8, -108)]), Color.WHITE)
	# What the needle has written
	var paper := Rect2(c + Vector2(-40, -78), Vector2(315, 150))
	draw_rect(paper, DIM * Color(0.7, 0.7, 0.7))
	for i in 9:
		draw_line(paper.position + Vector2(i * 39.4, 0), paper.position + Vector2(i * 39.4, paper.size.y), DIM, 1.0)
	var middle := paper.position.y + paper.size.y / 2
	var tall := paper.size.y / 2 - 6
	for s: float in [-1.0, 1.0]:
		var y := middle + s * tall * (BREAKS - 0.05)
		draw_dashed_line(Vector2(paper.position.x, y), Vector2(paper.end.x, y), Color(1, 0.7, 0.3, 0.8), 1.5, 7.0)
	var line := PackedVector2Array()
	for i in trace.size():
		var p := Vector2(paper.position.x + i * (paper.size.x - 14) / (TRACE - 1), middle + trace[i] * tall)
		if i > 1: # in pairs: a polyline breaks up on strokes this steep
			line.append(line[-1])
		line.append(p)
	draw_multiline(line, RED if too_fast() else (Color.WHITE if shake == 1.0 else GREEN), 2.0)
	draw_circle(line[-1], 4, Color.WHITE)
	draw_string(font, paper.position + Vector2(0, 172), "OVERSPEED" if too_fast() else ("[%s] FREEWHEEL: NO TRACE" % Pad.name_of(JOY_BUTTON_LEFT_SHOULDER) if Pad.active else "{sprint} FREEWHEEL: NO TRACE".format(Settings.names())), HORIZONTAL_ALIGNMENT_LEFT, 315, 13, RED if too_fast() else soft)

func _draw_circuit(c: Vector2) -> void:
	var live := _powered()
	var step := 64.0
	var o := c + Vector2(-step * (GRID.x - 1) / 2, -step + 8)
	var on := Color(1, 0.7, 0.3)
	draw_line(o + Vector2(-90, rows.x * step), o + Vector2(-32, rows.x * step), on, 6)
	var through := live.has(Vector2i(GRID.x, rows.y))
	draw_line(o + Vector2((GRID.x - 1) * step + 32, rows.y * step), o + Vector2((GRID.x - 1) * step + 90, rows.y * step), on if through else GREEN * Color(0.4, 0.4, 0.4), 6)
	draw_circle(o + Vector2((GRID.x - 1) * step + 96, rows.y * step), 9, on if through else RED * Color(0.6, 0.6, 0.6))
	for y in GRID.y:
		for x in GRID.x:
			var p := o + Vector2(x, y) * step
			draw_rect(Rect2(p - Vector2(30, 30), Vector2(60, 60)), DIM)
			var col := on if live.has(Vector2i(x, y)) else GREEN * Color(0.5, 0.5, 0.5)
			for i in 4:
				if tiles[_tile(Vector2i(x, y))] & (1 << i):
					draw_line(p, p + Vector2(STEPS[i]) * 30, col, 7)
			draw_circle(p, 6, col)
			if at == Vector2i(x, y):
				draw_rect(Rect2(p - Vector2(31, 31), Vector2(62, 62)), Color.WHITE, false, 2.0)

func _draw_pressure(c: Vector2) -> void:
	var tube := Rect2(c + Vector2(-60, -95), Vector2(70, 205))
	draw_rect(tube, DIM)
	var y := func(v: float) -> float: return tube.end.y - v * tube.size.y
	var held := absf(level - band()) < BAND_HALF
	draw_rect(Rect2(tube.position.x, y.call(band() + BAND_HALF), tube.size.x, tube.size.y * BAND_HALF * 2), GREEN * Color(0.6, 0.6, 0.6) if held else GREEN * Color(0.3, 0.3, 0.3))
	draw_rect(Rect2(tube.position.x - 10, y.call(level) - 3, tube.size.x + 20, 6), Color.WHITE)
	for i in 11:
		draw_line(Vector2(tube.position.x - 22, y.call(i / 10.0)), Vector2(tube.position.x - 14, y.call(i / 10.0)), GREEN * Color(0.5, 0.5, 0.5), 1.5)
	draw_arc(c + Vector2(130, 8), 58, 0, TAU, 48, DIM, 16)
	draw_arc(c + Vector2(130, 8), 58, -PI / 2, -PI / 2 + TAU * clampf(filled, 0.001, 1.0), 48, GREEN, 16)
	draw_string(Style.DIAL, c + Vector2(80, 16), "%d%%" % int(filled * 100), HORIZONTAL_ALIGNMENT_CENTER, 100, 22, GREEN)
