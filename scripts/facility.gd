class_name Facility
extends Node3D
## Generates the building, answers path questions, and places everything in it.
##
## Layout: winding hallways with rooms attached through doorways. The outline is
## different every time. Everything here must come from the seeded global random
## generator, in a fixed order, so every co-op player builds the same map.

const GW := 28
const GH := 27
const CELL := 4.0
const WALL_H := 3.0
const WALL_T := 0.3
const DOOR_W := 2.0
const DOOR_H := 2.65
const DIRS: Array[Vector2i] = [Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT, Vector2i.UP]

enum Kind { SECURITY, STORAGE, SERVERS, LAB, PLANT, SHAFT, CONTAINMENT, COOLANT, GENERATOR, LOBBY, OBSERVATION, FLOODED, ANECHOIC }
## Short names, as printed on the office floor plans.
const KIND_NAMES: Array[String] = ["SEC", "STO", "SRV", "LAB", "PLT", "SHAFT", "CONTAINMENT", "COOLANT", "GENERATOR", "LOBBY", "OBS", "FLOODED", "ECHO TEST"]
## Painted beside the doors, in full.
const SIGNS: Array[String] = ["SECURITY", "STORAGE", "SERVERS", "LABORATORY", "PLANT", "SHAFT", "CONTAINMENT", "COOLANT", "GENERATOR", "LOBBY", "OBSERVATION", "SUMP", "ACOUSTICS"]
const WALK_W := 1.6 ## catwalk width
const PIT := 6.0 ## how far down a shaft goes
const ROOF := 7.0 ## height of the generator hall
const HATCH_OPEN := -1.6
const TUNNEL_W := 1.44
const TUNNEL_H := 1.95
const STRIP_REACH := 1.7 ## how far the light strips shine
const SILL := 0.95 ## bottom and top of the observation window
const LINTEL := 2.35
const BASEMENT := 1.2 ## how far down the flooded room is
const WATER := -0.65 ## height of the water in it
## The generator hall on a 5 x 5 patch: a stem and two diagonal arms.
const Y_WALK: Array[Vector2i] = [Vector2i(2, 4), Vector2i(2, 3), Vector2i(2, 2), Vector2i(1, 1), Vector2i(0, 0), Vector2i(3, 1), Vector2i(4, 0)]
const Y_LINKS := [[0, 1], [1, 2], [2, 3], [3, 4], [2, 5], [5, 6]]
const Y_DOORS := [[0, Vector2i.DOWN], [4, Vector2i.LEFT], [6, Vector2i.RIGHT]]

class Room:
	var rect: Rect2i
	var kind: Kind
	var walk: Array[Vector2i] = [] ## where you can stand; the rest is open air
	var turn := 0 ## quarter turns, for the generator hall

var cells: Array[Vector2i] = []
var room_of := {} ## cell -> index into rooms, or -1 for a hallway
var rooms: Array[Room] = []
var edges := {} ## connected neighbours; true when they join through a doorway
var voids := {} ## cells inside a room that nobody can stand on -> room index
var diagonals := {} ## cell -> cells joined to it corner to corner
var tunnels := {} ## hallway cells squeezed into a tunnel -> the way it runs
var depth := {} ## [cell, wall] -> how far things on it stick out
var used := {} ## cell -> walls that already have something on them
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
var outside: Outside
var hatch_wheel: Node3D
var hatch_bolts: Node3D
var wall_mat := Looks.concrete(Color(0.43, 0.42, 0.4))
var panel_mat := Looks.panels()
var cold_mat := Looks.panels(Color(0.62, 0.70, 0.74), Color(0.02, 0.40, 0.46))
var floor_mat := Looks.tiles()
var prop_mat := Looks.metal(Color(0.24, 0.27, 0.27))
var pipe_mat := Looks.metal(Color(0.3, 0.2, 0.12))
var puddle_mat := Looks.puddle()
var caustic_mat := Looks.caustics()
var mirror := PuddleMirror.new()
var beacons := Node3D.new() ## every red light hangs under this
var fills: Array[OmniLight3D] = []
var lamps: Array[SpotLight3D] = []
var zone_lights := {} ## zone -> its lamps
var airlocks: Array[Array] = [] ## [chamber cell, BlastDoor, BlastDoor]
var lair := Vector2i.ZERO ## where the entity starts
var tracker_spot := Vector3.ZERO ## where the tracker lies in the entity's chamber
var deck_way := Vector2i.ZERO ## from the chamber towards its observation deck
var windows := {} ## edges with a broken window in them, instead of a whole wall
var breach := Vector2i.ZERO ## the cell of the chamber whose ceiling has come down
var stairs := {} ## cell with steps down into the flooded room -> the way back up
var surging := false ## the emergency lighting is being overloaded
var grate_mat := ShaderMaterial.new()
var lights_on := false
var alarm := false
var tutorial := false ## build the fixed tutorial map instead (see TutorialMap)

func build() -> void:
	if tutorial:
		TutorialMap.lay(self)
	else:
		while not _layout():
			pass
		_choose_airlocks()
		_choose_blast_doors()
		_choose_tunnels()
	_build_astar()
	var after := randi() # some engine nodes draw random numbers too, but only with a real screen
	_build_geometry()
	seed(after)
	_build_tunnels()
	if tutorial:
		TutorialMap.fill(self)
	else:
		_populate()
	_furnish()
	if not tutorial:
		_dress_lair()
	_dress_coolant()
	_dress_flood()
	_dress_anechoic()
	_dress_halls()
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
	var c := Vector2i(clampi(floori(p.x / CELL), 0, GW - 1), clampi(floori(p.z / CELL), 0, GH - 1))
	if not voids.has(c):
		return c
	# Leaning out over open air: go by the nearest bit of catwalk.
	var best := c
	var best_d := INF
	for w: Vector2i in rooms[voids[c]].walk:
		var d := Vector2(p.x, p.z).distance_squared_to((Vector2(w) + Vector2(0.5, 0.5)) * CELL)
		if d < best_d:
			best_d = d
			best = w
	return best

## How far from the middle of a cell the entity can crawl along one of its walls.
## 0 if there is a doorway, or something in the way.
func climbable(c: Vector2i, d: Vector2i) -> float:
	if tunnels.has(c) or is_catwalk(kind_at(c)) or kind_at(c) == Kind.FLOODED or not room_of.has(c) or not wall_dirs(c).has(d):
		return 0.0
	var out: float = depth.get([c, d], 0.0)
	return CELL / 2 - WALL_T / 2 - out if out < 0.45 else 0.0

func has_ceiling(c: Vector2i) -> bool:
	return not tunnels.has(c) and kind_at(c) not in [Kind.GENERATOR, Kind.FLOODED, Kind.COOLANT] and c != breach

## Height of whatever is overhead: lower under a doorway.
func ceiling_at(p: Vector3) -> float:
	var c := cell_of(p)
	for n in ways(c):
		if is_door(c, n):
			var edge := (cell_pos(c) + cell_pos(n)) / 2
			if Vector2(p.x - edge.x, p.z - edge.z).length() < 1.1:
				return DOOR_H - 0.1
	return WALL_H - 0.05

## Cells you can step to from here.
func ways(c: Vector2i) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for d in DIRS:
		if room_of.has(c + d) and is_open(c, c + d):
			out.append(c + d)
	for n: Vector2i in diagonals.get(c, []):
		out.append(n)
	return out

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
	return lights_on or rooms.slice(0, 3).any(func(r: Room) -> bool: return cell_pos(r.rect.get_center()).distance_to(p) < 16.0)

func random_cell() -> Vector2i:
	return cells.pick_random()

func random_cell_near(c: Vector2i, r: int) -> Vector2i:
	var near := cells.filter(func(o: Vector2i) -> bool: return absi(o.x - c.x) <= r and absi(o.y - c.y) <= r)
	return near.pick_random() if not near.is_empty() else random_cell()

func kind_at(c: Vector2i) -> int:
	var i: int = room_of.get(c, -1)
	return rooms[i].kind if i >= 0 else -1

func on_catwalk(p: Vector3) -> bool:
	return is_catwalk(kind_at(cell_of(p)))

func is_catwalk(kind: int) -> bool:
	return kind == Kind.SHAFT or kind == Kind.GENERATOR

## Lighting zone: a room, or a stretch of hallway.
func zone_of(c: Vector2i) -> int:
	var i: int = room_of.get(c, -1)
	return i if i >= 0 else -1 - (c.y / 5) * GW - c.x / 5

func is_lit(_p: Vector3) -> bool:
	return lights_on

func in_office(p: Vector3) -> bool:
	var i: int = room_of.get(cell_of(p), -1)
	return i >= 0 and rooms[i].kind == Kind.SECURITY

## Height of the floor. Everywhere but the flooded room and its steps it is 0.
func floor_at(p: Vector3) -> float:
	var c := cell_of(p)
	if kind_at(c) != Kind.FLOODED:
		return 0.0
	if not stairs.has(c):
		return -BASEMENT
	var up: Vector2i = stairs[c]
	var down := CELL / 2 - (p - cell_pos(c)).dot(Vector3(up.x, 0, up.y)) # metres in from the door
	return -BASEMENT * clampf((down - 0.5) / 3.2, 0.0, 1.0)

## Wading in the flooded room, where every step is loud.
func wading(p: Vector3) -> bool:
	return kind_at(cell_of(p)) == Kind.FLOODED and floor_at(p) < WATER

## The echo test chamber: no sound gets in, out or across it.
func dead_air(p: Vector3) -> bool:
	return kind_at(cell_of(p)) == Kind.ANECHOIC

## Is this point under water, where a lidar beam is lost?
func swallowed(p: Vector3) -> bool:
	if kind_at(cell_of(p)) == Kind.FLOODED:
		return p.y < WATER + 0.02
	return p.y < 0.05 and in_puddle(p)

func in_puddle(p: Vector3) -> bool:
	if wading(p):
		return true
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
	voids.clear()
	windows.clear()
	diagonals.clear()
	stairs.clear()
	# Random limits, so buildings come out long, squat, lopsided...
	var area := Rect2i(randi_range(0, 4), randi_range(0, 4), 0, 0)
	area.end = Vector2i(GW - randi_range(0, 4), GH - 2)
	_add_cell(exit_cell, -1)
	var head := exit_cell
	for i in randi_range(4, 6):
		_add_cell(head + Vector2i.UP, -1)
		edges[_edge(head, head + Vector2i.UP)] = false
		head += Vector2i.UP
	_grow_halls(22, area)
	var stubs := _add_generator()
	if stubs.is_empty():
		return false
	_grow_halls(randi_range(58, 70), area)
	for i in 3:
		if not _add_room(Kind.SECURITY, Vector2i(2, 2) if randf() < 0.5 else Vector2i(3, 2)):
			return false
	# The entity's old cell, far from the way out
	if not _add_room(Kind.CONTAINMENT, Vector2i(3, 3)):
		return false
	lair = rooms[-1].rect.position + Vector2i.ONE
	if not _add_deck():
		return false
	if not _add_room(Kind.COOLANT, [Vector2i(3, 3), Vector2i(4, 3), Vector2i(3, 4)].pick_random()):
		return false
	var lobbies := 0
	for i in 4:
		if _add_lobby():
			lobbies += 1
	if lobbies < 2 or not _add_shaft() or not _add_flooded():
		return false
	if not _add_room(Kind.ANECHOIC, [Vector2i(2, 3), Vector2i(3, 2), Vector2i(3, 3)].pick_random()):
		return false
	for i in randi_range(8, 11):
		_add_room([Kind.LAB, Kind.LAB, Kind.STORAGE, Kind.SERVERS, Kind.PLANT].pick_random(), [Vector2i(2, 2), Vector2i(2, 3), Vector2i(3, 2), Vector2i(3, 3)].pick_random())
	# Second and third doors, so most rooms lead somewhere.
	for i in rooms.size():
		if rooms[i].kind in [Kind.CONTAINMENT, Kind.SHAFT, Kind.GENERATOR, Kind.LOBBY, Kind.OBSERVATION, Kind.FLOODED]:
			continue
		if randf() < (0.5 if rooms[i].kind == Kind.SECURITY else 0.9):
			_extra_door(i)
		if rooms[i].kind != Kind.SECURITY and randf() < 0.35:
			_extra_door(i)
	# Every arm of the generator hall has to go on to somewhere.
	return rooms.size() >= 15 and stubs.all(func(c: Vector2i) -> bool: return ways(c).size() >= 2)

