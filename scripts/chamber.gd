class_name Chamber
extends RefCounted
## The entity's chamber: a room with a free-standing vault in it, where they kept it
## and taught it to use the lidar. The vault fills the middle cell. Its walls stand on
## the edges of that cell, are 70 cm of steel, concrete and steel, and were braced again
## each time it nearly got through. The one way in is a round door in two halves, facing
## the observation deck. Nothing here gave way tonight: somebody spliced into the lock,
## the bolts drew back, the clamps let go, and it walked out.
##
## Part of the building, so it draws on the seeded global random generator in a fixed
## order. Measurements are in the vault's own frame: the origin on the floor in its
## middle, Z towards the deck, and `b` the side (1 or -1 along X) where it once got out
## through the ceiling.

const EDGE := 2.0 ## from the middle to the middle of a wall
const HALF := 0.34 ## half as thick as a wall
const EYE := Vector2(0, 1.3) ## middle of the round doorway
const BORE := 1.45 ## its radius
const PIN := Vector2(1.66, 0.52) ## the hinges: along X, and out from the middle of the wall
const WIDE := 2.36 ## half the length of a wall
const FLAT_ON_WALL := 0.4 ## how far the outer walls stand out: the entity still crawls on them
const LOCK := 2.26 ## how far along X the lock's box is, on the deck's door's side: between that and a window
const RANGE := 5.2 ## Z of the rail the targets hang from
## Along X, away from the deck's door: which target hangs where. The middle is left
## open, so that the vault can be seen from the deck. It was to go for the marked ones.
const TARGETS := {-1.45: false, 1.42: true, 2.3: false, 3.15: true, 4.0: false, 4.85: false}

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
var ink := Heavy._ink(Color(0.02, 0.02, 0.022), 0.15)
var pale := Heavy._ink(Color(0.55, 0.53, 0.46), 0.3)
var marker := Heavy._ink(Color(0.62, 0.20, 0.03), 0.12)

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
	_head_rig()
	_overhead()
	_marks()
	_lamp()
	_range()
	_lock()
	_patched_ceiling()
	_outer_walls()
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

## A shape cut out of plate, `thick` metres of it, facing +Z of `on`. `warp` bends it.
static func cutout(k: Kit, on: Transform3D, shape: PackedVector2Array, thick: float, mat: Material, warp := Callable()) -> void:
	var tris := Geometry2D.triangulate_polygon(shape)
	var bend := func(p: Vector2) -> Vector3: return warp.call(p) if warp.is_valid() else Vector3(p.x, p.y, 0)
	var area := 0.0
	for i in shape.size():
		area += shape[i].cross(shape[(i + 1) % shape.size()])
	var here: PackedVector3Array = []
	var face: PackedVector3Array = []
	for p in shape:
		var c: Vector3 = bend.call(p)
		here.append(c)
		face.append((bend.call(p + Vector2(0.01, 0)) - c).cross(bend.call(p + Vector2(0, 0.01)) - c).normalized())
	for s: float in [1.0, -1.0]:
		var v: PackedVector3Array = []
		var n: PackedVector3Array = []
		var uv: PackedVector2Array = []
		for i in shape.size():
			v.append(on * (here[i] + face[i] * s * thick / 2))
			n.append((on.basis * face[i] * s).normalized())
			uv.append(Vector2.ZERO)
		var index: PackedInt32Array = []
		for t in range(0, tris.size(), 3):
			var a := tris[t]
			var c := tris[t + 1]
			var e := tris[t + 2]
			index.append_array([a, c, e] if (v[c] - v[a]).cross(v[e] - v[a]).dot(n[a] + n[c] + n[e]) < 0.0 else [a, e, c])
		k._add(mat, v, n, uv, index)
	if thick < 0.002:
		return # paint has no edge
	for i in shape.size():
		var j := (i + 1) % shape.size()
		var out := (on.basis * ((here[j] - here[i]).cross(face[i]) * signf(area))).normalized()
		var v: PackedVector3Array = [on * (here[i] - face[i] * thick / 2), on * (here[j] - face[j] * thick / 2), on * (here[j] + face[j] * thick / 2), on * (here[i] + face[i] * thick / 2)]
		k._add(mat, v, [out, out, out, out], [Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO], [0, 1, 2, 0, 2, 3] if (v[1] - v[0]).cross(v[2] - v[0]).dot(out) < 0.0 else [0, 2, 1, 0, 3, 2])

const FIGURE: Array[Vector2] = [Vector2(0.05, 1.79), Vector2(0.09, 1.745), Vector2(0.10, 1.67), Vector2(0.085, 1.59), Vector2(0.056, 1.535), Vector2(0.062, 1.485), Vector2(0.15, 1.45), Vector2(0.215, 1.405), Vector2(0.245, 1.31), Vector2(0.265, 1.12), Vector2(0.295, 0.93), Vector2(0.305, 0.80), Vector2(0.275, 0.745), Vector2(0.245, 0.80), Vector2(0.225, 0.95), Vector2(0.20, 1.13), Vector2(0.178, 1.20), Vector2(0.165, 1.06), Vector2(0.18, 0.90), Vector2(0.172, 0.62), Vector2(0.152, 0.36), Vector2(0.142, 0.10), Vector2(0.158, 0.0), Vector2(0.055, 0.0), Vector2(0.05, 0.14), Vector2(0.046, 0.45), Vector2(0.018, 0.80)]

## Somebody standing there: the outline of every target, its points close together so
## that it can be bent.
static func figure() -> PackedVector2Array:
	var round_it: Array[Vector2] = FIGURE.duplicate()
	for i in range(FIGURE.size() - 1, -1, -1):
		round_it.append(FIGURE[i] * Vector2(-1, 1))
	var out: PackedVector2Array = []
	var n := round_it.size()
	for i in n:
		var p := round_it[i]
		var q := round_it[(i + 1) % n]
		var steps := maxi(1, int(p.distance_to(q) / 0.05))
		for s in steps:
			out.append(p.cubic_interpolate(q, round_it[(i - 1 + n) % n], round_it[(i + 2) % n], float(s) / steps))
	return out

## Ribbed hose through some points.
func _hose(points: Array[Vector3], thick: float) -> void:
	_wire(small, points, thick, black)
	for i in points.size() - 1:
		var way := points[i + 1] - points[i]
		var turn := Basis() if absf(way.normalized().y) > 0.999 else Basis(Quaternion(Vector3.UP, way.normalized()))
		var n := maxi(1, int(way.length() / 0.045))
		for s in n:
			small.cyl(points[i] + way * (s + 0.5) / n, thick * 1.22, 0.018, iron, false, turn, -1.0, 10)

## The same, hanging between two points by its own weight.
func _slack(from: Vector3, to: Vector3, sag: float, n := 9) -> Array[Vector3]:
	var points: Array[Vector3] = []
	for i in n + 1:
		var t := float(i) / n
		points.append(from.lerp(to, t) + Vector3.DOWN * sag * 4.0 * t * (1.0 - t))
	return points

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

# --- The vault ---

## The wall with the doorway: a stepped bore, and sockets for the bolts.
func _front() -> void:
	var wall := Transform3D(Basis(), Vector3(0, 0, EDGE))
	var ring := PackedVector2Array()
	for a in _angles(EYE, 120):
		ring.append(Vector2(a, BORE))
	_face_round(shell, wall, HALF, [], skin, EYE, ring)
	_face_round(shell, wall, -HALF, [], bare, EYE, ring)
	var on := wall * Transform3D(Basis(), Vector3(EYE.x, EYE.y, 0))
	for step: Array in [[1.41, 0.10, HALF, bare], [1.36, -0.12, 0.10, iron], [1.31, -HALF - 0.02, -0.12, bare], [1.66, HALF, HALF + 0.10, bare]]:
		_arc(shell, on, step[0], 1.72 if step[0] > 1.5 else 1.47, step[1], step[2], 0, 360, step[3])
	_arc(shell, on, BORE, 1.66, HALF, HALF + 0.07, 0, 360, iron)
	for i in 30: # bolts round the collar
		var way := Vector3(cos(i * PI / 15), sin(i * PI / 15), 0)
		if EYE.y + way.y * 1.6 > 0.05 and absf(way.y) < 0.95:
			small.cyl(on * (way * 1.565 + Vector3(0, 0, HALF + 0.09)), 0.036, 0.05, bare, false, Basis(Vector3.RIGHT, PI / 2), -1.0, 6)
	for deg in _bolt_angles(): # empty sockets, worn bright round the rim
		var way := Vector3(cos(deg_to_rad(deg)), sin(deg_to_rad(deg)), 0)
		if EYE.y + way.y * 1.36 < 0.1:
			continue
		var across := Basis(Quaternion(Vector3.UP, way)) if way.y > -0.99 else Basis(Vector3.RIGHT, PI)
		small.cyl(on * (way * 1.357 + Vector3(0, 0, 0.0)), 0.078, 0.012, bare, false, across, -1.0, 16)
		small.cyl(on * (way * 1.353 + Vector3(0, 0, 0.0)), 0.060, 0.012, black, false, across, -1.0, 16)
	for i in 14: # its claws found the edge of the way out long before it opened
		var deg := randf_range(-60.0, 60.0) + (180.0 if i % 2 else 0.0)
		for claw in 3:
			var way := Vector3(cos(deg_to_rad(deg + claw * 3.4)), sin(deg_to_rad(deg + claw * 3.4)), 0)
			_mark(on * (way * 1.306 + Vector3(0, 0, -0.37)), on * (way * 1.306 + Vector3(0, 0, -randf_range(0.13, 0.24))), 0.02, -way)
	for x: float in [-1.0, 1.0]:
		shell.solid_box(Vector3(x * 1.86, 1.5, EDGE), Vector3(1.0, 3.0, HALF * 2 + 0.1))
	shell.solid_box(Vector3(0, 2.84, EDGE), Vector3(4.6, 0.32, HALF * 2))

