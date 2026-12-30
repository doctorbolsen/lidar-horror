class_name Facility
extends Node3D
## Generates the building, answers path questions, and places everything in it.
##
## Layout: winding hallways with rooms attached through doorways. The outline is
## different every time. Everything here must come from the seeded global random
## generator, in a fixed order, so every co-op player builds the same map.

const GW := 34
const GH := 30
const CELL := 4.0
const WALL_H := 3.0
const WALL_T := 0.3
const DOOR_W := 2.0
const DOOR_H := 2.65
const DIRS: Array[Vector2i] = [Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT, Vector2i.UP]

enum Kind { SECURITY, STORAGE, SERVERS, LAB, PLANT, SHAFT, CONTAINMENT }
## Short names, as printed on the office floor plans.
const KIND_NAMES: Array[String] = ["SEC", "STO", "SRV", "LAB", "PLT", "SHAFT", "CONTAINMENT"]
const WALK_W := 1.6 ## catwalk width
const PIT := 6.0 ## how far down a shaft goes

class Room:
	var rect: Rect2i
	var kind: Kind

var cells: Array[Vector2i] = []
var room_of := {} ## cell -> index into rooms, or -1 for a hallway
var rooms: Array[Room] = []
var edges := {} ## connected neighbours; true when they join through a doorway
var astar := AStar2D.new() ## every connection, ignoring blast doors
var astar_open := AStar2D.new() ## only what can be walked right now
var shut := {} ## edges blocked by a closed blast door -> BlastDoor
var blast_doors: Array[BlastDoor] = []
var exit_cell := Vector2i(GW / 2, GH - 1)
var taken := {}
var panels: Array[Panel3D] = []
var speakers: Array[Speaker] = []
var boards: Array[SecurityBoard] = []
var batteries: Array[Battery] = []
var puddles: Array[Vector3] = [] ## x, z, radius
var door: Node3D
var wall_mat := Looks.concrete(Color(0.43, 0.42, 0.4))
var floor_mat := Looks.concrete(Color(0.3, 0.3, 0.3))
var prop_mat := Looks.metal(Color(0.24, 0.27, 0.27))
var pipe_mat := Looks.metal(Color(0.3, 0.2, 0.12))
var puddle_mat := Looks.puddle()
var caustic_mat := Looks.caustics()
var mirror := PuddleMirror.new()
var beacons := Node3D.new() ## every red light hangs under this
var fills: Array[OmniLight3D] = []
var lamps: Array[SpotLight3D] = []
var zone_lights := {} ## zone -> its lamps, so rooms can be lit one at a time
var lit_zones := {} ## zones lit by an emergency flash right now
var plates: Array[PressurePlate] = []
var airlocks: Array[Array] = [] ## [chamber cell, BlastDoor, BlastDoor]
var lair := Vector2i.ZERO ## where the entity starts
var grate_mat := ShaderMaterial.new()
var lights_on := false
var alarm := false

func build() -> void:
	while not _layout():
		pass
	_choose_airlocks()
	_choose_blast_doors()
	_build_astar()
	_build_geometry()
	_industrial_ceiling()
	_populate()
	_furnish()
	_dress_lair()
	_clutter()
	_place_plates()
	_place_red_lights()
	mirror.facility = self
	add_child(mirror)
	puddle_mat.set_shader_parameter("mirror_tex", mirror.get_texture())
	for a in airlocks: # one side always starts shut
		set_blast_door(a[2].index, true)

# --- Queries ---

func cell_pos(c: Vector2i) -> Vector3:
	return Vector3((c.x + 0.5) * CELL, 0, (c.y + 0.5) * CELL)

func cell_of(p: Vector3) -> Vector2i:
	return Vector2i(clampi(floori(p.x / CELL), 0, GW - 1), clampi(floori(p.z / CELL), 0, GH - 1))

func cid(c: Vector2i) -> int:
	return c.y * GW + c.x

func is_open(a: Vector2i, b: Vector2i) -> bool:
	return edges.has(_edge(a, b))

func is_door(a: Vector2i, b: Vector2i) -> bool:
	return edges.get(_edge(a, b), false)

func path_cells(from: Vector3, to: Vector3) -> PackedVector2Array:
	var a := cid(cell_of(from))
	var b := cid(cell_of(to))
	if not astar.has_point(a) or not astar.has_point(b):
		return PackedVector2Array()
	return astar.get_point_path(a, b)

func path_distance(from: Vector3, to: Vector3) -> float:
	return maxf(0.0, path_cells(from, to).size() - 1) * CELL

## Cells to walk through to get there. Goes around closed blast doors unless
## that is much longer (or impossible), in which case it leads up to the door.
func route(from: Vector3, to: Vector3) -> PackedVector2Array:
	var direct := path_cells(from, to)
	if direct.is_empty():
		return direct
	var clear := astar_open.get_point_path(cid(cell_of(from)), cid(cell_of(to)))
	return direct if clear.is_empty() or clear.size() > direct.size() + Tuning.DOOR_DETOUR else clear

func blast_door_at(a: Vector2i, b: Vector2i) -> BlastDoor:
	return shut.get(_edge(a, b))

## Open as far as the map is concerned, but still on its way up.
func door_rising(a: Vector2i, b: Vector2i) -> bool:
	return blast_doors.any(func(d: BlastDoor) -> bool: return d.settle > 0.2 and not d.closed and a in d.cells and b in d.cells)

func set_blast_door(index: int, closed: bool) -> void:
	var d := blast_doors[index]
	var a := d.cells[0]
	var b := d.cells[1]
	if closed:
		shut[_edge(a, b)] = d
		astar_open.disconnect_points(cid(a), cid(b))
	else:
		shut.erase(_edge(a, b))
		astar_open.connect_points(cid(a), cid(b))
	d.set_closed(closed)

## Is any lamp close enough to show up in a puddle?
func lit_near(p: Vector3) -> bool:
	return lights_on or not lit_zones.is_empty() or rooms.slice(0, 3).any(func(r: Room) -> bool: return cell_pos(r.rect.get_center()).distance_to(p) < 16.0)

