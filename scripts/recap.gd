class_name Recap
extends Control
## After a run: the lidar map. Everything that was scanned, seen from above, filling
## in as it did at the time, with your route and the entity's. Only what somebody
## scanned is drawn; the rest of the building stays unknown.

const FADE := 1.4
const PLAY_TIME := 16.0 ## seconds the whole run is squeezed into
const HOLD := 9.0 ## and then it stands complete, before the routes run again
const AFTER_DEATH := 1.6 ## seconds before it can be asked for: when the last words are up
const AFTER_WIN := 3.0
const UNDER := 0.5 ## seconds to a dash of a route through the tunnels
const ENOUGH := 6 ## dots in a cell before it counts as mapped
const YOU := Color(0.55, 1.0, 0.92)
const RED := Color(1.0, 0.22, 0.14)
const FRIENDS: Array[Color] = [Color(1.0, 0.78, 0.3), Color(0.45, 0.65, 1.0), Color(0.85, 0.5, 1.0), Color(0.6, 0.9, 0.4),
	Color(0.3, 0.9, 0.85), Color(1.0, 0.55, 0.65), Color(0.75, 0.6, 0.4), Color(0.9, 0.95, 0.7)]

var game: Game
var log: RunLog
var clock := -1.0 ## since the end of the run; below 0 while there is nothing to show
var delay := 0.0
var age := 0.0 ## since it was opened
var won := false
var length := 1.0 ## of the run, in seconds
var mapped := {} ## cell -> when it was first properly scanned
var share := 0.0
var panels: Array[Dictionary] = [] ## {pos, smashed, dead}
var movers := {} ## track id -> the dot running along it
var exit := Vector3.ZERO
var radius := 20.0
var middle := Vector3.ZERO
var stats: Array[Array] = []
var view := SubViewport.new()
var picture := TextureRect.new()
var over := Control.new()
var cam := Camera3D.new()
var scene: Node3D
var mat := ShaderMaterial.new()
var line_mat := ShaderMaterial.new()

func _ready() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	visible = false
	view.own_world_3d = true
	view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	view.msaa_3d = Viewport.MSAA_2X
	add_child(view)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.004, 0.007, 0.010)
	view.add_child(env)
	cam.fov = 38.0
	cam.far = 900.0
	view.add_child(cam)
	for c: Control in [picture, over]:
		add_child(c)
		c.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
		c.mouse_filter = MOUSE_FILTER_IGNORE
	picture.texture = view.get_texture()
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_SCALE
	over.draw.connect(_draw_over)
	mat.shader = load("res://shaders/recap_dots.gdshader")
	line_mat.shader = load("res://shaders/recap_lines.gdshader")

func close() -> void:
	clock = -1.0
	visible = false
	view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	if scene:
		scene.queue_free()
		scene = null
	log = null

## The run is over: get the map ready. It is only shown if somebody wants to see it.
func prepare(from: RunLog, victory: bool) -> void:
	close()
	log = from
	won = victory
	clock = 0.0
	delay = AFTER_WIN if won else maxf(AFTER_DEATH, Tuning.KILL_TIME if game.kill_clock >= 0.0 and game.kill_clock < Tuning.KILL_TIME else 0.0)
	age = 0.0
	length = maxf(1.0, game.run_time)
	log.step(RunLog.IT, game.monster.global_position, game.run_time)
	var fac := game.facility
	exit = fac.cell_pos(fac.exit_cell) + Vector3(0, 0, 2)
	panels = []
	for p in fac.panels:
		panels.append({"pos": p.global_position, "dead": p.dead, "smashed": p.smashed})
	_survey(fac)
	scene = Node3D.new()
	view.add_child(scene)
	_build_dots()
	_build_lines(fac)
	_write_stats(fac)
	if not DisplayServer.get_name() == "headless":
		view.size = get_window().size

## There is a map, and the ending has been seen.
func offered() -> bool:
	return clock >= delay and log != null

## Look at it, or go back to how it ended.
func flip() -> void:
	if not offered():
		return
	visible = not visible
	age = 0.0
	modulate.a = 0.0
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS if visible else SubViewport.UPDATE_DISABLED

