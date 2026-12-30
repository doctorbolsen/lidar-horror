class_name Gauges
extends Control
## The instruments: a steel plate at the bottom left that belongs to the tool in
## your hands, one at the bottom right that belongs to you, and a strip of lamps
## for the lockdown panels.

const TOOL_SIZE := Vector2(268, 132)
const BODY_SIZE := Vector2(204, 132)
const EDGE := 22.0
const FROM := PI * 1.12 ## where a dial starts and ends, over the top
const TO := PI * 1.88
const GLASS := Color(0.018, 0.022, 0.020)
const PAINT := Color(0.60, 0.59, 0.54)
const FAINT := Color(0.34, 0.34, 0.31)
const RED := Color(0.86, 0.17, 0.10)
const AMBER := Color(0.92, 0.55, 0.18)
const GREEN := Color(0.36, 0.78, 0.46)
const WHITE := Color(0.80, 0.84, 0.82)
const BLUE := Color(0.40, 0.62, 0.86)
const NAMES := {Player.Tool.LIDAR: "LIDAR", Player.Tool.RADAR: "RADAR", Player.Tool.FLASH: "BYPASS", Player.Tool.TRACKER: "TRACKER", Player.Tool.PINGER: "PINGER"}

var game: Game
var tool_plate: Control ## slides out of sight while you swap tools
var body_plate: Control
var strip: Control
var rime: ColorRect
var shown := Player.Tool.LIDAR ## the tool on the plate, which lags behind a swap
var clock := 0.0
var beat := 0.0 ## phase of the heart trace
var _needles := {} ## name -> [value, speed]
var _known: Player
var _paint := 0.0
var _turn := 0

func _ready() -> void:
	visible = false
	mouse_filter = MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	tool_plate = _plate(TOOL_SIZE, 1.0, _draw_tool)
	body_plate = _plate(BODY_SIZE, 2.0, _draw_body)
	strip = _plate(Vector2(60, 26), 3.0, _draw_strip, false)
	rime = ColorRect.new()
	rime.material = _shader("rime")
	rime.size = TOOL_SIZE
	rime.mouse_filter = MOUSE_FILTER_IGNORE
	tool_plate.add_child(rime)

## A sheet of steel with something drawn on it.
func _plate(extent: Vector2, seed_: float, draws: Callable, bolts := true) -> Control:
	var holder := Control.new()
	holder.size = extent
	holder.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(holder)
	var steel := ColorRect.new()
	steel.name = "Steel"
	steel.material = _shader("plate")
	steel.material.set_shader_parameter("extent", extent)
	steel.material.set_shader_parameter("seed", seed_)
	steel.material.set_shader_parameter("bolts", 1.0 if bolts else 0.0)
	steel.size = extent
	steel.show_behind_parent = true
	steel.mouse_filter = MOUSE_FILTER_IGNORE
	holder.add_child(steel)
	holder.draw.connect(draws)
	return holder

static func _shader(id: String) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/%s.gdshader" % id)
	return m

# --- What the needles are doing ---

## Pull a needle towards its reading. It has weight: it lags, and overshoots a little.
func _swing(id: String, goal: float, dt: float, stiff := 130.0, damp := 14.0) -> void:
	var n: Array = _needles.get_or_add(id, [goal, 0.0])
	for i in 2: # half steps, so a slow frame cannot throw it about
		n[1] += ((goal - n[0]) * stiff - n[1] * damp) * dt / 2
		n[0] += n[1] * dt / 2

func reading(id: String) -> float:
	return clampf(_needles[id][0], 0.0, 1.0) if _needles.has(id) else 0.0

func frost(p: Player, tool: int) -> float:
	return clampf(p.call("frost", tool), 0.0, 1.0) if p.has_method("frost") else 0.0

func smacking(p: Player) -> float:
	var v: Variant = p.get("smacking")
	return clampf(v, 0.0, 1.0) if v is float else 0.0

