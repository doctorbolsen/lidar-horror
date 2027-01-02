class_name Gauges
extends Control
## The instruments: a steel plate at the bottom left that belongs to the tool in
## your hands, one at the bottom right that belongs to you, and a strip of lamps
## for the lockdown panels.

# The standard plate. Every tool has the same one, in the same place, with its name, its
# lamp and its charge where the last one had them: only what is to the right differs.
const FULL_TOOL := Vector2(268, 152) ## what the plates are laid out as
const FULL_BODY := Vector2(204, FULL_TOOL.y)
const SCALE := 0.82 ## and how much smaller they are bolted up
const TOOL_SIZE := FULL_TOOL * SCALE
const BODY_SIZE := FULL_BODY * SCALE
const EDGE := Style.MARGIN
const IN := 20.0 ## from the side of a plate to what is on it
const HEAD := 22.0 ## the line its name stands on
const FOOT := FULL_TOOL.y - 11.0 ## the line everything under a dial or a column stands on
const FLOOR := FULL_TOOL.y - 30.0 ## and the line the dials and columns stand on themselves
const LAMP := Vector2(FULL_TOOL.x - IN - 4.0, 16) ## at the end of the top line
const CHARGE := Rect2(IN + 4.0, 34, 26, FLOOR - 34.0) ## the column that says what is left in it
const DIAL_AT := Vector2(178, FLOOR - 11.0)
const DIAL_R := 58.0
const NAME_PX := 17
const UNDER_PX := 13
const LAMP_GAP := 17.0 ## between two lamps of the strip
const FROM := PI * 1.12 ## where a dial starts and ends, over the top
const TO := PI * 1.88
const GLASS := Color(0.018, 0.022, 0.020)
const PAINT := Color(0.60, 0.59, 0.54)
const FAINT := Color(0.34, 0.34, 0.31)
const UNDER := Color(0.52, 0.52, 0.48)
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
var load_plate: Control ## only there while you carry what is left of somebody
var pocket: Control ## and only while you have any valuables: a small picture of each
var _pocketed: Array[String] = []
var _load_in := 0.0
var _load_of := 0
var rime: ColorRect
var shown := Player.Tool.LIDAR ## the tool on the plate, which lags behind a swap
var clock := 0.0
var beat := 0.0 ## phase of the heart trace
var _stowed := 0.0 ## 1 while there is no room for the tool: see Crawlways
var _needles := {} ## name -> [value, speed]
var _known: Player
var _paint := 0.0
var _turn := 0

func _ready() -> void:
	visible = false
	mouse_filter = MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	tool_plate = _plate(TOOL_SIZE, 1, _draw_tool)
	body_plate = _plate(BODY_SIZE, 2, _draw_body)
	strip = _plate(Vector2(60, 22), 3, _draw_strip, false)
	load_plate = _plate(Vector2(58, 58), 4, _draw_load, false)
	pocket = _plate(Vector2(40, 40), 5, _draw_pocket, false)
	rime = ColorRect.new()
	rime.material = _shader("rime")
	rime.size = TOOL_SIZE
	rime.material.set_shader_parameter("extent", FULL_TOOL)
	rime.mouse_filter = MOUSE_FILTER_IGNORE
	tool_plate.add_child(rime)