func _grow_halls(goal: int, area: Rect2i) -> void:
	for i in 1200:
		var halls := cells.filter(func(c: Vector2i) -> bool: return room_of[c] < 0)
		if halls.size() >= goal:
			return
		_run_hall(halls.pick_random(), DIRS.pick_random(), randi_range(3, 7), area)

## The big one: a Y of catwalks around a generator, with a way out at each tip.
## Returns the hallway cells outside its doors, or nothing if it does not fit.
func _add_generator() -> Array[Vector2i]:
	var stubs: Array[Vector2i] = []
	for attempt in 400:
		var base: Vector2i = cells.pick_random()
		var turn := randi() % 4
		var spin := func(v: Vector2i) -> Vector2i:
			for i in turn:
				v = Vector2i(-v.y, v.x)
			return v
		var place := func(v: Vector2i) -> Vector2i: return spin.call(v - Vector2i(2, 2)) + Vector2i(2, 2)
		var way: Array = Y_DOORS.pick_random()
		var o: Vector2i = base - (place.call(Y_WALK[way[0]]) + spin.call(way[1]))
		var rect := Rect2i(o, Vector2i(5, 5))
		if base.y > GH - 7 or not Rect2i(0, 0, GW, GH - 6).encloses(rect):
			continue
		var fits := true
		for x in 5:
			for y in 5:
				fits = fits and not room_of.has(o + Vector2i(x, y))
		for w: Array in Y_DOORS:
			var out: Vector2i = o + place.call(Y_WALK[w[0]]) + spin.call(w[1])
			fits = fits and Rect2i(0, 0, GW, GH - 5).has_point(out)
		if not fits:
			continue
		var room := Room.new()
		room.rect = rect
		room.kind = Kind.GENERATOR
		room.turn = turn
		rooms.append(room)
		var index := rooms.size() - 1
		for x in 5:
			for y in 5:
				voids[o + Vector2i(x, y)] = index
		for v in Y_WALK:
			var c: Vector2i = o + place.call(v)
			voids.erase(c)
			room.walk.append(c)
			_add_cell(c, index)
		for link: Array in Y_LINKS:
			var a := room.walk[link[0]]
			var b := room.walk[link[1]]
			edges[_edge(a, b)] = false
			if a.x != b.x and a.y != b.y:
				diagonals.get_or_add(a, []).append(b)
				diagonals.get_or_add(b, []).append(a)
		for w: Array in Y_DOORS:
			var c := room.walk[w[0]]
			var out: Vector2i = c + spin.call(w[1])
			if not room_of.has(out):
				_add_cell(out, -1)
			edges[_edge(c, out)] = true
			stubs.append(out)
		return stubs
	return stubs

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
		if voids.has(n) or room_of.get(n, -1) >= 0:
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
		if base.y > GH - 4 or room_of.has(n) or voids.has(n):
			continue
		var host: int = room_of[base]
		if host >= 0 and (kind in [Kind.SECURITY, Kind.CONTAINMENT] or rooms[host].kind in [Kind.SECURITY, Kind.CONTAINMENT, Kind.GENERATOR, Kind.SHAFT, Kind.OBSERVATION, Kind.FLOODED]):
			continue # offices open onto hallways only
		var rect := _slot(n, d, room_size)
		var o := rect.position
		var fits := _is_free(rect)
		if fits and kind == Kind.SECURITY:
			for r in rooms: # spread the offices out, giving way if space is short
				if Vector2(r.rect.get_center()).distance_to(rect.get_center()) < 9.0 - attempt * 0.05:
					fits = false
		if kind == Kind.CONTAINMENT and Vector2(rect.get_center()).distance_to(exit_cell) < 19.0 - attempt * 0.05:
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

## A room-sized patch that touches cell n, reached by walking in direction d.
func _slot(n: Vector2i, d: Vector2i, room_size: Vector2i) -> Rect2i:
	var o := n
	if d.x != 0:
		o.y -= randi() % room_size.y
		if d.x < 0:
			o.x -= room_size.x - 1
	else:
		o.x -= randi() % room_size.x
		if d.y < 0:
			o.y -= room_size.y - 1
	return Rect2i(o, room_size)

func _is_free(rect: Rect2i) -> bool:
	if not Rect2i(0, 0, GW, GH - 1).encloses(rect):
		return false
	for x in rect.size.x:
		for y in rect.size.y:
			var c := rect.position + Vector2i(x, y)
			if room_of.has(c) or voids.has(c):
				return false
	return true

## [inside, outside] pairs where a patch could have a doorway.
func _doorways(rect: Rect2i, halls_only := true) -> Array[Array]:
	var out: Array[Array] = []
	for x in rect.size.x:
		for y in rect.size.y:
			var c := rect.position + Vector2i(x, y)
			for d in DIRS:
				var n := c + d
				if rect.has_point(n) or not room_of.has(n) or n.y > GH - 4:
					continue
				var kind := kind_at(n)
				if kind < 0 or (not halls_only and kind in [Kind.LAB, Kind.STORAGE, Kind.SERVERS, Kind.PLANT, Kind.LOBBY, Kind.COOLANT]):
					out.append([c, n])
	return out

## A lobby: it joins hallways that pass on at least two of its sides.
func _add_lobby() -> bool:
	for attempt in 500:
		var base: Vector2i = cells.pick_random()
		var d: Vector2i = DIRS.pick_random()
		if room_of[base] >= 0 or base.y > GH - 5:
			continue
		var rect := _slot(base + d, d, [Vector2i(2, 2), Vector2i(3, 2), Vector2i(2, 3), Vector2i(3, 3)].pick_random())
		if not _is_free(rect):
			continue
		var by_side := {}
		for w: Array in _doorways(rect):
			by_side.get_or_add(w[1] - w[0], []).append(w)
		if by_side.size() < 2:
			continue
		var room := Room.new()
		room.rect = rect
		room.kind = Kind.LOBBY
		rooms.append(room)
		_fill(room)
		for side: Vector2i in by_side:
			var w: Array = by_side[side].pick_random()
			edges[_edge(w[0], w[1])] = true
		return true
	return false

## The gallery they watched it from: a strip along one side of the chamber, with
## windows between, a door at one end, and a way out to a hallway if there is one.
func _add_deck() -> bool:
	var best := Rect2i()
	var out: Array[Array] = []
	var ways := DIRS.duplicate()
	ways.shuffle()
	for d: Vector2i in ways:
		var side := Vector2i(absi(d.y), absi(d.x))
		var rect := Rect2i(lair + d * 2 - side, Vector2i.ONE + side * 2)
		if not _is_free(rect):
			continue
		var halls := _doorways(rect)
		if best.size == Vector2i.ZERO or (out.is_empty() and not halls.is_empty()):
			best = rect
			out = halls
			deck_way = d
	if best.size == Vector2i.ZERO:
		return false
	var room := Room.new()
	room.rect = best
	room.kind = Kind.OBSERVATION
	rooms.append(room)
	_fill(room)
	var line := Vector2i(absi(deck_way.y), absi(deck_way.x))
	var end := 1 if randf() < 0.5 else -1
	for i: int in [-1, 0, 1]:
		var c := lair + deck_way * 2 + line * i
		if i == end:
			edges[_edge(c, c - deck_way)] = true
		else:
			windows[_edge(c, c - deck_way)] = true
	if not out.is_empty():
		var w: Array = out.pick_random()
		edges[_edge(w[0], w[1])] = true
	# The ceiling came down in a corner away from the deck.
	breach = lair - deck_way + line * (1 if randf() < 0.5 else -1)
	return true

func _fill(room: Room) -> void:
	for x in room.rect.size.x:
		for y in room.rect.size.y:
			var c := room.rect.position + Vector2i(x, y)
			_add_cell(c, rooms.size() - 1)
			if x > 0:
				edges[_edge(c, c + Vector2i.LEFT)] = false
			if y > 0:
				edges[_edge(c, c + Vector2i.UP)] = false

## An open shaft with a single catwalk, from one doorway to another.
func _add_shaft() -> bool:
	for attempt in 900:
		var base: Vector2i = cells.pick_random()
		var d: Vector2i = DIRS.pick_random()
		if room_of[base] >= 0 or base.y > GH - 5:
			continue
		var rect := _slot(base + d, d, [Vector2i(3, 3), Vector2i(4, 3), Vector2i(3, 4)].pick_random())
		if not _is_free(rect):
			continue
		var from := base + d
		var far := _doorways(rect, false).filter(func(w: Array) -> bool: return absi(w[0].x - from.x) + absi(w[0].y - from.y) >= 3 and w[1] != base)
		if far.is_empty():
			continue
		var exit: Array = far.pick_random()
		var room := Room.new()
		room.rect = rect
		room.kind = Kind.SHAFT
		rooms.append(room)
		var index := rooms.size() - 1
		for x in rect.size.x:
			for y in rect.size.y:
				voids[rect.position + Vector2i(x, y)] = index
		var c := from
		var x_first := randf() < 0.5
		var last := base
		while true:
			voids.erase(c)
			room.walk.append(c)
			_add_cell(c, index)
			edges[_edge(last, c)] = last == base
			if c == exit[0]:
				break
			last = c
			var to: Vector2i = exit[0] - c
			c += Vector2i(signi(to.x), 0) if to.x != 0 and (x_first or to.y == 0) else Vector2i(0, signi(to.y))
		edges[_edge(exit[0], exit[1])] = true
		return true
	return false

## A sunken room under water, with steps down from two hallways. Each flight has a
## stairwell to itself: you come off it straight ahead, not over the side.
func _add_flooded() -> bool:
	for attempt in 900:
		var base: Vector2i = cells.pick_random()
		var d: Vector2i = DIRS.pick_random()
		if room_of[base] >= 0 or base.y > GH - 5:
			continue
		var from := base + d
		var rect := _slot(from, d, [Vector2i(3, 3), Vector2i(4, 3), Vector2i(3, 4)].pick_random())
		if not _is_free(rect):
			continue
		var others := _doorways(rect).filter(func(w: Array) -> bool: return w[0] != from and w[1] != base)
		if others.is_empty():
			continue
		var other: Array = others.pick_random()
		var flights := {from: -d, other[0]: other[1] - other[0]}
		var passes := func(a: Vector2i, b: Vector2i) -> bool:
			return (not flights.has(a) or b == a - flights[a]) and (not flights.has(b) or a == b - flights[b])
		var seen := {from: true}
		var todo: Array[Vector2i] = [from]
		while not todo.is_empty():
			var c: Vector2i = todo.pop_back()
			for way in DIRS:
				if rect.has_point(c + way) and not seen.has(c + way) and passes.call(c, c + way):
					seen[c + way] = true
					todo.append(c + way)
		if seen.size() < rect.get_area():
			continue
		var room := Room.new()
		room.rect = rect
		room.kind = Kind.FLOODED
		rooms.append(room)
		_fill(room)
		for c: Vector2i in seen:
			for way: Vector2i in [Vector2i.RIGHT, Vector2i.DOWN]:
				if rect.has_point(c + way) and not passes.call(c, c + way):
					edges.erase(_edge(c, c + way))
		edges[_edge(base, from)] = true
		edges[_edge(other[0], other[1])] = true
		stairs = flights
		return true
	return false

