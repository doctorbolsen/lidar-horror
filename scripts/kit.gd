class_name Kit
extends RefCounted
## Builds one merged mesh out of bevelled boxes, cylinders, rings and balls,
## with a surface per material, plus the simple shapes that make it solid.

static var _round := {} ## primitive meshes already generated
var _parts := {} ## material -> [vertices, normals, uvs, indices, second uvs]
var solids: Array[Array] = [] ## [shape, transform]

func _add(mat: Material, v: PackedVector3Array, n: PackedVector3Array, uv: PackedVector2Array, index: PackedInt32Array, uv2 := PackedVector2Array()) -> void:
	if not _parts.has(mat):
		_parts[mat] = [PackedVector3Array(), PackedVector3Array(), PackedVector2Array(), PackedInt32Array(), PackedVector2Array()]
	var p: Array = _parts[mat]
	var base: int = p[0].size()
	p[0].append_array(v)
	p[1].append_array(n)
	p[2].append_array(uv)
	if uv2.is_empty():
		uv2.resize(v.size())
	p[4].append_array(uv2)
	for i in index:
		p[3].append(base + i)

## A box with its edges shaved off, so light catches them. Its UVs tell the grit
## shader where those edges are.
func box(at: Vector3, size: Vector3, mat: Material, solid := false, turn := Basis(), bevel := 0.014) -> void:
	var h := size / 2
	var b := minf(bevel, minf(h.x, minf(h.y, h.z)) * 0.6)
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var uv := PackedVector2Array()
	var uv2 := PackedVector2Array()
	var index := PackedInt32Array()
	var corner := func(s: Vector3, axis: int) -> Vector3: # on the face of `axis`, set in on the others
		var c := (h - Vector3.ONE * b) * s
		c[axis] = h[axis] * s[axis]
		return c
	var face := func(points: Array, out: Vector3, axis := -1) -> void:
		var first := v.size()
		if (points[1] - points[0]).cross(points[2] - points[0]).dot(out) > 0.0:
			points.reverse() # clockwise is the front
		for i in points.size():
			v.append(points[i])
			n.append(out.normalized())
			if axis < 0: # all of it is edge
				uv.append(Vector2.ZERO)
				uv2.append(Vector2.ONE * 1e-5)
			else:
				uv.append(Vector2(points[i][(axis + 1) % 3], points[i][(axis + 2) % 3]))
				uv2.append(Vector2(h[(axis + 1) % 3] - b, h[(axis + 2) % 3] - b))
		for i in range(1, points.size() - 1):
			index.append_array([first, first + i, first + i + 1])
	for a in 3:
		var j := (a + 1) % 3
		var k := (a + 2) % 3
		for sa: float in [-1.0, 1.0]:
			var points := []
			for q: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
				var s := Vector3()
				s[a] = sa
				s[j] = q.x
				s[k] = q.y
				points.append(corner.call(s, a))
			var out := Vector3()
			out[a] = sa
			face.call(points, out, a)
			for sj: float in [-1.0, 1.0]: # the shaved edge between faces a and j
				var s0 := Vector3()
				s0[a] = sa
				s0[j] = sj
				s0[k] = -1.0
				var s1 := s0
				s1[k] = 1.0
				var slope := out
				slope[j] = sj
				face.call([corner.call(s0, a), corner.call(s0, j), corner.call(s1, j), corner.call(s1, a)], slope)
	for sx: float in [-1.0, 1.0]:
		for sy: float in [-1.0, 1.0]:
			for sz: float in [-1.0, 1.0]:
				var s := Vector3(sx, sy, sz)
				face.call([corner.call(s, 0), corner.call(s, 1), corner.call(s, 2)], s)
	var x := Transform3D(turn, at)
	_add(mat, x * v, Transform3D(turn) * n, uv, index, uv2)
	if solid:
		solid_box(at, size, turn)

func solid_box(at: Vector3, size: Vector3, turn := Basis()) -> void:
	var s := BoxShape3D.new()
	s.size = size
	solids.append([s, Transform3D(turn, at)])

func _primitive(key: String, make: Callable) -> Array:
	if not _round.has(key):
		_round[key] = (make.call() as PrimitiveMesh).get_mesh_arrays()
	return _round[key]

func _place(arrays: Array, x: Transform3D, mat: Material) -> void:
	_add(mat, x * (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array), Transform3D(x.basis.orthonormalized()) * (arrays[Mesh.ARRAY_NORMAL] as PackedVector3Array), arrays[Mesh.ARRAY_TEX_UV], arrays[Mesh.ARRAY_INDEX])

## Upright unless turned. `top` is the radius at the upper end.
func cyl(at: Vector3, radius: float, height: float, mat: Material, solid := false, turn := Basis(), top := -1.0, sides := 14) -> void:
	var taper := snappedf(1.0 if top < 0.0 else top / radius, 0.01)
	var arrays := _primitive("cyl %s %d" % [taper, sides], func() -> Mesh:
		var m := CylinderMesh.new()
		m.bottom_radius = 1.0
		m.top_radius = taper
		m.height = 1.0
		m.radial_segments = sides
		m.rings = 1
		return m)
	_place(arrays, Transform3D(turn * Basis.from_scale(Vector3(radius, height, radius)), at), mat)
	if solid:
		var s := CylinderShape3D.new()
		s.radius = radius
		s.height = height
		solids.append([s, Transform3D(turn, at)])