func _bolt_angles() -> Array[float]:
	var out: Array[float] = []
	for side: float in [0.0, 180.0]:
		for i in 9:
			out.append(side - 80.0 + i * 20.0)
	return out

## The other three walls: beaten outwards from inside, and braced from outside, again
## and again. On the side by the patched ceiling it once got its head through.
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
			for go in 2:
				var lean := randf_range(-0.25, 0.25)
				var off := Vector2(randf_range(-0.2, 0.2), randf_range(-0.2, 0.2)) * go
				for claw in 4:
					var from := p + off + Vector2((claw - 1.5) * 0.085, 0.42 + claw % 2 * 0.07)
					_scratch(wall, dents, from, from + Vector2(lean, -0.85 + go * 0.3))

## A claw mark through some points: narrow at the ends, and bright along one side where
## the metal was turned up. No thickness to it. `out` is the way the surface faces.
func _gouge(points: Array[Vector3], wide: float, out: Vector3) -> void:
	var dark: Array[PackedVector3Array] = [PackedVector3Array(), PackedVector3Array()]
	var burr: Array[PackedVector3Array] = [PackedVector3Array(), PackedVector3Array()]
	for i in points.size():
		var along := points[mini(i + 1, points.size() - 1)] - points[maxi(i - 1, 0)]
		var side := along.cross(out).normalized()
		var half := wide / 2 * (0.12 + 0.88 * sin(PI * clampf(float(i) / (points.size() - 1), 0.0, 1.0)))
		dark[0].append(points[i] - side * half)
		dark[1].append(points[i] + side * half)
		burr[0].append(points[i] + side * half)
		burr[1].append(points[i] + side * (half + 0.0045))
	_sheet(small, dark, black, out)
	_sheet(small, burr, bare, out)

## The same, straight.
func _mark(from: Vector3, to: Vector3, wide: float, out: Vector3) -> void:
	_gouge([from, from.lerp(to, 0.3), from.lerp(to, 0.7), to], wide, out)

func _scratch(wall: Transform3D, dents: Array, from: Vector2, to: Vector2) -> void:
	var points: Array[Vector3] = []
	for i in 8:
		var p := from.lerp(to, i / 7.0)
		points.append(wall * Vector3(p.x, p.y, -HALF - 0.012 + _bulge(dents, p)))
	_gouge(points, 0.024, -wall.basis.z)

## Where it got its head through. From inside the hole is as it was, the reinforcement
## bowed out; from outside, a patch of the heaviest plate they had.
func _wound(wall: Transform3D, dents: Array) -> void:
	var middle := Vector2(b * 0.62, 1.52) # towards the back
	dents[1] = [middle, 0.10, 0.62]
	dents[2 if b > 0.0 else 0] = [Vector2(b * 1.5, 0.7), 0.12, 0.3]
	var ring := PackedVector2Array()
	var wide := PackedVector2Array()
	for a in _angles(middle, 64):
		var r := randf_range(0.36, 0.56)
		ring.append(Vector2(a, r))
		wide.append(Vector2(a, r + 0.13))
	for set_of: PackedVector2Array in [ring, wide]:
		set_of[-1].y = set_of[0].y
	_face(shell, wall, HALF, dents, skin)
	_face_round(shell, wall, -HALF, dents, bare, middle, wide)
	_face_round(shell, wall, -HALF + 0.04, dents, stone, middle, ring, 0.3)
	_broken_rim(shell, wall, dents, middle, ring)
	var behind := HALF + 0.10
	shell.box(wall * Vector3(middle.x, middle.y, behind - 0.14), Vector3(1.2, 1.2, 0.03), iron, false, wall.basis, 0.0)
	for claw in 4: # and it has been at the patch
		small.box(wall * Vector3(middle.x + (claw - 1.5) * 0.09, middle.y + claw % 2 * 0.05, behind - 0.158), Vector3(0.02, 0.5, 0.006), bare, false, wall.basis * Basis(Vector3.BACK, 0.2), 0.0)
	for i in 5:
		var off := -0.4 + i * 0.2
		var half := sqrt(0.62 * 0.62 - off * off)
		for up: bool in [true, false]:
			var points: Array[Vector3] = []
			for n in 7:
				var t := lerpf(-half, half, n / 6.0)
				var p := middle + (Vector2(off, t) if up else Vector2(t, off))
				points.append(wall * Vector3(p.x, p.y, -0.02 + 0.22 * exp(-(p - middle).length_squared() / 0.2) + (0.03 if up else 0.0)))
			if i == 2: # these two have gone
				points = points.slice(0, 3)
			_wire(small, points, 0.015, fac.pipe_mat)
	# The patch: two plates, one on the other, bolted right through
	var size := Vector2(1.34, 1.34)
	for n in 2:
		shell.box(wall * Vector3(middle.x, middle.y, HALF + 0.10 + n * 0.07), Vector3(size.x - n * 0.3, size.y - n * 0.3, 0.07), [skin, bare][n], false, wall.basis * Basis(Vector3.BACK, n * 0.03), 0.012)
		for i in 5:
			for j in 5:
				if i in [0, 4] or j in [0, 4]:
					var p := Vector2(i - 2, j - 2) * (size.x - n * 0.3 - 0.13) / 4.0
					small.cyl(wall * Vector3(middle.x + p.x, middle.y + p.y, HALF + 0.145 + n * 0.07), 0.030, 0.045, [bare, iron][n], false, wall.basis * Basis(Vector3.RIGHT, PI / 2), -1.0, 6)

## Columns first; then red channels across them; then props down to the floor.
func _braces(wall: Transform3D, dents: Array, side: int) -> void:
	var columns: Array[float] = [-1.55, 1.55]
	if side < 2:
		columns = [-1.55, -0.78, 0.78, 1.55]
	for x in columns:
		_band(shell, wall, Vector2(x, 0), Vector2(x, 3), Vector2(0.03, 0.15), 0.07, dents, iron)
		_band(shell, wall, Vector2(x, 0), Vector2(x, 3), Vector2(0.17, 0.025), 0.15, dents, iron)
	for y: float in [0.62, 2.42]:
		_band(shell, wall, Vector2(-2.05, y), Vector2(2.05, y), Vector2(0.20, 0.07), 0.20, dents, primer)
		for x in columns:
			small.cyl(wall * Vector3(x, y, HALF + 0.27 + _bulge(dents, Vector2(x, y))), 0.045, 0.06, bare, false, wall.basis * Basis(Vector3.RIGHT, PI / 2), -1.0, 6)
	for s: float in [-1.0, 1.0]:
		var foot := Vector3(s * 1.16, 0.14, 1.28)
		var head := Vector3(s * 1.16, 2.42, HALF + 0.30)
		shell.box(wall * (foot + Vector3(0, -0.02, 0)), Vector3(0.44, 0.26, 0.40), stone, true, wall.basis, 0.03)
		for x: float in [-0.13, 0.13]:
			small.cyl(wall * (foot + Vector3(x, 0.13, 0.12)), 0.025, 0.07, bare, false, Basis(), -1.0, 6)
		_beam(wall, foot, head, primer)
		shell.box(wall * (head + Vector3(0, 0, -0.04)), Vector3(0.36, 0.36, 0.05), iron, false, wall.basis)
		var way := (head - foot).normalized()
		shell.solid_box(wall * ((foot + head) / 2), Vector3(0.18, foot.distance_to(head), 0.18), wall.basis * Basis(Vector3.RIGHT, way, Vector3.RIGHT.cross(way)))
	# Each time is dated
	var p := Vector2(columns[0], 1.5)
	small.text(wall * Vector3(p.x + 0.02, p.y, HALF + 0.18 + _bulge(dents, p)), ["REINFORCED  3 71", "REINFORCED  9 74", "REINFORCED  10 79"][side], 0.085, pale, wall.basis * Basis(Vector3.BACK, PI / 2))

## A rolled steel joist between two points in a wall's frame.
func _beam(wall: Transform3D, from: Vector3, to: Vector3, mat: Material) -> void:
	var y := (to - from).normalized()
	var z := Vector3.RIGHT.cross(y).normalized()
	var turn := Basis(y.cross(z), y, z)
	var long := from.distance_to(to)
	shell.box(wall * ((from + to) / 2), Vector3(0.025, long, 0.15), mat, false, wall.basis * turn, 0.0)
	for s: float in [-1.0, 1.0]:
		shell.box(wall * ((from + to) / 2 + turn.z * s * 0.08), Vector3(0.17, long, 0.028), mat, false, wall.basis * turn, 0.006)

