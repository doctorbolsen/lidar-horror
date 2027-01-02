class_name Sight
extends Node
## Leaves out what the camera cannot possibly see: lamps whose light reaches nothing in
## view, and the building behind the walls. Without it the graphics card works through
## all of that as well. What is on the screen does not change.

const RAYS := 260
const FAR := 30 ## cells a ray goes at most
const FIXTURE := -1 ## instead of its layers: part of something with a script of its own
const MOVED := 0.4 ## metres the camera goes before it is worked out again

var fac: Facility
var seen := {} ## cells the camera might see, and those next to them
var everything := false ## nothing is left out, as when the camera is outside
var _things: Array[Node3D] = [] ## lamps and meshes; null once forgotten
var _near := {} ## cell -> which of them reach into it
var _views := PackedInt32Array() ## for each of them, how many of its cells are seen
var _layers := PackedInt32Array() ## what a mesh without a shadow had
var _from := Vector3.INF
var _holes := PackedByteArray() ## for each cell, which of its four sides can be seen through
var _grid := Rect2i() ## the cells in there: all there can be, and one more on every side

func _ready() -> void:
	process_priority = 100 # once everybody has moved

## From now on this lamp is only lit where it matters. It uses the lamp's `visible`:
## whoever wants to switch it as well has to do that on a parent.
func watch(l: Light3D) -> void:
	var p := fac.to_local(l.global_position)
	var reach: float = l.get_param(Light3D.PARAM_RANGE)
	if l is AreaLight3D: # from its ends, not only its middle
		reach += l.area_size.length() / 2
	var ids := PackedInt32Array()
	var span := ceili(reach / Facility.CELL) + 1
	var mid := Vector2i(floori(p.x / Facility.CELL), floori(p.z / Facility.CELL))
	for x in range(mid.x - span, mid.x + span + 1):
		for y in range(mid.y - span, mid.y + span + 1):
			var corner := Vector2(x, y) * Facility.CELL
			var close := Vector2(p.x, p.z).clamp(corner, corner + Vector2.ONE * Facility.CELL)
			if close.distance_to(Vector2(p.x, p.z)) < reach:
				ids.append(_id(Vector2i(x, y)))
	_add(l, ids, 0)

## The same for everything built into the building that never moves.
func watch_meshes(leave: Array[Node]) -> void:
	for m: GeometryInstance3D in fac.find_children("*", "GeometryInstance3D", true, false):
		if leave.any(func(n: Node) -> bool: return n and (n == m or n.is_ancestor_of(m))) or _moves(m):
			continue
		if m.cast_shadow not in [GeometryInstance3D.SHADOW_CASTING_SETTING_ON, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF] or m.layers == 0:
			continue
		_add(m, _cells_of(m, 0.1), m.layers)

## Things that do something, but never leave their place: doors going up and down, panels,
## speakers, boards, batteries. Their scripts may do what they like with their meshes, so
## nothing on those is touched: only the renderer is told. Call this once they are finished.
func watch_fixtures(all: Array) -> void:
	if not is_inside_tree(): # the building is gone again already
		return
	for n: Variant in all:
		if is_instance_valid(n):
			for m: GeometryInstance3D in n.find_children("*", "GeometryInstance3D", true, false):
				if m is MeshInstance3D or m is Label3D:
					_add(m, _cells_of(m, 0.25), FIXTURE)

func _cells_of(m: GeometryInstance3D, spare: float) -> PackedInt32Array:
	var box := (fac.global_transform.affine_inverse() * m.global_transform * m.get_aabb()).grow(spare)
	var ids := PackedInt32Array()
	for x in range(floori(box.position.x / Facility.CELL), floori(box.end.x / Facility.CELL) + 1):
		for y in range(floori(box.position.z / Facility.CELL), floori(box.end.z / Facility.CELL) + 1):
			ids.append(_id(Vector2i(x, y)))
	return ids

## All of this is only there while a certain cell can be seen: the forest, by the hatch.
func watch_beyond(place: Node3D, c: Vector2i) -> void:
	for n: VisualInstance3D in place.find_children("*", "VisualInstance3D", true, false):
		if n is Light3D or n is GeometryInstance3D:
			_add(n, PackedInt32Array([_id(c)]), n.layers)

func _moves(m: Node) -> bool:
	while m != fac: # whatever does something has a script of its own
		if m is AnimatableBody3D or m is RigidBody3D or m.get_script():
			return true
		m = m.get_parent()
	return false

func _add(n: Node3D, ids: PackedInt32Array, layers: int) -> void:
	for id in ids:
		_near.get_or_add(id, []).append(_things.size())
	_things.append(n)
	_layers.append(layers)
	var views := 0
	for id in ids:
		views += 1 if seen.has(id) else 0
	_views.append(views)
	_show(_things.size() - 1, everything or views > 0)

func _show(i: int, on: bool) -> void:
	if not is_instance_valid(_things[i]): # used up, or smashed
		return
	var n := _things[i]
	if n is Light3D:
		n.visible = on
	elif _layers[i] == FIXTURE:
		if n.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
			RenderingServer.instance_set_layer_mask(n.get_instance(), n.layers if on else 0)
		else:
			RenderingServer.instance_geometry_set_cast_shadows_setting(n.get_instance(), n.cast_shadow if on else RenderingServer.SHADOW_CASTING_SETTING_SHADOWS_ONLY)
	elif n is GeometryInstance3D:
		if n.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
			n.layers = _layers[i] if on else 0
		else: # its shadow may still fall somewhere in view
			n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if on else GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY

## For lamps that are about to go.
func forget(gone: Array) -> void:
	for i in _things.size():
		if gone.has(_things[i]):
			_things[i] = null

static func _id(c: Vector2i) -> int:
	return (c.y + 50) * 1000 + c.x + 50

func _process(_dt: float) -> void:
	look()

func again() -> void:
	_from = Vector3.INF
	look()

func show_everything(on: bool) -> void:
	if on != everything:
		everything = on
		for i in _things.size():
			_show(i, on or _views[i] > 0)

## Work it out again if the camera has moved.
func look() -> void:
	if not is_inside_tree():
		return
	var cam := get_viewport().get_camera_3d()
	if cam == null or cam.global_position.distance_to(_from) < MOVED:
		return
	_from = cam.global_position
	var below := Crawlways.inside(_from)
	if fac.crawl and fac.crawl.look:
		fac.crawl.look.show_from(_from, below)
	if below: # nothing of the building. The one is no cell: empty would mean nobody has looked yet
		_see({-1: true})
		return
	var p := fac.to_local(_from) / Facility.CELL
	var start := Vector2i(floori(p.x), floori(p.z))
	if _room(start) == -9: # outside, or flying about
		show_everything(true)
		return
	if _holes.is_empty():
		_find_holes()
	_survey(Vector2(p.x, p.z), start)

## This is in view now, and nothing else.
func _see(now: Dictionary) -> void:
	var before := seen
	seen = now
	for id: int in seen:
		if not before.has(id):
			_count(id, 1)
	for id: int in before:
		if not seen.has(id):
			_count(id, -1)
	show_everything(false)

func _count(id: int, by: int) -> void:
	for i: int in _near.get(id, []):
		_views[i] += by
		if not everything and _views[i] == maxi(by, 0): # the first, or the last
			_show(i, by > 0)

## Walk rays over the floor plan until each comes to a wall.
func _survey(p: Vector2, start: Vector2i) -> void:
	var hit := {start: true}
	for i in RAYS:
		var way := Vector2.from_angle(TAU * (i + 0.5) / RAYS)
		var x := start.x
		var y := start.y
		var step := Vector2i(1 if way.x > 0.0 else -1, 1 if way.y > 0.0 else -1)
		var each := Vector2(1.0 / maxf(absf(way.x), 1e-6), 1.0 / maxf(absf(way.y), 1e-6))
		var next := Vector2((x + 1 - p.x if step.x > 0 else p.x - x) * each.x, (y + 1 - p.y if step.y > 0 else p.y - y) * each.y)
		var side_x := 1 if step.x > 0 else 4 # the bits of _holes, in the order of DIRS
		var side_y := 2 if step.y > 0 else 8
		for n in FAR:
			var holes := _holes[_at(x, y)]
			if next.x < next.y:
				if not holes & side_x:
					break
				x += step.x
				next.x += each.x
			else:
				if not holes & side_y:
					break
				y += step.y
				next.y += each.y
			hit[Vector2i(x, y)] = true
	var out := {}
	for c: Vector2i in hit: # a step further, for what lies between two rays
		out[_id(c)] = true
		var holes := _holes[_at(c.x, c.y)]
		for i in 4:
			if holes & (1 << i):
				out[_id(c + Facility.DIRS[i])] = true
		for n: Vector2i in fac.diagonals.get(c, []):
			out[_id(n)] = true
	_see(out)

## Whether the shadow of something here could fall on anything in view: light goes
## through openings only, and no lamp throws a shadow further than so many cells.
func shadow_seen(at: Vector3, steps := 4) -> bool:
	if Crawlways.inside(at) or Crawlways.inside(_from):
		return Crawlways.inside(at) and Crawlways.inside(_from)
	var c := fac.cell_of(at)
	if everything or _holes.is_empty() or _room(c) == -9:
		return true
	var been := {c: true}
	var edge: Array[Vector2i] = [c]
	for n in steps + 1:
		var next: Array[Vector2i] = []
		for a in edge:
			if seen.has(_id(a)):
				return true
			var holes := _holes[_at(a.x, a.y)]
			var ways: Array = fac.diagonals.get(a, []).duplicate()
			for i in 4:
				if holes & (1 << i):
					ways.append(a + Facility.DIRS[i])
			for b: Vector2i in ways:
				if not been.has(b):
					been[b] = true
					next.append(b)
		edge = next
	return false

func _find_holes() -> void:
	_grid = fac.grid.grow(1)
	for y in range(_grid.position.y, _grid.end.y):
		for x in range(_grid.position.x, _grid.end.x):
			var bits := 0
			for i in 4:
				if _through(Vector2i(x, y), Vector2i(x, y) + Facility.DIRS[i]):
					bits |= 1 << i
			_holes.append(bits)

## Where this cell is in _holes.
func _at(x: int, y: int) -> int:
	return (y - _grid.position.y) * _grid.size.x + x - _grid.position.x

func _room(c: Vector2i) -> int:
	return fac.room_of.get(c, fac.voids.get(c, -9))

## Doors, shut or not, and windows count as holes.
func _through(a: Vector2i, b: Vector2i) -> bool:
	var r := _room(a)
	if r == -9 or _room(b) == -9:
		return false
	return fac.is_open(a, b) or fac.windows.has(fac._edge(a, b)) or (r >= 0 and r == _room(b) and (fac.voids.has(a) or fac.voids.has(b)))