func random_cell() -> Vector2i:
	return cells.pick_random()

func random_cell_near(c: Vector2i, r: int) -> Vector2i:
	var near := cells.filter(func(o: Vector2i) -> bool: return absi(o.x - c.x) <= r and absi(o.y - c.y) <= r)
	return near.pick_random() if not near.is_empty() else random_cell()

func kind_at(c: Vector2i) -> int:
	var i: int = room_of.get(c, -1)
	return rooms[i].kind if i >= 0 else -1

func on_catwalk(p: Vector3) -> bool:
	return kind_at(cell_of(p)) == Kind.SHAFT

## Lighting zone: a room, or a stretch of hallway.
func zone_of(c: Vector2i) -> int:
	var i: int = room_of.get(c, -1)
	return i if i >= 0 else -1 - (c.y / 5) * GW - c.x / 5

## The zones that open directly onto this one.
func zones_beside(zone: int) -> Array[int]:
	var out: Array[int] = []
	for c in cells:
		if zone_of(c) != zone:
			continue
		for d in DIRS:
			if room_of.has(c + d) and is_open(c, c + d):
				var z := zone_of(c + d)
				if z != zone and not out.has(z):
					out.append(z)
	return out

func is_lit(p: Vector3) -> bool:
	return lights_on or lit_zones.has(zone_of(cell_of(p)))

func in_office(p: Vector3) -> bool:
	var i: int = room_of.get(cell_of(p), -1)
	return i >= 0 and rooms[i].kind == Kind.SECURITY

func in_puddle(p: Vector3) -> bool:
	for d in puddles:
		if Vector2(p.x - d.x, p.z - d.y).length() < d.z:
			return true
	return false

## Smallest rectangle, in cells, that holds the whole building.
func bounds() -> Rect2i:
	var r := Rect2i(cells[0], Vector2i.ONE)
	for c in cells:
		r = r.merge(Rect2i(c, Vector2i.ONE))
	return r

# --- Layout ---

func _edge(a: Vector2i, b: Vector2i) -> int:
	return mini(cid(a), cid(b)) * 10000 + maxi(cid(a), cid(b))

func _add_cell(c: Vector2i, room: int) -> void:
	cells.append(c)
	room_of[c] = room

func _layout() -> bool:
	cells.clear()
	room_of.clear()
	rooms.clear()
	edges.clear()
	# Random limits, so buildings come out long, squat, lopsided...
	var area := Rect2i(randi_range(0, 6), randi_range(0, 7), 0, 0)
	area.end = Vector2i(GW - randi_range(0, 6), GH - 2)
	_add_cell(exit_cell, -1)
	var head := exit_cell
	for i in randi_range(4, 7):
		_add_cell(head + Vector2i.UP, -1)
		edges[_edge(head, head + Vector2i.UP)] = false
		head += Vector2i.UP
	var goal := randi_range(90, 115)
	for i in 1600:
		if cells.size() >= goal:
			break
		_run_hall(cells.pick_random(), DIRS.pick_random(), randi_range(4, 9), area)
	if cells.size() < 75:
		return false
	for i in 3:
		if not _add_room(Kind.SECURITY, Vector2i(2, 2) if randf() < 0.5 else Vector2i(3, 2)):
			return false
	# The entity's old cell, far from the way out, and one or two open shafts
	if not _add_room(Kind.CONTAINMENT, Vector2i(3, 3)):
		return false
	lair = rooms[-1].rect.position + Vector2i.ONE
	for i in randi_range(1, 2):
		if not _add_room(Kind.SHAFT, [Vector2i(3, 3), Vector2i(3, 4), Vector2i(4, 3)].pick_random()) and i == 0:
			return false
		if rooms[-1].kind == Kind.SHAFT:
			_thin_catwalks(rooms[-1].rect)
	for i in randi_range(17, 24):
		_add_room([Kind.STORAGE, Kind.SERVERS, Kind.LAB, Kind.PLANT].pick_random(), Vector2i(randi_range(1, 4), randi_range(2, 4)))
	if rooms.size() < 14:
		return false
	# Second doors, so most rooms are not dead ends.
	for i in rooms.size():
		if rooms[i].kind == Kind.CONTAINMENT:
			continue # one way in
		if randf() < (0.5 if rooms[i].kind == Kind.SECURITY else 0.8):
			_extra_door(i)
	return true

func _run_hall(from: Vector2i, d: Vector2i, length: int, area: Rect2i) -> void:
	if from.y > GH - 4:
		return # keep the entrance hall clear
	var run: Array[Vector2i] = []
	var side := Vector2i(d.y, d.x)
	var c := from
	var joined := false
	for i in length:
		var n := c + d
		if not area.has_point(n):
			break
		if room_of.has(n):
			run.append(n)
			joined = true
			break
		if room_of.has(n + side) or room_of.has(n - side):
			break # would run flush against another hall
		run.append(n)
		c = n
	if run.size() < (2 if joined else 3):
		return
	var last := from
	for n in run:
		if not room_of.has(n):
			_add_cell(n, -1)
		edges[_edge(last, n)] = false
		last = n

