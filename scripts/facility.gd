class_name Facility
extends Node3D
## Generates the building, answers path questions, and places everything in it.
##
## Layout: winding hallways with rooms attached through doorways. The outline is
## different every time. Everything here must come from the seeded global random
## generator, in a fixed order, so every co-op player builds the same map.

const GW := 36 ## the grid, unless a building needs more: see `grid`. The way out is always in the last row
const GH := 33
const CELL := 4.0
const WALL_H := 3.0
const WALL_T := 0.3
const DOOR_W := 2.0
const DOOR_H := 2.65
const DIRS: Array[Vector2i] = [Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT, Vector2i.UP]

enum Kind { SECURITY, STORAGE, SERVERS, LAB, PLANT, SHAFT, CONTAINMENT, COOLANT, GENERATOR, LOBBY, OBSERVATION, ANECHOIC, DEVICES, RANGING, CLONING }
## Short names, as printed on the office floor plans.
const KIND_NAMES: Array[String] = ["SEC", "STO", "SRV", "LAB", "PLT", "SHAFT", "CONTAINMENT", "COOLANT", "GENERATOR", "LOBBY", "OBS", "ECHO TEST", "DEV", "LIDAR TEST", "CLONING"]
## Painted beside the doors, in full.
const SIGNS: Array[String] = ["SECURITY", "STORAGE", "SERVERS", "LABORATORY", "PLANT", "SHAFT", "CONTAINMENT", "COOLANT", "GENERATOR", "LOBBY", "OBSERVATION", "ACOUSTICS", "DEVICES", "LIDAR TEST", "CLONING"]
const WALK_W := 1.6 ## catwalk width
const PIT := 6.0 ## how far down a shaft goes
const ROOF := 7.0 ## height of the generator hall
const HATCH_OPEN := -1.6
const TUNNEL_W := 1.44
const TUNNEL_H := 1.95
const STRIP_REACH := 1.7 ## how far the light strips shine
const SILL := 0.95 ## bottom and top of the observation window
const LINTEL := 2.35
const WORKS := [Kind.COOLANT, Kind.GENERATOR] ## the loud and dirty end of the building
const QUIET_GAP := 4 ## cells between that and the two test rooms, at least
const TEST_GAP := 4 ## and between those two, at most
const BAY_GAP := 6 ## from one coolant bay to the next, where there are more, or one burst would fill both
const PAIR_GAP := 10 ## and from one pair of them to the next, at least, where there are more
const GIVE_TRIES := 20 ## how often a custom building is tried before it gives way, and after each step
const GIVE_PLOT := 3 ## steps of that after which the plot grows as well
const GIVE_ROOMS := 7 ## and after which there may be special rooms missing, one more each step
const CLONING_WALK := 8 ## cells from the entity's chamber to the cloning chamber, at most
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
var puddles: Array[Vector3] = [] ## x, z, radius. Those that were always there
var goods: Array[Vector3] = [] ## where valuables lie on the floor at the start, for the water to leave a way to
var deluge: Deluge ## the sprinklers and their puddles, once they are on
var door: Node3D
var outside: Outside
var devices := 0 ## which side of the entrance hall the device room is on: 1 east, -1 west
var cradle := Transform3D() ## where the lidar lies in there, before the opening scene
var hatch_wheel: Node3D
var hatch_bolts: Node3D
var wall_mat := Looks.concrete(Color(0.43, 0.42, 0.4))
var panel_mat := Looks.panels()
var cold_mat := Looks.panels(Color(0.62, 0.70, 0.74), Color(0.02, 0.40, 0.46))
var floor_mat := Looks.tiles()
var prop_mat := Looks.metal(Color(0.24, 0.27, 0.27))
var pipe_mat := Looks.metal(Color(0.3, 0.2, 0.12))
var puddle_mat := Looks.puddle()
var mirror := PuddleMirror.new()
var beacons := Node3D.new() ## every red light hangs under this
var fills: Array[OmniLight3D] = []
var lamps: Array[SpotLight3D] = []
var zone_lights := {} ## zone -> its lamps
var airlocks: Array[Array] = [] ## [chamber cell, BlastDoor, BlastDoor]
var lair := Vector2i.ZERO ## where the entity starts
var tracker_spot := Vector3.ZERO ## where the tracker lies in the entity's chamber
var deck_way := Vector2i.ZERO ## from the chamber towards its observation deck
var windows := {} ## edges with a window in them, instead of a whole wall
var clone_lab: CloneLab ## the cloning chamber; none on the first tutorial map
var crawl: Crawlways ## the maintenance tunnels under it all; none on the first tutorial map
var rangings: Array[Ranging] = [] ## the lidar test rooms; none on the first tutorial map
var ranging: Ranging: ## the first of them, or null
	get: return rangings[0] if not rangings.is_empty() else null