func _process(dt: float) -> void:
	var p := game.player
	visible = game.state == Game.State.PLAY and p != null and p.alive and not p.escaped and not game.paused and game.kill_clock < 0.0
	if not visible:
		return
	dt = minf(dt, 0.05)
	clock += dt
	if p != _known: # another run: do not swing over from the last one
		_known = p
		_needles.clear()
		shown = p.tool
	# Halfway through a swap the plate is out of sight, and comes back as another one
	var k := p.swap_left / Tuning.TOOL_SWAP_TIME
	if k < 0.55 and shown != p.tool:
		shown = p.tool
	var down := smoothstep(1.0, 0.6, k) if shown != p.tool else smoothstep(0.05, 0.5, k)
	var clack := sin(k * 60.0) * 2.5 * smoothstep(0.0, 0.05, k) * smoothstep(0.14, 0.05, k)
	tool_plate.position = Vector2(EDGE, size.y - EDGE - TOOL_SIZE.y + down * (TOOL_SIZE.y + EDGE) + clack)
	body_plate.position = size - BODY_SIZE - Vector2.ONE * EDGE
	_swing("charge", p.lidar.charge, dt)
	_swing("heat", p.lidar.heat + (randf_range(-0.05, 0.05) if p.lidar.glitching else 0.0), dt)
	_swing("cells", p.radar.battery, dt)
	_swing("flash", p.flash_charge, dt, 70.0, 9.0)
	_swing("lever", 1.0 if p.flash_charge >= 1.0 and game.overload_left <= 0.0 else 0.0, dt, 260.0, 20.0)
	_swing("ping", 1.0 - p.ping_cool / Tuning.PINGER_COOLDOWN, dt)
	_swing("noise", p.loudness / 25.0, dt, 220.0, 17.0)
	_swing("breath", 1.0 if game.escaping else p.stamina, dt)
	beat += dt * (2.4 if game.escaping else lerpf(1.9, 0.85, p.stamina))
	var cold := frost(p, shown)
	rime.visible = cold > 0.0
	rime.material.set_shader_parameter("amount", cold)
	rime.material.set_shader_parameter("smack", smacking(p))
	# Painting them costs far more than showing them: each thirty times a second, in turn
	_paint += dt * 60.0
	if _paint >= 1.0:
		_paint = minf(_paint - 1.0, 1.0)
		_turn += 1
		(tool_plate if _turn % 2 else body_plate).queue_redraw()
		if _turn % 6 == 0:
			strip.queue_redraw()
	var wide := 24.0 + 21.0 * game.facility.panels.size()
	if strip.size.x != wide:
		strip.size.x = wide
		var steel: ColorRect = strip.get_node("Steel")
		steel.size.x = wide
		steel.material.set_shader_parameter("extent", steel.size)
	strip.position = Vector2(EDGE, EDGE)

# --- Parts that every instrument is made of ---

static func _at(a: float, r: float) -> Vector2:
	return Vector2(cos(a), sin(a)) * r

## Old bulbs do not burn quite evenly.
func _unsteady(which: float) -> float:
	return 0.93 + 0.07 * sin(clock * 23.0 + which * 5.0) * sin(clock * 7.3 + which)

func _label(on: Control, p: Vector2, text: String, px := 12, col := PAINT) -> void:
	on.draw_string(Style.HEAD, p + Vector2(0, 1), text, HORIZONTAL_ALIGNMENT_LEFT, -1, px, Color(0, 0, 0, 0.7))
	on.draw_string(Style.HEAD, p, text, HORIZONTAL_ALIGNMENT_LEFT, -1, px, col)

## A sunken window with dark glass in it.
func _window(on: Control, r: Rect2) -> void:
	on.draw_rect(r.grow(2.0), Color(0, 0, 0, 0.75))
	on.draw_rect(Rect2(r.position + Vector2(-2, r.size.y + 1), Vector2(r.size.x + 4, 1)), Color(0.30, 0.30, 0.28, 0.6))
	on.draw_rect(r, GLASS)

