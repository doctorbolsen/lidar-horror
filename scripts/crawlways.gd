class_name Crawlways
extends Node3D
## The maintenance tunnels: a low bore deep under the building that joins its furthest
## corners. You crawl through it, and so does the entity, which is at home there.
##
## Everything down here has its own floor, FLOOR metres below the other one, in the same
## x and z. Whether something is in the tunnels is a question of its height alone:
## see inside(). The map's own cells and paths know nothing about them.
##
## The layout follows from the map without a single random number, so it is the same on
## every computer and no older sound, lamp or room moves because of it. Every
## two hatches are joined by the shortest way with one corner in it, so there are loops.
## Where there are more than CORNERS of them every two neighbours are, and round by the other
## corner too if there is room: a net under all of the building.

const FLOOR := -9.0 ## below the deepest pit (Facility.PIT)
const WIDTH := 1.3
const HEIGHT := 1.1
const NICHE := 0.85 ## how deep the recesses in its walls are
const MARGIN := 4 ## cells from the edge of the building in which a hatch may be, at first
const CORNERS := 4 ## hatches that are near an edge
const VAST := 180 ## cells of bore there should be where there are more hatches than that
const CLEAR := 7 ## cells of corridor between a hatch and the way out, at least
const CELL := Facility.CELL

var fac: Facility
var hatches: Array[CrawlHatch] = [] ## the ones up in the building
var ladders: Array[CrawlHatch] = [] ## and the same ones, seen from below
var bore := {} ## cells it runs under -> the directions it goes on in from there
var niches := {} ## cells with a recess -> which side it is on
var astar := AStar2D.new()
var _mouths := {} ## cells with a hatch
var beast: Burrow ## the entity's part in this
var level := 0.0 ## of the water: 0 dry, 1 up to the roof
var body := StaticBody3D.new()
var look: CrawlLook ## everything you see of them
var clock := 0.0 ## the lamps go by this

static func inside(p: Vector3) -> bool:
	return p.y < FLOOR / 2

static func foot(c: Vector2i) -> Vector3:
	return Vector3((c.x + 0.5) * CELL, FLOOR, (c.y + 0.5) * CELL)

## Where they go. Before anything is built, so that the floor can leave room for the hatches.
func plan(f: Facility) -> void:
	fac = f
	_dig(_choose() if f.hatch_cells.is_empty() else f.hatch_cells)

## Once the building is finished. Whoever wants to see it as well calls dress() after this.
func build(f: Facility) -> void:
	if fac == null:
		plan(f)
	add_child(body)
	_walls()
	for i in hatches.size():
		for h: CrawlHatch in [hatches[i], ladders[i]]:
			h.index = i
			h.ways = self
			add_child(h)

func dress() -> void:
	look = CrawlLook.new()
	add_child(look)
	look.build(self)
	for h in hatches:
		h.dress()

func _process(dt: float) -> void:
	clock += dt

## Is there a hatch in the floor of this cell?
func mouth(c: Vector2i) -> bool:
	return _mouths.has(c)

## How bright the lamp down in this cell is now, CRAWL_DIM to 1. They all breathe alike, but
## never together: of any two next to each other one is always up, round a corner as well.
func glow(c: Vector2i) -> float:
	var at := 0.5 - 0.5 * cos(TAU * (clock / Tuning.CRAWL_BREATH + c.x * 0.45 + c.y * 0.47))
	return lerpf(Tuning.CRAWL_DIM, 1.0, at * at * (3.0 - 2.0 * at))

# --- Queries ---

## The way along the bore between two points in it: the middles of the cells on the way,
## and then the point itself.
func path(from: Vector3, to: Vector3) -> PackedVector3Array:
	var out := PackedVector3Array()
	var a := Vector2i(floori(from.x / CELL), floori(from.z / CELL))
	var b := Vector2i(floori(to.x / CELL), floori(to.z / CELL))
	if not bore.has(a) or not bore.has(b):
		return out
	for c in astar.get_point_path(fac.cid(a), fac.cid(b)):
		out.append(foot(Vector2i(c)))
	out.append(Vector3(to.x, FLOOR, to.z))
	return out

func distance(from: Vector3, to: Vector3) -> float:
	var way := path(from, to)
	var long := 0.0 if not way.is_empty() else INF
	for i in range(1, way.size()):
		long += way[i - 1].distance_to(way[i])
	return long

## The way up that is closest to somebody down there.
func nearest(p: Vector3) -> CrawlHatch:
	var best: CrawlHatch = null
	var d := INF
	for h in ladders:
		var to := distance(p, h.global_position)
		if to < d:
			d = to
			best = h
	return best