func _add_room(kind: Kind, room_size: Vector2i) -> bool:
	for attempt in 150:
		var base: Vector2i = cells.pick_random()
		var d: Vector2i = DIRS.pick_random()
		var n := base + d
		if base.y > GH - 4 or room_of.has(n):
			continue
		var host: int = room_of[base]
		if host >= 0 and (kind in [Kind.SECURITY, Kind.CONTAINMENT] or rooms[host].kind in [Kind.SECURITY, Kind.CONTAINMENT]):
			continue # offices open onto hallways only
		var o := n
		if d.x != 0:
			o.y -= randi() % room_size.y
			if d.x < 0:
				o.x -= room_size.x - 1
		else:
			o.x -= randi() % room_size.x
			if d.y < 0:
				o.y -= room_size.y - 1
		var rect := Rect2i(o, room_size)
		if not Rect2i(0, 0, GW, GH - 1).encloses(rect):
			continue
		var fits := true
		for x in room_size.x:
			for y in room_size.y:
				if room_of.has(o + Vector2i(x, y)):
					fits = false
		if fits and kind == Kind.SECURITY:
			for r in rooms: # spread the offices out, giving way if space is short
				if Vector2(r.rect.get_center()).distance_to(rect.get_center()) < 9.0 - attempt * 0.05:
					fits = false
		if kind == Kind.CONTAINMENT and Vector2(rect.get_center()).distance_to(exit_cell) < 24.0 - attempt * 0.08:
			fits = false
		if not fits:
			continue
		var room := Room.new()
		room.rect = rect
		room.kind = kind
		rooms.append(room)
		for x in room_size.x:
			for y in room_size.y:
				var c := o + Vector2i(x, y)
				_add_cell(c, rooms.size() - 1)
				if x > 0:
					edges[_edge(c, c + Vector2i.LEFT)] = false
				if y > 0:
					edges[_edge(c, c + Vector2i.UP)] = false
		edges[_edge(base, n)] = true
		return true
	return false

## Leave out some of the walkways, but never cut a corner of the room off.
func _thin_catwalks(rect: Rect2i) -> void:
	var inner: Array[Array] = []
	for x in rect.size.x:
		for y in rect.size.y:
			var c := rect.position + Vector2i(x, y)
			for n: Vector2i in [c + Vector2i.LEFT, c + Vector2i.UP]:
				if rect.has_point(n):
					inner.append([c, n])
	inner.shuffle()
	for i in inner.size() / 3:
		var e := _edge(inner[i][0], inner[i][1])
		edges.erase(e)
		if _reach(rect.position, func(c: Vector2i) -> bool: return rect.has_point(c)).size() < rect.get_area():
			edges[e] = false

## Every cell that can be walked to from here through cells that pass the test.
func _reach(from: Vector2i, allowed: Callable) -> Dictionary:
	var seen := {from: true}
	var todo: Array[Vector2i] = [from]
	while not todo.is_empty():
		var c: Vector2i = todo.pop_back()
		for d in DIRS:
			var n := c + d
			if not seen.has(n) and room_of.has(n) and is_open(c, n) and allowed.call(n):
				seen[n] = true
				todo.append(n)
	return seen

## A straight bit of hallway with an interlocked door at each end. Always with a
## way around, so the entity is never sealed off from half the building.
func _choose_airlocks() -> void:
	var options := cells.filter(func(c: Vector2i) -> bool:
		if room_of[c] >= 0 or c.y > GH - 9:
			return false
		var ways := DIRS.filter(func(d: Vector2i) -> bool: return room_of.has(c + d) and is_open(c, c + d))
		return ways.size() == 2 and ways[0] == -ways[1] and room_of[c + ways[0]] < 0 and room_of[c + ways[1]] < 0)
	options.shuffle()
	for c: Vector2i in options:
		if airlocks.size() >= Tuning.AIRLOCKS:
			return
		if airlocks.any(func(a: Array) -> bool: return Vector2(a[0]).distance_to(c) < 8.0):
			continue
		if _reach(exit_cell, func(n: Vector2i) -> bool: return n != c).size() < cells.size() - 1:
			continue
		var way: Vector2i = DIRS.filter(func(d: Vector2i) -> bool: return room_of.has(c + d) and is_open(c, c + d))[0]
		taken[c] = true
		var pair: Array[BlastDoor] = []
		for d: Vector2i in [way, -way]:
			var node := _hang_door(c, c + d)
			node.airlock = airlocks.size()
			pair.append(node)
		airlocks.append([c, pair[0], pair[1]])

func _hang_door(a: Vector2i, b: Vector2i) -> BlastDoor:
	var node := BlastDoor.new()
	node.cells = [a, b]
	edges[_edge(a, b)] = true # builds a door frame here
	add_child(node)
	var p := (cell_pos(a) + cell_pos(b)) / 2
	node.position.x = p.x
	node.position.z = p.z
	node.rotation.y = PI / 2 if a.y == b.y else 0.0
	return node

func _extra_door(index: int) -> void:
	var options: Array[Array] = []
	for c in cells:
		if room_of[c] != index:
			continue
		for d in DIRS:
			var n := c + d
			if not room_of.has(n) or room_of[n] == index or is_open(c, n) or n.y > GH - 4:
				continue
			var other: int = room_of[n]
			if other >= 0 and (rooms[other].kind == Kind.CONTAINMENT or Kind.SECURITY in [rooms[index].kind, rooms[other].kind]):
				continue
			options.append([c, n])
	if not options.is_empty():
		var pick: Array = options.pick_random()
		edges[_edge(pick[0], pick[1])] = true

## Turn some hallway crossings and room doorways into blast doors.
func _choose_blast_doors() -> void:
	var options: Array[Array] = []
	for c in cells:
		for d: Vector2i in [Vector2i.RIGHT, Vector2i.DOWN]:
			var n := c + d
			if not room_of.has(n) or not is_open(c, n) or maxi(c.y, n.y) > GH - 4:
				continue
			if in_office(cell_pos(c)) or in_office(cell_pos(n)) or taken.has(c) or taken.has(n):
				continue
			if (room_of[c] < 0 and room_of[n] < 0) or is_door(c, n):
				options.append([c, n])
	options.shuffle()
	var spacing := 5.0
	while blast_doors.size() < Tuning.BLAST_DOORS and spacing > 0.0:
		for o in options:
			var mid := (Vector2(o[0]) + Vector2(o[1])) / 2
			if blast_doors.size() >= Tuning.BLAST_DOORS or blast_doors.any(
				func(b: BlastDoor) -> bool: return ((Vector2(b.cells[0]) + Vector2(b.cells[1])) / 2).distance_to(mid) < spacing):
				continue
			var node := _hang_door(o[0], o[1])
			node.index = blast_doors.size()
			blast_doors.append(node)
		spacing -= 1.0
	for a in airlocks: # numbered after the doors the boards control
		for node: BlastDoor in [a[1], a[2]]:
			node.index = blast_doors.size()
			blast_doors.append(node)