## A pier at each corner, the lines to keep behind, the roof and the floor.
func _corners() -> void:
	for x: float in [-1.0, 1.0]:
		for z: float in [-1.0, 1.0]:
			var p := Vector3(x, 0, z) * 2.36
			shell.box(p + Vector3.UP * 1.5, Vector3(0.52, 3.0, 0.52), skin, true, Basis(), 0.03)
			for y: float in [0.42, 1.5, 2.62]:
				shell.box(p + Vector3.UP * y, Vector3(0.58, 0.10, 0.58), iron, false, Basis(), 0.012)
			for i in 6:
				small.cyl(p + Vector3((i % 3 - 1) * 0.2, 0.42 + i / 3 * 2.2, 0.295 * z), 0.026, 0.04, bare, false, Basis(Vector3.RIGHT, PI / 2), -1.0, 6)
	for x: float in [-1.0, 1.0]: # keep back
		for i in 2:
			small.box(Vector3(x * 2.86, 0.002, 0) if i else Vector3(0, 0.002, x * 2.86), Vector3(0.16, 0.012, 5.88) if i else Vector3(5.56, 0.012, 0.16), stripes, false, Basis(), 0.0)
	for i in 3: # the roof of it is the room's, plated and tied
		shell.box(Vector3(0, 2.90, -1.1 + i * 1.1), Vector3(3.3, 0.16, 0.14), iron, false, Basis(), 0.01)
	shell.box(Vector3(0, 2.985, 0), Vector3(3.36, 0.03, 3.36), bare, false, Basis(), 0.0)
	small.box(Vector3(0, 0.004, 0), Vector3(3.3, 0.012, 3.3), Looks.metal(Color(0.20, 0.205, 0.20), -100.0, 0.7), false, Basis(), 0.0)
	small.box(Vector3(0, 0.006, EDGE + 0.06), Vector3(1.56, 0.014, 0.82), bare, false, Basis(), 0.004) # worn threshold
	small.cyl(Vector3(-b * 0.75, 0.012, 0.75), 0.21, 0.012, iron, false, Basis(), -1.0, 20) # a drain
	for i in 5:
		small.box(Vector3(-b * 0.75, 0.018, 0.75 - 0.12 + i * 0.06), Vector3(0.3, 0.006, 0.022), black, false, Basis(), 0.0)

## Two and a half metres and half a metre thick, in two halves. The bolts are drawn, and
## each half stands swung right back on its hinges, with what the entity did to the
## inside of it turned outwards.
func _door() -> void:
	for s: float in [-1.0, 1.0]:
		var pin := Vector3(s * PIN.x, EYE.y, EDGE + PIN.y)
		var swing := s * deg_to_rad(166.0 if s == b else 170.0)
		var on := Transform3D(Basis(), pin) * Transform3D(Basis(Vector3.UP, swing), Vector3.ZERO) * Transform3D(Basis(), Vector3(0, EYE.y, EDGE + 0.17) - pin)
		var from := -90.0 if s > 0.0 else 90.0
		var dents := [[Vector2(s * 0.45, 0.35), 0.10, 0.36], [Vector2(s * 0.62, -0.42), 0.12, 0.34], [Vector2(s * 0.18, -0.1), 0.08, 0.30]]
		var warp := func(p: Vector3) -> Vector3: # cut off level with the floor, and beaten in from inside
			return Vector3(p.x, maxf(p.y, -1.275), p.z + (_bulge(dents, Vector2(p.x, p.y)) if p.z < -0.1 else 0.0))
		# Inside, where the entity was, to outside: it widens in steps, like a plug
		_arc(shell, on, 0.0, 1.22, -0.24, -0.08, from, from + 180.0, bare, warp)
		_arc(shell, on, 1.05, 1.17, -0.275, -0.235, from, from + 180.0, iron, warp)
		_arc(shell, on, 0.0, 1.29, -0.08, 0.07, from, from + 180.0, iron, warp)
		_arc(shell, on, 0.0, 1.38, 0.07, 0.22, from, from + 180.0, skin, warp)
		_arc(shell, on, 1.20, 1.38, 0.22, 0.27, from, from + 180.0, bare, warp)
		for i in 9: # its bolts, back in their holes, and the rods that drew them
			var way := Vector3.RIGHT.rotated(Vector3.BACK, deg_to_rad(from + 10.0 + i * 20.0))
			var turn := lean_to(on.basis, way)
			small.cyl(on * (way * 1.292), 0.074, 0.012, bare, false, turn, -1.0, 16)
			small.cyl(on * (way * 1.297), 0.053, 0.014, black, false, turn, -1.0, 14)
			small.cyl(on * (way * 1.290), 0.049, 0.03, bare, false, turn, -1.0, 14)
			small.box(on * (way * 0.78 + Vector3(0, 0, 0.245)), Vector3(0.075, 0.72, 0.05), iron, false, turn, 0.008)
			small.cyl(on * warp.call(way * 1.11 + Vector3(0, 0, -0.28)), 0.026, 0.03, bare, false, on.basis * Basis(Vector3.RIGHT, PI / 2), -1.0, 6)
		_arc(shell, on, 0.0, 0.34, 0.22, 0.34, from, from + 180.0, skin)
		_arc(shell, on, 0.22, 0.27, 0.34, 0.38, from, from + 180.0, bare)
		# The seam: a rubber lip, and four shear pins or the holes they go into
		small.box(on * Vector3(-s * 0.006, 0.03, 0.02), Vector3(0.012, 2.3, 0.035), black, false, on.basis, 0.0)
		for i in 4:
			var y := -0.9 + i * 0.6
			small.cyl(on * Vector3(-s * 0.012, y, 0.145), 0.055, 0.024, bare, false, on.basis * Basis(Vector3.BACK, PI / 2), -1.0, 14)
			small.cyl(on * Vector3(-s * (0.05 if s < 0.0 else 0.014), y, 0.145), 0.036, 0.09 if s < 0.0 else 0.024, bare if s < 0.0 else black, false, on.basis * Basis(Vector3.BACK, PI / 2), -1.0, 12)
		# Hinges as thick as a leg
		for y: float in [-0.74, 0.74]:
			shell.box(on * Vector3(s * 1.30, y, 0.30), Vector3(0.66, 0.30, 0.055), bare, false, on.basis, 0.012)
			shell.box(Vector3(s * 1.78, EYE.y + y, EDGE + 0.42), Vector3(0.24, 0.52, 0.20), iron, false, Basis(), 0.02)
			for i in 3:
				shell.cyl(pin + Vector3(0, y - 0.17 + i * 0.17, 0), 0.095, 0.15, iron if i % 2 else bare, false, Basis(), -1.0, 18)
			shell.cyl(pin + Vector3(0, y, 0), 0.05, 0.60, bare, false, Basis(), -1.0, 12)
		# Years of claws, all of them looking for the seam
		for set_of in 7:
			var start := Vector2(s * randf_range(0.35, 0.95), randf_range(-0.55, 0.85))
			var end := start + Vector2(-s * randf_range(0.15, 0.45), -randf_range(0.35, 0.65))
			for claw in 4:
				var points: Array[Vector3] = []
				for i in 9:
					var q := start.lerp(end, i / 8.0) + Vector2(claw * 0.075, claw % 2 * 0.05)
					q.x = s * maxf(s * q.x, 0.02)
					if q.length() < 1.03:
						points.append(on * (warp.call(Vector3(q.x, q.y, -0.24)) + Vector3(0, 0, -0.006)))
				if points.size() > 2:
					_gouge(points, 0.022, -on.basis.z)
		# Not quite as thick as it looks: the entity comes past within half a metre of the middle
		shell.solid_box(on * Vector3(s * 0.69, 0, 0.05), Vector3(1.38, 2.6, 0.4), on.basis)
		# Where its edge swings, painted on the floor
		var floor_ := Transform3D(Basis(Vector3.RIGHT, -PI / 2), Vector3(pin.x, 0.004, pin.z))
		_arc(small, floor_, 1.62, 1.68, 0.0, 0.004, -156.0 if s > 0.0 else -168.0, -12.0 if s > 0.0 else -24.0, Heavy._ink(Color(0.42, 0.31, 0.04), 0.7))

## Upright things turned to point along `way`, inside a turned frame.
func lean_to(frame: Basis, way: Vector3) -> Basis:
	return frame * (Basis(Vector3.RIGHT, PI) if way.y < -0.999 else Basis(Quaternion(Vector3.UP, way)))

## The frame it was held in, against the back wall. Every clamp has let go.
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
		var from := Vector3(randf_range(-0.2, 0.2), randf_range(1.2, 2.2), z - 0.021)
		_mark(from, from + Vector3(randf_range(-0.12, 0.12), -randf_range(0.3, 0.7), 0), 0.016, Vector3.BACK)
	# Four rams, run back, with a jaw on each standing wide open: hands above, feet below
	for i in 4:
		var s := 1.0 if i % 2 else -1.0
		var y: float = [1.98, 1.98, 0.62, 0.62][i]
		var root := Vector3(s * 0.92, y + 0.12, z + 0.04)
		var grip := Vector3(s * 0.58, y, z + 0.22)
		var way := (grip - root).normalized()
		shell.pipe(root, root.lerp(grip, 0.72), 0.078, primer)
		shell.pipe(root.lerp(grip, 0.6), grip, 0.044, bare)
		shell.ball(root, Vector3.ONE * 0.095, iron, 12)
		var turn := Basis(Quaternion(Vector3.UP, way))
		shell.cyl(root.lerp(grip, 0.72), 0.088, 0.05, iron, false, turn, -1.0, 14)
		shell.box(grip, Vector3(0.12, 0.17, 0.12), iron, false, turn, 0.012)
		for half: float in [-1.0, 1.0]: # hinged at the back, one half up and one half down
			var jaw := Transform3D(Basis(way.cross(Vector3.UP).normalized() * half, 1.05), grip + way * 0.05)
			var flat := Basis(way, Vector3.UP, way.cross(Vector3.UP)) # the ring lies in the plane of the ram
			_arc(shell, jaw * Transform3D(flat, way * 0.16), 0.115, 0.165, -0.06, 0.06, 180.0 if half < 0.0 else 0.0, 360.0 if half < 0.0 else 180.0, bare)
			_arc(small, jaw * Transform3D(flat, way * 0.16), 0.100, 0.116, -0.055, 0.055, 190.0 if half < 0.0 else 10.0, 350.0 if half < 0.0 else 170.0, black) # padded
		_wire(small, _slack(root + Vector3(s * 0.03, 0.08, 0.03), root.lerp(grip, 0.68) + Vector3.UP * 0.07, 0.16, 5), 0.014, black)
	# Chains from the roof and from the floor, their shackles undone
	for i in 4:
		var s := 1.0 if i % 2 else -1.0
		var top := Vector3(s * 1.30, 2.84, -0.85 if i < 2 else 0.80)
		var drop: float = [1.25, 1.10, 1.30, 1.18][i]
		small.box(top, Vector3(0.22, 0.05, 0.22), iron)
		_chain([top, top + Vector3.DOWN * drop])
		_shackle(top + Vector3.DOWN * (drop + 0.05), Basis(Vector3.UP, randf() * TAU))
	for s: float in [-1.0, 1.0]:
		var ring := Vector3(s * 1.2, 0.02, 0.45)
		small.box(ring, Vector3(0.30, 0.04, 0.30), iron, false, Basis(), 0.01)
		for x: float in [-0.11, 0.11]:
			for y: float in [-0.11, 0.11]:
				small.cyl(ring + Vector3(x, 0.03, y), 0.017, 0.03, bare, false, Basis(), -1.0, 6)
		small.ring(ring + Vector3(0, 0.08, 0), 0.075, 0.018, bare, Basis(Vector3.UP, 0.4) * Basis(Vector3.RIGHT, 1.3), 14)
		var lies: Array[Vector3] = [ring + Vector3(0, 0.14, 0)]
		for i in 9: # it lies where it fell
			lies.append(Vector3(s * (1.14 - i * 0.055 + 0.10 * sin(i * 1.5)), 0.035, 0.36 - i * 0.125))
		_chain(lies)
		_shackle(lies[-1] + Vector3(-s * 0.06, -0.01, -0.04), Basis(Vector3.RIGHT, PI / 2) * Basis(Vector3.BACK, s))
	_collar_post()