## Every cell that can be walked to from here through cells that pass the test.
func _reach(from: Vector2i, allowed: Callable) -> Dictionary:
	var seen := {from: true}
	var todo: Array[Vector2i] = [from]
	while not todo.is_empty():
		var c: Vector2i = todo.pop_back()
		for n in ways(c):
			if not seen.has(n) and allowed.call(n):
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
			if other >= 0 and (rooms[other].kind in [Kind.CONTAINMENT, Kind.GENERATOR, Kind.SHAFT, Kind.OBSERVATION, Kind.FLOODED] or Kind.SECURITY in [rooms[index].kind, rooms[other].kind]):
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
			if in_office(cell_pos(c)) or in_office(cell_pos(n)) or taken.has(c) or taken.has(n) or Kind.FLOODED in [kind_at(c), kind_at(n)]:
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

## Squeeze some straight stretches of hallway down into service tunnels.
func _choose_tunnels() -> void:
	var straight := func(c: Vector2i, d: Vector2i) -> bool:
		if room_of.get(c, 0) >= 0 or taken.has(c) or c.y > GH - 9 or in_office(cell_pos(c)):
			return false
		var w := ways(c)
		return w.size() == 2 and w.has(c + d) and w.has(c - d) and not is_door(c, c + d) and not is_door(c, c - d) and room_of[c + d] < 0 and room_of[c - d] < 0
	var runs: Array[Array] = []
	for c in cells:
		for d: Vector2i in [Vector2i.RIGHT, Vector2i.DOWN]:
			if not straight.call(c, d) or straight.call(c - d, d):
				continue
			var run: Array[Vector2i] = [c]
			while run.size() < 3 and straight.call(run[-1] + d, d):
				run.append(run[-1] + d)
			runs.append([run, d])
	runs.shuffle()
	runs.sort_custom(func(a: Array, b: Array) -> bool: return a[0].size() > b[0].size())
	for run in runs.slice(0, Tuning.TUNNELS):
		for c: Vector2i in run[0]:
			tunnels[c] = run[1]
			taken[c] = true

func _build_astar() -> void:
	for c in cells:
		astar.add_point(cid(c), Vector2(c))
		astar_open.add_point(cid(c), Vector2(c))
	for c in cells:
		for d: Vector2i in [Vector2i.RIGHT, Vector2i.DOWN]:
			if room_of.has(c + d) and is_open(c, c + d):
				astar.connect_points(cid(c), cid(c + d))
				astar_open.connect_points(cid(c), cid(c + d))
		for n: Vector2i in diagonals.get(c, []):
			astar.connect_points(cid(c), cid(n))
			astar_open.connect_points(cid(c), cid(n))

# --- Geometry ---

func _build_geometry() -> void:
	var body := StaticBody3D.new()
	add_child(body)
	# Floor and ceiling in strips, with holes where a room goes deeper or higher.
	for y in GH:
		_strips(body, y, -0.1, floor_mat, func(c: Vector2i) -> bool: return is_catwalk(_space(c)) or _space(c) == Kind.FLOODED)
		_strips(body, y, WALL_H + 0.1, panel_mat, func(c: Vector2i) -> bool: return _space(c) == Kind.GENERATOR or c == breach)
	var open_air: Array[Vector2i] = []
	for c: Vector2i in voids:
		if _space(c) == Kind.SHAFT:
			open_air.append(c)
	for c: Vector2i in cells + open_air:
		if kind_at(c) == Kind.GENERATOR:
			continue # has a shell of its own
		for d in DIRS:
			var n := c + d
			var inside := room_of.has(n) or (voids.has(n) and _space(n) == Kind.SHAFT)
			if _space(c) == Kind.SHAFT and _space(n) == Kind.SHAFT and _room_at(c) == _room_at(n):
				continue # open air
			if inside and (d == Vector2i.LEFT or d == Vector2i.UP) and kind_at(n) != Kind.GENERATOR:
				continue # shared edges are built once
			if c == exit_cell and d == Vector2i.DOWN:
				continue
			var mat := _wall_look(c, n)
			# Reach round a corner, but never into the next wall along.
			var line := Vector2i(absi(d.y), absi(d.x))
			var before := 0.0 if _walled(c - line, n - line) else WALL_T / 2 - 0.006
			var after := 0.0 if _walled(c + line, n + line) else WALL_T / 2 - 0.006
			if windows.has(_edge(c, n)):
				_wall(body, c, d, (after - before) / 2, CELL + before + after, 0.0, SILL, mat)
				_wall(body, c, d, (after - before) / 2, CELL + before + after, LINTEL, WALL_H - LINTEL, mat)
			elif not room_of.has(n) or not room_of.has(c) or not is_open(c, n):
				_wall(body, c, d, (after - before) / 2, CELL + before + after, 0.0, WALL_H, mat)
			elif is_door(c, n):
				var jamb := (CELL - DOOR_W) / 2
				_wall(body, c, d, -(DOOR_W + jamb + before) / 2, jamb + before, 0.0, WALL_H, mat)
				_wall(body, c, d, (DOOR_W + jamb + after) / 2, jamb + after, 0.0, WALL_H, mat)
				_wall(body, c, d, 0.0, DOOR_W, DOOR_H, WALL_H - DOOR_H, mat)
				_door_frame(cell_pos(c) + Vector3(d.x, 0, d.y) * CELL / 2, d)
	_shafts()
	_basement()
	if not tutorial:
		_generator_hall()
	_exit_hatch()

## Kind of room around a cell, counting its open air. -1 hallway, -2 nothing.
func _space(c: Vector2i) -> int:
	if voids.has(c):
		return rooms[voids[c]].kind
	return kind_at(c) if room_of.has(c) else -2

func _room_at(c: Vector2i) -> int:
	return voids.get(c, room_of.get(c, -2))

## Is there a wall (or a doorway) between two neighbouring cells?
func _walled(c: Vector2i, n: Vector2i) -> bool:
	var within := func(x: Vector2i) -> bool: return _space(x) > -2 and _space(x) != Kind.GENERATOR
	if not within.call(c) and not within.call(n):
		return false
	if _space(c) == Kind.SHAFT and _space(n) == Kind.SHAFT and _room_at(c) == _room_at(n):
		return false
	return not (room_of.has(c) and room_of.has(n) and is_open(c, n) and not is_door(c, n))

func _wall_look(c: Vector2i, n: Vector2i) -> Material:
	var kinds := [_space(c), _space(n)]
	if kinds.has(Kind.COOLANT):
		return cold_mat
	for k: int in [Kind.SHAFT, Kind.PLANT, Kind.CONTAINMENT, Kind.OBSERVATION, Kind.FLOODED]:
		if kinds.has(k):
			return wall_mat
	return panel_mat

func _strips(body: Node3D, y: int, height: float, mat: Material, hole: Callable) -> void:
	var from := 0
	for x in GW + 1:
		if x < GW and not hole.call(Vector2i(x, y)):
			continue
		if x > from:
			_slab(body, from * CELL, x * CELL, y * CELL, (y + 1) * CELL, height, mat)
		from = x + 1

func _slab(body: Node3D, x0: float, x1: float, z0: float, z1: float, y: float, mat: Material) -> void:
	Props.box(body, Vector3((x0 + x1) / 2, y, (z0 + z1) / 2), Vector3(x1 - x0, 0.2, z1 - z0), mat)
	if y < 0.0:
		(body.get_child(-2) as MeshInstance3D).layers = Looks.FLOOR_LAYER

## A steel lining around a doorway.
func _door_frame(p: Vector3, d: Vector2i) -> void:
	for kind: String in ["frame", "lintel"]:
		var f := Furniture.make(kind)
		_shadowless(f) # the wall it lines throws the same one
		add_child(f)
		f.position = p
		f.rotation.y = PI / 2 if d.x != 0 else 0.0
	# The room's name, up the pier beside the door, on the hallway side
	for s: float in [-1.0, 1.0]:
		var out := Vector3(d.x, 0, d.y) * s
		var beyond := kind_at(cell_of(p - out))
		if kind_at(cell_of(p + out)) >= 0 or beyond < 0:
			continue
		var sign_on := Heavy.words(SIGNS[beyond], 0.2, Color(0.02, 0.02, 0.022), 0.35)
		add_child(sign_on)
		sign_on.position = p + out * 0.254 + out.cross(Vector3.UP) * 1.32 + Vector3.UP * 1.45
		sign_on.basis = Basis(Vector3.UP, atan2(out.x, out.z)) * Basis(Vector3.BACK, PI / 2)

func _shafts() -> void:
	grate_mat.shader = load("res://shaders/grate.gdshader")
	grate_mat.set_shader_parameter("noise_tex", Looks.noise())
	var body := StaticBody3D.new()
	add_child(body)
	for room in rooms:
		if room.kind != Kind.SHAFT:
			continue
		for x in room.rect.size.x:
			for y in room.rect.size.y:
				var c := room.rect.position + Vector2i(x, y)
				add_box(body, cell_pos(c) + Vector3.DOWN * (PIT + 0.1), Vector3(CELL, 0.2, CELL))
				for d in DIRS:
					if not room.rect.has_point(c + d):
						var out := Vector3(d.x, 0, d.y)
						add_box(body, cell_pos(c) + out * (CELL / 2) + Vector3.DOWN * (PIT / 2 + 0.1), out.cross(Vector3.UP).abs() * CELL + out.abs() * WALL_T + Vector3.UP * PIT)
	for c in cells:
		if is_catwalk(kind_at(c)):
			_catwalk(c)

## Below floor level in the flooded room: its floor, the feet of its walls, the
## steps, and the water.
func _basement() -> void:
	var body := StaticBody3D.new()
	add_child(body)
	var steps := _loose() # how high you stand on them is up to floor_at()
	for c in cells:
		if kind_at(c) != Kind.FLOODED:
			continue
		add_box(body, cell_pos(c) + Vector3.DOWN * (BASEMENT + 0.1), Vector3(CELL, 0.2, CELL))
		for d in DIRS:
			var same: bool = room_of.get(c + d, -1) == room_of[c]
			if same and (is_open(c, c + d) or d == Vector2i.LEFT or d == Vector2i.UP):
				continue
			_wall(body, c, d, 0.0, CELL + WALL_T - 0.012, -BASEMENT, BASEMENT - 0.004, wall_mat)
		if stairs.has(c):
			var up := Vector3(stairs[c].x, 0, stairs[c].y)
			var side := up.cross(Vector3.UP).abs()
			for i in 7: # the top one is the landing
				var from := 0.0 if i == 0 else 0.5 + (i - 1) * 3.2 / 6
				var to := 0.5 + i * 3.2 / 6
				var top := -BASEMENT * i / 6.0
				if top <= -BASEMENT:
					break
				Props.box(steps, cell_pos(c) + up * (CELL / 2 - (from + to) / 2) + Vector3.UP * (top - BASEMENT) / 2, side * (CELL - WALL_T) + up.abs() * (to - from) + Vector3.UP * (top + BASEMENT), wall_mat)
	for room in rooms:
		if room.kind != Kind.FLOODED:
			continue
		var m := MeshInstance3D.new()
		var plane := PlaneMesh.new()
		plane.size = Vector2(room.rect.size) * CELL - Vector2.ONE * WALL_T
		m.mesh = plane
		m.material_override = Looks.flood()
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		m.layers = Looks.FLOOR_LAYER
		add_child(m)
		m.position = Vector3(room.rect.position.x + room.rect.size.x / 2.0, 0, room.rect.position.y + room.rect.size.y / 2.0) * CELL + Vector3.UP * WATER