## A sheet of steel with something drawn on it. The steel is painted once and stays;
## only the light across it moves, and that costs no painting.
func _plate(extent: Vector2, kind: int, draws: Callable, bolts := true) -> Control:
	var holder := Control.new()
	holder.size = extent
	holder.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(holder)
	var steel := Control.new()
	steel.name = "Steel"
	steel.size = extent
	steel.show_behind_parent = true
	steel.mouse_filter = MOUSE_FILTER_IGNORE
	steel.draw.connect(func() -> void:
		var r := Rect2(Vector2.ZERO, steel.size)
		Style.plate(steel, r, 0.30, 20 + kind, false, true, false)
		if bolts:
			Style.bolts(steel, r, 8.0, 8.0))
	holder.add_child(steel)
	var light := ColorRect.new()
	light.name = "Light"
	light.material = _shader("plate")
	light.material.set_shader_parameter("sheen", Style.SHEEN)
	light.size = extent
	light.show_behind_parent = true
	light.mouse_filter = MOUSE_FILTER_IGNORE
	holder.add_child(light)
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
	visible = game.state == Game.State.PLAY and p != null and p.alive and not p.escaped and not game.paused and not game.board.visible and game.kill_clock < 0.0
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
	_stowed = move_toward(_stowed, 1.0 if p.crawling() or p.climbing > 0.0 else 0.0, dt * 3.5)
	down = maxf(down, smoothstep(0.0, 1.0, _stowed))
	tool_plate.visible = down < 1.0
	var clack := sin(k * 60.0) * 2.5 * smoothstep(0.0, 0.05, k) * smoothstep(0.14, 0.05, k)
	tool_plate.position = Vector2(EDGE, size.y - EDGE - TOOL_SIZE.y + down * (TOOL_SIZE.y + EDGE) + clack)
	body_plate.position = size - BODY_SIZE - Vector2.ONE * EDGE
	_load_in = move_toward(_load_in, 1.0 if game.carried.has(p.peer_id) else 0.0, dt * 4.0)
	load_plate.visible = _load_in > 0.0
	load_plate.position = body_plate.position + Vector2(BODY_SIZE.x - 58.0 + (58.0 + EDGE) * (1.0 - smoothstep(0.0, 1.0, _load_in)), -58.0 - Style.GAP)
	if not load_plate.visible:
		_load_of = 0
	elif game.carried.get(p.peer_id, _load_of) != _load_of:
		_load_of = game.carried[p.peer_id]
		load_plate.queue_redraw()
	_fill_pocket(p)
	_swing("charge", p.lidar.charge, dt)
	_swing("heat", p.lidar.heat + (randf_range(-0.05, 0.05) if p.lidar.glitching else 0.0), dt)
	_swing("cells", p.radar.battery, dt)
	_swing("flash", 0.0 if game.lifted() else p.flash_charge, dt, 70.0, 9.0)
	_swing("lever", 1.0 if p.flash_charge >= 1.0 and game.overload_left <= 0.0 else 0.0, dt, 260.0, 20.0)
	_swing("ping", 1.0 - p.ping_cool / Tuning.PINGER_COOLDOWN, dt)
	_swing("noise", p.loudness / 25.0, dt, 220.0, 17.0)
	_swing("breath", p.air if p.under() else 1.0 if game.escaping else p.stamina, dt)
	beat += dt * (lerpf(2.4, 1.2, p.air) if p.under() else 2.4 if game.escaping else lerpf(1.9, 0.85, p.stamina))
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
	var wide := strip_wide(game.facility.panels.size())
	if strip.size.x != wide:
		for part: Control in [strip, strip.get_node("Steel"), strip.get_node("Light")]:
			part.size.x = wide
	strip.position = Vector2(EDGE, EDGE)
	# Turn your head and the light runs along the steel
	for part: Control in [tool_plate, body_plate, strip, load_plate, pocket]:
		var light: ColorRect = part.get_node("Light")
		light.material.set_shader_parameter("place", Vector4(part.position.x - p.rotation.y * 160.0, part.position.y, part.size.x, part.size.y))

static func strip_wide(lamps: int) -> float:
	return LAMP_GAP * (lamps - 1) + 28.0

# --- Parts that every instrument is made of ---

static func _at(a: float, r: float) -> Vector2:
	return Vector2(cos(a), sin(a)) * r

## Old bulbs do not burn quite evenly.
func _unsteady(which: float) -> float:
	return 0.93 + 0.07 * sin(clock * 23.0 + which * 5.0) * sin(clock * 7.3 + which)

func _label(on: Control, p: Vector2, text: String, px := 12, col := PAINT) -> void:
	on.draw_string(Style.HEAD, p + Vector2(0, 1), text, HORIZONTAL_ALIGNMENT_LEFT, -1, px, Color(0, 0, 0, 0.7))
	on.draw_string(Style.HEAD, p, text, HORIZONTAL_ALIGNMENT_LEFT, -1, px, col)

## The same, with its middle at x.
func _under(on: Control, x: float, text: String) -> void:
	_label(on, Vector2(x - Style.wide_of(text, UNDER_PX, Style.HEAD) / 2, FOOT), text, UNDER_PX, UNDER)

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

## What is left in the tool, and what to call it.
func _charge(on: Control, id: String, col: Color, text := "CHARGE", cells := 0) -> void:
	_column(on, CHARGE, reading(id), col, cells)
	_under(on, CHARGE.position.x + 21, text)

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