## Tucked away in one of its recesses, clear of whatever goes past.
func in_niche(p: Vector3) -> bool:
	var c := Vector2i(floori(p.x / CELL), floori(p.z / CELL))
	if not inside(p) or not niches.has(c):
		return false
	var side: Vector2i = niches[c]
	return (p - foot(c)).dot(Vector3(side.x, 0, side.y)) > WIDTH / 2 - 0.1

# --- The water, once the sprinklers are on ---

## Called with the seconds of rain so far, on every computer alike.
func fill(rain_age: float) -> void:
	level = clampf(rain_age / Tuning.CRAWL_FILL, 0.0, 1.0)

func flooded() -> bool:
	return level >= 1.0

## Height of its surface in the world.
func surface() -> float:
	return FLOOR + level * HEIGHT

## How far under it this camera is: 0 in the air, 1 when all of the picture is murky.
func under(p: Vector3) -> float:
	return smoothstep(-0.04, 0.04, surface() - p.y) if level > 0.0 and inside(p) else 0.0

## How much louder it makes everything that moves through it...
func splash() -> float:
	return lerpf(1.0, Tuning.CRAWL_SPLASH, minf(1.0, level / Tuning.CRAWL_DEEP))

## ...and, once it is deep enough, the share of their speed it leaves them.
func drag() -> float:
	return lerpf(1.0, Tuning.CRAWL_DRAG, clampf((level - Tuning.CRAWL_DEEP) / (1.0 - Tuning.CRAWL_DEEP), 0.0, 1.0))

# --- Layout ---

func _fits(c: Vector2i) -> bool:
	return fac.room_of.get(c, 0) < 0 and not fac.tunnels.has(c) and c != fac.exit_cell \
		and not fac.airlocks.any(func(a: Array) -> bool: return a[0] == c) \
		and not fac.blast_doors.any(func(d: BlastDoor) -> bool: return c in d.cells)

## The hallway cells near its edges that are furthest from each other to walk. Any more than
## CORNERS of them may be anywhere, always as far as can be from those there are.
func _choose() -> Array[Vector2i]:
	var box := fac.bounds()
	var spots: Array[Vector2i] = []
	var margin := MARGIN
	var way_out := fac.cell_pos(fac.exit_cell)
	while spots.size() < 12 and margin < fac.grid.size.x:
		spots.clear()
		var middle := box.grow(-margin)
		for c in fac.cells:
			if _fits(c) and not (middle.has_area() and middle.has_point(c)) and fac.path_distance(way_out, fac.cell_pos(c)) >= CLEAR * CELL:
				spots.append(c)
		margin += 1
	var out: Array[Vector2i] = []
	var near := {}
	for c in spots:
		near[c] = fac.path_distance(way_out, fac.cell_pos(c))
	var anywhere: bool = fac.rules.hatches <= CORNERS # there are no more to come
	while out.size() < fac.rules.hatches:
		var best := Vector2i.MAX
		for c in spots:
			if best == Vector2i.MAX or near[c] > near[best]:
				best = c
		if best == Vector2i.MAX or out.size() >= 2 and near[best] < 5 * CELL or not anywhere and out.size() == CORNERS:
			if anywhere:
				break
			anywhere = true
			for c in fac.cells:
				if _fits(c) and not near.has(c) and fac.path_distance(way_out, fac.cell_pos(c)) >= CLEAR * CELL:
					spots.append(c)
					near[c] = out.reduce(func(d: float, o: Vector2i) -> float: return minf(d, fac.path_distance(fac.cell_pos(o), fac.cell_pos(c))), INF)
			continue
		for c in spots:
			var d := fac.path_distance(fac.cell_pos(best), fac.cell_pos(c))
			near[c] = d if out.is_empty() else minf(near[c], d)
		out.append(best)
	return out