## A straight pipe between two points.
func pipe(a: Vector3, b: Vector3, radius: float, mat: Material, solid := false) -> void:
	var way := (b - a).normalized()
	var turn := Basis() if absf(way.y) > 0.999 else Basis(Quaternion(Vector3.UP, way))
	cyl((a + b) / 2, radius, a.distance_to(b), mat, solid, turn, -1.0, 10)

## Lies flat unless turned. `thick` is the radius of the tube.
func ring(at: Vector3, radius: float, thick: float, mat: Material, turn := Basis(), sides := 28) -> void:
	var share := snappedf(thick / radius, 0.005)
	var arrays := _primitive("ring %s %d" % [share, sides], func() -> Mesh:
		var m := TorusMesh.new()
		m.inner_radius = 1.0 - share
		m.outer_radius = 1.0 + share
		m.rings = sides
		m.ring_segments = 8
		return m)
	_place(arrays, Transform3D(turn * Basis.from_scale(Vector3.ONE * radius), at), mat)

func ball(at: Vector3, radii: Vector3, mat: Material, sides := 16) -> void:
	var arrays := _primitive("ball %d" % sides, func() -> Mesh:
		var m := SphereMesh.new()
		m.radius = 1.0
		m.height = 2.0
		m.radial_segments = sides
		m.rings = sides / 2
		return m)
	_place(arrays, Transform3D(Basis.from_scale(radii), at), mat)

## A flat picture facing +Z.
func screen(at: Vector3, size: Vector2, mat: Material, turn := Basis()) -> void:
	var arrays := _primitive("screen", func() -> Mesh:
		var m := QuadMesh.new()
		m.size = Vector2.ONE
		return m)
	_place(arrays, Transform3D(turn * Basis.from_scale(Vector3(size.x, size.y, 1.0)), at), mat)

## Stencilled words facing +Z, `tall` metres high.
func text(at: Vector3, words: String, tall: float, mat: Material, turn := Basis()) -> void:
	var arrays := _primitive("text " + words, func() -> Mesh:
		var m := TextMesh.new()
		m.text = words
		m.font_size = 32
		m.pixel_size = 1.0 / 32.0
		m.depth = 0.0
		m.curve_step = 4.0
		return m)
	_place(arrays, Transform3D(turn * Basis.from_scale(Vector3(tall, tall, 1.0)), at), mat)

## A splinter of something flat, seen from both sides.
func shard(a: Vector3, b: Vector3, c: Vector3, mat: Material) -> void:
	var n := (c - a).cross(b - a).normalized()
	var uv := PackedVector2Array([Vector2.ZERO, Vector2.RIGHT, Vector2.DOWN])
	_add(mat, [a, b, c], [n, n, n], uv, [0, 1, 2])
	_add(mat, [a, b, c], [-n, -n, -n], uv, [0, 2, 1])

func mesh() -> ArrayMesh:
	var m := ArrayMesh.new()
	for mat: Material in _parts:
		var p: Array = _parts[mat]
		var a := []
		a.resize(Mesh.ARRAY_MAX)
		a[Mesh.ARRAY_VERTEX] = p[0]
		a[Mesh.ARRAY_NORMAL] = p[1]
		a[Mesh.ARRAY_TEX_UV] = p[2]
		a[Mesh.ARRAY_TEX_UV2] = p[4]
		a[Mesh.ARRAY_INDEX] = p[3]
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
		m.surface_set_material(m.get_surface_count() - 1, mat)
	return m

## The exact outline of a mesh, for the lidar and nothing else (layer 16).
## Surfaces that a shader pushes about are left out: see Facility._drape.
static func outline(built: ArrayMesh) -> ConcavePolygonShape3D:
	var still := ArrayMesh.new()
	for i in built.get_surface_count():
		if not Looks.is_displaced(built.surface_get_material(i)):
			still.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, built.surface_get_arrays(i))
	return still.create_trimesh_shape() if still.get_surface_count() > 0 else null

static func scannable(node: Node3D, shape: Shape3D) -> void:
	if shape == null:
		return
	var body := StaticBody3D.new()
	body.collision_layer = 16
	body.collision_mask = 0
	var c := CollisionShape3D.new()
	c.shape = shape
	body.add_child(c)
	node.add_child(body)
	if node is CollisionObject3D:
		node.set_meta("stand_in", true)

## Put a finished mesh and its shapes on a node.
static func fit(body: Node3D, built: ArrayMesh, shapes: Array[Array]) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.mesh = built
	body.add_child(m)
	for s in shapes:
		var c := CollisionShape3D.new()
		c.shape = s[0]
		c.transform = s[1]
		body.add_child(c)
	return m
