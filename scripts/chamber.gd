class_name Chamber
extends RefCounted
## The entity's chamber: a room with a free-standing vault in it, and what is left of
## that. The vault fills the middle cell. Its walls stand on the edges of that cell, are
## 70 cm of steel, concrete and steel, and were braced again each time it nearly got
## through. The one way in is a round door, facing the observation deck. The door went
## last: it lies wedged in the deck's window, and claw marks lead out of the hole,
## round the vault, and up through the ceiling.
##
## Part of the building, so it draws on the seeded global random generator in a fixed
## order. Measurements are in the vault's own frame: the origin on the floor in its
## middle, Z towards the deck, and `b` the side (1 or -1 along X) the ceiling fell on.

const EDGE := 2.0 ## from the middle to the middle of a wall
const HALF := 0.34 ## half as thick as a wall
const EYE := Vector2(0, 1.3) ## middle of the round doorway
const BORE := 1.45 ## its radius
const TORN := Vector2(-68, 44) ## degrees round the doorway, from b's side, that came out with the hinges
const WIDE := 2.36 ## half the length of a wall
const FLAT_ON_WALL := 0.4 ## how far the battered walls stand out: the entity still crawls on them

var fac: Facility
var at := Transform3D() ## from the vault's frame to the building's
var b := 1.0
var gap := 1.0 ## the end of the deck its door is at, along X; the windows are at the other
var shell := Kit.new() ## big and solid
var small := Kit.new() ## too small to throw a shadow
var skin := Looks.metal(Color(0.36, 0.39, 0.36), 0.34)
var stripes := Looks.metal(Color(0.3, 0.3, 0.3), 100.0)
var primer := Looks.metal(Color(0.30, 0.085, 0.05))
var bare := Looks.metal(Color(0.47, 0.48, 0.48), -100.0, 1.0)
var iron := Heavy.iron()
var stone := Heavy.concrete()
var black := Looks.paint(Color(0.02, 0.02, 0.022), 0.6)
var fluid := Looks.paint(Color(0.015, 0.012, 0.012), 0.15)
var ink := Heavy._ink(Color(0.02, 0.02, 0.022), 0.15)
var pale := Heavy._ink(Color(0.55, 0.53, 0.46), 0.3)

## While the map is laid out: the middle cell is walled in, but for one doorway.
static func seal(f: Facility) -> void:
	for d in Facility.DIRS:
		f.edges.erase(f._edge(f.lair, f.lair + d))
	f.edges[f._edge(f.lair, f.lair + f.deck_way)] = true

## Is this edge one of the vault's walls, or its doorway? Those are built here.
static func owns(f: Facility, a: Vector2i, c: Vector2i) -> bool:
	return f.lair in [a, c] and f.kind_at(a) == Facility.Kind.CONTAINMENT and f.kind_at(c) == Facility.Kind.CONTAINMENT

func _init(f: Facility) -> void:
	fac = f
	var out := Vector3(f.deck_way.x, 0, f.deck_way.y)
	at = Transform3D(Basis(Vector3.UP.cross(out), Vector3.UP, out), f.cell_pos(f.lair))
	b = signf(_here(f.breach).x)
	for d in Facility.DIRS:
		if f.is_open(f.lair + f.deck_way + d, f.lair + f.deck_way * 2 + d) and d not in [f.deck_way, -f.deck_way]:
			gap = signf(_here(f.lair + d).x)

func _here(c: Vector2i) -> Vector3:
	return at.affine_inverse() * fac.cell_pos(c)

func build() -> void:
	_front()
	_braced_walls()
	_corners()
	_door()
	_restraint()
	_overhead()
	_trail()
	_debris()
	_lamp()
	_breach()
	_battered_walls()
	_deck()
	_put(shell)
	_put(small).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for d in Facility.DIRS: # nothing crawls over the braces
		fac.depth[[fac.lair, d]] = 9.0
		fac.depth[[fac.lair + d, -d]] = 9.0

func _put(k: Kit, from := Vector3.ZERO) -> MeshInstance3D:
	fac._put(k, at * from, at.basis)
	return fac.get_child(-1).get_child(0)

# --- Bent plate ---

## A surface through rows of points, facing `out`, or towards `middle` if given
## (away from it if `sense` is -1).
func _sheet(k: Kit, rows: Array[PackedVector3Array], mat: Material, out: Vector3, middle := Vector3.INF, sense := 1.0) -> void:
	var wide := rows[0].size()
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var uv := PackedVector2Array()
	var index := PackedInt32Array()
	for r in rows.size():
		for c in wide:
			var p := rows[r][c]
			var face := (rows[r][mini(c + 1, wide - 1)] - rows[r][maxi(c - 1, 0)]).cross(rows[mini(r + 1, rows.size() - 1)][c] - rows[maxi(r - 1, 0)][c])
			var toward := out if middle == Vector3.INF else (middle - p) * sense
			face = face.normalized() if face.length_squared() > 1e-9 else toward.normalized()
			v.append(p)
			n.append(face if face.dot(toward) >= 0.0 else -face)
			uv.append(Vector2.ZERO)
	for r in rows.size() - 1:
		for c in wide - 1:
			var i := r * wide + c
			for t: Array in [[i, i + 1, i + wide], [i + 1, i + wide + 1, i + wide]]:
				var flat := (v[t[1]] - v[t[0]]).cross(v[t[2]] - v[t[0]])
				if flat.length_squared() < 1e-9:
					continue
				index.append_array(t if flat.dot(n[t[0]] + n[t[1]] + n[t[2]]) < 0.0 else [t[0], t[2], t[1]])
	k._add(mat, v, n, uv, index)

## Dents: [middle, how deep, how wide]. How far they push the wall out at a point.
func _bulge(dents: Array, p: Vector2) -> float:
	var out := 0.0
	for d: Array in dents:
		out += float(d[1]) * exp(-p.distance_squared_to(d[0]) / (d[2] * d[2]))
	return out

## One face of a wall (`x` along it, `y` up), `z` out from its middle.
func _face(k: Kit, wall: Transform3D, z: float, dents: Array, mat: Material) -> void:
	var rows: Array[PackedVector3Array] = []
	for r in 17:
		var row := PackedVector3Array()
		for c in 25:
			var p := Vector2(-WIDE + c * WIDE / 12.0, -0.02 + r * 0.19)
			row.append(wall * Vector3(p.x, p.y, z + _bulge(dents, p)))
		rows.append(row)
	_sheet(k, rows, mat, wall.basis.z * signf(z))

## The same, with a hole: `ring` is [angle, radius] all the way round `middle`.
## `reach` stops it that far from the hole, for what is covered up beyond that.
func _face_round(k: Kit, wall: Transform3D, z: float, dents: Array, mat: Material, middle: Vector2, ring: PackedVector2Array, reach := INF) -> void:
	var rows: Array[PackedVector3Array] = []
	var steps := 1 if dents.is_empty() else (2 if reach < INF else 10)
	for r in steps + 1:
		var row := PackedVector3Array()
		for q in ring:
			var way := Vector2.from_angle(q.x)
			var far := _to_rim(middle, way)
			var p := middle + way * lerpf(minf(q.y, far), minf(far, q.y + reach), pow(float(r) / steps, 1.5))
			row.append(wall * Vector3(p.x, p.y, z + _bulge(dents, p)))
		rows.append(row)
	_sheet(k, rows, mat, wall.basis.z * signf(z))

func _to_rim(middle: Vector2, way: Vector2) -> float:
	var x := ((WIDE if way.x > 0.0 else -WIDE) - middle.x) / way.x if absf(way.x) > 1e-5 else INF
	var y := ((3.02 if way.y > 0.0 else -0.02) - middle.y) / way.y if absf(way.y) > 1e-5 else INF
	return minf(x, y)

## Angles all round, with one exactly at each corner of the wall.
func _angles(middle: Vector2, n: int) -> Array[float]:
	var out: Array[float] = []
	for i in n:
		out.append(i * TAU / n)
	for x: float in [-WIDE, WIDE]:
		for y: float in [-0.02, 3.02]:
			out.append(fposmod((Vector2(x, y) - middle).angle(), TAU))
	out.sort()
	out.append(TAU)
	return out