func _build_astar() -> void:
	for c in cells:
		astar.add_point(cid(c), Vector2(c))
		astar_open.add_point(cid(c), Vector2(c))
	for c in cells:
		for d: Vector2i in [Vector2i.RIGHT, Vector2i.DOWN]:
			if room_of.has(c + d) and is_open(c, c + d):
				astar.connect_points(cid(c), cid(c + d))
				astar_open.connect_points(cid(c), cid(c + d))

# --- Geometry ---

func _build_geometry() -> void:
	var body := StaticBody3D.new()
	add_child(body)
	var slab := Vector3(GW * CELL, 0.2, GH * CELL + 8)
	for y in GH: # strips of floor, with holes where the shafts are
		var from := 0
		for x in GW + 1:
			if x < GW and kind_at(Vector2i(x, y)) != Kind.SHAFT:
				continue
			if x > from:
				_floor(body, from * CELL, x * CELL, y * CELL, (y + 1) * CELL)
			from = x + 1
	_floor(body, 0, slab.x, GH * CELL, slab.z)
	_shafts()
	add_box(body, Vector3(slab.x / 2, WALL_H + 0.1, slab.z / 2), slab)
	for c in cells:
		for d in DIRS:
			var n := c + d
			if room_of.has(n) and (d == Vector2i.LEFT or d == Vector2i.UP):
				continue # shared edges are built once
			if c == exit_cell and d == Vector2i.DOWN:
				continue
			if room_of.has(n) and kind_at(c) == Kind.SHAFT and room_of[c] == room_of[n]:
				continue # open air between the catwalks
			if not room_of.has(n) or not is_open(c, n):
				_wall(body, c, d, 0.0, CELL + WALL_T, 0.0, WALL_H)
			elif is_door(c, n):
				var jamb := (CELL + WALL_T - DOOR_W) / 2
				_wall(body, c, d, -(DOOR_W + jamb) / 2, jamb, 0.0, WALL_H)
				_wall(body, c, d, (DOOR_W + jamb) / 2, jamb, 0.0, WALL_H)
				_wall(body, c, d, 0.0, DOOR_W, DOOR_H, WALL_H - DOOR_H)
	# Exit tunnel behind the door.
	var e := cell_pos(exit_cell) + Vector3(0, WALL_H / 2, CELL / 2)
	for side: float in [-1.0, 1.0]:
		add_box(body, e + Vector3(side * CELL / 2, 0, 3), Vector3(WALL_T, WALL_H, 6))
	add_box(body, e + Vector3(0, 0, 6), Vector3(CELL, WALL_H, WALL_T))
	var door_body := AnimatableBody3D.new()
	door_body.sync_to_physics = false
	add_child(door_body)
	door_body.position = e
	add_box(door_body, Vector3.ZERO, Vector3(CELL, WALL_H, 0.25))
	for i in 3: # ribs, so the door reads as a door in a scan
		add_box(door_body, Vector3(0, -0.9 + i * 0.9, -0.2), Vector3(CELL - 0.6, 0.15, 0.2))
	door = door_body

func _floor(body: Node3D, x0: float, x1: float, z0: float, z1: float) -> void:
	Props.box(body, Vector3((x0 + x1) / 2, -0.1, (z0 + z1) / 2), Vector3(x1 - x0, 0.2, z1 - z0), floor_mat)
	(body.get_child(-2) as MeshInstance3D).layers = Looks.FLOOR_LAYER

## Rooms with no floor: railed steel catwalks over a deep concrete pit.
func _shafts() -> void:
	grate_mat.shader = load("res://shaders/grate.gdshader")
	grate_mat.set_shader_parameter("noise_tex", Looks.noise())
	var body := StaticBody3D.new()
	add_child(body)
	var half := WALK_W / 2
	var arm := CELL / 2 - half
	for c in cells:
		if kind_at(c) != Kind.SHAFT:
			continue
		var p := cell_pos(c)
		add_box(body, p + Vector3.DOWN * (PIT + 0.1), Vector3(CELL, 0.2, CELL))
		Props.box(body, p + Vector3.DOWN * 0.04, Vector3(WALK_W, 0.06, WALK_W), grate_mat)
		Props.box(body, p + Vector3.DOWN * (PIT / 2 + 0.07), Vector3(0.16, PIT, 0.16), pipe_mat) # leg
		for d in DIRS:
			var out := Vector3(d.x, 0, d.y)
			var side := out.cross(Vector3.UP)
			if room_of.get(c + d, -1) != room_of[c]:
				add_box(body, p + out * (CELL / 2) + Vector3.DOWN * (PIT / 2 + 0.1), side.abs() * CELL + out.abs() * WALL_T + Vector3.UP * PIT)
			if not room_of.has(c + d) or not is_open(c, c + d):
				_rail(body, p + out * half, side.abs(), WALK_W)
				continue
			var mid := p + out * (half + arm / 2)
			Props.box(body, mid + Vector3.DOWN * 0.04, side.abs() * WALK_W + out.abs() * arm + Vector3.UP * 0.06, grate_mat)
			for s: float in [-1.0, 1.0]:
				_rail(body, mid + side * half * s, out.abs(), arm)

func _rail(body: Node3D, p: Vector3, along: Vector3, length: float) -> void:
	var thin := Vector3.ONE - along
	for y: float in [0.55, 1.05]:
		Props.box(body, p + Vector3.UP * y, along * length + thin * 0.05, pipe_mat)
	for s: float in [-0.5, 0.5]:
		Props.box(body, p + along * length * s + Vector3.UP * 0.5, Vector3(0.05, 1.1, 0.05), pipe_mat)

## A stretch of wall on side `d` of a cell, shifted `along` the wall.
func _wall(body: Node3D, c: Vector2i, d: Vector2i, along: float, length: float, bottom: float, height: float) -> void:
	var out := Vector3(d.x, 0, d.y)
	var line := Vector3(absi(d.y), 0, absi(d.x))
	var p := cell_pos(c) + out * CELL / 2 + line * along + Vector3.UP * (bottom + height / 2)
	add_box(body, p, line * length + out.abs() * WALL_T + Vector3.UP * height)