## One cell's worth of railed walkway, for paths leaving it at any angle.
func _catwalk(c: Vector2i) -> void:
	var k := Kit.new()
	var steel := Looks.paint(Color(0.50, 0.52, 0.54), 0.28, 0.85)
	var rail_mat := Looks.paint(Color(0.62, 0.46, 0.05), 0.45)
	var half := WALK_W / 2
	var paths := [] # [angle, direction, length]
	for n in ways(c):
		var v := cell_pos(n) - cell_pos(c)
		var length := v.length() / 2 - (WALL_T / 2 if room_of[n] != room_of[c] else 0.0)
		paths.append([atan2(v.z, v.x), v.normalized(), length])
	paths.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	for i in paths.size():
		var way: Vector3 = paths[i][1]
		var length: float = paths[i][2]
		var turn := Basis(Vector3.UP, -float(paths[i][0])) # local X runs along the path
		k.box(way * (length - half) / 2 + Vector3.DOWN * (0.045 + i * 0.003), Vector3(length + half, 0.05, WALK_W), grate_mat, true, turn, 0.0)
		for s: float in [-1.0, 1.0]: # beams under the edges
			k.box(way * length / 2 + turn * Vector3(0, -0.13, s * (half - 0.05)), Vector3(length, 0.14, 0.07), steel, false, turn)
		# Where this side meets the next path round, both railings turn the corner.
		var next: Array = paths[(i + 1) % paths.size()]
		var gap := fposmod(float(next[0]) - float(paths[i][0]), TAU)
		var start := -half if paths.size() == 1 else half / tan(gap / 2)
		_railing(k, rail_mat, turn, start, length, half)
		_railing(k, rail_mat, Basis(Vector3.UP, -float(next[0])), start, next[2], -half)
		if paths.size() == 1:
			_railing(k, rail_mat, Basis(Vector3.UP, -float(paths[i][0]) - PI / 2), -half, half, half)
	k.pipe(Vector3.DOWN * 0.1, Vector3.DOWN * PIT, 0.09, steel, true)
	var body := StaticBody3D.new()
	add_child(body)
	body.position = cell_pos(c)
	Kit.fit(body, k.mesh(), k.solids)

func _railing(k: Kit, mat: Material, turn: Basis, from: float, to: float, side: float) -> void:
	for y: float in [0.55, 1.05]:
		k.box(turn * Vector3((from + to) / 2, y, side), Vector3(to - from + 0.04, 0.045, 0.045), mat, true, turn)
	k.box(turn * Vector3((from + to) / 2, 0.06, side), Vector3(to - from, 0.12, 0.015), mat, false, turn, 0.0)
	for x: float in [from, to]:
		k.box(turn * Vector3(x, 0.52, side), Vector3(0.05, 1.08, 0.05), mat, true, turn)

func generator_room() -> Room:
	return rooms.filter(func(room: Room) -> bool: return room.kind == Kind.GENERATOR)[0]

## Three storeys high, shaped like a Y, with the machine standing in the fork.
func _generator_hall() -> void:
	var room := generator_room()
	var hall := StaticBody3D.new()
	add_child(hall)
	hall.position = Vector3((room.rect.position.x + 2.5) * CELL, 0, (room.rect.position.y + 2.5) * CELL)
	hall.rotation.y = -room.turn * PI / 2
	var e := 9.83
	# Corners of the shell, and where a doorway interrupts that side
	var outline := [Vector2(-4, e), Vector2(4, e), Vector2(4, 3.5), Vector2(e, -2.5), Vector2(e, -e), Vector2(3.4, -e), Vector2(-3.4, -e), Vector2(-e, -e), Vector2(-e, -2.5), Vector2(-4, 3.5)]
	var doors := {0: Vector2(0, e), 3: Vector2(e, -8), 7: Vector2(-e, -8)}
	for i in outline.size():
		var a: Vector2 = outline[i]
		var b: Vector2 = outline[(i + 1) % outline.size()]
		var way := (b - a).normalized()
		var turn := Basis(Vector3.UP, -way.angle())
		var pieces := [[0.0, a.distance_to(b), -PIT, ROOF]]
		if doors.has(i):
			var at: float = a.distance_to(doors[i])
			pieces = [[0.0, at - DOOR_W / 2, -PIT, ROOF], [at + DOOR_W / 2, a.distance_to(b), -PIT, ROOF], [at - DOOR_W / 2, at + DOOR_W / 2, -PIT, 0.0], [at - DOOR_W / 2, at + DOOR_W / 2, DOOR_H, ROOF]]
		for piece: Array in pieces:
			var mid: Vector2 = a + way * (piece[0] + piece[1]) / 2
			_turned_box(hall, Vector3(mid.x, (piece[2] + piece[3]) / 2, mid.y), Vector3(piece[1] - piece[0] + 0.12, piece[3] - piece[2], 0.3), turn, panel_mat if piece[3] > 0.0 else wall_mat)
		# Ribs up the walls
		var n := int(a.distance_to(b) / 2.6)
		for j in range(1, n):
			var q := a + way * a.distance_to(b) * j / n
			if not doors.has(i) or q.distance_to(doors[i]) > 1.4:
				_turned_box(hall, Vector3(q.x, 0.5, q.y), Vector3(0.35, ROOF + PIT, 0.8), turn, wall_mat)
	_turned_box(hall, Vector3(0, -PIT - 0.1, 0), Vector3(20, 0.2, 20), Basis(), wall_mat)
	_turned_box(hall, Vector3(0, ROOF + 0.1, 0), Vector3(20, 0.2, 20), Basis(), wall_mat)
	for i in 5: # roof beams
		_turned_box(hall, Vector3(0, ROOF - 0.35, -8.0 + i * 4.0), Vector3(20, 0.5, 0.3), Basis(), prop_mat)
	var machine := Furniture.make("generator")
	hall.add_child(machine)
	machine.add_to_group("generator")
	machine.position = Vector3(0, 0, -6.1)
	var number := Heavy.big("02", 0.85, Color(0.42, 0.40, 0.36), 0.6)
	machine.add_child(number)
	number.position = Vector3(0, 1.75, 3.035)
	var overhead := Kit.new() # a crane nobody will move again, and mains up both sides of the stem
	for z: float in [-0.55, 0.55]:
		overhead.box(Vector3(0, 6.2, 3.0 + z), Vector3(7.7, 0.55, 0.22), Heavy.steel(), false, Basis(), 0.02)
	overhead.box(Vector3(1.4, 6.6, 3.0), Vector3(1.3, 0.4, 1.5), Heavy.iron(), false, Basis(), 0.03)
	for x: float in [1.25, 1.55]:
		overhead.pipe(Vector3(x, 6.3, 3.0), Vector3(x, 4.1, 3.0), 0.025, Heavy.iron())
	overhead.box(Vector3(1.4, 3.95, 3.0), Vector3(0.5, 0.45, 0.22), Heavy.steel(), false, Basis(), 0.04)
	overhead.ring(Vector3(1.4, 3.55, 3.0), 0.2, 0.06, Heavy.iron(), Basis(Vector3.RIGHT, PI / 2), 16)
	for x: float in [-3.55, 3.55]:
		for i in 3:
			overhead.pipe(Vector3(x, -5.6, 4.6 + i * 0.5), Vector3(x, 6.9, 4.6 + i * 0.5), 0.14, Heavy.lagging() if i == 1 else Heavy.steel())
	var rig := StaticBody3D.new()
	hall.add_child(rig)
	var built := overhead.mesh()
	Kit.fit(rig, built, overhead.solids)
	Kit.scannable(rig, Kit.outline(built))
	machine.add_to_group("radar_contact") # its hum drowns out a heartbeat
	for at: Array in [[1.6, -2.0, 1.0], [-1.5, -6.0, 0.62]]:
		var hum := Sfx.loop_at("hum", machine, at[1], 30.0)
		hum.position.y = at[0]
		hum.pitch_scale = at[2]
		hum.play()

func _turned_box(body: Node3D, p: Vector3, size: Vector3, turn: Basis, mat: Material) -> void:
	Props.box(body, p, size, mat)
	for i: int in [-1, -2]:
		(body.get_child(i) as Node3D).basis = turn

## The way out: a slab of steel in a concrete bulkhead, and the world behind it.
func _exit_hatch() -> void:
	var e := cell_pos(exit_cell) + Vector3(0, 0, CELL / 2)
	outside = Outside.new()
	add_child(outside)
	outside.position = e
	outside.visible = false # nobody can see it until the hatch opens
	var parts := Outside.hatch(self, e)
	door = parts[0]
	hatch_wheel = parts[1]
	hatch_bolts = parts[2]

## Straight to open or shut, as the opening scene needs it.
func set_hatch(open: bool) -> void:
	outside.visible = open
	door.rotation.y = HATCH_OPEN if open else 0.0
	hatch_bolts.scale = Vector3(0.86, 0.86, 1.0) if open else Vector3.ONE

func exit_opening() -> AABB:
	return AABB(cell_pos(exit_cell) + Vector3(-2, 0, CELL / 2 - 0.7), Vector3(4, 3, 1.4))

## A stretch of wall on side `d` of a cell, shifted `along` the wall.
func _wall(body: Node3D, c: Vector2i, d: Vector2i, along: float, length: float, bottom: float, height: float, mat: Material) -> void:
	var out := Vector3(d.x, 0, d.y)
	var line := Vector3(absi(d.y), 0, absi(d.x))
	var p := cell_pos(c) + out * CELL / 2 + line * along + Vector3.UP * (bottom + height / 2)
	Props.box(body, p, line * length + out.abs() * WALL_T + Vector3.UP * height, mat)

func add_box(body: Node3D, pos: Vector3, box_size: Vector3) -> void:
	Props.box(body, pos, box_size, wall_mat)

## Service tunnels: barely wider than you are, lined with grubby padding.
func _build_tunnels() -> void:
	var lining := Looks.displaced({"tint": Color(0.42, 0.40, 0.34), "deep": Color(0.10, 0.09, 0.08), "amount": 0.05, "scale": 0.5, "quilt": 0.07, "shine": 0.75})
	var cable := Looks.paint(Color(0.055, 0.06, 0.065), 0.5)
	var body := StaticBody3D.new()
	add_child(body)
	var cables := _loose()
	for c: Vector2i in tunnels:
		var d: Vector2i = tunnels[c]
		var way := Vector3(d.x, 0, d.y)
		var side := way.cross(Vector3.UP)
		var p := cell_pos(c)
		var thick := CELL / 2 - TUNNEL_W / 2 - 0.1
		for s: float in [-1.0, 1.0]:
			Props.box(body, p + side * s * (CELL / 2 - thick / 2) + Vector3.UP * WALL_H / 2, side.abs() * thick + way.abs() * CELL + Vector3.UP * WALL_H, panel_mat)
			_skin(p + side * s * (TUNNEL_W / 2 + 0.08) + Vector3.UP * (TUNNEL_H + 0.1) / 2, -side * s, Vector2(CELL, TUNNEL_H + 0.1), lining)
			for i in 3:
				Props.box(cables, p + side * s * (TUNNEL_W / 2 - 0.05 - i * 0.045) + Vector3.UP * (TUNNEL_H - 0.02), way.abs() * CELL + (side.abs() + Vector3.UP) * 0.035, cable)
		Props.box(body, p + Vector3.UP * (WALL_H + TUNNEL_H + 0.1) / 2, side.abs() * CELL + way.abs() * CELL + Vector3.UP * (WALL_H - TUNNEL_H - 0.1), panel_mat)
		_skin(p + Vector3.UP * (TUNNEL_H + 0.08), Vector3.DOWN, Vector2(CELL, TUNNEL_W + 0.2) if d.x != 0 else Vector2(TUNNEL_W + 0.2, CELL), lining)
		for end: int in [-1, 1]:
			if not tunnels.has(c + d * end):
				var portal := Furniture.make("portal")
				add_child(portal)
				portal.position = p + way * end * (CELL / 2 + 0.02)
				portal.rotation.y = atan2(way.x * end, way.z * end)