## The thickness of the wall, seen inside a hole broken through it.
func _broken_rim(k: Kit, wall: Transform3D, dents: Array, middle: Vector2, ring: PackedVector2Array) -> void:
	var rows: Array[PackedVector3Array] = []
	for r in 5:
		var row := PackedVector3Array()
		for q in ring:
			var way := Vector2.from_angle(q.x)
			var rough := randf_range(-0.035, 0.05) if r in [1, 2, 3] else 0.0
			var p := middle + way * minf(q.y + rough, _to_rim(middle, way))
			row.append(wall * Vector3(p.x, p.y, lerpf(-0.31, 0.31, r / 4.0) + _bulge(dents, p)))
		rows.append(row)
	_sheet(k, rows, stone, Vector3.ZERO, wall * Vector3(middle.x, middle.y, 0))

## A piece of a thick ring, or all of it. Angles in degrees; `warp` bends it, and
## `cap` leaves out the face that something else covers.
func _arc(k: Kit, on: Transform3D, near: float, far: float, z0: float, z1: float, from: float, to: float, mat: Material, warp := Callable(), cap := 0.0) -> void:
	var n := maxi(2, int(absf(to - from) / 7.0))
	var line := func(r: float, z: float) -> PackedVector3Array:
		var row := PackedVector3Array()
		for i in n + 1:
			var way := Vector2.from_angle(deg_to_rad(lerpf(from, to, float(i) / n)))
			var p := Vector3(way.x * r, way.y * r, z)
			row.append(on * (warp.call(p) if warp.is_valid() else p))
		return row
	for side: Array in [[z1, 1.0], [z0, -1.0]]:
		if side[1] == -cap:
			continue
		var rows: Array[PackedVector3Array] = []
		var steps := 9 if far - near > 0.6 else 1
		for r in steps + 1:
			rows.append(line.call(lerpf(near, far, float(r) / steps), side[0]))
		_sheet(k, rows, mat, on.basis.z * side[1])
	var hub := on * Vector3(0, 0, (z0 + z1) / 2)
	if near > 0.01:
		_sheet(k, [line.call(near, z0), line.call(near, z1)] as Array[PackedVector3Array], mat, Vector3.ZERO, hub)
	_sheet(k, [line.call(far, z0), line.call(far, z1)] as Array[PackedVector3Array], mat, Vector3.ZERO, hub, -1.0)
	if absf(to - from) < 359.0:
		for a: float in [from, to]:
			var way := Vector2.from_angle(deg_to_rad(a))
			var along := on.basis * Vector3(-way.y, way.x, 0) * (1.0 if a == to else -1.0)
			var corner := func(r: float, z: float) -> Vector3:
				var p := Vector3(way.x * r, way.y * r, z)
				return on * (warp.call(p) if warp.is_valid() else p)
			_sheet(k, [PackedVector3Array([corner.call(near, z0), corner.call(far, z0)]), PackedVector3Array([corner.call(near, z1), corner.call(far, z1)])] as Array[PackedVector3Array], mat, along)

## A bar bent to follow a dented wall, from one place on it to another.
func _band(k: Kit, wall: Transform3D, from: Vector2, to: Vector2, size: Vector2, lift: float, dents: Array, mat: Material) -> void:
	var n := maxi(1, int(from.distance_to(to) / 0.36)) if not dents.is_empty() else 1
	var last := Vector3.ZERO
	for i in n + 1:
		var p := from.lerp(to, float(i) / n)
		var here := Vector3(p.x, p.y, HALF + _bulge(dents, p) + lift)
		if i > 0:
			var x := (here - last).normalized()
			var y := Vector3.BACK.cross(x).normalized()
			k.box(wall * ((here + last) / 2), Vector3(here.distance_to(last) + 0.015, size.x, size.y), mat, false, wall.basis * Basis(x, y, x.cross(y)), 0.008)
		last = here

## Lettering on a dented wall: the strokes of Heavy's big stencil.
func _nought(wall: Transform3D, middle: Vector2, tall: float, dents: Array) -> void:
	var unit := tall / 4.8
	for s: Array in Heavy.STROKES["0"]:
		var from := (Vector2(minf(s[0], s[2]), minf(s[1], s[3])) - Vector2(1, 2)) * unit - Vector2.ONE * unit * 0.4
		var to := (Vector2(maxf(s[0], s[2]), maxf(s[1], s[3])) - Vector2(1, 2)) * unit + Vector2.ONE * unit * 0.4
		var rows: Array[PackedVector3Array] = []
		for r in 7:
			var row := PackedVector3Array()
			for c in 7:
				var p := middle + Vector2(lerpf(from.x, to.x, c / 6.0), lerpf(from.y, to.y, r / 6.0))
				row.append(wall * Vector3(p.x, p.y, HALF + 0.012 + _bulge(dents, p)))
			rows.append(row)
		_sheet(small, rows, pale, wall.basis.z)

## Bent bars and wires, through some points.
func _wire(k: Kit, points: Array[Vector3], thick: float, mat: Material) -> void:
	for i in points.size() - 1:
		k.pipe(points[i], points[i + 1], thick, mat)

func _hanging_wire(k: Kit, top: Vector3, long: float) -> void:
	var points: Array[Vector3] = [top]
	var lean := Vector3(randf_range(-0.12, 0.12), 0, randf_range(-0.12, 0.12))
	for i in 4:
		points.append(top + Vector3.DOWN * long * (i + 1) / 4.0 + lean * (i + 1) * 0.5 * (1.0 if i < 3 else 0.3))
	_wire(k, points, randf_range(0.009, 0.02), black)

## Chain through some points, each link turned a quarter from the last.
func _chain(points: Array[Vector3], size := 0.055) -> void:
	var step := size * 1.5
	var link := small._primitive("link", func() -> Mesh:
		var m := TorusMesh.new()
		m.inner_radius = 0.7
		m.outer_radius = 1.3
		m.rings = 8
		m.ring_segments = 4
		return m)
	var over := 0.0
	var n := 0
	for i in points.size() - 1:
		var way := points[i + 1] - points[i]
		var long := way.length()
		var turn := Basis(Quaternion(Vector3.RIGHT, way.normalized())) if way.normalized().dot(Vector3.RIGHT) > -0.99 else Basis(Vector3.UP, PI)
		while over < long:
			small._place(link, Transform3D(turn * Basis(Vector3.RIGHT, n % 2 * PI / 2 + 0.35) * Basis.from_scale(Vector3(1.6, 1, 1) * size * 0.62), points[i] + way * over / long), iron)
			over += step
			n += 1
		over -= long

func _any_turn() -> Basis:
	return Basis.from_euler(Vector3(randf_range(-0.6, 0.6), randf() * TAU, randf_range(-0.6, 0.6)))

## Lumps of concrete heaped up around a point, biggest at the bottom.
func _rubble(k: Kit, middle: Vector3, spread: float, pieces: int) -> void:
	var mats: Array[Material] = [stone, stone, fac.wall_mat]
	for i in pieces:
		var far := spread * sqrt(randf())
		var a := randf() * TAU
		var size := Vector3(randf_range(0.5, 1.0), randf_range(0.25, 0.6), randf_range(0.4, 0.9)) * lerpf(0.75, 0.16, float(i) / pieces)
		var y := maxf(0.0, 0.42 * (1.0 - far / spread)) + size.y * 0.3
		k.box(middle + Vector3(cos(a) * far, y, sin(a) * far), size, mats.pick_random(), false, _any_turn(), 0.03)
	k.solid_box(middle + Vector3.UP * 0.25, Vector3(spread * 1.2, 0.5, spread * 1.2))

# --- The vault ---

