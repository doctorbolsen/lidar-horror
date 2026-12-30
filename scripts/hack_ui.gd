class_name HackUI
extends Control
## Breaking into a panel. Every panel has one of six locks, each with its own
## clock. Run out of time (or miss the needle) and the panel screams.
enum Kind { NEEDLE, MEMORY, SIGNAL, CODE, CIRCUIT, PRESSURE }

const TITLES := ["ROTARY LOCK", "SEQUENCE KEY", "CARRIER SIGNAL", "ACCESS CODE", "BYPASS CIRCUIT", "PRESSURE SEAL"]
const HELP := [
	"[Space] or click: stop the needle in the zone",
	"Watch, then repeat it with [W] [A] [S] [D]",
	"[A] [D] stretch, [W] [S] height: lay your wave over the other and hold it",
	"Digits show for a moment. Type them in order with [0]-[9]",
	"[W] [A] [S] [D] choose, [Space] turns: carry the power from left to right",
	"Hold [Space] or click to pump. Keep the mark inside the band",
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
# Code
var code := ""
var order: Array[int] = []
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
	return [Tuning.HACK_LOCKS, 3, 2, 1, 1, 1][kind]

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
		Kind.CODE:
			code = ""
			for i in 5:
				code += str(randi() % 10)
			order.assign(range(5))
			order.shuffle()
			entered = 0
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

## Which digit of the code is showing, or -1.
func digit_shown() -> int:
	var step := clock / 0.62
	return order[int(step) % 5] if fmod(step, 1.0) < 0.7 else -1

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
		Kind.PRESSURE:
			var pump := Input.is_action_pressed("use_tool") or Input.is_physical_key_pressed(KEY_SPACE)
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
	var k := (e as InputEventKey).keycode if e is InputEventKey and e.pressed and not e.echo else KEY_NONE
	if k == KEY_SPACE or e.is_action_pressed("use_tool"):
		get_viewport().set_input_as_handled()
		press()
	elif k >= KEY_0 and k <= KEY_9:
		get_viewport().set_input_as_handled()
		type(k - KEY_0)
	elif k >= KEY_KP_0 and k <= KEY_KP_9:
		get_viewport().set_input_as_handled()
		type(k - KEY_KP_0)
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
	elif kind == Kind.CIRCUIT:
		tiles[_tile(at)] = _turned(tiles[_tile(at)])
		Sfx.play("key", -8.0)
		if _powered().has(Vector2i(GRID.x, rows.y)):
			_unlock()

func steer(way: int) -> void:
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

func type(digit: int) -> void:
	if kind != Kind.CODE:
		return
	if str(digit) != code[entered]:
		entered = 0
		_slip()
		return
	Sfx.play("key", -6.0)
	entered += 1
	if entered == code.length():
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
	game.say("It heard that. Panel locked for %d seconds." % int(Tuning.HACK_COOLDOWN))

# --- Looks ---

func _draw() -> void:
	var c := size / 2
	var font := get_theme_default_font()
	var box := Rect2(c - Vector2(300, 170), Vector2(600, 340))
	var ink := GREEN.lerp(RED, slip / 0.4)
	draw_rect(box, Color(0.012, 0.035, 0.028, 0.96))
	for y in range(0, int(box.size.y), 4): # scan lines
		draw_rect(Rect2(box.position + Vector2(0, y), Vector2(box.size.x, 1)), Color(0, 0, 0, 0.35))
	draw_rect(box, ink * Color(0.5, 0.5, 0.5), false, 2.0)
	draw_string(font, c + Vector2(-275, -132), TITLES[kind], HORIZONTAL_ALIGNMENT_LEFT, -1, 22, ink)
	for i in locks():
		draw_rect(Rect2(c + Vector2(-20 + i * 24, -147), Vector2(16, 16)), ink, i < lock, -1.0 if i < lock else 1.5)
	var hurry := left < 4.0
	draw_string(font, c + Vector2(175, -132), "%.1f s" % maxf(0.0, left), HORIZONTAL_ALIGNMENT_RIGHT, 100, 22, RED if hurry else ink)
	draw_rect(Rect2(c + Vector2(-275, -118), Vector2(550 * clampf(left / Tuning.HACK_TIMES[kind], 0.0, 1.0), 3)), RED if hurry else ink * Color(0.6, 0.6, 0.6))
	draw_string(font, c + Vector2(-275, 142), HELP[kind], HORIZONTAL_ALIGNMENT_LEFT, 550, 14, GREEN * Color(0.75, 0.75, 0.75))
	draw_string(font, c + Vector2(-275, 160), "[Esc] back away", HORIZONTAL_ALIGNMENT_LEFT, 550, 12, GREEN * Color(0.5, 0.5, 0.5))
	match kind:
		Kind.NEEDLE: _draw_needle(c)
		Kind.MEMORY: _draw_memory(c)
		Kind.SIGNAL: _draw_signal(c)
		Kind.CODE: _draw_code(c, font)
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
		var p := c + Vector2(0, 5) + Vector2(STEPS[i]) * Vector2(82, 62)
		var on := lit == i
		draw_colored_polygon(_arrow(p, i, 34), GREEN if on else DIM)
		draw_polyline(_arrow(p, i, 34), GREEN * Color(0.6, 0.6, 0.6), 1.5)
	for i in sequence.size():
		draw_circle(c + Vector2((i - (sequence.size() - 1) / 2.0) * 22, 118), 6, GREEN if i < entered else DIM)
	draw_string(get_theme_default_font(), c + Vector2(130, -70), "OBSERVE" if showing >= 0.0 else "REPEAT", HORIZONTAL_ALIGNMENT_RIGHT, 145, 16, GREEN if showing < 0.0 else Color(1, 0.7, 0.3))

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

func _draw_code(c: Vector2, font: Font) -> void:
	var shown := digit_shown()
	for i in 5:
		var p := c + Vector2(-230 + i * 95, -65)
		draw_rect(Rect2(p, Vector2(80, 100)), DIM)
		if i == shown:
			draw_string(font, p + Vector2(0, 74), code[i], HORIZONTAL_ALIGNMENT_CENTER, 80, 66, Color(1, 0.7, 0.3))
		else: # noise
			for k in 9:
				draw_rect(Rect2(p + Vector2(randf_range(4, 60), randf_range(6, 92)), Vector2(randf_range(3, 16), 2)), GREEN * Color(0.3, 0.3, 0.3))
		draw_string(font, p + Vector2(0, 138), code[i] if i < entered else "_", HORIZONTAL_ALIGNMENT_CENTER, 80, 30, GREEN)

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
	draw_string(get_theme_default_font(), c + Vector2(80, 16), "%d%%" % int(filled * 100), HORIZONTAL_ALIGNMENT_CENTER, 100, 22, GREEN)