func add_box(body: Node3D, pos: Vector3, box_size: Vector3) -> void:
	Props.box(body, pos, box_size, wall_mat)

## Bare structure overhead: concrete beams across hallways, pipes along them.
func _industrial_ceiling() -> void:
	var body := StaticBody3D.new()
	add_child(body)
	for c in cells:
		if airlocks.any(func(a: Array) -> bool: return a[0] == c):
			continue
		var across := Vector3.ZERO
		if room_of[c] >= 0:
			across = Vector3.RIGHT
		else:
			var ns := room_of.has(c + Vector2i.UP) and is_open(c, c + Vector2i.UP) or room_of.has(c + Vector2i.DOWN) and is_open(c, c + Vector2i.DOWN)
			var ew := room_of.has(c + Vector2i.LEFT) and is_open(c, c + Vector2i.LEFT) or room_of.has(c + Vector2i.RIGHT) and is_open(c, c + Vector2i.RIGHT)
			if ns == ew:
				continue # corners and junctions stay clear
			across = Vector3.RIGHT if ns else Vector3.BACK
			var along := across.cross(Vector3.UP).abs()
			for i in 3:
				Props.box(body, cell_pos(c) + across * (1.72 - i * 0.2) + Vector3.UP * (2.82 - i * 0.02), along * CELL + (across + Vector3.UP) * (0.13 - i * 0.03), pipe_mat)
		add_box(body, cell_pos(c) + Vector3.UP * 2.88, across * CELL + (Vector3.ONE - across - Vector3.UP) * 0.4 + Vector3.UP * 0.24)

# --- Contents ---

func wall_dirs(c: Vector2i) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for d in DIRS:
		if c == exit_cell and d == Vector2i.DOWN:
			continue
		if kind_at(c) == Kind.SHAFT and room_of.get(c + d, -1) == room_of[c]:
			continue
		if not room_of.has(c + d) or not is_open(c, c + d):
			out.append(d)
	return out

## Pick a free cell with a wall, at least `spacing` cells from those in `avoid`
## (relaxed bit by bit if the building is too cramped).
func _pick_cell(avoid: Array[Vector2i], spacing: float) -> Vector2i:
	while spacing > -1.0:
		for i in 60:
			var c := random_cell()
			if taken.has(c) or c == exit_cell or wall_dirs(c).is_empty() or in_office(cell_pos(c)):
				continue
			var ok := true
			for a in avoid:
				if Vector2(a).distance_to(Vector2(c)) < spacing:
					ok = false
					break
			if ok:
				taken[c] = true
				return c
		spacing -= 0.5
	return cells[1]

## Fix a node to a wall of the cell, facing into the room.
func _mount(node: Node3D, c: Vector2i, height: float, side := 0.0, wall := -1) -> void:
	var walls := wall_dirs(c)
	var d: Vector2i = walls[maxi(wall, 0)] if not walls.is_empty() else Vector2i.UP
	var out := Vector3(d.x, 0, d.y)
	add_child(node)
	node.position = cell_pos(c) + out * (CELL / 2 - WALL_T / 2 - 0.12) + Vector3.UP * height + out.cross(Vector3.UP) * side
	node.rotation.y = atan2(-out.x, -out.z)

func _add_speaker(c: Vector2i, near_panel: bool) -> void:
	var s := Speaker.new()
	s.near_panel = near_panel
	_mount(s, c, 2.4, 0.9)
	speakers.append(s)

func _populate() -> void:
	for c in cells:
		if kind_at(c) in [Kind.SHAFT, Kind.CONTAINMENT]:
			taken[c] = true
	var avoid: Array[Vector2i] = [exit_cell]
	for i in randi_range(Tuning.PANELS_MIN, Tuning.PANELS_MAX):
		var c := _pick_cell(avoid, 6.0)
		avoid.append(c)
		var panel := Panel3D.new()
		panel.index = i
		_mount(panel, c, 1.3, -0.5)
		panels.append(panel)
		# Every panel has a speaker beside it, so luring is always possible.
		_add_speaker(c, true)
	for i in 3:
		_add_speaker(_pick_cell(avoid, 3.0), false)
	speakers.shuffle()
	for i in speakers.size():
		speakers[i].index = i
		speakers[i].label = "SPK-%02d" % (i + 1)
	for i in 3:
		_security_office(rooms[i], i)
	var spots: Array[Vector2i] = [exit_cell]
	for i in Tuning.MACHINES:
		var c := _pick_cell(spots, 5.0)
		spots.append(c)
		_mount(Machine.new(), c, 0.0)
	spots = [exit_cell]
	for i in Tuning.BATTERIES:
		var c := _pick_cell(spots, 3.0)
		spots.append(c)
		var b := Battery.new()
		b.index = i
		_mount(b, c, 0.12)
		batteries.append(b)

## A lit room with a control desk, lockers, and the speaker board on the wall.
func _security_office(room: Room, index: int) -> void:
	var spots: Array[Vector2i] = []
	for x in room.rect.size.x:
		for y in room.rect.size.y:
			var c := room.rect.position + Vector2i(x, y)
			taken[c] = true
			if not wall_dirs(c).is_empty():
				spots.append(c)
	spots.shuffle()
	var board := SecurityBoard.new()
	_mount(board, spots[0], 1.4)
	for s in speakers.size():
		if s % 3 == index:
			board.speakers.append(speakers[s])
	if index < Tuning.DOOR_BOARDS:
		for d in blast_doors:
			if d.airlock < 0 and d.index % Tuning.DOOR_BOARDS == index:
				board.doors.append(d)
	board.has_sensors = index == 2 # the office without door control
	boards.append(board)
	for i in range(1, spots.size()):
		_prop(spots[i], [[Vector3(-0.5, 0.95, 0.15), Vector3(0.5, 1.9, 0.5)], [Vector3(0.05, 0.95, 0.15), Vector3(0.5, 1.9, 0.5)]])
	_desk(_corner_pos(room.rect.position + Vector2i.ONE))
	_floor_strips(room)