## A bow, and its pin hanging loose beside it.
func _shackle(p: Vector3, turn: Basis) -> void:
	var on := Transform3D(turn, p)
	var bow: Array[Vector3] = []
	for i in 9:
		var a := deg_to_rad(-40.0 + i * 32.5)
		bow.append(on * Vector3(cos(a) * 0.062, sin(a) * 0.062 - 0.02, 0))
	_wire(small, bow, 0.014, bare)
	small.pipe(on * Vector3(0.05, -0.07, 0.03), on * Vector3(0.09, -0.19, 0.03), 0.011, bare)

## Where its collar was charged. The collar is out there with it; the remote is still
## in its place.
func _collar_post() -> void:
	var post := Vector3(-b * 1.30, 0, -0.42)
	var in_ := Vector3(b, 0, 0) # towards the middle
	shell.box(post + Vector3.UP * 0.34, Vector3(0.50, 0.68, 0.50), skin, true, Basis(), 0.03)
	shell.box(post + Vector3.UP * 0.70, Vector3(0.56, 0.05, 0.56), bare, true, Basis(), 0.012)
	for i in 5:
		small.box(post + in_ * 0.252 + Vector3.UP * (0.16 + i * 0.05), Vector3(0.012, 0.018, 0.30), black, false, Basis(), 0.0)
	small.box(post + Vector3(b * 0.03, 0.732, 0.05), Vector3(0.24, 0.016, 0.38), black, false, Basis(), 0.004) # a mat the remote lies on
	# A neck to hang it round, as thick as the real one
	var neck := post + Vector3(-b * 0.10, 1.32, 0.0)
	shell.box(post + Vector3(-b * 0.19, 1.02, 0.0), Vector3(0.09, 0.62, 0.14), iron, false, Basis(), 0.012)
	var on := Transform3D(Basis(Vector3.RIGHT, -PI / 2), neck + in_ * 0.06)
	_arc(shell, on, 0.0, 0.135, -0.13, 0.13, 0, 360, black)
	_arc(shell, on, 0.0, 0.15, 0.13, 0.15, 0, 360, bare)
	_arc(shell, on, 0.0, 0.19, -0.16, -0.13, 0, 360, bare)
	for i in 6: # contacts
		var way := Vector3.RIGHT.rotated(Vector3.BACK, i * TAU / 6)
		small.cyl(on * (way * 0.141), 0.013, 0.02, Looks.paint(Color(0.62, 0.28, 0.12), 0.35, 0.8), false, lean_to(on.basis, way), -1.0, 10)
	_wire(small, _slack(neck + Vector3(-b * 0.13, -0.1, 0.05), post + Vector3(-b * 0.22, 0.72, 0.18), 0.05, 6), 0.013, black)
	fac.tracker_spot = at * (post + Vector3(b * 0.03, 0.765, 0.05))

## The interface: made for a head with no eyes in it. A ring of needles goes where eyes
## would be, a lidar sits outside that, and a cable as thick as a wrist goes to the deck.
func _head_rig() -> void:
	var middle := Vector3(0, 2.06, -0.80)
	var level := Transform3D(Basis(Vector3.RIGHT, -PI / 2), middle) # rings lie flat: their X is X, their Y is -Z
	var brass := Looks.paint(Color(0.62, 0.28, 0.12), 0.35, 0.8)
	_arc(shell, level, 0.215, 0.245, -0.035, 0.035, 5.0, 175.0, bare) # the back of the head
	_arc(shell, level, 0.200, 0.216, -0.03, 0.03, 10.0, 170.0, black)
	for s: float in [-1.0, 1.0]: # over the crown, and down to the jaw
		var bow: Array[Vector3] = []
		for i in 8:
			var a := i * PI / 14
			bow.append(middle + Vector3(s * cos(a) * 0.23, sin(a) * 0.27, -0.02))
		for i in 7:
			var way := bow[i + 1] - bow[i]
			shell.box((bow[i] + bow[i + 1]) / 2, Vector3(0.016, way.length() + 0.012, 0.055), bare, false, Basis(Quaternion(Vector3.UP, way.normalized())), 0.004)
		shell.box(middle + Vector3(s * 0.235, -0.13, 0.0), Vector3(0.022, 0.24, 0.05), bare, false, Basis(), 0.004)
		shell.box(middle + Vector3(s * 0.205, -0.25, 0.05), Vector3(0.05, 0.05, 0.16), black, false, Basis(Vector3.UP, s * 0.35), 0.015) # jaw pads, swung apart
		shell.cyl(middle + Vector3(s * 0.248, 0, 0), 0.052, 0.045, iron, false, Basis(Vector3.BACK, PI / 2), -1.0, 18)
		small.cyl(middle + Vector3(s * 0.275, 0, 0), 0.024, 0.02, bare, false, Basis(Vector3.BACK, PI / 2), -1.0, 6)
		for i in 3: # screws that went in
			var a := deg_to_rad(35.0 + i * 24.0)
			var way := Vector3(s * cos(a), 0, -sin(a))
			small.pipe(middle + way * 0.15, middle + way * 0.285, 0.007, bare)
			small.cyl(middle + way * 0.285, 0.017, 0.012, iron, false, Basis(Quaternion(Vector3.UP, way)), -1.0, 12)
	# The mask, lifted off on its pivots
	var lift := Transform3D(Basis(Vector3.RIGHT, deg_to_rad(-38.0)), middle)
	var mask := lift * Transform3D(Basis(Vector3.RIGHT, -PI / 2), Vector3.ZERO)
	_arc(shell, mask, 0.212, 0.232, -0.085, 0.075, 188.0, 352.0, skin)
	_arc(shell, mask, 0.222, 0.244, -0.105, -0.080, 184.0, 356.0, bare)
	_arc(shell, mask, 0.222, 0.244, 0.070, 0.095, 184.0, 356.0, bare)
	for row in 5:
		for i in 13: # needles
			var a := deg_to_rad(212.0 + i * 9.6 + row % 2 * 4.8)
			var way := Vector3(cos(a), sin(a), 0)
			var long := 0.085 - 0.012 * absf(row - 2)
			small.cyl(mask * (way * (0.212 - long / 2) + Vector3(0, 0, (row - 2) * 0.028)), 0.0045, long, bare, false, lean_to(mask.basis, -way), 0.0006, 6)
			small.cyl(mask * (way * 0.208 + Vector3(0, 0, (row - 2) * 0.028)), 0.009, 0.012, brass, false, lean_to(mask.basis, way), -1.0, 8)
	# Its lidar: the same lens as on the one you carry, twice
	var steel := Looks.paint(Color(0.40, 0.41, 0.42), 0.4, 0.85)
	var front := lift * Transform3D(Basis(Vector3.RIGHT, PI / 2), Vector3(0, -0.005, 0.27))
	shell.box(front.origin, Vector3(0.25, 0.12, 0.09), Looks.paint(Color(0.15, 0.16, 0.14), 0.6), false, lift.basis, 0.012)
	shell.box(lift * Vector3(0, -0.005, 0.30), Vector3(0.256, 0.126, 0.018), Looks.paint(Color(0.42, 0.31, 0.05), 0.55), false, lift.basis, 0.004)
	for i in 6:
		small.box(lift * Vector3(-0.09 + i * 0.036, 0.064, 0.262), Vector3(0.010, 0.022, 0.07), steel, false, lift.basis, 0.002)
	for s: float in [-1.0, 1.0]:
		shell.cyl(lift * Vector3(s * 0.066, -0.005, 0.345), 0.043, 0.09, steel, false, front.basis, -1.0, 22)
		small.ring(lift * Vector3(s * 0.066, -0.005, 0.39), 0.042, 0.008, black, front.basis, 20)
		small.cyl(lift * Vector3(s * 0.066, -0.005, 0.388), 0.034, 0.006, Looks.paint(Color(0.02, 0.03, 0.05), 0.05), false, front.basis, -1.0, 20)
		_wire(small, _slack(lift * Vector3(s * 0.12, 0.03, 0.25), middle + Vector3(s * 0.13, 0.22, -0.05), 0.05, 6), 0.010, black)
	# It hangs from the roof on a jointed arm, so that it could follow a head that fought
	var crown := middle + Vector3(0, 0.29, -0.02)
	var elbow := Vector3(0.0, 2.60, -0.98)
	shell.cyl(crown, 0.075, 0.07, iron, false, Basis(), -1.0, 18)
	shell.pipe(crown, elbow, 0.034, bare)
	shell.cyl(elbow, 0.055, 0.13, iron, false, Basis(Vector3.BACK, PI / 2), -1.0, 16)
	shell.pipe(elbow, Vector3(0, 2.84, -0.86), 0.05, primer)
	# The cable: out of the crown, slack, along the roof, and out through the back wall
	var gland := Vector3(-b * 1.12, 2.60, -1.62)
	_hose(_slack(middle + Vector3(-b * 0.05, 0.27, -0.09), Vector3(-b * 0.66, 2.76, -0.72), 0.30, 10), 0.040)
	_hose(_slack(Vector3(-b * 0.66, 2.76, -0.72), gland, 0.05, 5), 0.040)
	small.box(Vector3(-b * 0.66, 2.80, -0.72), Vector3(0.05, 0.10, 0.14), iron)
	shell.cyl(gland, 0.095, 0.12, bare, false, Basis(Vector3.RIGHT, PI / 2), -1.0, 18)
	for i in 6:
		var way := Vector3.RIGHT.rotated(Vector3.BACK, i * TAU / 6)
		small.cyl(gland + way * 0.075 + Vector3(0, 0, 0.065), 0.012, 0.02, iron, false, Basis(Vector3.RIGHT, PI / 2), -1.0, 6)