## Things the lidar sees, but nobody can walk into.
func _loose() -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_layer = 16
	body.collision_mask = 0
	add_child(body)
	return body

## Let the lidar feel a displaced surface where the shader really puts it.
func _drape(arrays: Array, at: Transform3D, normals: PackedVector3Array, mat: ShaderMaterial) -> void:
	arrays[Mesh.ARRAY_VERTEX] = Looks.pushed(mat, at * (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array), normals)
	var bent := ArrayMesh.new()
	bent.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var c := CollisionShape3D.new()
	c.shape = bent.create_trimesh_shape()
	var body := _loose()
	body.add_to_group("skin")
	body.add_child(c)

## A finely divided sheet that a displacement shader can push about.
func _skin(p: Vector3, out: Vector3, size: Vector2, mat: Material) -> void:
	var m := MeshInstance3D.new()
	var sheet := PlaneMesh.new()
	sheet.size = size
	sheet.subdivide_width = int(size.x / 0.08)
	sheet.subdivide_depth = int(size.y / 0.08)
	sheet.orientation = PlaneMesh.FACE_Y if absf(out.y) > 0.5 else PlaneMesh.FACE_Z
	m.mesh = sheet
	m.material_override = mat
	m.extra_cull_margin = 0.3
	add_child(m)
	m.position = p
	if out.y < -0.5:
		m.rotation.x = PI
	elif absf(out.y) < 0.5:
		m.rotation.y = atan2(out.x, out.z)
	_drape(sheet.get_mesh_arrays(), m.transform, [out], mat)

# --- Contents ---

func wall_dirs(c: Vector2i) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	if is_catwalk(kind_at(c)):
		return out
	for d in DIRS:
		if c == exit_cell and d == Vector2i.DOWN:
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
func _mount(node: Node3D, c: Vector2i, height: float, side := 0.0, wall := -1, kind := "") -> void:
	var walls := wall_dirs(c)
	var d: Vector2i = walls[maxi(wall, 0)] if not walls.is_empty() else Vector2i.UP
	var out := Vector3(d.x, 0, d.y)
	used.get_or_add(c, []).append(d)
	depth[[c, d]] = maxf(depth.get([c, d], 0.0), Furniture.FLAT.get(kind, Heavy.FLAT.get(kind, 9.0)))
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
		if kind_at(c) in [Kind.SHAFT, Kind.CONTAINMENT, Kind.GENERATOR, Kind.COOLANT, Kind.OBSERVATION, Kind.FLOODED, Kind.ANECHOIC]:
			taken[c] = true
	var puzzles := HackUI.Kind.values()
	puzzles.shuffle()
	var avoid: Array[Vector2i] = [exit_cell]
	for i in randi_range(Tuning.PANELS_MIN, Tuning.PANELS_MAX):
		var c := _pick_cell(avoid, 6.0)
		avoid.append(c)
		var panel := Panel3D.new()
		panel.index = i
		panel.puzzle = puzzles[i]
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
	var offices := rooms.filter(func(room: Room) -> bool: return room.kind == Kind.SECURITY)
	for i in 3:
		_security_office(offices[i], i)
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
	boards.append(board)
	for i in range(1, spots.size()):
		_stand(["lockers", "cabinet", "screens", "cooler"].pick_random(), spots[i])
	_centre("desk", room.rect.position + Vector2i.ONE)
	_floor_strips(room, Color(0.12, 0.35, 1.0), Tuning.OFFICE_LIT, 0.9)

## Strips of light along the foot of the walls. In the offices most are dead.
## A single area light in view slows the whole picture down, so the coolant bay,
## which has plenty else to draw, gets `cheap` ones.
func _floor_strips(room: Room, color: Color, share: float, energy: float, cheap := false) -> void:
	var dead := StandardMaterial3D.new()
	dead.albedo_color = Color(0.05, 0.06, 0.07)
	var working := 0
	var glow := StandardMaterial3D.new()
	glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glow.albedo_color = color * 0.45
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
				var works := bits.size() == 1 and (working == 0 or randf() < share)
				for bit: Array in bits:
					Props.mesh(self, foot + line * bit[0], line * bit[1] + out.abs() * 0.03 + Vector3.UP * 0.04, glow if works else dead).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				if not works:
					continue
				working += 1
				if cheap: # shines straight out from the wall, and has no reflection to give it away
					var fan := SpotLight3D.new()
					fan.light_color = color
					fan.light_energy = energy
					fan.light_specular = 0.0
					fan.spot_range = STRIP_REACH
					fan.spot_angle = 80.0
					fan.spot_angle_attenuation = 0.4
					fan.distance_fade_enabled = true
					fan.distance_fade_begin = 22.0
					fan.distance_fade_length = 6.0
					add_child(fan)
					fan.position = foot - out * 0.03
					fan.basis = Basis.looking_at(-out)
					continue
				# A lamp shaped like the strip, shining only away from its wall. (A
				# round one made an egg on the floor.) Shadows this close to a wall
				# let light round its back, so where the strip meets a side wall the
				# lamp stops short by as far as it reaches: it cannot leak at all.
				var from := -(CELL - WALL_T) / 2
				var to := -from
				if not room.rect.has_point(c - Vector2i(absi(d.y), absi(d.x))):
					from += STRIP_REACH
				if not room.rect.has_point(c + Vector2i(absi(d.y), absi(d.x))):
					to -= STRIP_REACH
				var l := AreaLight3D.new()
				l.light_color = color
				l.light_energy = energy
				l.area_size = Vector2(to - from, 0.04)
				l.area_range = STRIP_REACH
				l.area_attenuation = 0.8
				l.shadow_enabled = true
				l.distance_fade_enabled = true
				l.distance_fade_begin = 14.0
				l.distance_fade_length = 5.0
				l.distance_fade_shadow = 40.0
				add_child(l)
				l.position = foot - out * 0.03 + line * (from + to) / 2
				l.basis = Basis.looking_at(-out)

## The point where four cells meet. Nothing walks through it, so furniture and
## pillars there never block a route.
func _corner_pos(c: Vector2i) -> Vector3:
	return Vector3(c.x * CELL, 0, c.y * CELL)

## Something with its back to a wall of this cell.
func _stand(kind: String, c: Vector2i, wall := 0, variant := 0) -> void:
	var node := Furniture.make(kind, variant)
	_mount(node, c, 0.0, 0.0, wall, kind)
	node.position -= node.basis.z * 0.12 # right up against it

## Something free-standing, where four cells meet.
func _centre(kind: String, c: Vector2i, variant := 0) -> StaticBody3D:
	var node := Furniture.make(kind, variant)
	add_child(node)
	node.position = _corner_pos(c)
	node.rotation.y = (randi() % 4) * PI / 2
	return node

func _furnish() -> void:
	var by_wall := {
		Kind.LAB: ["bench", "bench", "bench", "cabinet", "trolley", "gas", "screens"],
		Kind.STORAGE: ["shelves", "shelves", "shelves", "lockers", "gas"],
		Kind.SERVERS: ["rack"],
		Kind.PLANT: ["vessel", "vessel", "gas", "pipes", "fusebox"],
		Kind.LOBBY: ["seats", "seats", "cooler", "screens", "bin", "lockers", "window"],
	}
	var in_middle := {Kind.LAB: "island", Kind.STORAGE: "pallet", Kind.SERVERS: "rack_row", Kind.PLANT: "pump", Kind.LOBBY: "counter"}
	for room in rooms:
		if not by_wall.has(room.kind):
			continue
		for x in room.rect.size.x:
			for y in room.rect.size.y:
				var c := room.rect.position + Vector2i(x, y)
				if x > 0 and y > 0 and randf() < 0.85:
					_centre("column" if randf() < 0.2 else in_middle[room.kind], c, randi() % 3)
				var walls := wall_dirs(c)
				for i in walls.size(): # corners get something on both sides
					if used.has(c) and used[c].has(walls[i]) or randf() < (0.05 if i == 0 else 0.25):
						continue
					_stand(by_wall[room.kind].pick_random(), c, i, randi() % 3)

## Hallway walls are never just flat: ribs, bays, ducts, pipes, black windows,
## and the odd thing left standing. The middle of a hall always stays clear.
func _dress_halls() -> void:
	var looks := ["rib", "rib", "rib", "rib", "slab", "tray", "tray", "tray", "unit", "unit", "scar", "scar", "pilaster", "pilaster", "niche", "niche", "ducts", "ducts", "pipes", "pipes", "window", "window", "handrail", "handrail", "fusebox", "seats", "gurney", "trolley", "extinguisher", "cooler", "bin"]
	for c in cells:
		if room_of[c] >= 0 or tunnels.has(c) or airlocks.any(func(a: Array) -> bool: return a[0] == c):
			continue
		var walls := wall_dirs(c)
		for i in walls.size():
			if used.has(c) and used[c].has(walls[i]):
				continue
			# Plain near the exit, where you start blind
			var kind: String = ["handrail", "handrail", "slab"].pick_random() if c.y > GH - 8 else looks.pick_random()
			_stand(kind, c, i, randi() % 2)
			if kind == "slab":
				_sector(c, walls[i])
		if c.y < GH - 4 and randf() < 0.07: # somebody was dragged away
			_flat(cell_pos(c) + Vector3(randf_range(-0.5, 0.5), 0.004, randf_range(-0.5, 0.5)), 1.0, Heavy.smear(), false)
			var ran: Vector2i = ways(c).pick_random() - c
			var mark := get_child(-1) as Node3D
			mark.rotation.y = atan2(ran.x, ran.y) + randf_range(-0.2, 0.2)
			mark.scale = Vector3(0.6, 1, 1.9)
	for c in cells: # ceiling lamps, long dead
		if not tunnels.has(c) and not is_catwalk(kind_at(c)) and kind_at(c) not in [Kind.CONTAINMENT, Kind.ANECHOIC]:
			# Most still hang straight. Near the exit they all do.
			var lamp := Furniture.make("ceiling" if c.y > GH - 4 or randf() < 0.6 else ["lamp_down", "lamp_gone"].pick_random())
			_shadowless(lamp) # flat against the ceiling: nothing is lit from above it
			add_child(lamp)
			lamp.position = cell_pos(c)
			lamp.rotation.y = PI / 2 if (c.x + c.y) % 2 else 0.0