## The wall with the doorway. One side of it went with the hinges.
func _front() -> void:
	var wall := Transform3D(Basis(), Vector3(0, 0, EDGE))
	var angles := _angles(EYE, 120)
	var bite: Array[float] = []
	for i in 26:
		bite.append(randf())
	var ring := func(extra: float) -> PackedVector2Array:
		var out := PackedVector2Array()
		for a in angles:
			var deg := _from_b(rad_to_deg(a))
			var r := BORE
			if deg > TORN.x and deg < TORN.y:
				var along := (deg - TORN.x) / (TORN.y - TORN.x)
				var w := smoothstep(0.0, 0.10, along) * smoothstep(1.0, 0.86, along)
				r += w * (lerpf(0.10, 0.52, bite[int(along * 25.9)]) + extra)
			out.append(Vector2(a, r))
		return out
	var core: PackedVector2Array = ring.call(0.0)
	var torn_skin: PackedVector2Array = ring.call(0.12)
	_face_round(shell, wall, HALF, [], skin, EYE, torn_skin)
	_face_round(shell, wall, HALF - 0.04, [], stone, EYE, core, 0.35)
	_face_round(shell, wall, -HALF, [], bare, EYE, ring.call(0.06))
	_face_round(shell, wall, -HALF + 0.03, [], stone, EYE, core, 0.35)
	_broken_rim(shell, wall, [], EYE, core)
	_peeled(shell, wall, [], EYE, torn_skin, func(a: float) -> bool: return _from_b(a) > TORN.x + 8 and _from_b(a) < TORN.y - 8, 0.34, 0.16)
	# The lining steps inwards, and stops where the wall broke
	var on := wall * Transform3D(Basis(), Vector3(EYE.x, EYE.y, 0))
	var from := _at_b(TORN.y - 6.0)
	var to := _at_b(TORN.x + 6.0 + 360.0)
	for step: Array in [[1.41, 0.10, HALF, bare], [1.36, -0.12, 0.10, iron], [1.31, -HALF - 0.02, -0.12, bare], [1.75, HALF, HALF + 0.13, bare]]:
		_arc(shell, on, step[0], 1.82 if step[0] > 1.5 else 1.47, step[1], step[2], from, to, step[3])
	_arc(shell, on, BORE, 1.76, HALF, HALF + 0.10, from, to, iron)
	for i in 30: # bolts round the collar, and the sockets the door's own bolts went into
		var deg := i * 12.0
		var rel := _from_b(deg)
		if (rel > TORN.x - 4 and rel < TORN.y + 4) or EYE.y + sin(deg_to_rad(deg)) * 1.6 < 0.05:
			continue
		var way := Vector3(cos(deg_to_rad(deg)), sin(deg_to_rad(deg)), 0)
		small.cyl(on * (way * 1.61 + Vector3(0, 0, HALF + 0.11)), 0.036, 0.05, bare, false, Basis(Vector3.RIGHT, PI / 2), -1.0, 6)
		if i % 2:
			continue
		var across := Basis(Quaternion(Vector3.UP, way))
		small.cyl(on * (way * 1.405 + Vector3(0, 0, 0.22)), 0.062, 0.02, black, false, across, -1.0, 12)
		if i % 4 == 0: # and some are in there still, sheared off
			small.cyl(on * (way * 1.37 + Vector3(0, 0, 0.22)), 0.05, 0.10, bare, false, across * Basis(Vector3.RIGHT, 0.12), 0.043, 12)
	# Reinforcement, frayed and dragged outwards
	for i in 9:
		var y := 0.25 + i * 0.24
		var root := EYE.x + BORE * cos(asin(clampf((y - EYE.y) / BORE, -1.0, 1.0)))
		if y > EYE.y + BORE * sin(deg_to_rad(TORN.y)) + 0.1:
			continue
		for z: float in [-0.16, 0.14]:
			var long := randf_range(0.15, 0.5)
			var start := Vector3(b * (root + 0.62), y, EDGE + z)
			var bend := Vector3(b * (root + 0.12), y + randf_range(-0.04, 0.04), EDGE + z + 0.06)
			_wire(small, [start, bend, bend + Vector3(-b * long * 0.6, randf_range(-0.05, 0.08), long * 0.35), bend + Vector3(-b * long * 0.75, randf_range(-0.22, 0.05), long * 0.9)], 0.014, fac.pipe_mat)
	for x: float in [1.62, 1.86]:
		var y := randf_range(0.3, 0.6)
		_wire(small, [Vector3(b * x, 0, EDGE + 0.05), Vector3(b * x, y, EDGE + 0.06), Vector3(b * (x - 0.1), y + 0.25, EDGE + 0.42)], 0.016, fac.pipe_mat)
	# One hinge is still on the wall, with nothing on it
	var hinge := Vector3(b * 1.98, 2.62, EDGE + HALF + 0.13)
	shell.box(hinge + Vector3(0, 0, -0.06), Vector3(0.36, 0.5, 0.10), bare, false, Basis(Vector3.BACK, b * 0.14), 0.02)
	for i in 3:
		shell.cyl(hinge + Vector3(-b * 0.12, -0.16 + i * 0.16, 0.08), 0.085, 0.12, iron, false, Basis(Vector3.BACK, b * 0.14 + i * 0.05), -1.0, 16)
	shell.solid_box(Vector3(-b * 1.76, 1.5, EDGE), Vector3(1.2, 3.0, HALF * 2 + 0.1))
	shell.solid_box(Vector3(b * 2.06, 1.5, EDGE), Vector3(0.6, 3.0, HALF * 2))
	shell.solid_box(Vector3(0, 2.84, EDGE), Vector3(4.6, 0.32, HALF * 2))

## Degrees round the doorway from the side that broke: -180 to 180, up from level.
func _from_b(deg: float) -> float:
	return wrapf(deg if b > 0.0 else 180.0 - deg, -180.0, 180.0)

func _at_b(rel: float) -> float:
	return rel if b > 0.0 else 180.0 - rel

## Plate curling outwards from the edge of a hole, wherever `where` says.
func _peeled(k: Kit, wall: Transform3D, dents: Array, middle: Vector2, ring: PackedVector2Array, where: Callable, long: float, lift: float) -> void:
	for i in ring.size() - 1:
		if not where.call(rad_to_deg(ring[i].x)) or randf() < 0.25:
			continue
		var p: Array[Vector3] = []
		for q: Vector2 in [ring[i], ring[i + 1]]:
			var e := middle + Vector2.from_angle(q.x) * minf(q.y, _to_rim(middle, Vector2.from_angle(q.x)))
			p.append(Vector3(e.x, e.y, HALF + _bulge(dents, e)))
		var mid := (p[0] + p[1]) / 2
		var inward := Vector3(middle.x - mid.x, middle.y - mid.y, 0).normalized()
		var far := randf_range(0.4, 1.0)
		var bow := inward * long * 0.12 * far + Vector3.BACK * lift * far
		var tip := mid - inward * long * 0.45 * far + Vector3.BACK * (lift + long * 0.55) * far
		k.shard(wall * p[0], wall * p[1], wall * (p[0] + bow), skin)
		k.shard(wall * p[1], wall * (p[1] + bow), wall * (p[0] + bow), skin)
		k.shard(wall * (p[0] + bow), wall * (p[1] + bow), wall * tip, skin)

## The other three walls: beaten outwards from inside, and braced from outside, again
## and again. On the side the ceiling fell it had nearly got through before the door went.
func _braced_walls() -> void:
	for i in 3:
		var out: Vector3 = [Vector3.FORWARD, Vector3(-b, 0, 0), Vector3(b, 0, 0)][i]
		var wall := Transform3D(Basis(Vector3.UP.cross(out), Vector3.UP, out), out * EDGE)
		var dents := []
		for n in 3:
			dents.append([Vector2(-1.25 + n * 1.25 + randf_range(-0.3, 0.3), randf_range(0.8, 2.2)), randf_range(0.10, 0.24), randf_range(0.28, 0.46)])
		if i < 2:
			_face(shell, wall, HALF, dents, skin)
			_face(shell, wall, -HALF, dents, bare)
			_nought(wall, Vector2(0, 1.5), 1.15, dents)
		else:
			_wound(wall, dents)
		_braces(wall, dents, i)
		shell.solid_box(wall * Vector3(0, 1.5, 0), (wall.basis.x.abs() * WIDE + wall.basis.z.abs() * (HALF + 0.06)) * 2 + Vector3.UP * 3.0)
		for n in dents.size(): # scored by the same four claws, over and over
			if i == 2 and n == 1:
				continue # nothing left there to score
			var p: Vector2 = dents[n][0]
			for claw in 4:
				var from := Vector2(p.x + (claw - 1.5) * 0.085, p.y + 0.42 + claw % 2 * 0.07)
				_scratch(wall, dents, from, from + Vector2(0.10, -0.85))

## A claw mark: a strip with no thickness to it, facing `out`.
func _mark(from: Vector3, to: Vector3, wide: float, out: Vector3, mat: Material) -> void:
	var side := (to - from).cross(out).normalized() * wide / 2
	_sheet(small, [PackedVector3Array([from - side, from + side]), PackedVector3Array([to - side, to + side])] as Array[PackedVector3Array], mat, out)

func _scratch(wall: Transform3D, dents: Array, from: Vector2, to: Vector2) -> void:
	var last := Vector3.ZERO
	for i in 6:
		var p := from.lerp(to, i / 5.0)
		var here := Vector3(p.x, p.y, -HALF - 0.012 + _bulge(dents, p))
		if i > 0:
			_mark(wall * last, wall * here, 0.026, -wall.basis.z, black)
		last = here