var breach := Vector2i.ZERO ## the cell of the chamber whose ceiling was broken through once, and plated over
var surging := false ## the emergency lighting is being overloaded
var grate_mat := ShaderMaterial.new()
var lights_on := false
var powered := false ## the white lights of the opening scene are on
var sight := Sight.new()
var alarm := false
var rules: Dictionary = Levels.ALL[Levels.MEDIUM]
var plot := Rect2i(0, 0, GW, GH) ## the part of the grid this building may use
## All cells there can be. The way out keeps its place whatever the size, so a building too
## big for the usual grid goes on past it to the east, and to the north into negative numbers.
var grid := Rect2i(0, 0, GW, GH)
var tutorial := false ## build the fixed tutorial map instead (see TutorialMap)
var advanced := false ## the second of them (see AdvancedMap)
var gave := 0 ## how far a custom building had to give way before it fitted: see _make_room
var _short := 0 ## special rooms it may go without, and has
var hatch_cells: Array[Vector2i] = [] ## where the tunnels come up, if the map has its own idea of that

func build() -> void:
	if tutorial and advanced:
		AdvancedMap.lay(self)
	elif tutorial:
		TutorialMap.lay(self)
	else:
		if rules.get("custom", false):
			_make_room()
		else:
			while not _layout():
				pass
		_choose_airlocks()
		_choose_blast_doors()
		_choose_tunnels()
	_build_astar()
	if (not tutorial or advanced) and rules.hatches > 0:
		crawl = Crawlways.new()
		crawl.plan(self)
	var after := randi() # some engine nodes draw random numbers too, but only with a real screen
	_build_geometry()
	seed(after)
	_build_tunnels()
	if tutorial and advanced:
		AdvancedMap.fill(self)
	elif tutorial:
		TutorialMap.fill(self)
	else:
		_populate()
	_furnish()
	if not tutorial:
		Chamber.new(self).build()
	_dress_coolant()
	_dress_anechoic()
	_dress_devices()
	Ranging.furnish(self)
	CloneLab.furnish(self)
	_dress_halls()
	if rules.sprinklers > 0 and (not tutorial or advanced):
		Deluge.fit_heads(self)
	_place_red_lights()
	if crawl:
		add_child(crawl)
		crawl.build(self)
		crawl.dress()
	mirror.facility = self
	add_child(mirror)
	puddle_mat.set_shader_parameter("mirror_tex", mirror.get_texture())
	for a in airlocks: # one side always starts shut
		set_blast_door(a[2].index, true)

# --- Queries ---

func cell_pos(c: Vector2i) -> Vector3:
	return Vector3((c.x + 0.5) * CELL, 0, (c.y + 0.5) * CELL)

func cell_of(p: Vector3) -> Vector2i:
	var c := Vector2i(floori(p.x / CELL), floori(p.z / CELL)).clamp(grid.position, grid.end - Vector2i.ONE)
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
	if tunnels.has(c) or is_catwalk(kind_at(c)) or not room_of.has(c) or not wall_dirs(c).has(d):
		return 0.0
	var out: float = depth.get([c, d], 0.0)
	return CELL / 2 - WALL_T / 2 - out if out < 0.45 else 0.0

func has_ceiling(c: Vector2i) -> bool:
	return not tunnels.has(c) and kind_at(c) not in [Kind.GENERATOR, Kind.COOLANT] and c != breach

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
	return (c.y - grid.position.y) * grid.size.x + c.x - grid.position.x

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

## " 1", " 2"... behind the name of a room of which there are several that matter. The
## offices are numbered like the stations in them.
func number_of(room: int) -> String:
	if rooms[room].kind not in [Kind.SECURITY, Kind.ANECHOIC, Kind.RANGING]:
		return ""
	var same := range(rooms.size()).filter(func(i: int) -> bool: return rooms[i].kind == rooms[room].kind)
	return " %d" % (same.find(room) + 1) if same.size() > 1 else ""

func on_catwalk(p: Vector3) -> bool:
	return not Crawlways.inside(p) and is_catwalk(kind_at(cell_of(p)))

func is_catwalk(kind: int) -> bool:
	return kind == Kind.SHAFT or kind == Kind.GENERATOR

## Lighting zone: a room, or a stretch of hallway.
func zone_of(c: Vector2i) -> int:
	var i: int = room_of.get(c, -1)
	var at := c - grid.position
	return i if i >= 0 else -1 - (at.y / 5) * grid.size.x - at.x / 5

func is_lit(_p: Vector3) -> bool:
	return lights_on