## Run down: a lamp that blinks at the end of the top line, and the crank beside it.
## However long the name of the key, it stays between there and the name of the tool.
func _crank(on: Control, empty: bool) -> void:
	var x := LAMP.x
	if empty:
		var px := 13
		while px > 8 and cap_width(Settings.key("crank"), px) > 130.0:
			px -= 1
		x -= cap_width(Settings.key("crank"), px) - 4.0
		cap(on, Vector2(x, LAMP.y - px * 0.8), Settings.key("crank"), px)
		x -= 12.0
	_lamp(on, Vector2(x, LAMP.y), 4.0, RED, 1.0 if empty and fmod(clock, 0.9) < 0.5 else 0.0)

# --- The tool in your hands ---

func _draw_tool() -> void:
	var p := game.player
	var on := tool_plate
	on.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE * SCALE)
	_label(on, Vector2(IN, HEAD), NAMES[shown], NAME_PX)
	match shown:
		Player.Tool.LIDAR: _lidar(on, p)
		Player.Tool.RADAR: _radar(on, p)
		Player.Tool.FLASH: _bypass(on, p)
		Player.Tool.TRACKER: _tracker(on)
		Player.Tool.PINGER: _pinger(on, p)
	if frost(p, shown) > 0.0 and InputMap.has_action("smack"):
		cap(on, Vector2(0, -32), Settings.key("smack"), 15)

func _lidar(on: Control, p: Player) -> void:
	_charge(on, "charge", WHITE)
	_crank(on, p.lidar.charge <= 0.02)
	_dial(on, DIAL_AT, DIAL_R, reading("heat"), Tuning.LIDAR_CORRUPT_HEAT)
	_under(on, DIAL_AT.x, "TEMP")
	_lamp(on, Vector2(DIAL_AT.x + 44, FOOT - 4), 4.0, RED, 1.0 if p.lidar.glitching and fmod(clock, 0.5) < 0.3 else 0.0)