## A hole as big as its head, with the reinforcement bowed out but holding.
func _wound(wall: Transform3D, dents: Array) -> void:
	var middle := Vector2(b * 0.75, 1.55) # towards the back
	dents[1] = [middle, 0.30, 0.62]
	dents[2 if b > 0.0 else 0] = [Vector2(b * 1.5, 0.7), 0.12, 0.3]
	var ring := PackedVector2Array()
	var wide := PackedVector2Array()
	for a in _angles(middle, 64):
		var r := randf_range(0.36, 0.56)
		ring.append(Vector2(a, r))
		wide.append(Vector2(a, r + 0.13))
	for set_of: PackedVector2Array in [ring, wide]:
		set_of[-1].y = set_of[0].y
	_face_round(shell, wall, HALF, dents, skin, middle, wide)
	_face_round(shell, wall, HALF - 0.05, dents, stone, middle, ring, 0.3)
	_face_round(shell, wall, -HALF, dents, bare, middle, wide)
	_face_round(shell, wall, -HALF + 0.04, dents, stone, middle, ring, 0.3)
	_broken_rim(shell, wall, dents, middle, ring)
	_peeled(shell, wall, dents, middle, wide, func(_a: float) -> bool: return true, 0.3, 0.10)
	for i in 5:
		var off := -0.4 + i * 0.2
		var half := sqrt(0.62 * 0.62 - off * off)
		for up: bool in [true, false]:
			var points: Array[Vector3] = []
			for n in 7:
				var t := lerpf(-half, half, n / 6.0)
				var p := middle + (Vector2(off, t) if up else Vector2(t, off))
				points.append(wall * Vector3(p.x, p.y, 0.12 + 0.30 * exp(-(p - middle).length_squared() / 0.2) + (0.03 if up else 0.0) + _bulge(dents, p)))
			if i == 2: # these two have gone
				points = points.slice(0, 3)
			_wire(small, points, 0.015, fac.pipe_mat)

## Columns first; then red channels across them; then props down to the floor.
func _braces(wall: Transform3D, dents: Array, side: int) -> void:
	var columns: Array[float] = [-1.55, 1.55]
	if side < 2:
		columns = [-1.55, -0.78, 0.78, 1.55]
	for x in columns:
		_band(shell, wall, Vector2(x, 0), Vector2(x, 3), Vector2(0.03, 0.15), 0.07, dents, iron)
		_band(shell, wall, Vector2(x, 0), Vector2(x, 3), Vector2(0.17, 0.025), 0.15, dents, iron)
	for y: float in [0.62, 2.42]:
		if side == 2: # snapped at the hole, and sprung away
			for s: float in [-1.0, 1.0]:
				var end := Vector2(b * 0.75 + s * 0.35, y)
				var reach := Vector2(s * 2.05, y)
				_band(shell, wall, reach, end, Vector2(0.20, 0.07), 0.20, dents, primer)
			continue
		_band(shell, wall, Vector2(-2.05, y), Vector2(2.05, y), Vector2(0.20, 0.07), 0.20, dents, primer)
		for x in columns:
			small.cyl(wall * Vector3(x, y, HALF + 0.27 + _bulge(dents, Vector2(x, y))), 0.045, 0.06, bare, false, wall.basis * Basis(Vector3.RIGHT, PI / 2), -1.0, 6)
	for s: float in [-1.0, 1.0]:
		var foot := Vector3(s * 1.16, 0.14, 1.28)
		var head := Vector3(s * 1.16, 2.42, HALF + 0.30)
		shell.box(wall * (foot + Vector3(0, -0.02, 0)), Vector3(0.44, 0.26, 0.40), stone, true, wall.basis, 0.03)
		for x: float in [-0.13, 0.13]:
			small.cyl(wall * (foot + Vector3(x, 0.13, 0.12)), 0.025, 0.07, bare, false, Basis(), -1.0, 6)
		if side == 2: # the props on this side did not hold: one lies flat, one is bent double
			var knee := foot.lerp(head, 0.45) + Vector3(s * 0.12, 0, 0.12)
			_beam(wall, foot, knee, primer)
			if s == b:
				_beam(wall, knee, knee + Vector3(0.10, 0.10, 0.42), primer)
			else:
				_beam(wall, knee, head, primer)
			continue
		_beam(wall, foot, head, primer)
		shell.box(wall * (head + Vector3(0, 0, -0.04)), Vector3(0.36, 0.36, 0.05), iron, false, wall.basis)
		var way := (head - foot).normalized()
		shell.solid_box(wall * ((foot + head) / 2), Vector3(0.18, foot.distance_to(head), 0.18), wall.basis * Basis(Vector3.RIGHT, way, Vector3.RIGHT.cross(way)))
	for n in 3 - int(side == 2): # each round is dated, and they come closer together
		var said: String = ["REINFORCED  3 71", "REINFORCED  9 71", "REINFORCED  10 71"][n]
		small.text(wall * Vector3(columns[n % columns.size()] + 0.02, [1.15, 1.95, 1.15][n], HALF + 0.17 + _bulge(dents, Vector2(columns[n % columns.size()], 1.4)) + 0.01), said, 0.085, pale, wall.basis * Basis(Vector3.BACK, PI / 2))

## A rolled steel joist between two points in a wall's frame.
func _beam(wall: Transform3D, from: Vector3, to: Vector3, mat: Material) -> void:
	var y := (to - from).normalized()
	var z := Vector3.RIGHT.cross(y).normalized()
	var turn := Basis(y.cross(z), y, z)
	var long := from.distance_to(to)
	shell.box(wall * ((from + to) / 2), Vector3(0.025, long, 0.15), mat, false, wall.basis * turn, 0.0)
	for s: float in [-1.0, 1.0]:
		shell.box(wall * ((from + to) / 2 + turn.z * s * 0.08), Vector3(0.17, long, 0.028), mat, false, wall.basis * turn, 0.006)

## A pier at each corner, and what they thought people should be told.
func _corners() -> void:
	for x: float in [-1.0, 1.0]:
		for z: float in [-1.0, 1.0]:
			var p := Vector3(x, 0, z) * 2.36
			shell.box(p + Vector3.UP * 1.5, Vector3(0.52, 3.0, 0.52), skin, true, Basis(), 0.03)
			for y: float in [0.42, 1.5, 2.62]:
				shell.box(p + Vector3.UP * y, Vector3(0.58, 0.10, 0.58), iron, false, Basis(), 0.012)
			for i in 6:
				small.cyl(p + Vector3((i % 3 - 1) * 0.2, 0.42 + i / 3 * 2.2, 0.295 * z), 0.026, 0.04, bare, false, Basis(Vector3.RIGHT, PI / 2), -1.0, 6)
	var post := Vector3(-b * 2.36, 0, 2.36 + 0.262)
	small.text(post + Vector3(0.085, 0.98, 0.002), "CELL 0", 0.30, pale, Basis(Vector3.BACK, PI / 2))
	small.text(post * Vector3(-1, 1, 1) + Vector3(0.05, 2.06, 0.002), "TWO-PERSON RULE", 0.10, pale, Basis(Vector3.BACK, PI / 2))
	for x: float in [-1.0, 1.0]: # keep back
		for i in 2:
			small.box(Vector3(x * 2.86, 0.002, 0) if i else Vector3(0, 0.002, x * 2.86), Vector3(0.16, 0.012, 5.88) if i else Vector3(5.56, 0.012, 0.16), stripes, false, Basis(), 0.0)
	for i in 3: # the roof of it is the room's, plated and tied
		shell.box(Vector3(0, 2.90, -1.1 + i * 1.1), Vector3(3.3, 0.16, 0.14), iron, false, Basis(), 0.01)
	shell.box(Vector3(0, 2.985, 0), Vector3(3.36, 0.03, 3.36), bare, false, Basis(), 0.0)
	small.box(Vector3(0, 0.004, 0), Vector3(3.3, 0.012, 3.3), Looks.metal(Color(0.20, 0.205, 0.20), -100.0, 0.7), false, Basis(), 0.0)
	small.cyl(Vector3(-b * 0.75, 0.012, 0.75), 0.21, 0.012, iron, false, Basis(), -1.0, 20) # a drain
	for i in 5:
		small.box(Vector3(-b * 0.75, 0.018, 0.75 - 0.12 + i * 0.06), Vector3(0.3, 0.006, 0.022), black, false, Basis(), 0.0)