func in_office(p: Vector3) -> bool:
	if Crawlways.inside(p):
		return false
	var i: int = room_of.get(cell_of(p), -1)
	return i >= 0 and rooms[i].kind == Kind.SECURITY

## The echo test chamber: no sound gets in, out or across it.
func dead_air(p: Vector3) -> bool:
	return not Crawlways.inside(p) and kind_at(cell_of(p)) == Kind.ANECHOIC

## Is this point under water, where a lidar beam is lost?
func swallowed(p: Vector3) -> bool:
	return p.y < 0.05 and in_puddle(p)

func in_puddle(p: Vector3) -> bool:
	if Crawlways.inside(p):
		return false # the water down there is another matter: see Crawlways
	for d in puddles:
		if Vector2(p.x - d.x, p.z - d.y).length() < d.z:
			return true
	return deluge != null and deluge.wet(p)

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

## A custom building may be too full for its plot. It gets a few tries as it was asked for;
## then the rooms may stand closer together, then the plot grows and there are fewer ordinary
## rooms, and last of all some of the special ones are left out. All of it follows from the
## seed, so it ends the same way everywhere, and it does end.
func _make_room() -> void:
	while true:
		for i in GIVE_TRIES:
			if _layout():
				return
		gave += 1

func _layout() -> bool:
	cells.clear()
	room_of.clear()
	rooms.clear()
	edges.clear()
	voids.clear()
	windows.clear()
	diagonals.clear()
	_short = 0
	var wider := clampi(gave - GIVE_PLOT + 1, 0, 8)
	var room_for: Vector2i = (rules.plot + Vector2i(2, 2) * wider).min(Vector2i(64, 64)) # RunLog can tell no more apart
	plot = Rect2i(Vector2i(maxi(0, (GW - room_for.x) / 2), GH - room_for.y), room_for)
	grid = Rect2i(0, 0, GW, GH).merge(plot)
	# Random limits, so buildings come out long, squat, lopsided...
	var area := Rect2i(plot.position + Vector2i(randi_range(0, 4), randi_range(0, 4)), Vector2i.ZERO)
	area.end = Vector2i(plot.end.x - randi_range(0, 4), GH - 2)
	_add_cell(exit_cell, -1)
	var head := exit_cell
	for i in randi_range(4, 6):
		_add_cell(head + Vector2i.UP, -1)
		edges[_edge(head, head + Vector2i.UP)] = false
		head += Vector2i.UP
	_add_devices()
	_grow_halls(rules.halls.x, area)
	var stubs: Array[Vector2i] = []
	if rules.generator:
		stubs = _add_generator()
		if stubs.is_empty():
			return false
	_grow_halls(randi_range(rules.halls.y, rules.halls.z) + wider * 10, area)
	for i in rules.offices:
		if not _add_room(Kind.SECURITY, Vector2i(2, 2) if randf() < 0.5 else Vector2i(3, 2)) and not _without():
			return false
	# The entity's chamber, far from the way out
	if not _add_room(Kind.CONTAINMENT, Vector2i(3, 3)):
		return false
	lair = rooms[-1].rect.position + Vector2i.ONE
	if not _add_deck() or not _add_cloning():
		return false
	# The works: coolant by the generator. Then, well away from its noise, the test rooms.
	for i in Levels.many(rules, Kind.COOLANT):
		if not _add_room(Kind.COOLANT, [Vector2i(3, 3), Vector2i(4, 3), Vector2i(3, 4)].pick_random()) and not _without():
			return false
	var lobbies := 0
	for i in 4:
		if _add_lobby():
			lobbies += 1
	if (lobbies < 2 or not _add_shaft()) and gave < GIVE_ROOMS:
		return false
	# In pairs, as far as there are two of them
	var silent := Levels.many(rules, Kind.ANECHOIC)
	var measured := Levels.many(rules, Kind.RANGING)
	for i in maxi(silent, measured):
		if i < silent and not _add_room(Kind.ANECHOIC, [Vector2i(2, 3), Vector2i(3, 2), Vector2i(3, 3)].pick_random()) and not _without():
			return false
		if i < measured and not _add_room(Kind.RANGING, [Vector2i(2, 3), Vector2i(3, 2)].pick_random()) and not _without():
			return false
	for i in randi_range(rules.fillers.x, rules.fillers.y) / (1 + gave / GIVE_PLOT):
		if _add_room(Kind.STORAGE, [Vector2i(2, 2), Vector2i(2, 3), Vector2i(3, 2), Vector2i(3, 3)].pick_random()):
			rooms[-1].kind = _kind_for(rooms[-1].rect)
	# Second and third doors, so most rooms lead somewhere.
	for i in rooms.size():
		if rooms[i].kind in [Kind.DEVICES, Kind.CONTAINMENT, Kind.SHAFT, Kind.GENERATOR, Kind.LOBBY, Kind.OBSERVATION]:
			continue
		if randf() < (0.5 if rooms[i].kind == Kind.SECURITY else 0.9):
			_extra_door(i)
		if rooms[i].kind not in [Kind.SECURITY, Kind.RANGING, Kind.CLONING] and randf() < 0.35:
			_extra_door(i)
	# Every arm of the generator hall has to go on to somewhere.
	if rooms.size() < rules.rooms - gave * 3 or not stubs.all(func(c: Vector2i) -> bool: return ways(c).size() >= 2):
		return false
	# And a burst in a coolant bay has to get out of it (see Frost).
	for i in rooms.size():
		if rooms[i].kind == Kind.COOLANT:
			var cold := Frost.reach(self, i)
			if cold.size() < cold.values().count(0) + 4:
				return false
	return true