func _radar(on: Control, p: Player) -> void:
	var r := p.radar
	_charge(on, "cells", GREEN, "CELLS", 4)
	_lamp(on, LAMP, 4.0, RED, 1.0 if r.battery <= 0.0 and fmod(clock, 0.9) < 0.5 else 0.0)
	# The glass is as wide as the cone it listens to: up is ahead, and you are at the foot
	var foot := Vector2(168, 136)
	var far := 120.0
	var half := deg_to_rad(Tuning.RADAR_CONE) / 2
	var fan := func(a: float, out: float) -> Vector2: return foot + _at(a - PI / 2, out)
	for rim: Array in [[7.0, 0.05, Color(0.05, 0.05, 0.048)], [0.0, 0.02, Color(0.030, 0.012, 0.010)]]:
		var glass := PackedVector2Array([foot + Vector2(-rim[0], rim[0]), foot + Vector2(-rim[0], -4)])
		for i in 21:
			glass.append(fan.call(lerpf(-half - rim[1], half + rim[1], i / 20.0), far + rim[0]))
		glass.append(foot + Vector2(rim[0], -4))
		glass.append(foot + Vector2(rim[0], rim[0]))
		if rim[0] == 0.0:
			glass = PackedVector2Array([foot]) + glass.slice(2, -2)
		on.draw_colored_polygon(glass, rim[2])
		glass.append(glass[0])
		on.draw_polyline(glass, Color(0.24, 0.24, 0.22) if rim[0] else Color(0, 0, 0, 0.9), 1.5, true)
	for i in range(1, 5): # every 8 m
		on.draw_arc(foot, far * i / 4.0, -PI / 2 - half, -PI / 2 + half, 24, Color(RED, 0.42 if i % 2 == 0 else 0.22), 1.0, true)
		if i % 2 == 0:
			on.draw_string(Style.DIAL, fan.call(half, far * i / 4.0) + Vector2(3, 15), str(int(Tuning.RADAR_RANGE * i / 4)), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, PAINT)
	for i in 15: # five degrees to a notch
		var a := lerpf(-half, half, i / 14.0)
		on.draw_line(fan.call(a, far), fan.call(a, far - (7.0 if i % 7 == 0 else 4.0)), Color(RED, 0.6), 1.0, true)
	on.draw_line(foot, fan.call(0.0, far), Color(RED, 0.16))
	if r.active: # the beam, and the glow it drags behind it
		var way := 1.0 if r.rake < 1.0 else -1.0
		for i in 12:
			var a := r.beam() - i * 0.03 * way
			if absf(a) <= half:
				on.draw_line(foot, fan.call(a, far - 1), Color(RED, 0.5 * (1.0 - i / 12.0)), 2.0, true)
	for e in r.echoes:
		var out := r.distance(e)
		var a := r.bearing(e.pos)
		if out > Tuning.RADAR_RANGE or absf(a) > half:
			continue
		var at: Vector2 = fan.call(a, out / Tuning.RADAR_RANGE * far)
		var left: float = 1.0 - e.age / e.life
		var col: Color = Radar.LOOKS[e.kind][0]
		if e.kind != Radar.PULSE: # bolted down: a square
			on.draw_rect(Rect2(at - Vector2(3.5, 3.5), Vector2(7, 7)), Color(col, 0.8 * left), false, 1.5)
			continue
		var big := lerpf(2.0, 4.4, e.strength) * lerpf(0.5, 1.0, left) # the trail tapers, and so shows which way
		var lit: float = left * left * lerpf(0.65, 1.0, smoothstep(Tuning.RADAR_STILL, 1.0, e.strength))
		on.draw_circle(at, big * 2.3, Color(col, lit * 0.16), true, -1.0, true)
		on.draw_circle(at, big, Color(col.lightened(0.35 * lit), lit), true, -1.0, true)
		if e.age < 0.35 and e.strength > 0.6: # a strong one rings
			on.draw_arc(at, big + e.age * 30.0, 0, TAU, 20, Color(col, 0.7 * (1.0 - e.age / 0.35)), 1.5, true)
	# How far off it is, for the one that ticks
	var box := Rect2(190, FOOT - 19, 50, 22)
	_window(on, box)
	var metres := "%02d M" % roundi(r.distance(r.nearest)) if not r.nearest.is_empty() else "-- M"
	on.draw_string(Style.DIAL, box.position + Vector2(0, 17), metres, HORIZONTAL_ALIGNMENT_CENTER, box.size.x, 18, Color(Radar.LOOKS[Radar.PULSE][0], 0.35 if r.nearest.is_empty() else lerpf(0.6, 1.0, r.nearest.strength)))

func _bypass(on: Control, p: Player) -> void:
	var ready := p.flash_charge >= 1.0 and not game.lifted()
	_charge(on, "flash", AMBER)
	# Three breakers, thrown one after another as it fills
	for i in 3:
		var slot := Rect2(98 + i * 29, 40, 14, 56)
		_window(on, slot)
		var closed := clampf(reading("flash") * 3.0 - i, 0.0, 1.0) > 0.98 and not game.lifted()
		if game.overload_left > 0.0:
			closed = fmod(clock * 3.0 + i * 0.37, 1.0) < 0.5
		on.draw_rect(Rect2(slot.position + Vector2(1, 3.0 if closed else 35.0), Vector2(12, 18)), Color(0.30, 0.29, 0.26))
		on.draw_line(slot.position + Vector2(2, 12 if closed else 44), slot.position + Vector2(12, 12 if closed else 44), Color(0.06, 0.06, 0.06), 2.0)
		_lamp(on, Vector2(slot.position.x + 7, FLOOR - 6), 4.0, AMBER, _unsteady(i) if closed else 0.0)
	# The big one
	var pivot := Vector2(216, FLOOR - 6)
	on.draw_rect(Rect2(pivot.x - 7, 40, 14, FLOOR - 40), Color(0, 0, 0, 0.7))
	var tip := pivot + Vector2(0, lerpf(-8.0, -68.0, reading("lever")))
	on.draw_line(pivot, tip, Color(0.34, 0.34, 0.32), 5.0, true)
	on.draw_circle(pivot, 5.0, Color(0.10, 0.10, 0.10), true, -1.0, true)
	on.draw_rect(Rect2(tip - Vector2(12, 6), Vector2(24, 11)), Color(0, 0, 0, 0.8))
	on.draw_rect(Rect2(tip - Vector2(11, 5), Vector2(22, 9)), Color(0.46, 0.09, 0.06) if ready else Color(0.20, 0.08, 0.06))
	on.draw_rect(Rect2(tip - Vector2(11, 5), Vector2(22, 2)), Color(0.75, 0.25, 0.18, 0.6 if ready else 0.2))
	if game.lifted(): # the alarm has the circuit
		_lamp(on, LAMP, 4.0, RED, _unsteady(4.0))
	else:
		_crank(on, p.flash_charge < 1.0 and game.overload_left <= 0.0)