## The only light in an office: a few dim blue strips along the foot of the walls.
func _floor_strips(room: Room) -> void:
	var blue := Color(0.12, 0.35, 1.0)
	var dead := StandardMaterial3D.new()
	dead.albedo_color = Color(0.05, 0.06, 0.07)
	var working := 0
	var glow := StandardMaterial3D.new()
	glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glow.albedo_color = Color(0.05, 0.16, 0.5)
	for x in room.rect.size.x:
		for y in room.rect.size.y:
			var c := room.rect.position + Vector2i(x, y)
			for d in DIRS:
				var n := c + d
				if room.rect.has_point(n):
					continue
				var out := Vector3(d.x, 0, d.y)
				var line := Vector3(absi(d.y), 0, absi(d.x))
				var foot := cell_pos(c) + out * (CELL / 2 - WALL_T / 2 - 0.02) + Vector3.UP * 0.14
				var bits: Array = [[0.0, CELL - WALL_T]]
				if room_of.has(n) and is_open(c, n):
					var jamb := (CELL - DOOR_W - WALL_T) / 2
					bits = [[-(DOOR_W + jamb) / 2, jamb], [(DOOR_W + jamb) / 2, jamb]]
				# Most strips burnt out long ago; at least one still works.
				var works := bits.size() == 1 and (working == 0 or randf() < Tuning.OFFICE_LIT)
				for bit: Array in bits:
					Props.mesh(self, foot + line * bit[0], line * bit[1] + out.abs() * 0.03 + Vector3.UP * 0.04, glow if works else dead)
				if not works:
					continue
				working += 1
				var l := OmniLight3D.new()
				l.light_color = blue
				l.light_energy = 0.9
				l.light_size = 0.4
				l.omni_range = 3.4
				l.omni_attenuation = 1.4
				l.shadow_enabled = true
				l.distance_fade_enabled = true
				l.distance_fade_begin = 22.0
				l.distance_fade_length = 6.0
				l.distance_fade_shadow = 40.0
				add_child(l)
				l.position = foot - out * 0.3

## The point where four cells meet. Nothing walks through it, so furniture and
## pillars there never block a route.
func _corner_pos(c: Vector2i) -> Vector3:
	return Vector3(c.x * CELL, 0, c.y * CELL)

func _desk(p: Vector3) -> void:
	var b := StaticBody3D.new()
	add_child(b)
	b.position = p
	Props.box(b, Vector3(0, 0.72, 0), Vector3(1.7, 0.08, 0.8), prop_mat)
	for x: float in [-0.75, 0.75]:
		Props.box(b, Vector3(x, 0.34, 0), Vector3(0.08, 0.68, 0.7), prop_mat)
	Props.box(b, Vector3(0.2, 1.0, 0), Vector3(0.6, 0.4, 0.08), prop_mat)

## Boxes ([position, size] pairs) standing against a wall of the cell.
func _prop(c: Vector2i, boxes: Array) -> void:
	var b := StaticBody3D.new()
	_mount(b, c, 0.0, 0.0, randi() % wall_dirs(c).size())
	for box: Array in boxes:
		Props.box(b, box[0], box[1], prop_mat)

func _furnish() -> void:
	for room in rooms:
		if room.kind in [Kind.SECURITY, Kind.SHAFT, Kind.CONTAINMENT]:
			continue
		for x in room.rect.size.x:
			for y in room.rect.size.y:
				var c := room.rect.position + Vector2i(x, y)
				if x > 0 and y > 0 and randf() < 0.55:
					if room.kind == Kind.LAB:
						_desk(_corner_pos(c))
					else:
						var pillar := StaticBody3D.new()
						add_child(pillar)
						pillar.position = _corner_pos(c)
						Props.box(pillar, Vector3(0, WALL_H / 2, 0), Vector3(0.6, WALL_H, 0.6), wall_mat)
				if taken.has(c) or wall_dirs(c).is_empty() or randf() < 0.3:
					continue
				match room.kind:
					Kind.STORAGE: # stacked crates
						_prop(c, [[Vector3(-0.4, 0.4, 0.3), Vector3(0.8, 0.8, 0.8)], [Vector3(0.5, 0.3, 0.2), Vector3(0.6, 0.6, 0.6)], [Vector3(-0.35, 1.05, 0.25), Vector3(0.5, 0.5, 0.5)]])
					Kind.SERVERS: # racks
						_prop(c, [[Vector3(-0.75, 1.05, 0.25), Vector3(0.65, 2.1, 0.7)], [Vector3(0, 1.05, 0.25), Vector3(0.65, 2.1, 0.7)], [Vector3(0.75, 1.05, 0.25), Vector3(0.65, 2.1, 0.7)]])
					Kind.LAB: # bench with a shelf over it
						_prop(c, [[Vector3(0, 0.45, 0.2), Vector3(2.4, 0.9, 0.6)], [Vector3(0, 1.8, 0.05), Vector3(2.4, 0.06, 0.35)]])
					Kind.PLANT: # tank and pipes
						_prop(c, [[Vector3(-0.3, 0.8, 0.35), Vector3(0.9, 1.6, 0.9)], [Vector3(0.6, 1.5, 0.05), Vector3(0.14, 3.0, 0.14)], [Vector3(0.9, 1.5, 0.05), Vector3(0.14, 3.0, 0.14)]])