## Can this building do without the special room that has just not fitted?
func _without() -> bool:
	_short += 1
	return _short <= gave - GIVE_ROOMS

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
		if base.y > GH - 7 or not Rect2i(plot.position, plot.size - Vector2i(0, 6)).encloses(rect):
			continue
		var fits := true
		for x in 5:
			for y in 5:
				fits = fits and not room_of.has(o + Vector2i(x, y))
		for w: Array in Y_DOORS:
			var out: Vector2i = o + place.call(Y_WALK[w[0]]) + spin.call(w[1])
			fits = fits and Rect2i(plot.position, plot.size - Vector2i(0, 5)).has_point(out)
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

## Cells between two rooms: 0 if they touch.
static func gap(a: Rect2i, b: Rect2i) -> int:
	return maxi(0, maxi(maxi(a.position.x - b.end.x, b.position.x - a.end.x), maxi(a.position.y - b.end.y, b.position.y - a.end.y)))

## Cells from here to the nearest room of one of these kinds. 99 if there is none.
func _gap_to(rect: Rect2i, kinds: Array) -> int:
	var best := 99
	for r in rooms:
		if r.kind in kinds:
			best = mini(best, gap(rect, r.rect))
	return best

## Would anybody have built one of these here? In a custom building there can be several
## coolant bays, and a test room without its counterpart; and distances that give way.
func _makes_sense(kind: Kind, rect: Rect2i) -> bool:
	var quiet_gap := maxi(0, QUIET_GAP - gave)
	var pair_gap := maxi(0, PAIR_GAP - gave * 2)
	match kind:
		Kind.COOLANT: # it feeds the generator, and nobody wants it by the desk or the front door
			if _gap_to(rect, [Kind.SECURITY, Kind.DEVICES]) < (2 if gave < GIVE_PLOT else 1):
				return false
			var other := _gap_to(rect, [Kind.COOLANT])
			return other >= maxi(1, BAY_GAP - gave) if other < 99 else gave >= GIVE_PLOT or _gap_to(rect, [Kind.GENERATOR]) in [0, 1, 2, 3, 99]
		Kind.ANECHOIC: # they measure silence in one and distance in the other
			return _gap_to(rect, WORKS) >= quiet_gap and _gap_to(rect, [Kind.ANECHOIC, Kind.RANGING]) >= pair_gap
		Kind.RANGING:
			if _gap_to(rect, WORKS) < quiet_gap or _gap_to(rect, [Kind.RANGING]) < pair_gap:
				return false
			var has := func(k: Kind) -> int: return rooms.filter(func(r: Room) -> bool: return r.kind == k).size()
			return has.call(Kind.RANGING) >= has.call(Kind.ANECHOIC) or _gap_to(rect, [Kind.ANECHOIC]) <= TEST_GAP + gave * 2
	return true

## What an ordinary room is for depends on what is round it, but never for certain.
func _kind_for(rect: Rect2i) -> Kind:
	var odds := {Kind.LAB: 4, Kind.STORAGE: 2, Kind.SERVERS: 2, Kind.PLANT: 2}
	if _gap_to(rect, [Kind.ANECHOIC, Kind.RANGING]) <= 2: # nothing that thumps or hums
		odds = {Kind.LAB: 5, Kind.STORAGE: 2, Kind.SERVERS: 0, Kind.PLANT: 0}
	elif _gap_to(rect, WORKS) <= 2: # pumps, and servers that need cooling
		odds = {Kind.LAB: 0, Kind.STORAGE: 2, Kind.SERVERS: 3, Kind.PLANT: 5}
	elif _gap_to(rect, [Kind.CLONING, Kind.OBSERVATION]) <= 2:
		odds = {Kind.LAB: 6, Kind.STORAGE: 1, Kind.SERVERS: 2, Kind.PLANT: 1}
	elif _gap_to(rect, [Kind.DEVICES]) <= 4: # goods in
		odds = {Kind.LAB: 1, Kind.STORAGE: 6, Kind.SERVERS: 1, Kind.PLANT: 1}
	var bag: Array[Kind] = []
	for k: Kind in odds:
		for i: int in odds[k]:
			bag.append(k)
	return bag.pick_random()