## Two and a half metres and half a metre thick. Blown off whole, and on its edge
## against the window it was meant to be watched through.
func _door() -> void:
	var lean := Basis(Vector3.RIGHT, deg_to_rad(15.0)) * Basis(Vector3.UP, gap * 0.10)
	var on := Transform3D(lean * Basis(Vector3.BACK, randf_range(-0.5, 0.5)), Vector3(-gap * 2.03, 1.33, 5.13))
	var fold := Vector2.from_angle(randf() * TAU)
	var dents := [[Vector2(-0.35, 0.25), 0.20, 0.42], [Vector2(0.45, -0.1), 0.24, 0.40], [Vector2(-0.1, -0.65), 0.15, 0.36]]
	var warp := func(p: Vector3) -> Vector3:
		var q := Vector2(p.x, p.y)
		return p + Vector3.BACK * (_bulge(dents, q) - 0.34 * pow(maxf(0.0, q.dot(fold) - 0.35), 1.4))
	# Inside, towards the vault, to outside: it narrows inwards in steps, like a plug
	_arc(shell, on, 0.0, 1.22, -0.24, -0.08, 0, 360, bare, warp, -1.0)
	_arc(shell, on, 1.12, 1.29, -0.08, 0.07, 0, 360, iron, warp, -1.0)
	_arc(shell, on, 0.0, 1.38, 0.07, 0.22, 0, 360, skin, warp, 1.0)
	_arc(shell, on, 1.20, 1.38, 0.07, 0.08, 0, 360, skin, warp, -1.0)
	_arc(shell, on, 1.20, 1.38, 0.22, 0.27, 0, 360, bare, warp)
	_arc(shell, on, 0.98, 1.10, -0.29, -0.24, 0, 360, iron, warp)
	for i in 18: # its bolts: drawn, bent, or snapped off short
		var deg := i * 20.0
		var way := Vector3(cos(deg_to_rad(deg)), sin(deg_to_rad(deg)), 0)
		var long := randf_range(0.07, 0.24)
		var turn := lean_to(on.basis, way) * Basis.from_euler(Vector3(randf_range(-0.3, 0.3), 0, randf_range(-0.3, 0.3)))
		shell.cyl(on * warp.call(way * (1.29 + long / 2)), 0.052, long + 0.1, bare, false, turn, -1.0, 12)
		if i % 2 == 0: # the rods that threw them, across both faces
			for face: float in [0.27, -0.27]:
				var a: Vector3 = on * warp.call(way * 0.34 + Vector3(0, 0, face))
				var c: Vector3 = on * warp.call(way * 0.96 + Vector3(0, 0, face))
				shell.box((a + c) / 2, Vector3(0.075, a.distance_to(c), 0.05), iron if face > 0.0 else bare, false, lean_to(on.basis, on.basis.inverse() * (c - a).normalized()), 0.008)
		small.cyl(on * warp.call(way * 1.29 + Vector3(0, 0, 0.28)), 0.03, 0.04, iron, false, on.basis * Basis(Vector3.RIGHT, PI / 2), -1.0, 6)
	var hub: Vector3 = warp.call(Vector3(0, 0, 0.24))
	shell.cyl(on * (hub + Vector3(0, 0, 0.05)), 0.36, 0.16, skin, false, on.basis * Basis(Vector3.RIGHT, PI / 2), -1.0, 24)
	shell.cyl(on * (hub + Vector3(0, 0, 0.18)), 0.09, 0.2, bare, false, on.basis * Basis(Vector3.RIGHT, PI / 2), -1.0, 14)
	shell.ring(on * (hub + Vector3(0, 0, 0.26)), 0.42, 0.026, bare, on.basis * Basis(Vector3.RIGHT, PI / 2 + 0.16), 28)
	for i in 3:
		shell.box(on * (hub + Vector3(0, 0, 0.26)), Vector3(0.82, 0.035, 0.03), bare, false, on.basis * Basis(Vector3.BACK, i * PI / 3), 0.0)
	var back: Vector3 = warp.call(Vector3(0, 0, -0.24))
	shell.cyl(on * (back + Vector3(0, 0, -0.05)), 0.34, 0.12, iron, false, on.basis * Basis(Vector3.RIGHT, PI / 2), -1.0, 24)
	for mark: Array in [[Vector2(-0.75, 0.75), Vector2(-0.35, -0.55)], [Vector2(0.25, 0.85), Vector2(0.55, -0.5)]]:
		for claw in 4:
			var last := Vector3.INF
			for i in 7:
				var q: Vector2 = (mark[0] as Vector2).lerp(mark[1], i / 6.0) + Vector2(claw * 0.09, claw % 2 * 0.05)
				var here: Vector3 = on * warp.call(Vector3(q.x, q.y, -0.252))
				if last != Vector3.INF:
					_mark(last, here, 0.026, -on.basis.z, black)
				last = here
	var plug := CylinderShape3D.new()
	plug.radius = 1.38
	plug.height = 0.5
	shell.solids.append([plug, on * Transform3D(Basis(Vector3.RIGHT, PI / 2), Vector3.ZERO)])
	# It came down on its edge, and the floor under it gave
	for i in 11:
		var a := i * TAU / 11 + randf_range(-0.2, 0.2)
		var from := Vector3(on.origin.x, 0.006, 4.72)
		_wire(small, [from, from + Vector3(cos(a), 0, sin(a) * 0.5) * 0.4, from + Vector3(cos(a + 0.25), 0, sin(a + 0.25) * 0.5) * randf_range(0.6, 0.95)], 0.007, black)

## Upright things turned to point along `way`, inside a turned frame.
func lean_to(frame: Basis, way: Vector3) -> Basis:
	return frame * (Basis(Vector3.RIGHT, PI) if way.y < -0.999 else Basis(Quaternion(Vector3.UP, way)))