## Shadows are what the red lights cost most. Small and hidden things go without.
func _shadowless(piece: Node3D) -> void:
	(piece.get_child(0) as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

## Which part of the building this is, taller than you are.
func _sector(c: Vector2i, d: Vector2i) -> void:
	var out := Vector3(d.x, 0, d.y)
	var name_of := "%s%d" % ["ABCE"[mini(3, c.x / 7)], c.y / 7 + 1]
	for line: Array in [[name_of, 1.25, 1.62], ["SECTOR", 0.17, 2.55], ["NO UNACCOMPANIED STAFF", 0.09, 0.72]]:
		var w := Heavy.words(line[0], line[1]) if line[1] < 1.0 else Heavy.big(line[0], line[1])
		add_child(w)
		w.position = cell_pos(c) + out * (CELL / 2 - WALL_T / 2 - 0.125) + Vector3.UP * line[2]
		w.rotation.y = atan2(-out.x, -out.z)

## Liquid nitrogen: tanks in concrete cradles, frozen valves, pipes across the
## roof, and freezing mist to the knee.
func _dress_coolant() -> void:
	for room in rooms:
		if room.kind != Kind.COOLANT:
			continue
		_floor_strips(room, Color(0.0, 0.85, 1.0), 0.4, 2.0, true)
		_coolant_mains(room)
		for x in range(1, room.rect.size.x):
			for y in range(1, room.rect.size.y):
				var o := room.rect.position + Vector2i(x, y)
				_centre("cryo", o, randi() % 3)
				if (x + y) % 2: # a leak lit from below; the others are dark
					continue
				var under := OmniLight3D.new()
				under.light_color = Color(0.05, 0.8, 1.0)
				under.light_energy = 1.3
				under.light_volumetric_fog_energy = 0.35
				under.omni_range = 3.0 # it casts no shadows, so it must not reach the walls
				under.light_specular = 0.0
				under.distance_fade_enabled = true
				under.distance_fade_begin = 24.0
				add_child(under)
				under.position = _corner_pos(o) + Vector3(0.95, 0.22, 0.95)
				var jet := FogVolume.new() # vapour rolling off a valve
				jet.shape = RenderingServer.FOG_VOLUME_SHAPE_CONE
				jet.size = Vector3(0.6, 1.3, 0.6)
				var steam := FogMaterial.new()
				steam.density = 0.9
				steam.albedo = Color(0.8, 0.94, 1.0)
				steam.edge_fade = 0.8
				jet.material = steam
				add_child(jet)
				jet.position = _corner_pos(o) + Vector3(0.6, 1.5, 0.6)
		for x in room.rect.size.x:
			for y in room.rect.size.y:
				var c := room.rect.position + Vector2i(x, y)
				for i in wall_dirs(c).size():
					if randf() < 0.7:
						_stand(["gas", "unit", "tray", "rib"].pick_random(), c, i)
		var middle := (cell_pos(room.rect.position) + cell_pos(room.rect.end - Vector2i.ONE)) / 2
		# Short of the walls: fog is drawn in blocks thicker than a wall, so lit mist
		# right against one glows through it.
		var size := Vector3(room.rect.size.x * CELL - 2.0, 1.3, room.rect.size.y * CELL - 2.0)
		var fog := FogVolume.new()
		fog.shape = RenderingServer.FOG_VOLUME_SHAPE_BOX
		fog.size = size
		var mist := FogMaterial.new()
		mist.density = 1.1
		mist.albedo = Color(0.75, 0.92, 1.0)
		mist.height_falloff = 1.6
		mist.edge_fade = 0.25
		fog.material = mist
		add_child(fog)
		fog.position = middle + Vector3.UP * 0.55
		var cloud := StaticBody3D.new() # lidar beams die in it, as in smoke
		cloud.collision_layer = 8
		cloud.collision_mask = 0
		var shape := CollisionShape3D.new()
		var low := BoxShape3D.new()
		low.size = Vector3(size.x, 0.75, size.z)
		shape.shape = low
		cloud.add_child(shape)
		add_child(cloud)
		cloud.position = middle + Vector3.UP * 0.375
		cloud.add_to_group("mist")
		Sfx.loop_at("hiss", cloud, -12.0, 14.0).play()

## Everything in the coolant bay that runs from one end to the other: roof beams
## with a hoist, the mains under them, and drains in the floor.
func _coolant_mains(room: Room) -> void:
	var k := Kit.new()
	var lo := Vector3(room.rect.position.x, 0, room.rect.position.y) * CELL + Vector3(1, 0, 1) * WALL_T / 2
	var hi := Vector3(room.rect.end.x, 0, room.rect.end.y) * CELL - Vector3(1, 0, 1) * WALL_T / 2
	var middle := (lo.z + hi.z) / 2
	for x in range(1, room.rect.size.x):
		var at := (room.rect.position.x + x) * CELL
		for y: float in [2.66, 2.94]:
			k.box(Vector3(at + 0.55, y, middle), Vector3(0.26, 0.05, hi.z - lo.z), Heavy.iron(), false, Basis(), 0.0)
		k.box(Vector3(at + 0.55, 2.8, middle), Vector3(0.05, 0.28, hi.z - lo.z), Heavy.iron(), false, Basis(), 0.0)
		for s: float in [-0.17, 0.17]:
			k.box(Vector3(at + s, 0.006, middle), Vector3(0.05, 0.02, hi.z - lo.z), Heavy.steel(), false, Basis(), 0.0)
		for i in int((hi.z - lo.z) / 0.25) - 1:
			k.box(Vector3(at, 0.004, lo.z + 0.25 + i * 0.25), Vector3(0.3, 0.014, 0.05), Heavy.iron(), false, Basis(), 0.0)
		var hook := Vector3(at + 0.55, 0, lo.z + randf_range(1.2, 2.4)) # left where it was
		k.box(hook + Vector3.UP * 2.5, Vector3(0.3, 0.26, 0.42), Heavy.steel(), false, Basis(), 0.03)
		k.pipe(hook + Vector3.UP * 2.4, hook + Vector3.UP * 1.95, 0.018, Heavy.iron())
		k.ring(hook + Vector3.UP * 1.88, 0.08, 0.02, Heavy.iron(), Basis(Vector3.RIGHT, PI / 2), 14)
	for y in range(1, room.rect.size.y):
		var at := (room.rect.position.y + y) * CELL
		for i in 3: # two lagged, and one frozen
			var a := Vector3(lo.x, 2.60 + i * 0.02, at + (i - 1) * 0.30)
			var b := Vector3(hi.x, a.y, a.z)
			var r: float = [0.12, 0.14, 0.09][i]
			k.pipe(a, b, r, Heavy.cold() if i == 1 else Heavy.lagging())
			for j in int((b.x - a.x) / 2.0):
				k.cyl(Vector3(a.x + 1.0 + j * 2.0 + i * 0.2, a.y, a.z), r + 0.05, 0.06, Heavy.iron(), false, Heavy.SIDE, -1.0, 14)
	_put(k, Vector3.ZERO)

## What floats, what drips, and the reason to go in: batteries on high shelves.
func _dress_flood() -> void:
	for room in rooms:
		if room.kind != Kind.FLOODED:
			continue
		var deep := cells.filter(func(c: Vector2i) -> bool: return rooms.find(room) == room_of[c] and not stairs.has(c))
		deep.shuffle()
		var dry := 0
		for c: Vector2i in deep:
			var walls := wall_dirs(c)
			if walls.is_empty():
				continue
			if dry < Tuning.FLOOD_BATTERIES:
				dry += 1
				var b := Battery.new()
				b.index = batteries.size()
				_mount(b, c, 0.12)
				batteries.append(b)
				var shelf := Kit.new()
				shelf.box(Vector3.ZERO, Vector3(0.6, 0.03, 0.6), prop_mat, false, b.basis)
				_put(shelf, Vector3(b.position.x, -0.015, b.position.z))
			for i in walls.size():
				if not used.get(c, []).has(walls[i]) and randf() < 0.7:
					_stand("pipes", c, i, randi() % 2)
		for x in range(1, room.rect.size.x):
			for y in range(1, room.rect.size.y):
				var o := room.rect.position + Vector2i(x, y)
				if [o, o - Vector2i.ONE, o + Vector2i.LEFT, o + Vector2i.UP].any(func(c: Vector2i) -> bool: return stairs.has(c)) or randf() < 0.2:
					continue
				var k := Kit.new()
				if randf() < 0.5: # drums, bobbing on their sides
					for i in 2:
						var turn := Basis(Vector3.UP, randf() * TAU) * Basis(Vector3.RIGHT, PI / 2 + randf_range(-0.15, 0.15))
						k.cyl(Vector3((i - 0.5) * 0.62, WATER + 0.05 + i * 0.03, 0), 0.27, 0.85, Looks.paint([Color(0.05, 0.27, 0.34), Color(0.62, 0.24, 0.04)][i], 0.45), false, turn, -1.0, 20)
				else:
					k.box(Vector3(0, WATER + 0.08, 0), Vector3(0.95, 0.6, 0.8), prop_mat, false, Basis.from_euler(Vector3(randf_range(-0.25, 0.25), randf() * TAU, randf_range(-0.25, 0.25))), 0.03)
				k.solid_box(Vector3(0, -0.6, 0), Vector3(1.0, 1.2, 1.0))
				_put(k, _corner_pos(o))
		var drip := Sfx.loop_at("spray", self, -22.0, 9.0)
		drip.position = cell_pos(deep[0]) + Vector3.UP * 2.0
		drip.play()

## Foam wedges on every wall, and a chair that somebody was made to sit in.
func _dress_anechoic() -> void:
	var foam := Looks.paint(Color(0.06, 0.063, 0.07), 0.95)
	for i in rooms.size():
		var room := rooms[i]
		if room.kind != Kind.ANECHOIC:
			continue
		var above := _loose()
		for c in cells:
			if room_of[c] != i:
				continue
			for w in wall_dirs(c).size():
				_stand("wedges", c, w)
			for n in ways(c): # plain foam round the doorways
				if not is_door(c, n):
					continue
				var out := Vector3(n.x - c.x, 0, n.y - c.y)
				var line := out.cross(Vector3.UP)
				var face := cell_pos(c) + out * (CELL / 2 - WALL_T / 2 - 0.03)
				for s: float in [-1.0, 1.0]:
					Props.box(above, face + line * s * 1.56 + Vector3.UP * WALL_H / 2, line.abs() * 0.88 + out.abs() * 0.05 + Vector3.UP * WALL_H, foam)
				Props.box(above, face + Vector3.UP * (WALL_H + DOOR_H + 0.12) / 2, line.abs() * 2.3 + out.abs() * 0.05 + Vector3.UP * (WALL_H - DOOR_H - 0.12), foam)
		var size := Vector2(room.rect.size) * CELL
		Props.box(above, Vector3(room.rect.position.x * CELL + size.x / 2, 0.002, room.rect.position.y * CELL + size.y / 2), Vector3(size.x - WALL_T, 0.01, size.y - WALL_T), Looks.metal(Color(0.09, 0.09, 0.095)))
		Props.box(above, Vector3(room.rect.position.x * CELL + size.x / 2, WALL_H - 0.02, room.rect.position.y * CELL + size.y / 2), Vector3(size.x - WALL_T, 0.03, size.y - WALL_T), foam)
		_centre("subject", room.rect.position + Vector2i.ONE)

## A finished kit of parts, standing at p. The lidar sees every piece of it.
func _put(k: Kit, p: Vector3) -> void:
	var built := k.mesh()
	var body := StaticBody3D.new()
	add_child(body)
	body.position = p
	Kit.fit(body, built, k.solids)
	Kit.scannable(body, Kit.outline(built))

func _any_turn() -> Basis:
	return Basis.from_euler(Vector3(randf_range(-0.6, 0.6), randf() * TAU, randf_range(-0.6, 0.6)))

## Lumps of concrete heaped up around a point, biggest at the bottom.
func _rubble(k: Kit, at: Vector3, spread: float, pieces: int) -> void:
	var mats: Array[Material] = [wall_mat, wall_mat, panel_mat]
	for i in pieces:
		var far := spread * sqrt(randf())
		var a := randf() * TAU
		var size := Vector3(randf_range(0.5, 1.0), randf_range(0.25, 0.6), randf_range(0.4, 0.9)) * lerpf(0.75, 0.16, float(i) / pieces)
		var y := maxf(0.0, 0.42 * (1.0 - far / spread)) + size.y * 0.3
		k.box(at + Vector3(cos(a) * far, y, sin(a) * far), size, mats.pick_random(), false, _any_turn(), 0.03)
	k.solid_box(at + Vector3.UP * 0.25, Vector3(spread * 1.2, 0.5, spread * 1.2))

## A slack line of wire through some points.
func _wire(k: Kit, points: Array[Vector3], thick: float, mat: Material) -> void:
	for i in points.size() - 1:
		k.pipe(points[i], points[i + 1], thick, mat)

func _hanging_wire(k: Kit, top: Vector3, long: float, mat: Material) -> void:
	var points: Array[Vector3] = [top]
	var lean := Vector3(randf_range(-0.12, 0.12), 0, randf_range(-0.12, 0.12))
	for i in 4:
		points.append(top + Vector3.DOWN * long * (i + 1) / 4.0 + lean * (i + 1) * 0.5 * (1.0 if i < 3 else 0.3))
	_wire(k, points, randf_range(0.009, 0.02), mat)

## What it broke out of. Everything solid stays by the walls and near the corners
## where four cells meet, so the ways through the middle of each cell stay clear.
func _dress_lair() -> void:
	var p := cell_pos(lair)
	var steel := Looks.paint(Color(0.50, 0.52, 0.54), 0.28, 0.85)
	var black := Looks.paint(Color(0.02, 0.02, 0.022), 0.6)
	var stain := Looks.paint(Color(0.015, 0.012, 0.012), 0.15)
	_burst_cage(p, black)
	_breach(black)
	_battered_walls(stain)
	_deck(steel)
	# The slab it was strapped to, with the tracker left lying on it
	var k := Kit.new()
	var slab := Vector3(-1.25, 0, -1.3)
	k.box(slab + Vector3(0, 0.33, 0), Vector3(0.9, 0.66, 0.7), wall_mat, true, Basis(), 0.04)
	k.box(slab + Vector3(0, 0.68, 0), Vector3(1.1, 0.10, 0.9), steel, true, Basis(), 0.02)
	for x: float in [-0.35, 0.36]: # straps, bitten through
		k.box(slab + Vector3(x, 0.735, 0.22), Vector3(0.08, 0.012, 0.44), black)
		k.box(slab + Vector3(x, 0.52, 0.462), Vector3(0.08, 0.42, 0.012), black, false, Basis(Vector3.BACK, 0.12 * signf(x)))
	tracker_spot = p + slab + Vector3(0.05, 0.75, 0.1)
	for i in 16: # black fluid, and grit everywhere
		var middle := Vector3(randf_range(-5.2, 5.2), 0.004 + i * 0.0003, randf_range(-5.2, 5.2))
		var size := randf_range(0.15, 0.55)
		var rim: Array[Vector3] = []
		for n in 14:
			rim.append(middle + Vector3(cos(n * TAU / 14), 0, sin(n * TAU / 14)) * size * randf_range(0.65, 1.25))
		for n in 14:
			k.shard(middle, rim[n], rim[(n + 1) % 14], stain)
	for i in 70:
		k.box(Vector3(randf_range(-5.6, 5.6), 0.015, randf_range(-5.6, 5.6)), Vector3.ONE * randf_range(0.03, 0.10), wall_mat, false, _any_turn(), 0.01)
	for i in 5: # dead lamps, half torn out of the ceiling
		var at := Vector3(randi_range(-1, 1) * 4.0, WALL_H, randi_range(-1, 1) * 4.0) + Vector3(randf_range(-0.6, 0.6), 0, randf_range(-0.6, 0.6))
		if cell_of(p + at) == breach:
			continue
		var tilt := Basis.from_euler(Vector3(randf_range(-0.25, 0.25), randf() * TAU, randf_range(0.2, 0.45)))
		k.box(at + Vector3.DOWN * 0.42, Vector3(1.3, 0.05, 0.42), steel, false, tilt)
		_wire(k, [at, at + Vector3.DOWN * 0.42 + tilt * Vector3(0.55, 0, 0)], 0.012, black)
		_wire(k, [at + tilt * Vector3(-0.6, 0, 0) * Vector3(1, 0, 1), at + Vector3.DOWN * 0.42 + tilt * Vector3(-0.6, 0, 0)], 0.012, black)
	_put(k, p)

## Four posts, one of them torn loose, with the bars forced outwards from inside.
func _burst_cage(p: Vector3, black: Material) -> void:
	var k := Kit.new()
	var torn := randi() % 4
	var drooping := randi() % 4
	for i in 4:
		var corner := Vector3(2.0 if i % 2 else -2.0, 0, 2.0 if i / 2 else -2.0)
		if i == torn: # a stump, and the rest swinging from the head rail
			k.box(corner + Vector3(0, 0.3, 0), Vector3(0.22, 0.6, 0.22), pipe_mat, true)
			var foot := corner * 1.42 + Vector3.UP * 0.55
			var head := corner + Vector3.UP * 2.75
			k.box((foot + head) / 2, Vector3(0.2, foot.distance_to(head), 0.2), pipe_mat, true, Basis(Quaternion(Vector3.UP, (head - foot).normalized())))
		else:
			k.box(corner + Vector3(0, 1.5, 0), Vector3(0.22, 3.0, 0.22), pipe_mat, true)
		var out: Vector3 = [Vector3.RIGHT, Vector3.LEFT, Vector3.BACK, Vector3.FORWARD][i]
		var side := out.cross(Vector3.UP)
		var from := out * 2.0 - side * 2.0 + Vector3.UP * 2.75
		var to := out * 2.0 + side * 2.0 + Vector3.UP * (2.2 if i == drooping else 2.75)
		k.box((from + to) / 2, Vector3(from.distance_to(to), 0.13, 0.13), pipe_mat, false, _frame_along(side, to - from))
		for n in 13:
			var at := -1.68 + n * 0.28
			var top := from.lerp(to, (at + 2.0) / 4.0)
			var base := out * 2.0 + side * at
			var bend := out * randf_range(0.15, 0.5) + side * signf(at) * randf_range(0.05, 0.25)
			if absf(at) < 1.0: # ripped away here: short ends above, stubs in the floor
				var long := randf_range(0.15, 0.5)
				k.pipe(top, top + Vector3.DOWN * long + bend * 0.5, 0.024, pipe_mat)
				if absf(at) > 0.8:
					k.pipe(base, base + Vector3.UP * randf_range(0.05, 0.2) + bend * 0.15, 0.024, pipe_mat)
				continue
			var knee := base + Vector3.UP * randf_range(0.5, 1.3)
			k.pipe(base, knee, 0.024, pipe_mat)
			if randf() < 0.45: # snapped, and folded outwards
				k.pipe(knee, knee + bend * 0.9 + Vector3.UP * randf_range(0.3, 0.7), 0.024, pipe_mat)
			else:
				var belly := knee.lerp(top, 0.4) + bend * 0.7
				k.pipe(knee, belly, 0.024, pipe_mat)
				k.pipe(belly, top, 0.024, pipe_mat)
		for s: float in [-1.4, 1.4]: # what is left still stops you
			k.solid_box(out * 2.0 + side * s + Vector3.UP * 1.4, Vector3(0.7, 2.8, 0.06), _frame_along(side, side))
	for i in 7: # chains still hanging from the ceiling
		var a := i * TAU / 7 + PI / 12
		k.box(Vector3(cos(a) * 1.3, WALL_H - 0.4 - i % 3 * 0.12, sin(a) * 1.3), Vector3(0.035, 0.8 + i % 3 * 0.24, 0.035), black, false, Basis(), 0.0)
	_put(k, p)

## Axes with X along `way`, for a beam that runs level or nearly so.
func _frame_along(side: Vector3, way: Vector3) -> Basis:
	var x := way.normalized()
	var z := side.cross(Vector3.UP).normalized()
	return Basis(x, z.cross(x), z)

## A corner of the ceiling is down: a black hole above, and the heap below.
func _breach(black: Material) -> void:
	var c := cell_pos(breach)
	var body := StaticBody3D.new()
	add_child(body)
	var up := WALL_H + 0.75
	for d in DIRS: # the space above the ceiling
		var out := Vector3(d.x, 0, d.y)
		Props.box(body, c + out * CELL / 2 + Vector3.UP * up, out.cross(Vector3.UP).abs() * CELL + out.abs() * 0.1 + Vector3.UP * 1.5, wall_mat)
	Props.box(body, c + Vector3.UP * (WALL_H + 1.5), Vector3(CELL, 0.1, CELL), wall_mat)
	var k := Kit.new()
	for d in DIRS: # what still hangs on round the edge, broken off unevenly
		var out := Vector3(d.x, 0, d.y)
		var side := out.cross(Vector3.UP)
		for i in 5:
			var long := randf_range(0.35, 1.0)
			var at := out * (CELL / 2 - long / 2) + side * (-1.6 + i * 0.8)
			k.box(at + Vector3.UP * (WALL_H + 0.1), Vector3(0.84, 0.19, long), wall_mat, false, Basis(side, Vector3.UP, -out), 0.03)
			if randf() < 0.7: # bent reinforcement
				var end := at - out * long / 2 + Vector3.UP * (WALL_H + 0.08)
				k.pipe(end, end - out * 0.25 + Vector3.DOWN * randf_range(0.05, 0.3), 0.01, pipe_mat)
	for i in 3: # pipes and ducts up in the dark
		k.pipe(Vector3(-2, WALL_H + 0.7 + i * 0.2, -1.1 + i * 0.8), Vector3(2, WALL_H + 0.7 + i * 0.2, -0.9 + i * 0.8), 0.07, pipe_mat)
	for i in 9:
		var a := randf() * TAU
		_hanging_wire(k, Vector3(cos(a) * 1.3, WALL_H + 0.6, sin(a) * 1.3), randf_range(0.8, 1.5), black)
	# The biggest pieces slid into the far corner; the rest lies towards the cage.
	var far := Vector3(signf(c.x - cell_pos(lair).x), 0, signf(c.z - cell_pos(lair).z))
	var foot := far * 1.02
	var head := far * 1.62 + Vector3.UP * 2.0
	var yaw := Basis(Vector3.UP, atan2(far.x, far.z))
	var lean := atan2(head.distance_to(Vector3(foot.x, 2.0, foot.z)), 2.0)
	k.box((foot + head) / 2, Vector3(1.1, 2.2, 0.2), wall_mat, true, yaw * Basis(Vector3.RIGHT, lean), 0.03)
	k.box((foot + head) / 2 + far * 0.1 + Vector3.UP * 0.35, Vector3(0.7, 2.0, 0.12), panel_mat, false, yaw * Basis(Vector3.BACK, 0.3) * Basis(Vector3.RIGHT, lean + 0.12), 0.02)
	_rubble(k, far * 1.45, 0.5, 16)
	_rubble(k, far * -1.55, 0.55, 22)
	for i in 6:
		var from := far * -1.5 + Vector3(randf_range(-0.4, 0.4), 0.3, randf_range(-0.4, 0.4))
		k.pipe(from, from + Vector3(randf_range(-0.35, 0.35), randf_range(0.3, 0.8), randf_range(-0.35, 0.35)), 0.012, pipe_mat)
	_put(k, c)

## Walls beaten out of shape from the inside, clawed, and coming apart; and the
## things that were thrown at them.
func _battered_walls(stain: Material) -> void:
	var battered := Looks.displaced({"tint": Color(0.34, 0.33, 0.31), "deep": Color(0.17, 0.155, 0.145), "amount": 0.24, "scale": 0.10, "shine": 0.9})
	var body := StaticBody3D.new() # keeps you from putting your head through them
	body.set_meta("stand_in", true)
	add_child(body)
	var k := Kit.new()
	var free: Array[Array] = []
	for x in 3:
		for y in 3:
			var c := lair + Vector2i(x - 1, y - 1)
			for d in wall_dirs(c):
				if windows.has(_edge(c, c + d)):
					used.get_or_add(c, []).append(d)
					depth[[c, d]] = 9.0
					continue
				depth[[c, d]] = 0.4
				if c != breach:
					free.append([c, d])
				var out := Vector3(d.x, 0, d.y)
				var side := out.cross(Vector3.UP)
				var flat := cell_pos(c) + out * (CELL / 2 - WALL_T / 2 - 0.19)
				_skin(flat + Vector3.UP * WALL_H / 2, -out, Vector2(CELL, WALL_H), battered)
				var c_box := CollisionShape3D.new()
				var box := BoxShape3D.new()
				box.size = side.abs() * CELL + out.abs() * 0.2 + Vector3.UP * WALL_H
				c_box.shape = box
				body.add_child(c_box)
				c_box.position = cell_pos(c) + out * (CELL / 2 - WALL_T / 2 - 0.1) + Vector3.UP * WALL_H / 2
				for set_of in randi_range(1, 2): # four claws at a time
					var from := side * randf_range(-1.4, 1.0) + Vector3.UP * randf_range(1.2, 2.5)
					var slant := side * randf_range(-0.5, 0.5)
					var long := randf_range(0.6, 1.1)
					for claw in 4:
						var line: PackedVector3Array = []
						for i in 7:
							line.append(flat + from + side * claw * 0.085 + (slant + Vector3.DOWN) * long * (i / 6.0 + claw % 2 * 0.06))
						line = Looks.pushed(battered, line, [-out])
						for i in 6:
							var way := line[i + 1] - line[i]
							k.box((line[i] + line[i + 1]) / 2, Vector3(0.022, way.length() + 0.01, 0.014), stain, false, Basis(Quaternion(Vector3.UP, way.normalized())), 0.0)
	free.shuffle()
	for i in free.size():
		var c: Vector2i = free[i][0]
		var out := Vector3(free[i][1].x, 0, free[i][1].y)
		var side := out.cross(Vector3.UP)
		var wall := cell_pos(c) + out * (CELL / 2 - WALL_T / 2 - 0.3)
		var turn := Basis(Vector3.UP, atan2(-out.x, -out.z)) # local Z points into the room
		if i < 3: # thrown down against the wall
			var thing := Furniture.make(["cabinet", "gurney", "trolley"][i])
			add_child(thing)
			thing.basis = turn * Basis(Vector3.BACK, PI / 2)
			thing.position = wall + Vector3.UP * [0.6, 0.95, 0.48][i] + side * 0.4
			if i == 1: # on its side, wheels to the room
				thing.basis = turn * Basis(Vector3.UP, 0.1) * Basis(Vector3.RIGHT, -PI / 2)
				thing.position = wall + Vector3.UP * 0.76 - out * 0.05
			depth[[c, free[i][1]]] = 9.0
		else: # cladding peeled off, hanging by its top edge or slumped on the floor
			var slumped := i % 2 == 0
			var tilt := randf_range(0.18, 0.3)
			var at := wall + side * randf_range(-1.0, 1.0) + Vector3.UP * (0.62 if slumped else 1.9) - out * (0.12 if slumped else 0.2)
			k.box(at, Vector3(1.2, 1.25, 0.03), panel_mat, false, turn * Basis(Vector3.BACK, randf_range(-0.25, 0.25)) * Basis(Vector3.RIGHT, -tilt if slumped else tilt), 0.005)
	_put(k, Vector3.ZERO)
	# Two heaps of masonry on the floor, near corners of the cage
	var heaps := Kit.new()
	var away := breach - lair
	for corner: Vector2i in [Vector2i(-away.x, away.y), Vector2i(away.x, -away.y)]:
		_rubble(heaps, Vector3(corner.x, 0, corner.y) * 2.55, 0.42, 12)
	_put(heaps, cell_pos(lair))

## The observation deck: consoles under a window that burst inwards, on them.
func _deck(steel: Material) -> void:
	var glass := Looks.paint(Color(0.45, 0.62, 0.66, 0.28), 0.06)
	var k := Kit.new()
	var out := Vector3(deck_way.x, 0, deck_way.y) # from the chamber to the deck
	var side := out.cross(Vector3.UP)
	var fallen := false
	for i: int in [-1, 0, 1]:
		var inside := lair + deck_way + Vector2i(absi(deck_way.y), absi(deck_way.x)) * i
		var c := inside + deck_way
		var walls := wall_dirs(c)
		for w in walls.size():
			if windows.has(_edge(c, c + walls[w])):
				_stand("console", c, w, 1 if fallen else 0)
				depth[[c, walls[w]]] = 9.0
				fallen = true
			elif randf() < 0.75:
				_stand(["cabinet", "lockers", "screens"].pick_random(), c, w)
		if not windows.has(_edge(inside, c)):
			continue
		var chair := Furniture.make("chair") # kicked over against the back wall
		add_child(chair)
		chair.position = cell_pos(c) + out * 1.35 + side * randf_range(-1.2, 1.2) + Vector3.UP * 0.24
		chair.basis = Basis(Vector3.UP, randf() * TAU) * Basis(Vector3.BACK, PI / 2)
		var mid := cell_pos(inside) + out * CELL / 2
		for y: float in [SILL + 0.03, LINTEL - 0.03]:
			k.box(mid + Vector3.UP * y, Vector3(CELL, 0.07, 0.36), steel, false, Basis(side, Vector3.UP, side.cross(Vector3.UP)))
		for s: float in [-1.0, 1.0]:
			k.box(mid + side * s * 1.96 + Vector3.UP * (SILL + LINTEL) / 2, Vector3(0.09, LINTEL - SILL, 0.34), steel, true, Basis(side, Vector3.UP, side.cross(Vector3.UP)))
		# The bar down the middle has been bent out of the way.
		var knee := mid + Vector3.UP * (SILL + 0.75) + out * 0.42 + side * 0.15
		k.pipe(mid + Vector3.UP * SILL, knee, 0.035, steel)
		k.pipe(knee, mid + Vector3.UP * LINTEL, 0.035, steel)
		for n in 26: # teeth of glass all round the frame
			var along := randf_range(-1.85, 1.85)
			var wide := randf_range(0.08, 0.26)
			var up := n % 2 == 0
			var root := mid + side * along + Vector3.UP * (SILL + 0.06 if up else LINTEL - 0.06)
			var tip := root + Vector3.UP * randf_range(0.1, 0.55) * (1.0 if up else -1.0) + side * randf_range(-0.15, 0.15)
			k.shard(root - side * wide, root + side * wide, tip, glass)
		for n in 46: # and the rest of it on the floor, mostly on the deck
			var at := mid + side * randf_range(-1.9, 1.9) + out * (randf_range(0.9, 3.2) if n % 4 else randf_range(-1.6, -0.3)) + Vector3.UP * 0.012
			var a := randf() * TAU
			var size := randf_range(0.04, 0.17)
			k.shard(at, at + Vector3(cos(a), 0.05, sin(a)) * size, at + Vector3(cos(a + 0.9), 0.02, sin(a + 0.9)) * size * randf_range(0.6, 1.3), glass)
	_put(k, Vector3.ZERO)

# --- Lights and lockdown ---

func _place_red_lights() -> void:
	beacons.visible = false
	add_child(beacons)
	for c in cells:
		if (c.x % 2 == 0 and c.y % 2 == 0) or c == exit_cell:
			_red_light(cell_pos(c) + Vector3.UP * _lamp_height(c))
	_red_light(cell_pos(exit_cell) + Vector3(0, 2.5, CELL))
	var machine := get_tree().get_first_node_in_group("generator") as Node3D
	for y: float in ([-3.4, 5.6] if machine else []): # the generator stands black against a glow from the pit and the roof
		var glow := OmniLight3D.new()
		glow.light_color = Color(1.0, 0.09, 0.04)
		glow.light_energy = 2.4
		glow.omni_range = 7.5
		glow.light_volumetric_fog_energy = 2.0
		beacons.add_child(glow)
		glow.position = to_local(machine.global_transform * Vector3(0, y, 3.9 if y < 0.0 else -2.6))
	for c in cells: # every room and stretch of hall has at least one
		if not zone_lights.has(zone_of(c)):
			_red_light(cell_pos(c) + Vector3.UP * _lamp_height(c))

func _lamp_height(c: Vector2i) -> float:
	if tunnels.has(c):
		return TUNNEL_H - 0.25
	return 4.6 if kind_at(c) == Kind.GENERATOR else 2.62

## A weak glow plus a caged spotlight that throws soft-edged shadows.
func _red_light(p: Vector3) -> void:
	var red := Color(1.0, 0.105, 0.05)
	var group := Node3D.new()
	beacons.add_child(group)
	var zone := zone_of(cell_of(p))
	zone_lights.get_or_add(zone, []).append(group)
	var fill := OmniLight3D.new()
	fill.light_color = red
	fill.omni_range = 7.0
	fill.light_energy = 0.45
	group.add_child(fill)
	fill.position = p
	fills.append(fill)
	var lamp := SpotLight3D.new()
	lamp.light_color = red
	lamp.light_energy = 6.5
	lamp.light_volumetric_fog_energy = 2.0
	lamp.light_size = 0.25
	lamp.spot_range = 11.0
	lamp.spot_angle = 60.0
	lamp.shadow_enabled = true
	# Only nearby lamps pay for shadows; far ones fade out entirely.
	lamp.distance_fade_enabled = true
	lamp.distance_fade_begin = 23.0
	lamp.distance_fade_length = 8.0
	lamp.distance_fade_shadow = 14.0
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
	beacons.visible = on
	caustic_mat.set_shader_parameter("strength", 0.35 if on else 0.0)

## Every lamp in the building stutters. Never three flashes in a second or more:
## quicker red strobing than that can set off seizures.
func overload(time: float) -> void:
	surging = true
	var t := create_tween()
	var on := true
	while time > 0.0:
		var bit := minf(time, randf_range(0.22, 0.42) if on else randf_range(0.15, 0.26))
		t.tween_callback(_surge.bind(on))
		t.tween_interval(bit)
		time -= bit
		on = not on
	t.tween_callback(func() -> void:
		surging = false
		set_red_lights(alarm))

func _surge(on: bool) -> void:
	if alarm:
		return
	set_red_lights(on)
	if on:
		Sfx.play("flicker", -16.0, randf_range(0.8, 1.2))

## A split second of emergency light, then darkness again.
func flicker() -> void:
	if alarm or surging:
		return
	Sfx.play("flicker", -10.0)
	var t := create_tween()
	for step: Array in [[true, 0.1], [false, 0.07], [true, 0.22]]:
		t.tween_callback(set_red_lights.bind(step[0]))
		t.tween_interval(step[1])
	t.tween_callback(func() -> void: set_red_lights(alarm))

func open_exit() -> void:
	outside.visible = true
	alarm = true
	set_red_lights(true)
	# Spin the wheel, draw the rams, then swing the hatch out into the tunnel.
	var t := create_tween()
	t.tween_property(hatch_wheel, "rotation:z", TAU * 1.5, 0.9).set_trans(Tween.TRANS_QUAD)
	t.parallel().tween_property(hatch_bolts, "scale", Vector3(0.86, 0.86, 1.0), 0.5).set_delay(0.4)
	t.tween_property(door, "rotation:y", HATCH_OPEN, 2.0).set_trans(Tween.TRANS_QUAD)

func _process(dt: float) -> void:
	if alarm: # beacons sweep, and a slow swell of red rolls through the building to the exit
		var now := Time.get_ticks_msec() * 0.0021
		for i in lamps.size():
			lamps[i].rotation.y += dt * 0.7
			var swell := 0.5 + 0.5 * sin(now - fills[i].position.z * 0.11)
			fills[i].light_energy = 0.22 + 0.62 * swell * swell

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
		if randf() < 0.3 or is_catwalk(kind_at(c)) or kind_at(c) in [Kind.COOLANT, Kind.FLOODED]:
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