## Gas for the whole ring, floodlights on every pier, all of it aimed at the vault; and
## the cable from the head-rig, on its way to the deck.
func _overhead() -> void:
	var r := 3.02
	var y := 2.78
	for s: float in [-1.0, 1.0]:
		shell.pipe(Vector3(s * r, y, -r), Vector3(s * r, y, r), 0.05, primer)
		shell.pipe(Vector3(-r, y, s * r), Vector3(r, y, s * r), 0.05, primer)
		for z: float in [-1.0, 1.0]:
			shell.ball(Vector3(s * r, y, z * r), Vector3.ONE * 0.075, primer, 12)
	for p: Vector3 in [Vector3(-r, y, -1.5), Vector3(-r, y, 1.5), Vector3(r, y, -1.5), Vector3(r, y, 1.5), Vector3(-b * 1.2, y, -r), Vector3(-1.5, y, r), Vector3(1.5, y, r)]:
		var inward := Vector3(-signf(p.x), 0, 0) if absf(p.x) > absf(p.z) else Vector3(0, 0, -signf(p.z))
		small.cyl(p + inward * 0.07 + Vector3.DOWN * 0.09, 0.055, 0.12, bare, false, Basis(Quaternion(Vector3.UP, (inward + Vector3.DOWN).normalized())), 0.025, 10)
		small.box(p + Vector3.UP * 0.12, Vector3(0.05, 0.2, 0.05), iron, false, Basis(), 0.0)
	for x: float in [-1.0, 1.0]:
		for z: float in [-1.0, 1.0]:
			if z < 0.0 and x == b:
				continue # in the way of the girders
			var head := Vector3(x * 2.98, 2.50, z * 2.98)
			var aim := (Vector3(x * 1.2, 0.8, z * 4.6) - head).normalized()
			shell.box(Vector3(x * 2.78, 2.58, z * 2.78), Vector3(0.5, 0.07, 0.07), iron, false, Basis(Vector3.UP, -PI / 4 * x * z))
			var turn := Basis(Quaternion(Vector3.UP, aim))
			shell.cyl(head, 0.13, 0.26, iron, false, turn, 0.19, 18)
			small.cyl(head + aim * 0.132, 0.165, 0.012, Looks.dead_glass(), false, turn, -1.0, 18)
			for i in 3:
				small.box(head + aim * 0.15 + turn * Vector3(-0.09 + i * 0.09, 0, 0), Vector3(0.014, 0.014, 0.33), bare, false, turn, 0.0)
	var run: Array[Vector3] = [Vector3(-b * 1.12, 2.60, -2.40), Vector3(-b * 1.12, 2.90, -2.60), Vector3(-b * 3.30, 2.90, -3.30), Vector3(-b * 3.30, 2.90, 5.78)]
	_wire(shell, run, 0.042, black)
	for i in 5:
		small.box(Vector3(-b * 3.30, 2.92, -2.6 + i * 1.9), Vector3(0.14, 0.16, 0.05), iron, false, Basis(), 0.0)
	for i in 4: # lamps, switched off for the night
		var spot := Vector3([-b, -b, 0, b][i] * 4.2, Facility.WALL_H - 0.16, [2.0, -2.0, -4.2, 1.2][i])
		small.box(spot, Vector3(0.36, 0.09, 1.3), Heavy.steel(), false, Basis(Vector3.UP, PI / 2 * int(i == 2)))
		small.box(spot + Vector3.DOWN * 0.05, Vector3(0.26, 0.02, 1.2), Looks.paint(Color(0.30, 0.31, 0.31), 0.3), false, Basis(Vector3.UP, PI / 2 * int(i == 2)), 0.0)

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

# --- The room around it ---

## Out of the frame, through the doorway and away. On its hands, at a walk.
func _marks() -> void:
	var way: Array[Vector3] = [Vector3(0, 0, -0.5), Vector3(0, 0, 2.7), Vector3(gap * 1.1, 0, 3.9), Vector3(gap * 3.4, 0, 4.1)]
	var hands := 0
	for i in way.size() - 1:
		var step := way[i + 1] - way[i]
		var along := step.normalized()
		var side := along.cross(Vector3.UP)
		var n := int(step.length() / 0.58)
		for j in n: # left hand, right hand; and further off its claws were hardly down
			hands += 1
			var hand := way[i] + along * (j + 0.5) * step.length() / n + side * (0.40 if hands % 2 else -0.40) + Vector3.UP * 0.021
			for claw in 4:
				var from := hand + side * (claw - 1.5) * 0.075 + along * (claw % 2) * 0.05
				_mark(from, from + along * randf_range(0.7, 1.0) * lerpf(0.34, 0.10, hands / 15.0) + side * randf_range(-0.02, 0.02), 0.020, Vector3.UP)
	for i in 26: # and inside, all the years it only had this floor
		var from := Vector3(randf_range(-0.9, 0.9), 0.0205, randf_range(-0.6, 1.3))
		var turn := Vector3.FORWARD.rotated(Vector3.UP, randf() * TAU) * randf_range(0.15, 0.4)
		for claw in 4:
			var off := turn.cross(Vector3.UP).normalized() * claw * 0.06
			_mark(from + off, from + off + turn, 0.010, Vector3.UP)

## Steel people on a rail in front of the glass, for something that was learning what to
## go for. The marked ones have been gone for. The rest have not a scratch on them.
func _range() -> void:
	var plate := Looks.metal(Color(0.60, 0.60, 0.56), -100.0, 0.1)
	var ends := [gap * 1.9, -gap * 5.45]
	var long := absf(ends[1] - ends[0])
	var middle := (float(ends[0]) + float(ends[1])) / 2
	shell.box(Vector3(middle, 2.86, RANGE), Vector3(long, 0.02, 0.14), iron, false, Basis(), 0.0)
	shell.box(Vector3(middle, 2.80, RANGE), Vector3(long, 0.12, 0.02), iron, false, Basis(), 0.0)
	shell.box(Vector3(middle, 2.74, RANGE), Vector3(long, 0.02, 0.14), iron, false, Basis(), 0.0)
	for i in 5:
		small.box(Vector3(lerpf(ends[0], ends[1], 0.04 + i * 0.23), 2.93, RANGE), Vector3(0.05, 0.14, 0.18), bare, false, Basis(), 0.0)
	for x: float in ends:
		small.box(Vector3(x, 2.77, RANGE), Vector3(0.05, 0.22, 0.20), primer, false, Basis(), 0.008)
	shell.box(Vector3(ends[1] + gap * 0.28, 2.62, RANGE), Vector3(0.40, 0.18, 0.22), primer, false, Basis(), 0.02) # what drives it
	small.cyl(Vector3(ends[1] + gap * 0.28, 2.62, RANGE - 0.16), 0.085, 0.12, iron, false, Basis(Vector3.RIGHT, PI / 2), -1.0, 16)
	small.pipe(Vector3(middle, 2.70, RANGE - 0.05), Vector3(ends[1], 2.70, RANGE - 0.05), 0.006, black)
	for out: float in TARGETS:
		var x := -gap * out
		var hung := Transform3D(Basis(Vector3.UP, PI + randf_range(-0.10, 0.10)), Vector3(x, 0.10, RANGE))
		for s: float in [-1.0, 1.0]: # the carriage
			small.cyl(Vector3(x + s * 0.07, 2.775, RANGE - 0.045), 0.032, 0.02, bare, false, Basis(Vector3.RIGHT, PI / 2), -1.0, 14)
			small.pipe(hung * Vector3(s * 0.07, 2.66, 0), hung * Vector3(s * 0.07, 1.42, -0.022), 0.008, bare)
		small.box(hung * Vector3(0, 2.58, 0), Vector3(0.22, 0.10, 0.03), iron, false, hung.basis, 0.004)
		small.box(hung * Vector3(0, 1.10, -0.024), Vector3(0.045, 0.72, 0.02), bare, false, hung.basis, 0.003) # and a bar down its back
		for y: float in [0.82, 1.1, 1.38]:
			small.cyl(hung * Vector3(0, y, 0.008), 0.013, 0.014, bare, false, hung.basis * Basis(Vector3.RIGHT, PI / 2), -1.0, 6)
		if TARGETS[out]:
			_torn(hung, plate, out < 2.0)
		else:
			cutout(shell, hung, figure(), 0.010, plate)
		shell.solid_box(hung * Vector3(0, 0.9, 0), Vector3(0.5, 1.8, 0.08), hung.basis)