## Which cells were scanned well enough to know, and when.
func _survey(fac: Facility) -> void:
	mapped = {}
	var seen := {}
	for i in log.points.size():
		if log.kinds[i] != RunLog.WALL:
			continue
		var c := fac.cell_of(log.points[i])
		if not fac.room_of.has(c):
			continue
		seen[c] = seen.get(c, 0) + 1
		if seen[c] == ENOUGH:
			mapped[c] = log.times[i]
	share = float(mapped.size()) / maxi(1, fac.cells.size())
	var box := AABB(fac.cell_pos(fac.exit_cell), Vector3.ZERO)
	for c: Vector2i in mapped:
		box = box.expand(fac.cell_pos(c))
	for id: int in log.tracks:
		for p: Vector3 in log.tracks[id][0]:
			if p.z < Facility.GH * Facility.CELL + 1.0:
				box = box.expand(p)
	middle = box.get_center() * Vector3(1, 0, 1)
	radius = maxf(13.0, Vector2(box.size.x, box.size.z).length() / 2 + 3.0)

func _build_dots() -> void:
	if log.points.is_empty():
		return
	var uv := PackedVector2Array()
	uv.resize(log.points.size())
	for i in uv.size():
		uv[i] = Vector2(log.times[i], log.kinds[i])
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = log.points
	a[Mesh.ARRAY_TEX_UV] = uv
	_show_mesh(a, Mesh.PRIMITIVE_POINTS, mat)

func _show_mesh(a: Array, kind: Mesh.PrimitiveType, look: Material) -> void:
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(kind, a)
	var node := MeshInstance3D.new()
	node.mesh = m
	node.material_override = look
	node.custom_aabb = AABB(Vector3(-100, -20, -100), Vector3(400, 60, 400))
	scene.add_child(node)

## Floors and walls of the cells that were scanned, and everybody's route.
func _build_lines(fac: Facility) -> void:
	var v := PackedVector3Array()
	var uv := PackedVector2Array()
	var col := PackedColorArray()
	var quad := func(a: Vector3, b: Vector3, side: Vector3, t0: float, t1: float, ink: Color) -> void:
		for q: Array in [[a - side, t0], [b - side, t1], [b + side, t1], [a - side, t0], [b + side, t1], [a + side, t0]]:
			v.append(q[0])
			uv.append(Vector2(q[1], 0))
			col.append(ink)
	for c: Vector2i in mapped:
		var p := fac.cell_pos(c)
		var y := -0.03
		var t: float = mapped[c]
		var ink := Color(0.05, 0.085, 0.10)
		match fac.kind_at(c):
			Facility.Kind.SECURITY: ink = Color(0.03, 0.10, 0.17)
			Facility.Kind.CONTAINMENT: ink = Color(0.16, 0.03, 0.025)
		quad.call(p + Vector3(-1.96, y, 0), p + Vector3(1.96, y, 0), Vector3(0, 0, 1.96), t, t, ink)
		for d in fac.wall_dirs(c):
			var out := Vector3(d.x, 0, d.y)
			var along := out.cross(Vector3.UP)
			var at := p + out * 1.95 + Vector3.UP * (y + 0.05)
			quad.call(at - along * 2, at + along * 2, out * 0.07, t, t, Color(0.22, 0.36, 0.40))
	movers = {}
	for id: int in log.tracks:
		var pts: PackedVector3Array = log.tracks[id][0]
		var when: PackedFloat32Array = log.tracks[id][1]
		var ink := colour(id)
		var wide := 0.10 if id == RunLog.IT else 0.17
		var up := Vector3.UP * (0.35 if id == RunLog.IT else 0.45)
		for i in range(1, pts.size()):
			var way := pts[i] - pts[i - 1]
			var below := Crawlways.inside(pts[i])
			if below and int(when[i] / UNDER) % 2 == 1:
				continue # a dashed line: under the floor
			if way.length() > 6.0 or way.length() < 0.01 or i in log.breaks.get(id, []):
				continue # carried off, standing, or grown again
			var side := way.cross(Vector3.UP).normalized() * wide
			var shade := ink * Color(0.6, 0.6, 0.6) if id == RunLog.IT else ink
			quad.call(shown(pts[i - 1]) + up, shown(pts[i]) + up, side, when[i - 1], when[i], shade * Color(0.7, 0.7, 0.7) if below else shade)
		var ball := SphereMesh.new()
		ball.radius = 0.75 if id == RunLog.IT else 0.6
		ball.height = ball.radius * 2.0
		ball.material = Looks.glow(ink)
		var dot := MeshInstance3D.new()
		dot.mesh = ball
		scene.add_child(dot)
		movers[id] = dot
	if v.is_empty():
		return
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = v
	a[Mesh.ARRAY_TEX_UV] = uv
	a[Mesh.ARRAY_COLOR] = col
	_show_mesh(a, Mesh.PRIMITIVE_TRIANGLES, line_mat)

func colour(id: int) -> Color:
	if id == RunLog.IT:
		return RED
	if game.player == null or id == game.player.peer_id:
		return YOU
	var p: Player = game.players.get(id)
	return FRIENDS[(p.number if p else 0) % FRIENDS.size()]