## Things left standing in the hallways. They keep to one side: the middle of a
## hall is always clear, but you have to know where the middle is.
func _clutter() -> void:
	for c in cells:
		if room_of[c] >= 0 or taken.has(c) or c.y > GH - 9 or wall_dirs(c).is_empty() or randf() > Tuning.CLUTTER:
			continue
		match randi() % 6:
			0: # locker on its side
				_prop(c, [[Vector3(0, 0.26, 0.35), Vector3(1.9, 0.52, 0.6)], [Vector3(0.5, 0.56, 0.4), Vector3(0.6, 0.06, 0.5)]])
			1: # gurney
				_prop(c, [[Vector3(0, 0.8, 0.45), Vector3(1.9, 0.1, 0.65)], [Vector3(-0.85, 0.4, 0.45), Vector3(0.06, 0.8, 0.6)], [Vector3(0.85, 0.4, 0.45), Vector3(0.06, 0.8, 0.6)], [Vector3(-0.8, 1.0, 0.45), Vector3(0.05, 0.4, 0.6)]])
			2: # half a dividing wall
				var b := StaticBody3D.new()
				_mount(b, c, 0.0, 0.0, randi() % wall_dirs(c).size())
				add_box(b, Vector3(0, WALL_H / 2, 0.5), Vector3(0.22, WALL_H, 1.1))
			3: # crates
				_prop(c, [[Vector3(-0.5, 0.45, 0.4), Vector3(0.9, 0.9, 0.9)], [Vector3(0.55, 0.3, 0.35), Vector3(0.6, 0.6, 0.7)], [Vector3(-0.45, 1.15, 0.35), Vector3(0.5, 0.5, 0.5)]])
			4: # rubble
				var bits := []
				for i in 7:
					var s := randf_range(0.15, 0.45)
					bits.append([Vector3(randf_range(-0.9, 0.9), s / 2, randf_range(0.1, 0.8)), Vector3(s * randf_range(0.8, 1.6), s, s)])
				_prop(c, bits)
			5: # barrier
				_prop(c, [[Vector3(0, 0.95, 0.75), Vector3(1.7, 0.14, 0.06)], [Vector3(0, 0.55, 0.75), Vector3(1.7, 0.14, 0.06)], [Vector3(-0.75, 0.5, 0.75), Vector3(0.08, 1.0, 0.4)], [Vector3(0.75, 0.5, 0.75), Vector3(0.08, 1.0, 0.4)]])

## What it broke out of: a ruined glass-and-steel cage, torn chains, its slab.
func _dress_lair() -> void:
	var body := StaticBody3D.new()
	add_child(body)
	var p := cell_pos(lair)
	for x: float in [-2.0, 2.0]:
		for z: float in [-2.0, 2.0]:
			Props.box(body, p + Vector3(x, 1.5, z), Vector3(0.22, 3.0, 0.22), pipe_mat)
	for x: float in [-2.0, 2.0]: # head rails, and the stumps of bars bent out of the way
		Props.box(body, p + Vector3(x, 2.75, 0), Vector3(0.14, 0.14, 4.0), pipe_mat)
		Props.box(body, p + Vector3(0, 2.75, x), Vector3(4.0, 0.14, 0.14), pipe_mat)
		for i in 9:
			var at := -1.6 + i * 0.4
			if absf(at) < 1.1:
				continue # torn through here
			Props.box(body, p + Vector3(x, 1.4, at), Vector3(0.05, 2.8, 0.05), pipe_mat)
			Props.box(body, p + Vector3(at, 1.4, x), Vector3(0.05, 2.8, 0.05), pipe_mat)
	var loose := StaticBody3D.new() # the lidar sees chains, but they are not in the way
	loose.collision_layer = 16
	loose.collision_mask = 0
	add_child(loose)
	for i in 6: # chains still hanging from the ceiling
		var long := randf_range(0.5, 1.6)
		var a := i * TAU / 6 + PI / 12 # clear of the way through the middle
		Props.box(loose, p + Vector3(cos(a) * 1.3, WALL_H - long / 2, sin(a) * 1.3), Vector3(0.035, long, 0.035), pipe_mat)
	Props.box(body, p + Vector3(-1.25, 0.35, -1.3), Vector3(1.1, 0.7, 0.9), wall_mat) # slab
	var stain := StandardMaterial3D.new()
	stain.albedo_color = Color(0.015, 0.012, 0.012)
	stain.roughness = 0.15
	for i in 14: # black fluid, and long scratches down the walls
		var c := lair + Vector2i(randi_range(-1, 1), randi_range(-1, 1))
		var q := cell_pos(c) + Vector3(randf_range(-1.5, 1.5), 0.004 + i * 0.0004, randf_range(-1.5, 1.5))
		Props.mesh(self, q, Vector3(randf_range(0.2, 0.9), 0.004, randf_range(0.2, 0.9)), stain)
		var walls := wall_dirs(c)
		if walls.is_empty():
			continue
		var d: Vector2i = walls[i % walls.size()]
		var out := Vector3(d.x, 0, d.y)
		var side := out.cross(Vector3.UP)
		var from := cell_pos(c) + out * (CELL / 2 - WALL_T / 2 - 0.003) + side * randf_range(-1.2, 1.2) + Vector3.UP * randf_range(1.0, 2.0)
		for k in 4:
			Props.mesh(self, from + side * k * 0.07, side.abs() * 0.018 + out.abs() * 0.006 + Vector3.UP * randf_range(0.5, 0.9), stain)

func _place_plates() -> void:
	var options: Array[int] = []
	for i in rooms.size():
		if rooms[i].kind not in [Kind.SECURITY, Kind.CONTAINMENT, Kind.SHAFT]:
			options.append(i)
	options.shuffle()
	for i in options.slice(0, Tuning.SENSOR_ROOMS):
		for c in cells:
			if room_of[c] == i:
				var plate := PressurePlate.new()
				plate.room = i
				add_child(plate)
				plate.position = cell_pos(c)
				plates.append(plate)

# --- Lights and lockdown ---

func _place_red_lights() -> void:
	beacons.visible = false
	add_child(beacons)
	for c in cells:
		if (c.x % 2 == 0 and c.y % 2 == 0) or c == exit_cell:
			_red_light(cell_pos(c) + Vector3.UP * 2.5)
	_red_light(cell_pos(exit_cell) + Vector3(0, 2.5, CELL))
	for c in cells: # every room and stretch of hall has at least one
		if not zone_lights.has(zone_of(c)):
			_red_light(cell_pos(c) + Vector3.UP * 2.5)