func _add_room(kind: Kind, room_size: Vector2i) -> bool:
	for attempt in (600 if kind in [Kind.COOLANT, Kind.ANECHOIC, Kind.RANGING] else 150) * (1 + mini(gave, 3)):
		var base: Vector2i = cells.pick_random()
		var d: Vector2i = DIRS.pick_random()
		var n := base + d
		if base.y > GH - 4 or room_of.has(n) or voids.has(n):
			continue
		var host: int = room_of[base]
		if host >= 0 and (kind in [Kind.SECURITY, Kind.CONTAINMENT] or rooms[host].kind in [Kind.DEVICES, Kind.SECURITY, Kind.CONTAINMENT, Kind.GENERATOR, Kind.SHAFT, Kind.OBSERVATION, Kind.RANGING, Kind.CLONING]):
			continue # offices open onto hallways only
		var rect := _slot(n, d, room_size)
		var o := rect.position
		var fits := _is_free(rect)
		if fits and kind == Kind.SECURITY:
			for r in rooms: # spread the offices out, giving way if space is short
				if Vector2(r.rect.get_center()).distance_to(rect.get_center()) < maxf(9.0, rules.plot.x / 4.0) - attempt * 0.05:
					fits = false
		if kind == Kind.CONTAINMENT and Vector2(rect.get_center()).distance_to(exit_cell) < rules.lair - attempt * 0.05:
			fits = false
		if kind == Kind.RANGING and Vector2(rect.get_center()).distance_to(exit_cell) < 9.0:
			fits = false
		if not fits or not _makes_sense(kind, rect):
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

## The little room where they keep the scanners: always four cells up from the way
## out, so that the opening scene knows where it is. One door, onto the hall.
func _add_devices() -> void:
	devices = [1, -1].pick_random()
	var by_door := exit_cell + Vector2i(devices, -4)
	var room := Room.new()
	room.kind = Kind.DEVICES
	room.rect = Rect2i(mini(by_door.x, by_door.x + devices), by_door.y, 2, 1)
	rooms.append(room)
	_fill(room)
	edges[_edge(by_door - Vector2i(devices, 0), by_door)] = true

func _dress_devices() -> void:
	if devices == 0:
		return
	var near := exit_cell + Vector2i(devices, -4)
	var far := near + Vector2i(devices, 0)
	for piece: Array in [["dev_shelves", near, Vector2i.UP, 0], ["dev_bench", near, Vector2i.DOWN, 0], ["dev_bench", far, Vector2i.UP, 1], ["dev_cases", far, Vector2i.DOWN, 0], ["dev_cradle", far, Vector2i(devices, 0), 0]]:
		_stand(piece[0], piece[1], wall_dirs(piece[1]).find(piece[2]), piece[3])
	cradle = (get_child(-1) as Node3D).transform * Transform3D(Basis(), Research.CRADLE)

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
	if not Rect2i(plot.position, plot.size - Vector2i(0, 1)).encloses(rect):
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
	# It once got through the ceiling, in a corner away from the deck.
	breach = lair - deck_way + line * (1 if randf() < 0.5 else -1)
	Chamber.seal(self)
	return true