## The frame it was held in, against the back wall, with every clamp sprung.
func _restraint() -> void:
	var z := -1.22
	shell.box(Vector3(0, 0.11, z), Vector3(2.5, 0.22, 0.76), stone, true, Basis(), 0.03)
	for s: float in [-1.0, 1.0]:
		for x: float in [0.86, 1.02]:
			shell.box(Vector3(s * x, 1.42, z - 0.08), Vector3(0.05, 2.5, 0.26), iron, false, Basis(), 0.008)
		shell.box(Vector3(s * 0.94, 1.42, z - 0.08), Vector3(0.14, 2.5, 0.05), iron, false, Basis(), 0.0)
		_beam(Transform3D(), Vector3(s * 0.94, 0.2, z + 0.28), Vector3(s * 0.94, 1.3, z), iron)
	shell.solid_box(Vector3(0, 1.4, z - 0.12), Vector3(2.1, 2.6, 0.24))
	for y: float in [0.42, 1.42, 2.62]:
		shell.box(Vector3(0, y, z - 0.10), Vector3(2.1, 0.17, 0.14), iron, false, Basis(), 0.01)
	shell.box(Vector3(0, 1.5, z - 0.05), Vector3(0.62, 2.0, 0.05), bare, false, Basis(), 0.01) # the plate at its back
	for i in 7: # polished by what never stopped struggling
		small.box(Vector3(randf_range(-0.2, 0.2), randf_range(0.8, 2.2), z - 0.022), Vector3(0.018, randf_range(0.3, 0.7), 0.008), black, false, Basis(Vector3.BACK, randf_range(-0.5, 0.5)), 0.0)
	# Four rams with a jaw on each: hands above, feet below, and one for the neck
	for i in 5:
		var s := 1.0 if i % 2 else -1.0
		var root := Vector3(s * 0.88, [2.28, 2.28, 0.66, 0.66][i], z + 0.02) if i < 4 else Vector3(0, 2.66, z)
		var grip := Vector3(s * 0.52, [2.02, 2.02, 0.55, 0.55][i], z + 0.24) if i < 4 else Vector3(0, 2.26, z + 0.20)
		if i in [1, 2]: # torn off its mounting, and hanging by the hose
			grip += Vector3(s * 0.34, -0.42 if i == 1 else -0.12, 0.26)
		var way := (grip - root).normalized()
		shell.pipe(root, root.lerp(grip, 0.62), 0.078, primer)
		shell.pipe(root.lerp(grip, 0.5), grip - way * 0.1, 0.044, bare)
		shell.ball(root, Vector3.ONE * 0.085, iron, 12)
		var turn := Basis(Vector3.RIGHT, PI / 2) * Basis(Vector3.UP, randf_range(-0.5, 0.5))
		var jaw := Transform3D(Basis(Vector3.RIGHT, -0.9 if i == 1 else 0.0) * Basis(Vector3.UP, s * 0.3), grip)
		for half: float in [0.0, 1.0]: # both halves, forced apart
			if i == 0 and half == 1.0:
				continue # that half is on the floor
			var open := (half * 2 - 1) * (0.10 if i != 4 else 0.13)
			_arc(shell, jaw * Transform3D(Basis(Vector3.BACK, (half * 2 - 1) * -0.45), Vector3(open, 0, 0)), 0.12, 0.195, -0.075, 0.075, -84 if half else 96, 84 if half else 264, bare)
		var slack := Vector3(randf_range(-0.05, 0.05), -0.34, 0.10)
		_wire(small, [root + Vector3(s * 0.05, 0.05, 0.05), root.lerp(grip, 0.35) + slack, grip + turn.z * 0.02 + slack * 0.35], 0.016, black)
	_arc(shell, Transform3D(Basis(Vector3.RIGHT, -PI / 2 + 0.08), Vector3(-b * 0.95, 0.07, 0.55)), 0.12, 0.195, -0.075, 0.075, 10, 176, bare)
	# Chains: from the roof, snapped; and to the floor, where the anchors came out
	for i in 4:
		var s := 1.0 if i % 2 else -1.0
		var top := Vector3(s * 1.25, 2.84, -1.15 if i < 2 else 0.95)
		var drop: float = [1.15, 0.62, 0.85, 1.35][i]
		_chain([top, top + Vector3(-s * 0.08, -drop * 0.5, 0.04), top + Vector3(-s * 0.05, -drop, 0.02)])
		small.box(top, Vector3(0.22, 0.05, 0.22), iron)
	for s: float in [-1.0, 1.0]:
		var pit := Vector3(s * 1.2, 0, 0.12)
		var lump := pit + Vector3(-s * 0.18, 0.13, 1.02)
		for i in 9:
			var a := i * TAU / 9
			var rim := func(n: float) -> Vector3: return pit + Vector3(cos(n), 0, sin(n)) * (0.23 + 0.05 * sin(n * 3.0 + s)) + Vector3.UP * 0.016
			small.shard(pit + Vector3.UP * 0.016, rim.call(a), rim.call(a + TAU / 9), black)
		small.box(lump, Vector3(0.30, 0.24, 0.28), stone, false, _any_turn(), 0.05)
		small.ring(lump + Vector3(0, 0.15, 0), 0.075, 0.018, bare, Basis(Vector3.RIGHT, 1.2), 14)
		_chain([lump + Vector3(0, 0.17, 0), lump + Vector3(s * 0.22, 0.03, -0.25), pit + Vector3(s * 0.12, 0.03, -0.35), pit + Vector3(-s * 0.35, 0.03, -0.62), Vector3(s * 0.6, 0.30, z + 0.42)])
	# The pump that drove it all. Somebody put the tracker down on top.
	var pump := Vector3(-b * 1.30, 0, -0.42)
	shell.box(pump + Vector3.UP * 0.35, Vector3(0.52, 0.66, 0.50), primer, true, Basis(), 0.03)
	shell.box(pump + Vector3.UP * 0.70, Vector3(0.58, 0.05, 0.56), bare, true, Basis(), 0.012)
	for i in 3:
		small.pipe(pump + Vector3(b * 0.1 - i * 0.1, 0.35 + i * 0.1, -0.25), Vector3(pump.x + b * (0.1 - i * 0.1), 0.3 + i * 0.15, z + 0.1), 0.02, black)
	small.cyl(pump + Vector3(b * 0.265, 0.45, 0.05), 0.08, 0.03, black, false, Basis(Vector3.BACK, PI / 2), -1.0, 16)
	fac.tracker_spot = at * (pump + Vector3(0.0, 0.75, 0.04))

## Gas for the whole ring, floodlights and cameras on every pier: all of it aimed
## at the vault, and none of it any use.
func _overhead() -> void:
	var r := 3.02
	var y := 2.78
	shell.pipe(Vector3(-b * r, y, -r), Vector3(-b * r, y, r), 0.05, primer)
	shell.pipe(Vector3(-b * r, y, -r), Vector3(b * 1.5, y, -r), 0.05, primer)
	shell.pipe(Vector3(b * 1.5, y, -r), Vector3(b * 2.5, y - 0.75, -r + 0.12), 0.05, primer) # brought down with the ceiling
	shell.pipe(Vector3(-b * r, y, r), Vector3(b * r, y, r), 0.05, primer)
	shell.pipe(Vector3(b * r, y, r), Vector3(b * r, y, 0.6), 0.05, primer)
	for p: Vector3 in [Vector3(-b * r, y, -r), Vector3(-b * r, y, r), Vector3(b * r, y, r)]:
		shell.ball(p, Vector3.ONE * 0.075, primer, 12)
	for p: Vector3 in [Vector3(-b * r, y, -1.5), Vector3(-b * r, y, 1.5), Vector3(-b * 1.2, y, -r), Vector3(-1.5, y, r), Vector3(1.5, y, r), Vector3(b * r, y, 1.7)]:
		var inward := (Vector3(0, p.y, 0) - p)
		inward = (Vector3(signf(inward.x), 0, 0) if absf(inward.x) > absf(inward.z) else Vector3(0, 0, signf(inward.z)))
		small.cyl(p + inward * 0.07 + Vector3.DOWN * 0.09, 0.055, 0.12, bare, false, Basis(Quaternion(Vector3.UP, (inward + Vector3.DOWN).normalized())), 0.025, 10)
		small.box(p + Vector3.UP * 0.12, Vector3(0.05, 0.2, 0.05), iron, false, Basis(), 0.0)
	for x: float in [-1.0, 1.0]:
		for z: float in [-1.0, 1.0]:
			if x == b and z < 0.0:
				continue # where the ceiling came down
			var head := Vector3(x * 2.98, 2.42, z * 2.98)
			var aim := (Vector3(x * 1.2, 0.8, z * 4.6) - head).normalized()
			if x == b: # torn off its bracket
				head.y = 1.72
				aim = Vector3(0.2, -1, 0.1).normalized()
				_wire(small, [Vector3(x * 2.7, 2.5, z * 2.7), head + Vector3(0, 0.6, 0.05), head - aim * 0.1], 0.014, black)
			else:
				shell.box(Vector3(x * 2.78, 2.5, z * 2.78), Vector3(0.5, 0.07, 0.07), iron, false, Basis(Vector3.UP, -PI / 4 * x * z))
			var turn := Basis(Quaternion(Vector3.UP, aim))
			shell.cyl(head, 0.13, 0.26, iron, false, turn, 0.19, 18)
			small.cyl(head + aim * 0.132, 0.165, 0.012, Looks.dead_glass(), false, turn, -1.0, 18)
			for i in 3:
				small.box(head + aim * 0.15 + turn * Vector3(-0.09 + i * 0.09, 0, 0), Vector3(0.014, 0.014, 0.33), bare, false, turn, 0.0)

## One emergency lamp in the vault itself, so that the frame stands out through the
## doorway. It reaches as far as the back wall and no further, and throws no shadows.
func _lamp() -> void:
	var place := Vector3(0, 2.62, 1.30)
	var lamp := SpotLight3D.new()
	lamp.light_color = Color(1.0, 0.105, 0.05)
	lamp.light_energy = 7.0
	lamp.light_volumetric_fog_energy = 0.6
	lamp.spot_range = 3.6
	lamp.spot_angle = 62.0
	lamp.spot_attenuation = 0.5
	lamp.distance_fade_enabled = true
	lamp.distance_fade_begin = 20.0
	lamp.distance_fade_length = 6.0
	fac.beacons.add_child(lamp)
	lamp.transform = at * Transform3D(Basis.looking_at(Vector3(0, -1.2, -2.8)), place)
	small.box(place + Vector3(0, 0.1, 0.05), Vector3(0.26, 0.14, 0.2), iron)

# --- What it left behind ---