func _write_stats(fac: Facility) -> void:
	var best := Settings.best_time(game.level, game.together)
	var hacked := panels.filter(func(p: Dictionary) -> bool: return p.dead and not p.smashed).size()
	var smashed := panels.filter(func(p: Dictionary) -> bool: return p.smashed).size()
	stats = [
		["TIME INSIDE", Levels.clock(game.run_time)],
		["READINGS", _grouped(log.beams)],
		["BUILDING MAPPED", "%d%%" % roundi(share * 100.0)],
		["PANELS", "%d of %d down" % [hacked + smashed, panels.size()]],
	]
	if best > 0.0:
		stats.insert(1, ["", "new best" if game.new_best else "best " + Levels.clock(best)])
	if smashed > 0:
		stats.append(["", "%d smashed" % smashed])
	if log.closest < INF:
		stats.append(["CLOSEST CONTACT", "0 m" if log.ends.any(func(e: Dictionary) -> bool: return e.id == game.player.peer_id and not e.out and not e.drowned) else "%.1f m" % log.closest])

func _grouped(n: int) -> String:
	var s := str(n)
	for at in range(s.length() - 3, 0, -3):
		s = s.insert(at, " ")
	return s

## Seconds of the run that have been played back so far, and for the routes alone.
func _played() -> Vector2:
	var t := maxf(0.0, age - FADE * 0.5)
	var lap := fmod(t, PLAY_TIME + HOLD)
	var now := length * clampf(lap / PLAY_TIME, 0.0, 1.0)
	if lap >= PLAY_TIME:
		now = length + 0.1 # past the very last footprint
	return Vector2(length + 0.1 if t > PLAY_TIME else now, now)

func _process(dt: float) -> void:
	if clock < 0.0:
		return
	clock += dt
	if not visible:
		return
	age += dt
	modulate.a = clampf(age / FADE, 0.0, 1.0)
	var px := get_window().size
	if view.size != px and px.x > 8:
		view.size = px
	var turn := 0.5 + age * 0.07
	var from := Vector3(sin(turn) * cos(0.92), sin(0.92), cos(turn) * cos(0.92))
	var far := radius / sin(deg_to_rad(cam.fov / 2)) * 0.95
	cam.position = middle + from * far
	cam.look_at(middle)
	cam.h_offset = -radius * 0.30 # leave room for the figures on the left
	var t := _played()
	for m: ShaderMaterial in [mat, line_mat]:
		m.set_shader_parameter("clock", t.x)
		m.set_shader_parameter("pace", length / PLAY_TIME)
	mat.set_shader_parameter("tall", float(view.size.y))
	for id: int in movers:
		movers[id].position = shown(where(id, t.y)) + Vector3.UP * 0.5
	over.queue_redraw()

## Where something is drawn. The tunnels lie right under the floor that hides them, so what
## went on in there is drawn on top of it, in dashes.
static func shown(p: Vector3) -> Vector3:
	return p * Vector3(1, 0, 1) if Crawlways.inside(p) else p

func where(id: int, time: float) -> Vector3:
	var pts: PackedVector3Array = log.tracks[id][0]
	var when: PackedFloat32Array = log.tracks[id][1]
	var i := when.bsearch(time)
	if i <= 0:
		return pts[0]
	if i >= pts.size():
		return pts[-1]
	if pts[i].distance_to(pts[i - 1]) > 6.0 or i in log.breaks.get(id, []):
		return pts[i - 1]
	return pts[i - 1].lerp(pts[i], inverse_lerp(when[i - 1], when[i], time) if when[i] > when[i - 1] else 1.0)

func _mark(p: Vector3, col: Color, label: String, cross := false) -> void:
	var s := cam.unproject_position(p) * over.size / Vector2(view.size)
	if cross:
		for d: Vector2 in [Vector2(7, 7), Vector2(7, -7)]:
			over.draw_line(s - d, s + d, Color.BLACK, 6.0)
			over.draw_line(s - d, s + d, col, 2.5)
	else:
		over.draw_circle(s, 6, Color.BLACK)
		over.draw_circle(s, 4, col)
	var font := Style.DIAL
	over.draw_string_outline(font, s + Vector2(11, 21 if cross else 5), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, 8, Color.BLACK)
	over.draw_string(font, s + Vector2(11, 21 if cross else 5), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, col)