## A weak glow plus a caged spotlight that throws soft-edged shadows.
func _red_light(p: Vector3) -> void:
	var red := Color(1.0, 0.15, 0.08)
	var group := Node3D.new()
	beacons.add_child(group)
	var zone := zone_of(cell_of(p))
	zone_lights.get_or_add(zone, []).append(group)
	var fill := OmniLight3D.new()
	fill.light_color = red
	fill.omni_range = 7.0
	fill.light_energy = 0.8
	group.add_child(fill)
	fill.position = p
	fills.append(fill)
	var lamp := SpotLight3D.new()
	lamp.light_color = red
	lamp.light_energy = 12.0
	lamp.light_volumetric_fog_energy = 1.4
	lamp.light_size = 0.25
	lamp.spot_range = 11.0
	lamp.spot_angle = 60.0
	lamp.shadow_enabled = true
	# Only nearby lamps pay for shadows; far ones fade out entirely.
	lamp.distance_fade_enabled = true
	lamp.distance_fade_begin = 26.0
	lamp.distance_fade_length = 8.0
	lamp.distance_fade_shadow = 18.0
	group.add_child(lamp)
	lamp.position = p
	lamp.rotation = Vector3(deg_to_rad(-42), lamps.size() * 2.4, 0)
	lamps.append(lamp)
	var glow := StandardMaterial3D.new()
	glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glow.albedo_color = Color(1.0, 0.25, 0.15)
	Props.mesh(group, p + Vector3.UP * 0.17, Vector3(0.24, 0.1, 0.24), glow).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func set_red_lights(on: bool) -> void:
	lights_on = on
	lit_zones = {}
	_show_lamps(on, zone_lights.keys())
	caustic_mat.set_shader_parameter("strength", 0.35 if on else 0.0)

func _show_lamps(on: bool, zones: Array) -> void:
	beacons.visible = on
	for z: int in zone_lights:
		for g: Node3D in zone_lights[z]:
			g.visible = z in zones
			# On its own, a room must not glow through its walls.
			(g.get_child(0) as OmniLight3D).shadow_enabled = on and not lights_on

## Light only these zones for a split second (the emergency flash tool).
func flash(zones: Array) -> void:
	if lights_on:
		return
	var t := create_tween()
	for step: Array in [[true, 0.08], [false, 0.06], [true, 0.4], [false, 0.05]]:
		t.tween_callback(func() -> void:
			if lights_on:
				return
			lit_zones = {}
			if step[0]:
				for z: int in zones:
					lit_zones[z] = true
			_show_lamps(step[0], zones)
			caustic_mat.set_shader_parameter("strength", 0.35 if step[0] else 0.0))
		t.tween_interval(step[1])

## A split second of emergency light, then darkness again.
func flicker() -> void:
	if alarm:
		return
	Sfx.play("flicker", -10.0)
	var t := create_tween()
	for step: Array in [[true, 0.1], [false, 0.07], [true, 0.22]]:
		t.tween_callback(set_red_lights.bind(step[0]))
		t.tween_interval(step[1])
	t.tween_callback(func() -> void: set_red_lights(alarm))

func open_exit() -> void:
	alarm = true
	set_red_lights(true)
	create_tween().tween_property(door, "position:y", door.position.y + WALL_H - 0.1, 3.0)

func _process(dt: float) -> void:
	if alarm: # beacons sweep the halls and pulse
		var pulse := 0.8 + 0.3 * sin(Time.get_ticks_msec() * 0.004)
		for i in lamps.size():
			lamps[i].rotation.y += dt * 1.1
			fills[i].light_energy = 0.8 * pulse

# --- Broken secondary systems ---

## A few patches of building, each everything within two cells of a random spot.
func _sections() -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for i in Tuning.BREAK_SECTIONS:
		var from := cell_pos(random_cell())
		for c in cells:
			if c != exit_cell and not out.has(c) and path_distance(from, cell_pos(c)) <= CELL * 2:
				out.append(c)
	return out

func burst_sprinklers() -> void:
	for c in _sections():
		if randf() < 0.3 or kind_at(c) == Kind.SHAFT:
			continue
		var r := randf_range(0.7, 1.3)
		var p := cell_pos(c) + Vector3(randf_range(-0.5, 0.5), 0, randf_range(-0.5, 0.5))
		puddles.append(Vector3(p.x, p.z, r))
		_flat(p + Vector3.UP * 0.01, r * 1.3, puddle_mat, false)
		_flat(p + Vector3.UP * (WALL_H - 0.02), 1.7, caustic_mat, true)
		if randf() < 0.4:
			var a := Sfx.loop_at("spray", self, -16.0, 11.0)
			a.position = p + Vector3.UP * 2.8
			a.play(randf())

func _flat(p: Vector3, radius: float, mat: Material, down: bool) -> void:
	var m := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(radius, radius) * 2
	m.mesh = plane
	m.material_override = mat
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	m.layers = 1 if down else Looks.FLOOR_LAYER
	add_child(m)
	m.position = p

func vent_smoke() -> void:
	var mat := FogMaterial.new()
	mat.density = 0.45
	mat.albedo = Color(0.7, 0.7, 0.7)
	mat.edge_fade = 0.5
	for c in _sections():
		if randf() < 0.25:
			continue
		var cloud := StaticBody3D.new() # layer 8: only lidar beams notice it
		cloud.collision_layer = 8
		cloud.collision_mask = 0
		var shape := CollisionShape3D.new()
		var ball := SphereShape3D.new()
		ball.radius = 1.8
		shape.shape = ball
		cloud.add_child(shape)
		add_child(cloud)
		cloud.position = cell_pos(c) + Vector3.UP * 1.4
		var fog := FogVolume.new()
		fog.shape = RenderingServer.FOG_VOLUME_SHAPE_ELLIPSOID
		fog.size = Vector3(4.4, 3.4, 4.4)
		fog.material = mat
		cloud.add_child(fog)
		if randf() < 0.4:
			Sfx.loop_at("hiss", cloud, -16.0, 11.0).play(randf())