## Out of the frame, through the doorway, round the side, and up.
func _trail() -> void:
	var way: Array[Vector3] = [Vector3(0, 0, -0.6), Vector3(0, 0, 2.4), Vector3(b * 0.9, 0, 3.7), Vector3(b * 3.1, 0, 4.0), Vector3(b * 4.0, 0, 3.0), Vector3(b * 4.0, 0, -3.4)]
	var smear := Heavy.smear()
	for i in way.size() - 1:
		var step := way[i + 1] - way[i]
		var along := step.normalized()
		var side := along.cross(Vector3.UP)
		var n := int(step.length() / 0.62)
		small.screen((way[i] + way[i + 1]) / 2 + Vector3.UP * (0.017 + i * 0.001), Vector2(1.5, step.length() + 1.0), smear, Basis(side, along, side.cross(along)))
		for j in n: # left hand, right hand
			var hand := way[i] + along * (j + 0.5) * step.length() / n + side * (0.42 if j % 2 else -0.42) + Vector3.UP * 0.013
			for claw in 4:
				var from := hand + side * (claw - 1.5) * 0.075
				var long := randf_range(0.28, 0.5)
				from += along * (claw % 2) * 0.05 + Vector3.UP * 0.008
				_mark(from, from + along * long + side * randf_range(-0.03, 0.03), 0.024, Vector3.UP, black)
	# Where the door skidded, on its edge, to the window
	var from := Vector3(-gap * 0.35, 0.014, 2.6)
	var to := Vector3(-gap * 1.75, 0.014, 4.6)
	for i in 7:
		var off := Vector3(randf_range(-0.22, 0.22), 0, randf_range(-0.1, 0.1))
		var line := to - from
		small.box((from + to) / 2 + off, Vector3(randf_range(0.015, 0.05), 0.014, line.length() * randf_range(0.6, 1.0)), black if i % 3 else bare, false, Basis(Vector3.UP, atan2(line.x, line.z)), 0.0)
	for i in 13: # black fluid, most of it along the way
		var leg := randi() % (way.size() - 1)
		var middle := way[leg].lerp(way[leg + 1], randf()) + Vector3(randf_range(-0.8, 0.8), 0, randf_range(-0.8, 0.8))
		middle.y = 0.021 + i * 0.0004
		var size := randf_range(0.10, 0.36)
		var rim: Array[Vector3] = []
		for n in 14:
			rim.append(middle + Vector3(cos(n * TAU / 14), 0, sin(n * TAU / 14)) * size * randf_range(0.65, 1.25))
		for n in 14:
			small.shard(middle, rim[n], rim[(n + 1) % 14], fluid)

func _debris() -> void:
	_rubble(shell, Vector3(b * 1.75, 0, 3.05), 0.42, 16) # the side of the doorway
	_rubble(shell, Vector3(b * 3.02, 0, -0.75), 0.36, 9) # and what came out of the hole
	for i in 90:
		var p := Vector3(randf_range(-5.4, 5.4), 0.015, randf_range(-5.4, 5.4))
		if i < 45:
			p = Vector3(b * randf_range(0.2, 3.4), 0.015, randf_range(2.5, 4.8))
		small.box(p, Vector3.ONE * randf_range(0.03, 0.10), stone, false, _any_turn(), 0.01)
	for i in 4: # dead lamps, half torn out of the ceiling
		var spot: Vector2 = [Vector2(-b, 1), Vector2(-b, -1), Vector2(-b, 0), Vector2(b, 1)][i]
		var up := Vector3(spot.x * 4.4, Facility.WALL_H, spot.y * 4.4) + Vector3(randf_range(-0.4, 0.4), 0, randf_range(-0.4, 0.4))
		var tilt := Basis.from_euler(Vector3(randf_range(-0.2, 0.2), randf() * TAU, randf_range(0.15, 0.35)))
		small.box(up + Vector3.DOWN * 0.36, Vector3(1.3, 0.05, 0.42), Heavy.steel(), false, tilt)
		for s: float in [-0.55, 0.55]:
			_wire(small, [up + tilt * Vector3(s, 0, 0) * Vector3(1, 0, 1), up + Vector3.DOWN * 0.36 + tilt * Vector3(s, 0, 0)], 0.012, black)

# --- The room around it ---

## A corner of the ceiling is down: a black hole above, and the heap below.
func _breach() -> void:
	var c := Vector3(b, 0, -1) * Facility.CELL
	var high := Facility.WALL_H
	var body := StaticBody3D.new()
	fac.add_child(body)
	body.transform = at * Transform3D(Basis(), c)
	for d in Facility.DIRS: # the space above the ceiling
		var out := Vector3(d.x, 0, d.y)
		Props.box(body, out * EDGE + Vector3.UP * (high + 0.75), out.cross(Vector3.UP).abs() * Facility.CELL + out.abs() * 0.1 + Vector3.UP * 1.5, fac.wall_mat)
	Props.box(body, Vector3.UP * (high + 1.5), Vector3(Facility.CELL, 0.1, Facility.CELL), fac.wall_mat)
	var k := Kit.new()
	for d in Facility.DIRS: # what still hangs on round the edge, broken off unevenly
		var out := Vector3(d.x, 0, d.y)
		var side := out.cross(Vector3.UP)
		for i in 5:
			var long := randf_range(0.35, 1.0)
			var spot := out * (EDGE - long / 2) + side * (-1.6 + i * 0.8)
			k.box(spot + Vector3.UP * (high + 0.1), Vector3(0.84, 0.19, long), fac.wall_mat, false, Basis(side, Vector3.UP, -out), 0.03)
			if randf() < 0.7: # bent reinforcement
				var end := spot - out * long / 2 + Vector3.UP * (high + 0.08)
				k.pipe(end, end - out * 0.25 + Vector3.DOWN * randf_range(0.05, 0.3), 0.01, fac.pipe_mat)
	for i in 3: # pipes and ducts up in the dark
		k.pipe(Vector3(-2, high + 0.7 + i * 0.2, -1.1 + i * 0.8), Vector3(2, high + 0.7 + i * 0.2, -0.9 + i * 0.8), 0.07, fac.pipe_mat)
	for i in 9:
		var a := randf() * TAU
		_hanging_wire(k, Vector3(cos(a) * 1.3, high + 0.6, sin(a) * 1.3), randf_range(0.8, 1.5))
	# The biggest pieces slid into the far corner; the rest lies against the vault.
	var far := Vector3(b, 0, -1)
	var foot := far * 1.02
	var head := far * 1.62 + Vector3.UP * 2.0
	var yaw := Basis(Vector3.UP, atan2(far.x, far.z))
	var lean := atan2(head.distance_to(Vector3(foot.x, 2.0, foot.z)), 2.0)
	k.box((foot + head) / 2, Vector3(1.1, 2.2, 0.2), fac.wall_mat, true, yaw * Basis(Vector3.RIGHT, lean), 0.03)
	k.box((foot + head) / 2 + far * 0.1 + Vector3.UP * 0.35, Vector3(0.7, 2.0, 0.12), fac.panel_mat, false, yaw * Basis(Vector3.BACK, 0.3) * Basis(Vector3.RIGHT, lean + 0.12), 0.02)
	_rubble(k, far * 1.45, 0.5, 16)
	_rubble(k, far * -1.0, 0.45, 20)
	for i in 6:
		var from := far * -0.95 + Vector3(randf_range(-0.35, 0.35), 0.3, randf_range(-0.35, 0.35))
		k.pipe(from, from + Vector3(randf_range(-0.3, 0.3), randf_range(0.3, 0.8), randf_range(-0.3, 0.3)), 0.012, fac.pipe_mat)
	_put(k, c)