func _draw_over() -> void:
	if log == null or not visible:
		return
	var now := _played()
	_mark(exit, Color(0.55, 1.0, 0.65), "EXIT")
	if age > PLAY_TIME + FADE: # only once the run has been played through
		for p in panels:
			_mark(p.pos, Color(0.55, 0.55, 0.55) if p.smashed else (Color(0.4, 1.0, 0.75) if p.dead else RED), "smashed" if p.smashed else ("hacked" if p.dead else "panel"))
	for e in log.ends:
		if now.x >= e.time and not e.out:
			if now.x >= e.back: # not the last of them
				_mark(shown(e.pos) + Vector3.UP * 0.5, RED * Color(0.6, 0.6, 0.6), "", true)
				continue
			var p: Player = game.players.get(e.id)
			_mark(shown(e.pos) + Vector3.UP * 0.5, RED, "LAST POSITION" if e.id == game.player.peer_id else "PLAYER %d" % (p.number if p else 0), true)
	LootIcons.notes(over, over.size, game.loot.brought())
	var at := Vector2(Style.MARGIN + Style.PAD, 0)
	var head := "YOU GOT OUT" if won and game.player.escaped else ("%d OUT" % game.players.values().filter(func(p: Player) -> bool: return p.escaped).size() if won else "NO PULSE" if not game.co_op() else "NO SURVIVORS")
	var inner := maxf(maxf(258.0, Style.wide_of(game.hud._again(), 15)), Style.wide_of(head, 32, Style.HEAD))
	var heads := stats.filter(func(s: Array) -> bool: return s[0] != "").size()
	var gap := 52.0
	var tall := 82.0 + heads * gap + (stats.size() - heads) * Style.LINE + 24.0 + log.tracks.size() * Style.LINE + 46.0
	var door := MenuRows.sheet(over.size, at.x, Vector2(inner, tall))
	Style.panel(over, door, 0.42, 9)
	at.y = door.position.y + Style.PAD + 26
	Style.stencil(over, at, head, 32, Style.BONE if won else Color(0.66, 0.12, 0.08), Color(0.2, 0.2, 0.19), 4)
	MenuRows.words(over, at + Vector2(1, 24), "SCAN RECORD", 16, MenuRows.PALE)
	at.y += 40
	# The figures, each in its own window
	for i in stats.size():
		var s: Array = stats[i]
		if s[0] == "":
			MenuRows.words(over, at + Vector2(10, 11), s[1], 15, MenuRows.PALE)
			at.y += Style.LINE
			continue
		var well := Rect2(at, Vector2(inner, gap - Style.GAP))
		over.draw_rect(well, Color(0.025, 0.027, 0.025))
		Style.bevel(over, well, true, 1.5)
		MenuRows.words(over, at + Vector2(10, 16), s[0], 13, MenuRows.DIM, Style.HEAD)
		MenuRows.words(over, Vector2(at.x + 10, well.end.y - 8), s[1], 22, Color(0.80, 0.80, 0.70), Style.DIAL)
		at.y += gap
	at.y += 24
	var half := ceili(log.tracks.size() / 2.0) if log.tracks.size() > 5 else 99 # a crowd stands in two columns
	var row := 0
	var top := at
	for id: int in log.tracks:
		at = top + Vector2(inner * 0.52 * (row / half), Style.LINE * (row % half))
		row += 1
		var p: Player = game.players.get(id)
		over.draw_rect(Rect2(at + Vector2(0, -9), Vector2(26, 8)), Color(0.02, 0.02, 0.02))
		over.draw_rect(Rect2(at + Vector2(2, -7), Vector2(22, 4)), colour(id))
		MenuRows.words(over, at + Vector2(36, 0), "occupant" if id == RunLog.IT else ("you" if id == game.player.peer_id else "player %d" % (p.number if p else 0)), 16, MenuRows.NOTE)
	at = top
	var secs := int(now.y)
	var bar := Rect2(Vector2(at.x, door.end.y - Style.PAD - 34), Vector2(inner - 58, 8))
	for i in 5: # quarters of the run
		over.draw_rect(Rect2(bar.position.x + bar.size.x * i / 4.0 - 1, bar.position.y - 7, 2, 7), MenuRows.PALE)
	over.draw_rect(bar, Color(0.02, 0.02, 0.02))
	over.draw_rect(Rect2(bar.position + Vector2(0, 2), Vector2(bar.size.x * minf(1.0, now.y / length), 4)), YOU * Color(0.7, 0.7, 0.7))
	Style.bevel(over, bar, true, 1.0)
	MenuRows.words(over, bar.position + Vector2(bar.size.x + 14, 9), "%d:%02d" % [secs / 60, secs % 60], 18, MenuRows.NOTE, Style.DIAL)
	MenuRows.words(over, Vector2(at.x, door.end.y - Style.PAD + 4), game.hud._again(), 15, MenuRows.PALE)