## The mark they painted on: a broken ring, and four ticks pointing in.
func _reticle(middle: Vector2, r: float) -> Array[PackedVector2Array]:
	var out: Array[PackedVector2Array] = []
	for q in 4:
		var a := q * PI / 2 + PI / 4
		var near: PackedVector2Array = []
		var far: PackedVector2Array = []
		for i in 9:
			var way := Vector2.from_angle(a + lerpf(-0.60, 0.60, i / 8.0))
			near.append(middle + way * r * 0.80)
			far.append(middle + way * r)
		far.reverse()
		near.append_array(far)
		out.append(near)
		var tick := Vector2.from_angle(q * PI / 2)
		var side := tick.orthogonal() * r * 0.10
		out.append(PackedVector2Array([middle + tick * r * 1.25 - side, middle + tick * r * 1.25 + side, middle + tick * r * 0.45 + side * 0.6, middle + tick * r * 0.45 - side * 0.6]))
	return out

## One it has been at: four claws down through the chest, again and again, the strips
## between them dragged outwards, and what came off on the floor below. `worst`: more so.
func _torn(on: Transform3D, plate: Material, worst: bool) -> void:
	var whole: Array[PackedVector2Array] = [figure()]
	var paint := _reticle(Vector2(0, 1.22), 0.15)
	var cuts: Array[PackedVector2Array] = []
	var slant := Vector2(-0.52, -0.86).normalized() # down across the body
	var pitch := 0.088
	var start := Vector2(0.30, 1.50)
	var over := slant.orthogonal() # from one claw to the next
	if over.x > 0.0:
		over = -over
	for claw in 4:
		var from := start + over * (claw - 1.0) * pitch - slant * 0.15
		var cut: PackedVector2Array = []
		var back: PackedVector2Array = []
		var long := randf_range(0.62, 0.74) + (0.12 if worst else 0.0)
		for i in 9: # ragged
			var p := from + slant * long * i / 8.0
			var w := 0.016 * sin(PI * minf(1.0, i / 8.0 * 0.85 + 0.15)) + 0.002
			cut.append(p + over * (w + randf_range(-0.004, 0.006)))
			back.append(p - over * (w + randf_range(-0.004, 0.006)))
		back.reverse()
		cut.append_array(back)
		cuts.append(cut)
	# An arm gone, or the head with it
	var gone: PackedVector2Array = []
	var line: Array[Vector2] = [Vector2(-0.42, 1.62), Vector2(-0.10, 1.50), Vector2(-0.16, 1.36), Vector2(-0.13, 1.22), Vector2(-0.19, 1.08), Vector2(-0.18, 0.6), Vector2(-0.42, 0.6)]
	if worst:
		line = [Vector2(-0.42, 2.0), Vector2(0.4, 2.0), Vector2(0.4, 1.60), Vector2(0.10, 1.57), Vector2(0.05, 1.50), Vector2(-0.02, 1.53), Vector2(-0.09, 1.45), Vector2(-0.16, 1.36), Vector2(-0.13, 1.22), Vector2(-0.19, 1.08), Vector2(-0.18, 0.6), Vector2(-0.42, 0.6)]
	gone.append_array(line)
	var off: Array[PackedVector2Array] = Geometry2D.intersect_polygons(whole[0], gone)
	var left := func(shapes: Array[PackedVector2Array], minus: PackedVector2Array) -> Array[PackedVector2Array]:
		var out: Array[PackedVector2Array] = []
		for s in shapes:
			out.append_array(Geometry2D.clip_polygons(s, minus))
		return out
	whole = left.call(whole, gone)
	paint = left.call(paint, gone)
	for cut in cuts:
		whole = left.call(whole, cut)
		paint = left.call(paint, cut)
	var pull: Array[float] = []
	for i in 6:
		pull.append(randf_range(0.10, 0.34) if i % 2 else randf_range(-0.06, 0.12))
	var bend := func(p: Vector2, lift: float) -> Vector3:
		var q := p - start
		var strip := clampi(floori(q.dot(over) / pitch + 1.0) + 1, 0, 5)
		var down := q.dot(slant) # the strips stay fast at the lower end
		var free := smoothstep(0.62, 0.05, down) * smoothstep(-0.05, 0.10, p.x) * smoothstep(0.85, 1.0, p.y)
		return Vector3(p.x + 0.12 * free * pull[strip], p.y - 0.18 * free * absf(pull[strip]), lift + pull[strip] * free)
	for s in whole:
		if s.size() > 2:
			cutout(shell, on, s, 0.010, plate, bend.bind(0.0))
	for s in paint:
		if s.size() > 2:
			cutout(small, on, s, 0.001, marker, bend.bind(0.0066))
	for i in off.size(): # what came away, on the floor under it
		var flat := Basis(Vector3.UP, randf() * TAU) * Basis(Vector3.RIGHT, -PI / 2 + randf_range(-0.05, 0.05))
		var size := off[i].size()
		var centre := Vector2.ZERO
		for p in off[i]:
			centre += p / size
		var curl := randf_range(0.5, 1.1)
		cutout(shell, Transform3D(flat, on.origin * Vector3(1, 0, 1) + Vector3(-gap * (0.30 - i * 0.45), 0.03, randf_range(-0.12, 0.10))), off[i], 0.010, plate, func(p: Vector2) -> Vector3: return Vector3(p.x - centre.x, p.y - centre.y, curl * p.distance_squared_to(centre)))
	for i in 7: # and splinters of it
		var p := on.origin * Vector3(1, 0, 1) + Vector3(randf_range(-0.5, 0.5), 0.008, randf_range(-0.55, 0.25))
		var a := randf() * TAU
		small.shard(p, p + Vector3(cos(a), 0.1, sin(a)) * randf_range(0.05, 0.13), p + Vector3(cos(a + 0.6), 0.25, sin(a + 0.6)) * randf_range(0.04, 0.09), bare)