func _tracker(on: Control) -> void:
	var left := game.tracker_uses
	var sounding := game.tracker_left > 0.0
	for i in Tuning.TRACKER_USES: # a fuse for every use, and a lamp over it
		var x := 48.0 + i * 42.0
		var whole := i < left
		var now := sounding and i == left
		_lamp(on, Vector2(x, 47), 6.0, GREEN, _unsteady(i) if whole or (now and fmod(clock, 0.36) < 0.2) else 0.0)
		var glass := Rect2(x - 7, 66, 14, 52)
		_window(on, glass)
		for y: float in [63.0, FLOOR - 8]:
			on.draw_rect(Rect2(x - 9, y, 18, 8), Color(0.33, 0.30, 0.20))
			on.draw_line(Vector2(x - 9, y + 2), Vector2(x + 9, y + 2), Color(0.55, 0.50, 0.36, 0.7), 1.0)
		if whole or now:
			on.draw_line(Vector2(x, 71), Vector2(x, 114), Color(0.75, 0.80, 0.55) if not now else Color(1.0, 0.75, 0.35), 1.5)
		else: # blown: soot, and two ends of wire
			on.draw_rect(Rect2(x - 5, 79, 10, 26), Color(0.09, 0.07, 0.05))
			on.draw_line(Vector2(x, 71), Vector2(x - 2, 82), Color(0.5, 0.45, 0.35), 1.0)
			on.draw_line(Vector2(x, 114), Vector2(x + 2, 104), Color(0.5, 0.45, 0.35), 1.0)
	_under(on, 90, "SIGNAL")
	# The aerial sends while the collar sounds
	var foot := Vector2(210, FLOOR - 4)
	on.draw_line(foot, foot + Vector2(0, -62), Color(0.33, 0.33, 0.31), 3.0, true)
	for i in 3:
		on.draw_line(foot + Vector2(-13 + i * 3, -56 + i * 12), foot + Vector2(13 - i * 3, -56 + i * 12), Color(0.33, 0.33, 0.31), 2.0, true)
	on.draw_rect(Rect2(foot - Vector2(12, 4), Vector2(24, 8)), Color(0.05, 0.05, 0.05))
	if sounding:
		for i in 3:
			var k := fmod(clock * 1.6 + i / 3.0, 1.0)
			for turn: float in [0.0, PI]:
				on.draw_arc(foot + Vector2(0, -56), 8 + k * 26, turn - 0.6, turn + 0.6, 10, Color(GREEN, 0.6 * (1.0 - k)), 1.5, true)

func _pinger(on: Control, p: Player) -> void:
	var v := reading("ping")
	_charge(on, "ping", BLUE)
	_lamp(on, LAMP, 4.0, BLUE, _unsteady(0.0) if p.ping_cool <= 0.0 else 0.0)
	# A tuning fork between two coils, still ringing from the last one
	var foot := Vector2(DIAL_AT.x, FLOOR + 8)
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
	on.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE * SCALE)
	_label(on, Vector2(IN - 4, HEAD), "NOISE", 13)
	# The mark is where the entity hears you across a room
	_dial(on, Vector2(FULL_BODY.x / 2, 78), 52.0, reading("noise"), 11.0 / 25.0)
	_lamp(on, Vector2(FULL_BODY.x - IN - 2, 17), 4.0, RED, clampf((p.loudness - 11.0) / 4.0, 0.0, 1.0))
	var r := Rect2(18, 97, FULL_BODY.x - 36, 28)
	var col := RED if game.escaping or p.under() else (Color(0.62, 0.22, 0.17) if p.winded else Color(0.47, 0.64, 0.66))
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
	var rail := Rect2(18, 132, r.size.x, 5)
	on.draw_rect(rail.grow(1.0), Color(0, 0, 0, 0.8))
	on.draw_rect(Rect2(rail.position, Vector2(rail.size.x * v, rail.size.y)), Color(col, 0.8 * (_unsteady(2.0) if not game.escaping else 0.8 + 0.2 * _heart(beat))))
	for i in range(1, 16):
		var x := rail.position.x + rail.size.x * i / 16.0
		on.draw_line(Vector2(x, rail.position.y + (0.0 if i % 4 == 0 else 3.0)), Vector2(x, rail.end.y + (4.0 if i == 8 else (2.0 if i % 4 == 0 else 0.0))), Color(0, 0, 0, 0.8) if i % 4 else Color(0.02, 0.02, 0.02), 2.0 if i % 4 == 0 else 1.0)