func _lamp(on: Control, p: Vector2, r: float, col: Color, lit: float) -> void:
	on.draw_circle(p, r + 2.0, Color(0, 0, 0, 0.8), true, -1.0, true)
	on.draw_arc(p, r + 1.6, 0.3, PI - 0.3, 10, Color(0.36, 0.36, 0.33, 0.8), 1.0, true)
	on.draw_circle(p, r, Color(col.r * 0.13 + 0.02, col.g * 0.13 + 0.02, col.b * 0.13 + 0.02), true, -1.0, true)
	if lit > 0.02:
		on.draw_circle(p, r * 2.1, Color(col, 0.10 * lit), true, -1.0, true)
		on.draw_circle(p, r, Color(col, lit), true, -1.0, true)
		on.draw_circle(p - Vector2(0.3, 0.3) * r, r * 0.35, Color(1, 1, 1, 0.45 * lit), true, -1.0, true)

## An upright column with lines across it at every quarter, and finer ones between.
func _column(on: Control, r: Rect2, v: float, col: Color, cells := 0) -> void:
	_window(on, r)
	var h := r.size.y * v
	if cells > 0: # a stack of cells: the top one fades as it runs down
		var each := r.size.y / cells
		for i in cells:
			var full := clampf(v * cells - i, 0.0, 1.0)
			var cell := Rect2(r.position + Vector2(2, r.size.y - each * (i + 1) + 1.5), Vector2(r.size.x - 4, each - 3))
			on.draw_rect(cell, Color(col, 0.07))
			if full > 0.0:
				on.draw_rect(Rect2(cell.position + Vector2(0, cell.size.y * (1.0 - full)), Vector2(cell.size.x, cell.size.y * full)), Color(col, 0.75 * _unsteady(i)))
	elif h > 0.5:
		var fill := Rect2(r.position + Vector2(2, r.size.y - h), Vector2(r.size.x - 4, h))
		on.draw_rect(fill, Color(col, 0.62 * _unsteady(1.0)))
		on.draw_rect(Rect2(fill.position, Vector2(3, h)), Color(col, 0.35))
		on.draw_rect(Rect2(fill.position, Vector2(fill.size.x, 1.5)), Color(col.lightened(0.4), 0.9))
	for i in 17:
		var y := r.end.y - r.size.y * i / 16.0
		var long := 12.0 if i % 8 == 0 else (8.0 if i % 4 == 0 else 4.0)
		on.draw_line(Vector2(r.end.x + 4, y), Vector2(r.end.x + 4 + long, y), PAINT if i % 4 == 0 else FAINT, 1.5 if i % 4 == 0 else 1.0)
		if i % 4 == 0 and i % 16 != 0:
			on.draw_line(Vector2(r.position.x, y), Vector2(r.end.x, y), Color(0, 0, 0, 0.65), 1.5 if i == 8 else 1.0)

## A needle over a scale. Whatever lies past `red` is painted red.
func _dial(on: Control, c: Vector2, r: float, v: float, red := 2.0) -> void:
	var face := PackedVector2Array()
	for i in 25:
		face.append(c + _at(lerpf(FROM - 0.12, TO + 0.12, i / 24.0), r + 5))
	face.append(c + Vector2(r * 0.55, 10))
	face.append(c + Vector2(-r * 0.55, 10))
	on.draw_colored_polygon(face, Color(0.40, 0.385, 0.32) * 0.42)
	face.append(face[0])
	on.draw_polyline(face, Color(0, 0, 0, 0.9), 3.0, true)
	if red < 1.0:
		on.draw_arc(c, r - 5, lerpf(FROM, TO, red), TO, 14, Color(RED, 0.55), 7.0, true)
	on.draw_arc(c, r - 1, FROM, TO, 32, Color(0.03, 0.03, 0.03), 1.2, true)
	for i in 17:
		var a := lerpf(FROM, TO, i / 16.0)
		var long := 11.0 if i % 8 == 0 else (8.0 if i % 4 == 0 else 4.0)
		on.draw_line(c + _at(a, r - 1), c + _at(a, r - 1 - long), Color(0.02, 0.02, 0.02), 2.0 if i % 4 == 0 else 1.0, true)
	var way := lerpf(FROM, TO, v)
	on.draw_line(c + Vector2(1.5, 2), c + Vector2(1.5, 2) + _at(way, r - 6), Color(0, 0, 0, 0.45), 2.0, true) # its shadow
	on.draw_line(c - _at(way, 6), c + _at(way, r - 5), Color(0.85, 0.80, 0.68) if v < red else Color(1.0, 0.35, 0.22), 1.8, true)
	on.draw_circle(c, 5.5, Color(0.05, 0.05, 0.05), true, -1.0, true)
	on.draw_circle(c, 2.5, Color(0.26, 0.26, 0.24), true, -1.0, true)