## The control box of the vault's lock, beside the way to the deck. Neat wiring, and
## what one person did to it with the wrong tools: see Research for the other half.
func _lock() -> void:
	var on := Transform3D(Basis(Vector3.UP, PI).scaled(Vector3.ONE * 0.84), Vector3(gap * LOCK, 1.45, 5.845)) # Z into the room
	var put := func(p: Vector3, size: Vector3, mat: Material, turn := Basis(), bevel := 0.004) -> void:
		small.box(on * p, size, mat, false, on.basis * turn, bevel)
	var deep := 0.17
	for x: float in [-0.24, 0.24]:
		shell.box(on * Vector3(x, 0, deep / 2), Vector3(0.018, 0.70, deep), skin, false, on.basis, 0.003)
	for y: float in [-0.345, 0.345]:
		shell.box(on * Vector3(0, y, deep / 2), Vector3(0.498, 0.018, deep), skin, false, on.basis, 0.003)
	put.call(Vector3(0, 0, 0.012), Vector3(0.47, 0.68, 0.012), Looks.paint(Color(0.20, 0.21, 0.21), 0.5))
	# Its door, forced and hanging open
	var hinge := on * Transform3D(Basis(Vector3.UP, deg_to_rad(-118.0)), Vector3(-0.245, 0, deep)) * Transform3D(Basis(Vector3.BACK, -0.02), Vector3(0.245, 0, 0))
	shell.box(hinge.origin, Vector3(0.49, 0.70, 0.016), skin, false, hinge.basis, 0.004)
	small.cyl(hinge * Vector3(0.18, 0.0, 0.014), 0.022, 0.02, bare, false, hinge.basis * Basis(Vector3.RIGHT, PI / 2), -1.0, 14)
	small.shard(hinge * Vector3(0.245, 0.06, 0.009), hinge * Vector3(0.19, 0.02, 0.011), hinge * Vector3(0.262, -0.05, 0.05), bare) # prised here
	small.shard(hinge * Vector3(0.245, -0.09, 0.009), hinge * Vector3(0.20, -0.04, 0.011), hinge * Vector3(0.258, -0.03, 0.035), bare)
	# As it was built: relays in rows, a rail of terminals, looms laced square
	var ceramic := Looks.paint(Color(0.50, 0.50, 0.46), 0.5)
	var bronze := Looks.paint(Color(0.62, 0.28, 0.12), 0.35, 0.8)
	for row in 2:
		put.call(Vector3(0.03, 0.235 - row * 0.15, 0.026), Vector3(0.36, 0.02, 0.012), bare)
		for i in 5:
			var x := -0.12 + i * 0.075
			put.call(Vector3(x, 0.235 - row * 0.15, 0.058), Vector3(0.056, 0.092, 0.07), black if (i + row) % 3 else ceramic)
			put.call(Vector3(x, 0.235 - row * 0.15, 0.095), Vector3(0.036, 0.05, 0.004), Looks.dead_glass())
	put.call(Vector3(0.02, -0.115, 0.034), Vector3(0.38, 0.045, 0.03), ceramic)
	for i in 14:
		small.cyl(on * Vector3(-0.150 + i * 0.026, -0.115, 0.052), 0.007, 0.008, bronze, false, on.basis * Basis(Vector3.RIGHT, PI / 2), -1.0, 8)
		var x := -0.150 + i * 0.026
		var run := -0.205 + i * 0.004
		if i in [4, 5, 9]:
			continue # these were cut
		_wire(small, [on * Vector3(x, -0.13, 0.05), on * Vector3(x, -0.185 - i * 0.004, 0.045), on * Vector3(run, -0.185 - i * 0.004, 0.045), on * Vector3(run, 0.31, 0.04)], 0.0035, black)
	for i in 6:
		put.call(Vector3(-0.182, -0.14 + i * 0.085, 0.043), Vector3(0.068, 0.010, 0.018), ceramic)
	# Two throws, for the two halves of the door: both over
	for i in 2:
		var pivot := Vector3(0.09 + i * 0.09, -0.265, 0.03)
		put.call(pivot, Vector3(0.06, 0.12, 0.03), iron)
		small.pipe(on * pivot, on * (pivot + Vector3(0, -0.055, 0.085)), 0.009, bare)
		small.ball(on * (pivot + Vector3(0, -0.055, 0.085)), Vector3.ONE * 0.017, primer, 10)
	# And what does not belong: the same beige box, blue tape and odd wires as on the cradle
	var plastic := Looks.paint(Color(0.46, 0.43, 0.35), 0.85)
	var tape := Looks.paint(Color(0.05, 0.13, 0.26), 0.85)
	var solder := Looks.paint(Color(0.40, 0.41, 0.42), 0.4, 0.85)
	var yellow := Looks.paint(Color(0.62, 0.46, 0.06), 0.7)
	var white := Looks.paint(Color(0.55, 0.55, 0.52), 0.7)
	var red := Looks.paint(Color(0.45, 0.05, 0.03), 0.7)
	var askew := Basis(Vector3.BACK, 0.19) * Basis(Vector3.UP, -0.15)
	var box := Vector3(0.105, -0.045, 0.145)
	put.call(box, Vector3(0.115, 0.080, 0.055), plastic, askew, 0.006)
	put.call(box + Vector3(-0.02, 0.0, 0.0), Vector3(0.026, 0.084, 0.060), tape, askew, 0.002)
	put.call(box + Vector3(0.005, 0.058, 0.004), Vector3(0.050, 0.028, 0.030), black, askew, 0.003) # a battery
	put.call(box + Vector3(0.030, 0.063, 0.004), Vector3(0.014, 0.029, 0.031), bronze, askew, 0.002)
	small.cyl(on * (box + Vector3(0.035, -0.018, 0.034)), 0.006, 0.014, black, false, on.basis * Basis(Vector3.RIGHT, PI / 2), -1.0, 10)
	for i in 2: # a clamp from a workbench, screwed up tight across two relays
		put.call(box + Vector3(0.07, 0.012 - i * 0.035, -0.045), Vector3(0.012, 0.012, 0.12), solder, askew, 0.002)
	small.cyl(on * (box + Vector3(0.07, -0.005, 0.030)), 0.011, 0.045, bare, false, on.basis * Basis(Vector3.RIGHT, PI / 2), -1.0, 10)
	var odd := [yellow, white, red, yellow]
	for i in 4: # straight across everything, to the terminals they cut
		var x: float = [-0.046, -0.020, 0.084, 0.006][i]
		var mid := Vector3(0.02 + i * 0.012, -0.02 - i * 0.022, 0.165 + i * 0.008)
		var end := Vector3(x, -0.118, 0.062) if i < 3 else Vector3(-0.10, 0.10, 0.10)
		var line: Array[Vector3] = [box + Vector3(-0.055, 0.02 - i * 0.013, 0.01), mid, mid.lerp(end, 0.55) + Vector3(-0.03 + i * 0.012, -0.045, 0.025), end]
		var here: Array[Vector3] = []
		for p in 13: # they sag as they like
			var t := p / 12.0 * 3.0
			var j := mini(int(t), 2)
			here.append(on * line[j].cubic_interpolate(line[j + 1], line[maxi(j - 1, 0)], line[mini(j + 2, 3)], t - j))
		_wire(small, here, 0.0042, odd[i])
		small.ball(here[8], Vector3(0.012, 0.012, 0.012), tape, 8)
		for n in 2:
			small.pipe(here[8], here[8] + on.basis * Vector3(-0.012 + n * 0.022, 0.014, 0.012), 0.0014, bronze)
	var spare: Array[Vector3] = [on * (box + Vector3(0.02, -0.04, 0.01)), on * Vector3(0.10, -0.20, 0.17), on * Vector3(0.02, -0.40, 0.185), on * Vector3(0.05, -0.52, 0.10), on * Vector3(0.02, -0.60, 0.06)]
	_wire(small, spare, 0.0042, red) # one was not needed
	for i in 2: # the ends of their own wires, left sticking out
		small.pipe(on * Vector3(-0.046 + i * 0.026, -0.14, 0.05), on * Vector3(-0.052 + i * 0.034, -0.165, 0.085), 0.0035, black)
	# Its conduit, up and over to the head of the door
	shell.pipe(on * Vector3(0, 0.35, 0.09), on * Vector3(0, 1.71, 0.09), 0.032, iron)
	shell.pipe(on * Vector3(0, 1.71, 0.09), Vector3(gap * LOCK, 2.89, 2.6), 0.032, iron)
	shell.pipe(Vector3(gap * LOCK, 2.89, 2.6), Vector3(gap * 1.2, 2.89, 2.42), 0.032, iron)

## It went up through the ceiling here, years ago. They closed the hole with plate, put
## girders under that, and stood the girders on the floor.
func _patched_ceiling() -> void:
	var c := Vector3(b, 0, -1) * Facility.CELL
	var k := Kit.new()
	var high := Facility.WALL_H
	k.solid_box(Vector3.UP * (high + 0.1), Vector3(Facility.CELL + 0.2, 0.2, Facility.CELL + 0.2))
	for i in 3: # plates overlapping like scales
		for j in 2:
			var lie := Vector3((i - 1) * 1.36, high + 0.02 - (i + j) % 2 * 0.022, (j - 0.5) * 2.06)
			k.box(lie, Vector3(1.46, 0.05, 2.14), bare if (i + j) % 2 else Heavy.steel(), false, Basis(), 0.008)
			for x: float in [-0.64, 0.0, 0.64]:
				for z: float in [-0.97, 0.97]:
					small.cyl(c + lie + Vector3(x, -0.035, z), 0.028, 0.03, iron, false, Basis(), -1.0, 6)
	for x: float in [-1.15, 1.35]: # and one prop at either end of each girder
		var on := x * b
		for y: float in [2.955, 2.775]:
			k.box(Vector3(on, y, 0), Vector3(0.18, 0.025, 3.7), primer, false, Basis(), 0.004)
		k.box(Vector3(on, 2.865, 0), Vector3(0.025, 0.17, 3.7), primer, false, Basis(), 0.0)
		for z: float in [-1.55, 1.40]:
			var foot := Vector3(on, 0, z)
			k.box(foot + Vector3.UP * 0.02, Vector3(0.30, 0.04, 0.30), iron, false, Basis(), 0.006)
			k.cyl(foot + Vector3.UP * 0.78, 0.062, 1.5, primer, false, Basis(), -1.0, 16)
			k.cyl(foot + Vector3.UP * 2.1, 0.046, 1.3, bare, false, Basis(), -1.0, 14)
			k.cyl(foot + Vector3.UP * 1.55, 0.082, 0.12, iron, false, Basis(), -1.0, 16)
			k.pipe(foot + Vector3(-0.15, 1.56, 0.0), foot + Vector3(0.15, 1.56, 0.0), 0.012, bare)
			k.box(foot + Vector3.UP * 2.745, Vector3(0.24, 0.03, 0.24), iron, false, Basis(), 0.004)
			k.solid_box(foot + Vector3.UP * 1.4, Vector3(0.14, 2.8, 0.14))
	for set_of in 3: # it has tried since
		var from := c + Vector3(randf_range(-0.8, 0.5), high - 0.030, randf_range(-0.9, 0.3))
		var way := Vector3(randf_range(-0.3, 0.3), 0, randf_range(0.5, 0.8))
		for claw in 4:
			_mark(from + Vector3(claw * 0.08, 0, claw % 2 * 0.05), from + Vector3(claw * 0.08, 0, 0) + way, 0.022, Vector3.DOWN)
	_put(k, c)