## Where they tried to make more of it: off a hallway near its chamber, on foot. Every
## place that fits is looked at, so it only fails if there really is none.
func _add_cloning() -> bool:
	var far := {} # hallway cells near the chamber -> steps from it
	var todo: Array[Vector2i] = []
	for c in cells:
		if kind_at(c) in [Kind.CONTAINMENT, Kind.OBSERVATION]:
			for n in ways(c):
				if room_of[n] < 0 and not far.has(n):
					far[n] = 1
					todo.append(n)
	var options: Array[Array] = []
	var nearest := CLONING_WALK
	while not todo.is_empty():
		var base: Vector2i = todo.pop_front()
		if far[base] > mini(nearest + 2, CLONING_WALK):
			break
		for n in ways(base):
			if room_of[n] < 0 and not far.has(n):
				far[n] = far[base] + 1
				todo.append(n)
		if base.y > GH - 4:
			continue
		for d in DIRS:
			for size: Vector2i in [Vector2i(2, 3), Vector2i(3, 2)]:
				for along in (size.y if d.x != 0 else size.x):
					var o := base + d - Vector2i(absi(d.y), absi(d.x)) * along
					if d.x + d.y < 0:
						o -= Vector2i(absi(d.x), absi(d.y)) * (size - Vector2i.ONE)
					if _is_free(Rect2i(o, size)):
						options.append([Rect2i(o, size), base, base + d])
						nearest = mini(nearest, far[base])
	if options.is_empty():
		return false
	var pick: Array = options.pick_random()
	var room := Room.new()
	room.rect = pick[0]
	room.kind = Kind.CLONING
	rooms.append(room)
	_fill(room)
	edges[_edge(pick[1], pick[2])] = true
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
		if airlocks.size() >= rules.airlocks:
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
			if other >= 0 and (rooms[other].kind in [Kind.DEVICES, Kind.CONTAINMENT, Kind.GENERATOR, Kind.SHAFT, Kind.OBSERVATION, Kind.RANGING, Kind.CLONING] or Kind.SECURITY in [rooms[index].kind, rooms[other].kind]):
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
			if in_office(cell_pos(c)) or in_office(cell_pos(n)) or taken.has(c) or taken.has(n) or Kind.DEVICES in [kind_at(c), kind_at(n)] or Chamber.owns(self, c, n):
				continue
			if (room_of[c] < 0 and room_of[n] < 0) or is_door(c, n):
				options.append([c, n])
	options.shuffle()
	var spacing := 5.0
	while blast_doors.size() < rules.doors and spacing > 0.0:
		for o in options:
			var mid := (Vector2(o[0]) + Vector2(o[1])) / 2
			if blast_doors.size() >= rules.doors or blast_doors.any(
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
	for run in runs.slice(0, rules.tunnels):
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
	for y in range(grid.position.y, grid.end.y):
		_strips(body, y, -0.1, floor_mat, func(c: Vector2i) -> bool: return is_catwalk(_space(c)) or crawl != null and crawl.mouth(c))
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
			if c == exit_cell and d == Vector2i.DOWN or Chamber.owns(self, c, n):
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
	if not tutorial and rules.generator:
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
	for k: int in [Kind.SHAFT, Kind.PLANT, Kind.CONTAINMENT, Kind.OBSERVATION, Kind.CLONING]:
		if kinds.has(k):
			return wall_mat
	return panel_mat

func _strips(body: Node3D, y: int, height: float, mat: Material, hole: Callable) -> void:
	var from := grid.position.x
	for x in range(from, grid.end.x + 1):
		if x < grid.end.x and not hole.call(Vector2i(x, y)):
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
		var sign_on := Heavy.words(SIGNS[beyond] + number_of(room_of[cell_of(p - out)]), 0.2, Color(0.02, 0.02, 0.022), 0.35)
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
## With `clear_of`, never within rules.lone_path of those, along the hallways.
func _pick_cell(avoid: Array[Vector2i], spacing: float, clear_of: Array[Vector2i] = []) -> Vector2i:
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
			if ok and clear_of.all(func(a: Vector2i) -> bool: return path_distance(cell_pos(a), cell_pos(c)) >= rules.lone_path):
				taken[c] = true
				return c
		spacing -= 0.5
	return _last_cell(clear_of) if rules.get("custom", false) else cells[1]

## Nothing came of picking at random: whatever is free, as far as can be from those.
func _last_cell(clear_of: Array[Vector2i]) -> Vector2i:
	var best := cells[1]
	var most := -1.0
	for c in cells:
		if taken.has(c) or c == exit_cell or wall_dirs(c).is_empty() or in_office(cell_pos(c)):
			continue
		var d := minf(rules.lone_path, path_distance(cell_pos(exit_cell), cell_pos(c)))
		for a in clear_of:
			d = minf(d, path_distance(cell_pos(a), cell_pos(c)))
		if d > most:
			most = d
			best = c
	taken[best] = true
	return best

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
		if kind_at(c) in [Kind.DEVICES, Kind.SHAFT, Kind.CONTAINMENT, Kind.GENERATOR, Kind.COOLANT, Kind.OBSERVATION, Kind.ANECHOIC, Kind.RANGING, Kind.CLONING]:
			taken[c] = true
	var puzzles := HackUI.Kind.values()
	puzzles.shuffle()
	var avoid: Array[Vector2i] = [exit_cell]
	# Most panels have a speaker beside them, for the entity to be lured to. One to three
	# are far from any, and have to be hacked. Those come last: where there are more panels
	# than kinds of lock, it is theirs that you have met before, somewhere else.
	var count: int = rules.panels
	var lone: Array[Vector2i] = []
	for i in (count + 1) / 3:
		lone.append(_pick_cell(avoid, 6.0))
		avoid.append(lone[-1])
	for i in count:
		var alone := i >= count - lone.size()
		var c := lone[i - count] if alone else _pick_cell(avoid, 6.0, lone)
		if not alone:
			avoid.append(c)
		var panel := Panel3D.new()
		panel.index = i
		panel.puzzle = puzzles[i % puzzles.size()]
		_mount(panel, c, 1.3, -0.5)
		panels.append(panel)
		panel.lone = alone
		if not alone:
			_add_speaker(c, true)
	for i in rules.speakers:
		_add_speaker(_pick_cell(avoid, 3.0, lone), false)
	speakers.shuffle()
	for i in speakers.size():
		speakers[i].index = i
		speakers[i].label = "SPK-%02d" % (i + 1)
	var offices := rooms.filter(func(room: Room) -> bool: return room.kind == Kind.SECURITY)
	for i in offices.size():
		_security_office(offices[i], i, offices.size())
	var spots: Array[Vector2i] = [exit_cell]
	for i in rules.machines:
		var c := _pick_cell(spots, 5.0)
		spots.append(c)
		_mount(Machine.new(), c, 0.0)
	spots = [exit_cell]
	for i in rules.batteries:
		var c := _pick_cell(spots, 3.0)
		spots.append(c)
		var b := Battery.new()
		b.index = i
		_mount(b, c, 0.12)
		batteries.append(b)

## A lit room with a control desk, lockers, and the speaker board on the wall.
func _security_office(room: Room, index: int, of := 1) -> void:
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
		if s % of == index:
			board.speakers.append(speakers[s])
	for d in blast_doors:
		if d.airlock < 0 and d.index % of == index:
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
	if strips.get_parent() == null:
		add_child(strips)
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
					Props.mesh(strips if works else self, foot + line * bit[0], line * bit[1] + out.abs() * 0.03 + Vector3.UP * 0.04, glow if works else dead).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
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
					strips.add_child(fan)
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
				strips.add_child(l)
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
	for c in cells: # ceiling lamps, all out
		if not tunnels.has(c) and not is_catwalk(kind_at(c)) and kind_at(c) not in [Kind.CONTAINMENT, Kind.ANECHOIC, Kind.RANGING, Kind.CLONING]:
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
	var at := c - grid.position
	var name_of := "%s%d" % ["ABCEFHJKLMN"[at.x / 9], at.y / 7 + 1]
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

## Foam wedges on every wall, and a chair with microphones pointed at it.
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
func _put(k: Kit, p: Vector3, turn := Basis()) -> void:
	var built := k.mesh()
	var body := StaticBody3D.new()
	add_child(body)
	body.transform = Transform3D(turn, p)
	Kit.fit(body, built, k.solids)
	Kit.scannable(body, Kit.outline(built))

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
	sight.fac = self
	add_child(sight)
	for l: Light3D in beacons.find_children("*", "Light3D", true, false):
		sight.watch(l)
	for l: Light3D in find_children("*", "AreaLight3D", true, false): # these cost the most by far
		sight.watch(l)
	var apart: Array[Node] = [outside, beacons, door]
	apart.append_array(rangings)
	sight.watch_meshes(apart)
	sight.watch_fixtures.call_deferred(blast_doors + panels + speakers + boards + batteries) # some are not finished yet
	if outside:
		sight.watch_beyond(outside, exit_cell)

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
	Graphics.soft(lamp, 0.25)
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
	if on:
		sight.look()

## Every lamp in the building stutters. Never three flashes in a second or more:
## quicker red strobing than that can set off seizures.
func overload(time: float) -> void:
	surging = true
	var t := _flash()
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
	if alarm or dark:
		return
	set_red_lights(on)
	if on:
		Sfx.play("flicker", -16.0, randf_range(0.8, 1.2))

## A split second of emergency light, then darkness again.
func flicker() -> void:
	if alarm or surging or dark:
		return
	Sfx.play("flicker", -10.0)
	var t := _flash()
	for step: Array in [[true, 0.1], [false, 0.07], [true, 0.22]]:
		t.tween_callback(set_red_lights.bind(step[0]))
		t.tween_interval(step[1])
	t.tween_callback(func() -> void: set_red_lights(alarm))

var dark := false ## the last panel has gone, and the alarm has not started yet
var alarm_for := 0.0 ## seconds of alarm so far
var strips := Node3D.new() ## the working floor strips, lamps and all
var _flashing: Tween
var _swung := false
var _roll: Array[Array] = [] ## [what hangs under beacons, when it comes on], the first last
var _hums: Array[Array] = [] ## [player, its loudness, its pitch, the tween that takes it down]
var _phase := 0.0

func _flash() -> Tween:
	if _flashing:
		_flashing.kill()
	_flashing = create_tween()
	return _flashing

## Everything that runs on power stops, and the water with it. `from` is the last panel:
## it will come back from there. See Tuning.HUSH_TIME.
func black_out(from: Vector3) -> void:
	dark = true
	if _flashing:
		_flashing.kill()
	surging = false
	set_red_lights(false)
	_power(false)
	var far := maxf(20.0, path_distance(from, cell_pos(exit_cell)))
	for n: Node3D in beacons.get_children():
		var lamp: Node3D = n if n is Light3D or n.get_child_count() == 0 else n.get_child(0)
		var to := lamp.global_position * Vector3(1, 0, 1)
		var d := maxf(path_distance(from, to), from.distance_to(to)) # nobody can walk to the ones over a pit
		_roll.append([n, Tuning.HUSH_ROLL * pow(clampf(d / far, 0.0, 1.0), 0.6)]) # not so fast where you can see it
		n.visible = false
	_roll.sort_custom(func(a: Array, b: Array) -> bool: return a[1] > b[1])

## The lamps come on again one by one, and each only once: nothing flashes.
func roll(since: float) -> void:
	if not dark or since < Tuning.HUSH_DARK:
		return
	if not lights_on:
		set_red_lights(true)
	var eye := get_viewport().get_camera_3d()
	while not _roll.is_empty() and _roll[-1][1] <= since - Tuning.HUSH_DARK:
		var n: Node3D = _roll.pop_back()[0]
		n.visible = true
		var at := (n.get_child(0) as Node3D).global_position if n.get_child_count() else n.global_position
		if eye and at.distance_to(eye.global_position) < 26.0:
			Sfx.play_at("lamp_strike", self, at, -1.0, 30.0, randf_range(0.8, 0.95))

func _power(on: bool) -> void:
	strips.visible = on
	for b in boards:
		b.power(on)
	if deluge:
		deluge.run(on)
	if on:
		for h in _hums:
			h[3].kill()
			h[0].stream_paused = false
			h[0].volume_db = h[1]
			h[0].pitch_scale = h[2]
		_hums.clear()
		return
	for s in speakers:
		s.cut()
	for p: AudioStreamPlayer3D in find_children("*", "AudioStreamPlayer3D", true, false):
		if p.playing and p.stream == Sfx.stream("hum", true):
			var t := p.create_tween() # the machinery runs down
			_hums.append([p, p.volume_db, p.pitch_scale, t])
			t.tween_property(p, "pitch_scale", p.pitch_scale * 0.35, 1.5)
			t.parallel().tween_property(p, "volume_db", -60.0, 1.5)
			t.tween_callback(func() -> void: p.stream_paused = dark)

## 0 to 1: how far the alarm has wound itself up.
func wound_up() -> float:
	return clampf(alarm_for / Tuning.ALARM_BUILD, 0.0, 1.0)

## The sirens, and all of it at once.
func open_exit() -> void:
	alarm = true
	dark = false
	for r in _roll:
		r[0].visible = true
	_roll.clear()
	_power(true)
	set_red_lights(true)
	swing_hatch()

## True if that was it, and not done before.
func swing_hatch() -> bool:
	if _swung:
		return false
	_swung = true
	outside.visible = true
	# Spin the wheel, draw the rams, then swing the hatch out into the tunnel.
	var t := create_tween()
	t.tween_property(hatch_wheel, "rotation:z", TAU * 1.5, 0.9).set_trans(Tween.TRANS_QUAD)
	t.parallel().tween_property(hatch_bolts, "scale", Vector3(0.86, 0.86, 1.0), 0.5).set_delay(0.4)
	t.tween_property(door, "rotation:y", HATCH_OPEN, 2.0).set_trans(Tween.TRANS_QUAD)
	return true

func _process(dt: float) -> void:
	if alarm: # beacons sweep, and a slow swell of red rolls through the building to the exit
		alarm_for += dt
		_phase += dt * lerpf(Tuning.ALARM_SWELL.x, Tuning.ALARM_SWELL.y, wound_up())
		for s in speakers:
			s.player.pitch_scale = lerpf(1.0, Tuning.ALARM_PITCH, wound_up())
		var sweep := lerpf(Tuning.ALARM_SWEEP.x, Tuning.ALARM_SWEEP.y, wound_up())
		for i in lamps.size():
			lamps[i].rotation.y += dt * sweep
			var swell := 0.5 + 0.5 * sin(_phase - fills[i].position.z * 0.11)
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

## The sprinklers come on, everywhere, and stay on. What that looks like follows from the seed.
func rain(layout_seed: int) -> void:
	if deluge == null:
		deluge = Deluge.new()
		add_child(deluge)
		deluge.begin(self, layout_seed)

func _flat(p: Vector3, radius: float, mat: Material) -> void:
	var m := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(radius, radius) * 2
	m.mesh = plane
	m.material_override = mat
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	m.layers = Looks.FLOOR_LAYER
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