func _dig(mouths: Array[Vector2i]) -> void:
	for c in mouths:
		bore.get_or_add(c, [])
	# Every pair, or every two neighbours, the one with the most to gain first, by
	# whichever corner needs the least digging
	var pairs: Array[Array] = []
	for i in mouths.size():
		for j in range(i + 1, mouths.size()):
			if mouths.size() > CORNERS and _between(mouths, mouths[i], mouths[j]):
				continue
			var off := (mouths[i] - mouths[j]).abs()
			pairs.append([fac.path_distance(fac.cell_pos(mouths[i]), fac.cell_pos(mouths[j])) / CELL - off.x - off.y, mouths[i], mouths[j]])
	pairs.sort_custom(func(x: Array, y: Array) -> bool: return x[0] > y[0] or x[0] == y[0] and x[1] < y[1])
	for p in pairs:
		var best: Array[Vector2i] = []
		var least := INF
		for corner: Vector2i in [Vector2i(p[1].x, p[2].y), Vector2i(p[2].x, p[1].y)]:
			var run := _round(p[1], corner, p[2])
			var fresh := run.filter(func(c: Vector2i) -> bool: return not bore.has(c)).size()
			if fresh < least:
				least = fresh
				best = run
		_open(best)
	# And then round by the other corner as well, where there is rock enough between. If that
	# does not come to much, with less of it
	for near: int in [2, 4, 6] if mouths.size() > CORNERS else []:
		if near > 2 and bore.size() >= VAST:
			break
		for p in pairs:
			for corner: Vector2i in [Vector2i(p[1].x, p[2].y), Vector2i(p[2].x, p[1].y)]:
				var run := _round(p[1], corner, p[2])
				var beside := 0
				for i in range(1, run.size()):
					var side := Vector2i(run[i].y - run[i - 1].y, run[i].x - run[i - 1].x)
					if not bore.has(run[i]) and (bore.has(run[i] + side) or bore.has(run[i] - side)):
						beside += 1
				if beside <= near:
					_open(run)
	for c: Vector2i in bore:
		astar.add_point(fac.cid(c), Vector2(c))
	for c: Vector2i in bore:
		for d: Vector2i in bore[c]:
			astar.connect_points(fac.cid(c), fac.cid(c + d))
	# Somewhere to squeeze into, in every third straight stretch
	var at := 0
	for c: Vector2i in bore:
		var ways: Array = bore[c]
		if ways.size() == 2 and ways[0] == -ways[1] and not c in mouths:
			if at % 3 == 1:
				niches[c] = Vector2i(ways[0].y, ways[0].x) * (1 if at % 2 else -1)
			at += 1
	for c in mouths:
		_mouths[c] = true
		var h := CrawlHatch.new()
		h.position = fac.cell_pos(c)
		hatches.append(h)
		var l := CrawlHatch.new()
		l.below = true
		l.position = foot(c)
		ladders.append(l)

## Is there another hatch on the way from one to the other? Whoever joins only those with
## none has joined them all, and every crossing of theirs is near a way up.
static func _between(mouths: Array[Vector2i], a: Vector2i, b: Vector2i) -> bool:
	return mouths.any(func(c: Vector2i) -> bool: return c != a and c != b and (c - a).length_squared() + (c - b).length_squared() < (a - b).length_squared())

## The cells from one to another in the same row or column, without the last.
func _straight(from: Vector2i, to: Vector2i) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var step := (to - from).sign()
	while from != to:
		out.append(from)
		from += step
	return out

## All the cells from one to another by way of a corner.
func _round(from: Vector2i, corner: Vector2i, to: Vector2i) -> Array[Vector2i]:
	var out := _straight(from, corner)
	out.append_array(_straight(corner, to))
	out.append(to)
	return out

func _open(run: Array[Vector2i]) -> void:
	for i in range(1, run.size()):
		_join(run[i - 1], run[i])

func _join(a: Vector2i, b: Vector2i) -> void:
	for pair: Array in [[a, b - a], [b, a - b]]:
		var ways: Array = bore.get_or_add(pair[0], [])
		if not ways.has(pair[1]):
			ways.append(pair[1])

# --- Its shell, for everything that bumps into it ---

func _walls() -> void:
	var half := WIDTH / 2
	for c: Vector2i in bore:
		var p := foot(c)
		_box(p + Vector3(0, -0.1, 0), Vector3(CELL, 0.2, CELL))
		_box(p + Vector3(0, HEIGHT + 0.1, 0), Vector3(CELL, 0.2, CELL))
		for d in Facility.DIRS:
			var out := Vector3(d.x, 0, d.y)
			var side := Vector3(-d.y, 0, d.x)
			if bore[c].has(d): # goes on: a wall on either hand
				for s: float in [-1.0, 1.0]:
					var long := CELL / 2 - half
					_box(p + out * (half + long / 2) + side * s * (half + 0.1) + Vector3.UP * HEIGHT / 2, (out * long + side * 0.2).abs() + Vector3.UP * HEIGHT)
			elif niches.get(c) == d:
				_box(p + out * (half + NICHE + 0.1) + Vector3.UP * HEIGHT / 2, (out * 0.2 + side * (WIDTH + 0.4)).abs() + Vector3.UP * HEIGHT)
				for s: float in [-1.0, 1.0]:
					_box(p + out * (half + NICHE / 2) + side * s * (half + 0.1) + Vector3.UP * HEIGHT / 2, (out * NICHE + side * 0.2).abs() + Vector3.UP * HEIGHT)
			else:
				_box(p + out * (half + 0.1) + Vector3.UP * HEIGHT / 2, (out * 0.2 + side * WIDTH).abs() + Vector3.UP * HEIGHT)

func _box(at: Vector3, size: Vector3) -> void:
	var s := CollisionShape3D.new()
	var b := BoxShape3D.new()
	b.size = size
	s.shape = b
	s.position = at
	body.add_child(s)