static func cap_width(key: String, px := 13) -> float:
	return maxf(px * 1.6, Style.HEAD.get_string_size(key, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x + px * 0.8)

## The top of a key, with its name on it. Returns how wide it came out.
static func cap(on: Control, p: Vector2, key: String, px := 13, soft := 1.0) -> float:
	var wide := cap_width(key, px)
	var r := Rect2(p, Vector2(wide, px * 1.6))
	on.draw_rect(Rect2(r.position + Vector2(0, 2), r.size), Color(0, 0, 0, 0.8 * soft))
	on.draw_rect(r, Color(0.17, 0.172, 0.165, 0.95 * soft))
	on.draw_rect(Rect2(r.position + Vector2(2, 1), r.size - Vector2(4, 5)), Color(0.24, 0.242, 0.23, soft))
	on.draw_rect(r, Color(0.02, 0.02, 0.02, soft), false, 1.0)
	on.draw_string(Style.HEAD, p + Vector2(0, px * 1.13), key, HORIZONTAL_ALIGNMENT_CENTER, wide, px, Color(Style.BONE, soft))
	return wide

## Run down: a lamp that blinks, and the crank beside it.
func _crank(on: Control, p: Vector2, empty: bool) -> void:
	var lit := 1.0 if empty and fmod(clock, 0.9) < 0.5 else 0.0
	_lamp(on, p, 4.0, RED, lit)
	if empty:
		cap(on, p + Vector2(11, -9), Settings.key("crank"), 11)

# --- The tool in your hands ---

func _draw_tool() -> void:
	var p := game.player
	var on := tool_plate
	_label(on, Vector2(20, 21), NAMES[shown], 15)
	match shown:
		Player.Tool.LIDAR: _lidar(on, p)
		Player.Tool.RADAR: _radar(on, p)
		Player.Tool.FLASH: _bypass(on, p)
		Player.Tool.TRACKER: _tracker(on)
		Player.Tool.PINGER: _pinger(on, p)
	if frost(p, shown) > 0.0 and InputMap.has_action("smack"):
		cap(on, Vector2(4, -26), Settings.key("smack"), 13)

func _lidar(on: Control, p: Player) -> void:
	_column(on, Rect2(24, 34, 26, 78), reading("charge"), WHITE)
	_label(on, Vector2(68, 111), "CHARGE", 10, FAINT)
	_crank(on, Vector2(82, 44), p.lidar.charge <= 0.02)
	_dial(on, Vector2(192, 92), 54.0, reading("heat"), Tuning.LIDAR_CORRUPT_HEAT)
	_label(on, Vector2(178, 119), "TEMP", 10, FAINT)
	_lamp(on, Vector2(247, 112), 4.0, RED, 1.0 if p.lidar.glitching and fmod(clock, 0.5) < 0.3 else 0.0)

func _radar(on: Control, p: Player) -> void:
	_column(on, Rect2(24, 34, 30, 78), reading("cells"), GREEN, 4)
	_label(on, Vector2(78, 111), "CELLS", 10, FAINT)
	_lamp(on, Vector2(84, 44), 4.0, RED, 1.0 if p.radar.battery <= 0.0 and fmod(clock, 0.9) < 0.5 else 0.0)
	var c := Vector2(194, 66)
	var r := 49.0
	on.draw_circle(c, r + 7, Color(0.05, 0.05, 0.048), true, -1.0, true)
	on.draw_arc(c, r + 5, 0, TAU, 48, Color(0.24, 0.24, 0.22), 2.0, true)
	for i in 6: # screws round the bezel
		on.draw_circle(c + _at(TAU * i / 6.0 + 0.5, r + 4), 1.8, Color(0.02, 0.02, 0.02), true, -1.0, true)
	on.draw_circle(c, r, Color(0.030, 0.012, 0.010), true, -1.0, true)
	for i in 4:
		on.draw_arc(c, r * (i + 1) / 4.0, 0, TAU, 40, Color(RED, 0.30 if i % 2 else 0.15), 1.0, true)
	for i in 24:
		var a := TAU * i / 24.0
		on.draw_line(c + _at(a, r), c + _at(a, r - (8.0 if i % 6 == 0 else 4.0)), Color(RED, 0.5), 1.0, true)
	on.draw_line(c - Vector2(r, 0), c + Vector2(r, 0), Color(RED, 0.12))
	on.draw_line(c - Vector2(0, r), c + Vector2(0, r), Color(RED, 0.12))
	if p.radar.active: # up on the scope is where you are facing
		var a := p.radar.angle + p.rotation.y - PI / 2
		for i in 10:
			on.draw_line(c, c + _at(a - i * 0.05, r - 1), Color(RED, 0.45 * (1.0 - i / 10.0)), 2.0, true)
	for contact in p.radar.contacts: # the same echoes you see hanging in the dark
		var to: Vector3 = (contact.pos - p.global_position).rotated(Vector3.UP, -p.rotation.y)
		var flat := Vector2(to.x, to.z) / Tuning.RADAR_RANGE * r
		if flat.length() < r:
			var col := Color(contact.color, 1.0 - contact.age / contact.life)
			on.draw_circle(c + flat, 4.0, Color(col, col.a * 0.25), true, -1.0, true)
			on.draw_circle(c + flat, 2.0, col, true, -1.0, true)
	on.draw_colored_polygon(PackedVector2Array([c + Vector2(0, -3.5), c + Vector2(2.5, 3), c + Vector2(-2.5, 3)]), Color(PAINT, 0.8))
	on.draw_arc(c, r - 5, PI * 1.12, PI * 1.38, 10, Color(1, 1, 1, 0.05), 5.0, true) # a shine on the glass

func _bypass(on: Control, p: Player) -> void:
	var ready := p.flash_charge >= 1.0 and not game.escaping
	_dial(on, Vector2(82, 92), 54.0, 0.0 if game.escaping else reading("flash"))
	_label(on, Vector2(62, 119), "CHARGE", 10, FAINT)
	# Three breakers, thrown one after another as it fills
	for i in 3:
		var slot := Rect2(158 + i * 19, 34, 12, 44)
		_window(on, slot)
		var closed := clampf(reading("flash") * 3.0 - i, 0.0, 1.0) > 0.98 and not game.escaping
		if game.overload_left > 0.0:
			closed = fmod(clock * 3.0 + i * 0.37, 1.0) < 0.5
		on.draw_rect(Rect2(slot.position + Vector2(1, 3.0 if closed else 25.0), Vector2(10, 16)), Color(0.30, 0.29, 0.26))
		on.draw_line(slot.position + Vector2(2, 11 if closed else 33), slot.position + Vector2(10, 11 if closed else 33), Color(0.06, 0.06, 0.06), 2.0)
		_lamp(on, Vector2(slot.position.x + 6, 91), 3.0, AMBER, _unsteady(i) if closed else 0.0)
	# The big one
	var pivot := Vector2(236, 98)
	on.draw_rect(Rect2(229, 30, 14, 74), Color(0, 0, 0, 0.7))
	var tip := pivot + Vector2(0, lerpf(-8.0, -62.0, reading("lever")))
	on.draw_line(pivot, tip, Color(0.34, 0.34, 0.32), 5.0, true)
	on.draw_circle(pivot, 5.0, Color(0.10, 0.10, 0.10), true, -1.0, true)
	on.draw_rect(Rect2(tip - Vector2(12, 6), Vector2(24, 11)), Color(0, 0, 0, 0.8))
	on.draw_rect(Rect2(tip - Vector2(11, 5), Vector2(22, 9)), Color(0.46, 0.09, 0.06) if ready else Color(0.20, 0.08, 0.06))
	on.draw_rect(Rect2(tip - Vector2(11, 5), Vector2(22, 2)), Color(0.75, 0.25, 0.18, 0.6 if ready else 0.2))
	if game.escaping: # the alarm has the circuit
		_lamp(on, Vector2(168, 112), 4.0, RED, _unsteady(4.0))
	else:
		_crank(on, Vector2(164, 112), p.flash_charge < 1.0 and game.overload_left <= 0.0)

func _tracker(on: Control) -> void:
	var left := game.tracker_uses
	var sounding := game.tracker_left > 0.0
	for i in Tuning.TRACKER_USES: # a fuse for every use, and a lamp over it
		var x := 48.0 + i * 46.0
		var whole := i < left
		var now := sounding and i == left
		_lamp(on, Vector2(x, 46), 6.5, GREEN, _unsteady(i) if whole or (now and fmod(clock, 0.36) < 0.2) else 0.0)
		var glass := Rect2(x - 7, 62, 14, 38)
		_window(on, glass)
		for y: float in [59.0, 95.0]:
			on.draw_rect(Rect2(x - 9, y, 18, 8), Color(0.33, 0.30, 0.20))
			on.draw_line(Vector2(x - 9, y + 2), Vector2(x + 9, y + 2), Color(0.55, 0.50, 0.36, 0.7), 1.0)
		if whole or now:
			on.draw_line(Vector2(x, 67), Vector2(x, 95), Color(0.75, 0.80, 0.55) if not now else Color(1.0, 0.75, 0.35), 1.5)
		else: # blown: soot, and two ends of wire
			on.draw_rect(Rect2(x - 5, 71, 10, 20), Color(0.09, 0.07, 0.05))
			on.draw_line(Vector2(x, 67), Vector2(x - 2, 74), Color(0.5, 0.45, 0.35), 1.0)
			on.draw_line(Vector2(x, 95), Vector2(x + 2, 89), Color(0.5, 0.45, 0.35), 1.0)
	_label(on, Vector2(80, 119), "SIGNAL", 10, FAINT)
	# The aerial sends while the collar sounds
	var foot := Vector2(210, 104)
	on.draw_line(foot, foot + Vector2(0, -52), Color(0.33, 0.33, 0.31), 3.0, true)
	for i in 3:
		on.draw_line(foot + Vector2(-13 + i * 3, -46 + i * 11), foot + Vector2(13 - i * 3, -46 + i * 11), Color(0.33, 0.33, 0.31), 2.0, true)
	on.draw_rect(Rect2(foot - Vector2(12, 4), Vector2(24, 8)), Color(0.05, 0.05, 0.05))
	if sounding:
		for i in 3:
			var k := fmod(clock * 1.6 + i / 3.0, 1.0)
			for turn: float in [0.0, PI]:
				on.draw_arc(foot + Vector2(0, -46), 8 + k * 26, turn - 0.6, turn + 0.6, 10, Color(GREEN, 0.6 * (1.0 - k)), 1.5, true)

func _pinger(on: Control, p: Player) -> void:
	var v := reading("ping")
	_column(on, Rect2(24, 34, 26, 78), v, BLUE)
	_label(on, Vector2(68, 111), "CHARGE", 10, FAINT)
	_lamp(on, Vector2(82, 44), 4.0, BLUE, _unsteady(0.0) if p.ping_cool <= 0.0 else 0.0)
	# A tuning fork between two coils, still ringing from the last one
	var foot := Vector2(194, 114)
	var ring := smoothstep(0.75, 0.0, v) * 5.0
	var shake := sin(clock * 95.0) * ring
	for s: float in [-1.0, 1.0]:
		on.draw_rect(Rect2(foot + Vector2(s * 36 - 9, -78), Vector2(18, 40)), Color(0.05, 0.05, 0.05))
		for i in 8:
			on.draw_line(foot + Vector2(s * 36 - 9, -75 + i * 5), foot + Vector2(s * 36 + 9, -73 + i * 5), Color(0.42, 0.24, 0.12), 3.0, true)
		if ring > 0.2: # the blur of it
			on.draw_line(foot + Vector2(s * 12, -36), foot + Vector2(s * (12 + ring), -88), Color(BLUE, 0.22), 6.0, true)
			on.draw_line(foot + Vector2(s * 12, -36), foot + Vector2(s * (12 - ring), -88), Color(BLUE, 0.22), 6.0, true)
		on.draw_line(foot + Vector2(s * 12, -36), foot + Vector2(s * 12 + s * shake, -88), Color(0.50, 0.51, 0.50), 5.0, true)
	on.draw_arc(foot + Vector2(0, -36), 12, 0, PI, 16, Color(0.46, 0.47, 0.46), 5.0, true)
	on.draw_line(foot + Vector2(0, -24), foot, Color(0.42, 0.43, 0.42), 6.0, true)

# --- You ---

func _draw_body() -> void:
	var p := game.player
	var on := body_plate
	_label(on, Vector2(20, 21), "NOISE", 11)
	# The mark is where the entity hears you across a room
	_dial(on, Vector2(BODY_SIZE.x / 2, 66), 46.0, reading("noise"), 11.0 / 25.0)
	_lamp(on, Vector2(BODY_SIZE.x - 24, 26), 4.0, RED, clampf((p.loudness - 11.0) / 4.0, 0.0, 1.0))
	var r := Rect2(18, 86, BODY_SIZE.x - 36, 24)
	var col := RED if game.escaping else (Color(0.62, 0.22, 0.17) if p.winded else Color(0.47, 0.64, 0.66))
	_window(on, r)
	# A heart, tracing itself from left to right
	var v := reading("breath")
	var trace := PackedVector2Array()
	var tall := 10.5 if game.escaping else lerpf(9.0, 5.5, p.stamina)
	var pen := fmod(clock / 2.2, 1.0)
	var n := 120
	for i in n:
		var x := float(i) / (n - 1)
		var y := _heart(beat - fposmod(pen - x, 1.0) * (5.3 if game.escaping else 2.6))
		trace.append(Vector2(r.position.x + x * r.size.x, r.get_center().y + 3.0 - y * tall))
	var gap := int(pen * n)
	if gap > 1:
		on.draw_polyline(trace.slice(0, gap), Color(col, 0.95), 1.5, true)
	if gap + 8 < n - 1:
		on.draw_polyline(trace.slice(gap + 8), Color(col, 0.45), 1.5, true)
	# What is left in you
	var rail := Rect2(18, 114, r.size.x, 5)
	on.draw_rect(rail.grow(1.0), Color(0, 0, 0, 0.8))
	on.draw_rect(Rect2(rail.position, Vector2(rail.size.x * v, rail.size.y)), Color(col, 0.8 * (_unsteady(2.0) if not game.escaping else 0.8 + 0.2 * _heart(beat))))
	for i in range(1, 16):
		var x := rail.position.x + rail.size.x * i / 16.0
		on.draw_line(Vector2(x, rail.position.y + (0.0 if i % 4 == 0 else 3.0)), Vector2(x, rail.end.y + (4.0 if i == 8 else (2.0 if i % 4 == 0 else 0.0))), Color(0, 0, 0, 0.8) if i % 4 else Color(0.02, 0.02, 0.02), 2.0 if i % 4 == 0 else 1.0)

## One beat for every whole number: a bump, a spike, a dip, a bump.
static func _heart(t: float) -> float:
	var x := fposmod(t, 1.0)
	return 0.16 * exp(-pow((x - 0.20) / 0.035, 2)) + exp(-pow((x - 0.34) / 0.028, 2)) - 0.34 * exp(-pow((x - 0.41) / 0.026, 2)) + 0.24 * exp(-pow((x - 0.58) / 0.05, 2))

# --- The lockdown ---

func _draw_strip() -> void:
	for i in game.facility.panels.size():
		var panel := game.facility.panels[i]
		var lit := 0.0 if panel.smashed else (0.75 if panel.dead else 0.85 * _unsteady(i))
		_lamp(strip, Vector2(22 + i * 21, 13), 5.0, GREEN if panel.dead and not panel.smashed else RED, lit)
		if panel.smashed: # the glass is cracked as well
			strip.draw_line(Vector2(18 + i * 21, 10), Vector2(25 + i * 21, 16), Color(0.34, 0.34, 0.31), 1.0, true)
			strip.draw_line(Vector2(22 + i * 21, 13), Vector2(20 + i * 21, 17), Color(0.34, 0.34, 0.31), 1.0, true)