## The walls it faced when it did get out. They are clad in plate now, and some of that
## has been changed since.
func _outer_walls() -> void:
	var body := StaticBody3D.new() # keeps you from putting your head through them
	body.set_meta("stand_in", true)
	fac.add_child(body)
	var olive := Looks.metal(Color(0.25, 0.27, 0.25), 0.30)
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
				var c_box := CollisionShape3D.new()
				var box := BoxShape3D.new()
				box.size = side.abs() * Facility.CELL + out.abs() * 0.2 + Vector3.UP * Facility.WALL_H
				c_box.shape = box
				body.add_child(c_box)
				c_box.position = fac.cell_pos(c) + out * (Facility.CELL / 2 - Facility.WALL_T / 2 - 0.1) + Vector3.UP * Facility.WALL_H / 2
				# From here on in the vault's frame, Z into the room from the face of the wall
				var turn := at.basis.inverse() * Basis(Vector3.UP, atan2(-out.x, -out.z))
				var wall := Transform3D(turn, at.affine_inverse() * (fac.cell_pos(c) + out * (Facility.CELL / 2 - Facility.WALL_T / 2)))
				shell.box(wall * Vector3(0, 1.5, 0.05), Vector3(3.99, 3.0, 0.08), iron, false, turn, 0.0)
				for i in 4:
					var p := Vector3((i % 2 - 0.5) * 1.99, 0.74 + i / 2 * 1.51, 0.12)
					var changed := randf() < 0.18
					shell.box(wall * p, Vector3(1.955, 1.47, 0.06), bare if changed else olive, false, turn, 0.012)
					for n in 14: # bolts all round
						var q := Vector2(-0.90 + n * 0.30, 0.66) if n < 7 else Vector2(-0.90 + (n - 7) * 0.30, -0.66)
						small.cyl(wall * (p + Vector3(q.x, q.y, 0.04)), 0.028, 0.035, bare if changed else iron, false, turn * Basis(Vector3.RIGHT, PI / 2), -1.0, 6)
				for s: float in [-1.0, 1.0]: # straps over the seams
					shell.box(wall * Vector3(s * 1.995, 1.5, 0.155), Vector3(0.05, 3.0, 0.03), iron, false, turn, 0.004)
				var climbs := c == fac.breach # up here, and out
				for set_of in 4 if climbs else randi_range(0, 1): # four claws at a time
					var from := Vector3(randf_range(-1.6, 1.1), 2.9 - set_of * 0.5 if climbs else randf_range(1.2, 2.5), 0.1535)
					var way := Vector3(randf_range(-0.5, 0.5), -1, 0) * randf_range(0.5, 0.95)
					for claw in 4:
						_mark(wall * (from + Vector3(claw * 0.085, claw % 2 * 0.06, 0)), wall * (from + Vector3(claw * 0.085, 0, 0) + way), 0.024, wall.basis.z)
	free.shuffle()
	for i in mini(3, free.size()): # against the walls: more people for it, a gurney, a trolley
		var c: Vector2i = free[i][0]
		var out := Vector3(free[i][1].x, 0, free[i][1].y)
		var turn := Basis(Vector3.UP, atan2(-out.x, -out.z))
		var wall := fac.cell_pos(c) + out * (Facility.CELL / 2 - Facility.WALL_T / 2 - 0.20)
		fac.depth[[c, free[i][1]]] = 9.0
		if i > 0:
			var thing := Furniture.make(["gurney", "trolley"][i - 1])
			fac.add_child(thing)
			thing.transform = Transform3D(turn, wall)
			continue
		var on := Transform3D(turn, wall)
		var plate := Looks.metal(Color(0.60, 0.60, 0.56), -100.0, 0.1)
		for n in 7:
			var lean := Transform3D(Basis(Vector3.RIGHT, -0.13 - n * 0.012), Vector3(-0.75 + n * 0.05 + (0.55 if n > 3 else 0.0), 0.005, 0.30 + n * 0.035))
			cutout(k, on * lean, figure(), 0.010, plate)
		k.box(on * Vector3(-0.35, 0.05, 0.62), Vector3(1.7, 0.10, 0.06), primer, false, turn, 0.01) # so that they do not slide
		k.solid_box(on * Vector3(-0.35, 0.9, 0.32), Vector3(1.6, 1.8, 0.55), turn)
	fac._put(k, Vector3.ZERO)

## The observation deck, tidied up for the night. Consoles under two windows; the glass
## is as thick as a hand, and one pane shows how much it needed to be.
func _deck() -> void:
	var glass := StandardMaterial3D.new()
	glass.albedo_color = Color(0.45, 0.62, 0.66, 0.10)
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass.roughness = 0.12
	glass.specular_mode = BaseMaterial3D.SPECULAR_DISABLED # or every red lamp is a sun in it
	var frosted := Looks.paint(Color(0.62, 0.70, 0.71), 0.95)
	var out := Vector3(fac.deck_way.x, 0, fac.deck_way.y) # from the chamber to the deck
	var panes := Kit.new()
	var first := true
	for i: int in [-1, 0, 1]:
		var inside := fac.lair + fac.deck_way + Vector2i(absi(fac.deck_way.y), absi(fac.deck_way.x)) * i
		var c := inside + fac.deck_way
		var walls := fac.wall_dirs(c)
		for w in walls.size():
			if fac.windows.has(fac._edge(c, c + walls[w])):
				fac._stand("console", c, w, 1 if first else 2)
				fac.depth[[c, walls[w]]] = 9.0
				first = false
			elif randf() < 0.75:
				fac._stand(["cabinet", "lockers", "screens"].pick_random(), c, w)
		if not fac.windows.has(fac._edge(inside, c)):
			continue
		var mid := at.affine_inverse() * (fac.cell_pos(inside) + out * Facility.CELL / 2)
		var chair := Furniture.make("chair") # pushed in, or nearly
		fac.add_child(chair)
		chair.transform = at * Transform3D(Basis(Vector3.UP, randf_range(-0.5, 0.5)), mid + Vector3(randf_range(-0.6, 0.6), 0, 1.12))
		for y: float in [Facility.SILL + 0.03, Facility.LINTEL - 0.03]:
			shell.box(mid + Vector3.UP * y, Vector3(Facility.CELL, 0.07, 0.36), bare)
		for s: float in [-1.0, 1.0]:
			shell.box(mid + Vector3(s * 1.96, (Facility.SILL + Facility.LINTEL) / 2, 0), Vector3(0.09, Facility.LINTEL - Facility.SILL, 0.34), bare, true)
		shell.box(mid + Vector3.UP * (Facility.SILL + Facility.LINTEL) / 2, Vector3(0.07, Facility.LINTEL - Facility.SILL, 0.20), bare)
		for s: float in [-1.0, 1.0]:
			var size := Vector2(1.86, Facility.LINTEL - Facility.SILL - 0.13)
			var middle := mid + Vector3(s * 0.975, (Facility.SILL + Facility.LINTEL) / 2, 0)
			panes.box(middle, Vector3(size.x, size.y, 0.05), glass, false, Basis(), 0.0)
			for n in 8: # clamped all round
				var x := -0.8 + n % 4 * 0.533
				small.cyl(middle + Vector3(x, (size.y / 2 - 0.02) * (1 if n > 3 else -1), 0.10), 0.018, 0.03, iron, false, Basis(Vector3.RIGHT, PI / 2), -1.0, 6)
			for y: float in [-1.0, 1.0]:
				small.box(middle + Vector3(0, y * (size.y / 2 - 0.015), 0.07), Vector3(size.x, 0.055, 0.05), iron, false, Basis(), 0.004)
			if absf(middle.x) > 4.0:
				_starred(middle, size, frosted)
	# No shape to it: the lidar goes through glass, and nothing else ever gets to it
	var sheet := MeshInstance3D.new()
	sheet.mesh = panes.mesh()
	sheet.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	fac.add_child(sheet)
	sheet.transform = at
	_sheets()
	# For whoever sat here
	small.text(Vector3(0, 2.67, 6.158), "DO NOT ANSWER IT", 0.24, ink)

## Something hit this pane, from the inside, once. It held; they strapped it anyway.
func _starred(middle: Vector3, size: Vector2, frosted: Material) -> void:
	var hit := Vector2(gap * 0.22, 0.12)
	var rays: Array[Array] = []
	for i in 19:
		var a := i * TAU / 19 + randf_range(-0.12, 0.12)
		var ray: Array[Vector2] = [hit]
		var long := randf_range(0.35, 0.95)
		for n in 5:
			a += randf_range(-0.13, 0.13)
			ray.append(ray[-1] + Vector2.from_angle(a) * long / 5.0)
		for n in ray.size():
			ray[n] = ray[n].clamp(-size / 2, size / 2)
		rays.append(ray)
	for i in rays.size():
		var points: Array[Vector3] = []
		for q: Vector2 in rays[i]:
			points.append(middle + Vector3(q.x, q.y, -0.028))
		_wire(small, points, 0.0022, frosted)
		var beside: Array = rays[(i + 1) % rays.size()]
		for n in [1, 2, 3]:
			if n == 1 or randf() < 0.5:
				var q: Vector2 = beside[n]
				_wire(small, [points[n], middle + Vector3(q.x, q.y, -0.028)], 0.0018, frosted)
		var way := (rays[i][1] as Vector2) - hit
		small.shard(points[0], points[0] + Vector3(way.x, way.y, 0) * 0.8, middle + Vector3(beside[1].x, beside[1].y, -0.028).lerp(Vector3(hit.x, hit.y, -0.028), 0.4), frosted)
	for s: float in [-1.0, 1.0]:
		var turn := Basis(Vector3.BACK, s * atan2(size.y, size.x))
		shell.box(middle + Vector3(0, 0, 0.045 + s * 0.006), Vector3(size.length() - 0.05, 0.075, 0.010), bare, false, turn, 0.002)

## What it saw, as they printed it out: nothing at first, then something, then somebody,
## and then the one it was told to go for. Beside the way in to it.
func _sheets() -> void:
	var paper := Looks.paint(Color(0.60, 0.59, 0.53), 0.95)
	var rng := RandomNumberGenerator.new()
	rng.seed = 40 # they are the same sheets in every building
	var shape := figure()
	small.box(Vector3(gap * LOCK, 1.50, 6.168), Vector3(0.37, 1.76, 0.022), iron, false, Basis(), 0.004)
	for n in 4:
		var on := Transform3D(Basis(Vector3.BACK, rng.randf_range(-0.03, 0.03)), Vector3(gap * LOCK, 2.145 - n * 0.43, 6.183))
		small.box(on.origin, Vector3(0.31, 0.40, 0.003), paper, false, on.basis, 0.0)
		small.box(on * Vector3(0, 0.188, 0.004), Vector3(0.09, 0.022, 0.008), bare, false, on.basis, 0.002)
		var stray: float = [0.36, 0.085, 0.004, 0.0][n]
		for i in 330 if n < 2 else 1100:
			var p := Vector2(rng.randf_range(-0.32, 0.32), rng.randf_range(0.0, 1.8))
			if not Geometry2D.is_point_in_polygon(p, shape):
				continue
			p = (p - Vector2(0, 0.9)) + Vector2.from_angle(rng.randf() * TAU) * sqrt(rng.randf()) * stray * 1.6
			p = (p * 0.19).clamp(Vector2(-0.145, -0.19), Vector2(0.145, 0.17))
			small.screen(on * Vector3(p.x, p.y, 0.0022), Vector2.ONE * 0.0042, black, on.basis)
		if n == 3:
			for q in _reticle(Vector2(0, 0.06), 0.053):
				cutout(small, on * Transform3D(Basis(), Vector3(0, 0, 0.0035)), q, 0.001, marker)