## One beat for every whole number: a bump, a spike, a dip, a bump.
static func _heart(t: float) -> float:
	var x := fposmod(t, 1.0)
	return 0.16 * exp(-pow((x - 0.20) / 0.035, 2)) + exp(-pow((x - 0.34) / 0.028, 2)) - 0.34 * exp(-pow((x - 0.41) / 0.026, 2)) + 0.24 * exp(-pow((x - 0.58) / 0.05, 2))

## A sack, and the number of whoever is in it.
func _draw_load() -> void:
	var p: Player = game.players.get(_load_of)
	if p == null:
		return
	var on := load_plate
	var c := Vector2(29, 34)
	var bag := PackedVector2Array()
	for i in 31: # round, sagging, and gathered at the neck
		var a := -PI / 2 + lerpf(0.22, TAU - 0.22, i / 30.0)
		var out := _at(a, 17.0) * Vector2(1.0 + 0.10 * sin(a), 0.94)
		bag.append(c + out)
	bag.append(c + Vector2(-7, -23))
	bag.append(c + Vector2(7, -23))
	on.draw_colored_polygon(Transform2D(0, Vector2(1, 2)) * bag, Color(0, 0, 0, 0.6))
	on.draw_colored_polygon(bag, Color(0.21, 0.195, 0.15))
	bag.append(bag[0])
	on.draw_polyline(bag, Color(0.03, 0.03, 0.03), 1.5, true)
	on.draw_arc(c + Vector2(-1, 0), 14.0, PI * 0.95, PI * 1.35, 10, Color(PAINT, 0.30), 1.5, true)
	on.draw_line(c + Vector2(-6, -17), c + Vector2(6, -17), Color(RED, 0.8), 2.5, true) # tied shut
	var text := str(p.number)
	on.draw_string(Style.HEAD, c + Vector2(-Style.wide_of(text, 20, Style.HEAD) / 2, 8), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 20, Style.BONE)

const IN_POCKET := 32.0 ## from one picture to the next

func _fill_pocket(p: Player) -> void:
	var ids := game.loot.carried_by(p.peer_id)
	pocket.visible = not ids.is_empty()
	if ids != _pocketed:
		_pocketed = ids
		for part: Control in [pocket, pocket.get_node("Steel"), pocket.get_node("Light")]:
			part.size.x = IN_POCKET * ids.size() + 8.0
		pocket.queue_redraw()
	pocket.position = body_plate.position + Vector2(BODY_SIZE.x - pocket.size.x - ((58.0 + Style.GAP) * smoothstep(0.0, 1.0, _load_in)), -40.0 - Style.GAP)

func _draw_pocket() -> void:
	for i in _pocketed.size():
		LootIcons.draw(pocket, _pocketed[i], Vector2(20.0 + IN_POCKET * i, 20), 24.0, 0.85)

# --- The lockdown ---

func _draw_strip() -> void:
	for i in game.facility.panels.size():
		var panel := game.facility.panels[i]
		var lit := 0.0 if panel.smashed else (0.75 if panel.dead else 0.85 * _unsteady(i))
		_lamp(strip, Vector2(14 + i * LAMP_GAP, 11), 4.2, GREEN if panel.dead and not panel.smashed else RED, lit)
		if panel.smashed: # the glass is cracked as well
			strip.draw_line(Vector2(10 + i * LAMP_GAP, 8), Vector2(17 + i * LAMP_GAP, 14), Color(0.34, 0.34, 0.31), 1.0, true)
			strip.draw_line(Vector2(14 + i * LAMP_GAP, 11), Vector2(12 + i * LAMP_GAP, 15), Color(0.34, 0.34, 0.31), 1.0, true)