## Walls beaten out of shape from the inside, clawed, and coming apart; and the
## things that were thrown at them.
func _battered_walls() -> void:
	var battered := Looks.displaced({"tint": Color(0.34, 0.33, 0.31), "deep": Color(0.17, 0.155, 0.145), "amount": 0.24, "scale": 0.10, "shine": 0.9})
	var body := StaticBody3D.new() # keeps you from putting your head through them
	body.set_meta("stand_in", true)
	fac.add_child(body)
	var k := Kit.new()
	var free: Array[Array] = []
	for x in 3:
		for y in 3:
			var c := fac.lair + Vector2i(x - 1, y - 1)
			for d in fac.wall_dirs(c):
				if owns(fac, c, c + d):
					continue
				if fac.windows.has(fac._edge(c, c + d)):
					fac.used.get_or_add(c, []).append(d)
					fac.depth[[c, d]] = 9.0
					continue
				fac.depth[[c, d]] = FLAT_ON_WALL
				if c != fac.breach:
					free.append([c, d])
				var out := Vector3(d.x, 0, d.y)
				var side := out.cross(Vector3.UP)
				var flat := fac.cell_pos(c) + out * (Facility.CELL / 2 - Facility.WALL_T / 2 - 0.19)
				fac._skin(flat + Vector3.UP * Facility.WALL_H / 2, -out, Vector2(Facility.CELL, Facility.WALL_H), battered)
				var c_box := CollisionShape3D.new()
				var box := BoxShape3D.new()
				box.size = side.abs() * Facility.CELL + out.abs() * 0.2 + Vector3.UP * Facility.WALL_H
				c_box.shape = box
				body.add_child(c_box)
				c_box.position = fac.cell_pos(c) + out * (Facility.CELL / 2 - Facility.WALL_T / 2 - 0.1) + Vector3.UP * Facility.WALL_H / 2
				var climbs := c == fac.breach # up here, and out
				for set_of in 4 if climbs else randi_range(1, 2): # four claws at a time
					var from := side * randf_range(-1.4, 1.0) + Vector3.UP * (2.95 - set_of * 0.45 if climbs else randf_range(1.2, 2.5))
					var slant := side * randf_range(-0.5, 0.5)
					var long := randf_range(0.6, 1.1)
					for claw in 4:
						var line: PackedVector3Array = []
						for i in 7:
							line.append(flat + from + side * claw * 0.085 + (slant + Vector3.DOWN) * long * (i / 6.0 + claw % 2 * 0.06))
						line = Looks.pushed(battered, line, [-out])
						for i in 6:
							var way := line[i + 1] - line[i]
							k.box((line[i] + line[i + 1]) / 2, Vector3(0.022, way.length() + 0.01, 0.014), fluid, false, Basis(Quaternion(Vector3.UP, way.normalized())), 0.0)
	free.shuffle()
	for i in free.size():
		var c: Vector2i = free[i][0]
		var out := Vector3(free[i][1].x, 0, free[i][1].y)
		var side := out.cross(Vector3.UP)
		var wall := fac.cell_pos(c) + out * (Facility.CELL / 2 - Facility.WALL_T / 2 - 0.3)
		var turn := Basis(Vector3.UP, atan2(-out.x, -out.z)) # local Z points into the room
		if i < 3: # thrown down against the wall
			var thing := Furniture.make(["cabinet", "gurney", "trolley"][i])
			fac.add_child(thing)
			thing.basis = turn * Basis(Vector3.BACK, PI / 2)
			thing.position = wall + Vector3.UP * [0.6, 0.95, 0.48][i] + side * 0.4
			if i == 1: # on its side, wheels to the room
				thing.basis = turn * Basis(Vector3.UP, 0.1) * Basis(Vector3.RIGHT, -PI / 2)
				thing.position = wall + Vector3.UP * 0.76 - out * 0.05
			fac.depth[[c, free[i][1]]] = 9.0
		else: # cladding peeled off, hanging by its top edge or slumped on the floor
			var slumped := i % 2 == 0
			var tilt := randf_range(0.18, 0.3)
			var at := wall + side * randf_range(-1.0, 1.0) + Vector3.UP * (0.62 if slumped else 1.9) - out * (0.12 if slumped else 0.2)
			k.box(at, Vector3(1.2, 1.25, 0.03), fac.panel_mat, false, turn * Basis(Vector3.BACK, randf_range(-0.25, 0.25)) * Basis(Vector3.RIGHT, -tilt if slumped else tilt), 0.005)
	fac._put(k, Vector3.ZERO)

## The observation deck: consoles under a window that burst inwards, on them.
func _deck() -> void:
	var steel := bare
	var glass := Looks.paint(Color(0.45, 0.62, 0.66, 0.28), 0.19) # not so smooth that a lamp burns a white spot in it
	var frosted := Looks.paint(Color(0.62, 0.70, 0.71), 0.95)
	var k := Kit.new()
	var out := Vector3(fac.deck_way.x, 0, fac.deck_way.y) # from the chamber to the deck
	var side := out.cross(Vector3.UP)
	var fallen := false
	for i: int in [-1, 0, 1]:
		var inside := fac.lair + fac.deck_way + Vector2i(absi(fac.deck_way.y), absi(fac.deck_way.x)) * i
		var c := inside + fac.deck_way
		var walls := fac.wall_dirs(c)
		for w in walls.size():
			if fac.windows.has(fac._edge(c, c + walls[w])):
				fac._stand("console", c, w, 1 if fallen else 0)
				fac.depth[[c, walls[w]]] = 9.0
				fallen = true
			elif randf() < 0.75:
				fac._stand(["cabinet", "lockers", "screens"].pick_random(), c, w)
		if not fac.windows.has(fac._edge(inside, c)):
			continue
		var chair := Furniture.make("chair") # kicked over against the back wall
		fac.add_child(chair)
		chair.position = fac.cell_pos(c) + out * 1.35 + side * randf_range(-1.2, 1.2) + Vector3.UP * 0.24
		chair.basis = Basis(Vector3.UP, randf() * TAU) * Basis(Vector3.BACK, PI / 2)
		var mid := fac.cell_pos(inside) + out * Facility.CELL / 2
		for y: float in [Facility.SILL + 0.03, Facility.LINTEL - 0.03]:
			k.box(mid + Vector3.UP * y, Vector3(Facility.CELL, 0.07, 0.36), steel, false, Basis(side, Vector3.UP, side.cross(Vector3.UP)))
		for s: float in [-1.0, 1.0]:
			k.box(mid + side * s * 1.96 + Vector3.UP * (Facility.SILL + Facility.LINTEL) / 2, Vector3(0.09, Facility.LINTEL - Facility.SILL, 0.34), steel, true, Basis(side, Vector3.UP, side.cross(Vector3.UP)))
		# The bar down the middle has been bent out of the way.
		var knee := mid + Vector3.UP * (Facility.SILL + 0.75) + out * 0.42 + side * 0.15
		k.pipe(mid + Vector3.UP * Facility.SILL, knee, 0.035, steel)
		k.pipe(knee, mid + Vector3.UP * Facility.LINTEL, 0.035, steel)
		for n in 26: # teeth of glass all round the frame
			var along := randf_range(-1.85, 1.85)
			var wide := randf_range(0.08, 0.26)
			var up := n % 2 == 0
			var root := mid + side * along + Vector3.UP * (Facility.SILL + 0.06 if up else Facility.LINTEL - 0.06)
			var tip := root + Vector3.UP * randf_range(0.1, 0.55) * (1.0 if up else -1.0) + side * randf_range(-0.15, 0.15)
			k.shard(root - side * wide, root + side * wide, tip, glass)
		for n in 46: # and the rest of it on the floor, mostly on the deck
			var at := mid + side * randf_range(-1.9, 1.9) + out * (randf_range(0.9, 3.2) if n % 4 else randf_range(-1.6, -0.3)) + Vector3.UP * 0.012
			var a := randf() * TAU
			var size := randf_range(0.04, 0.17)
			k.shard(at, at + Vector3(cos(a), 0.05, sin(a)) * size, at + Vector3(cos(a + 0.9), 0.02, sin(a + 0.9)) * size * randf_range(0.6, 1.3), glass)
	fac._put(k, Vector3.ZERO)
	# One pane by the end held, more or less
	var pane := Transform3D(Basis(), Vector3(-gap * 4.95, 0, 6.0))
	var hole := Vector2(gap * 0.25, 1.75)
	var rays: Array[Vector2] = []
	var bored: Array[Vector2] = []
	for i in 22:
		var way := Vector2.from_angle(i * TAU / 22 + randf_range(-0.1, 0.1))
		var x := ((0.98 if way.x > 0.0 else -0.98) - hole.x) / way.x if absf(way.x) > 0.01 else INF
		var y := ((Facility.LINTEL - 0.05 if way.y > 0.0 else Facility.SILL + 0.05) - hole.y) / way.y if absf(way.y) > 0.01 else INF
		rays.append(hole + way * minf(x, y))
		bored.append(hole + way * randf_range(0.10, 0.19))
	for i in 22:
		var n := (i + 1) % 22
		var points: Array[Vector3] = []
		for q: Vector2 in [bored[i], bored[n], rays[i], rays[n]]:
			points.append(pane * Vector3(q.x, q.y, 0))
		small.shard(points[0], points[1], points[2], glass)
		small.shard(points[1], points[3], points[2], glass)
		_wire(small, [points[0], points[2]], 0.004, frosted)
		for ring: float in [0.22, 0.5]:
			_wire(small, [points[0].lerp(points[2], ring), points[1].lerp(points[3], ring + randf_range(-0.05, 0.05))], 0.003, frosted)
	# For whoever sat here
	small.text(Vector3(0, 2.67, 6.158), "DO NOT ANSWER IT", 0.24, ink)
