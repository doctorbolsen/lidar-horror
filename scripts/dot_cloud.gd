class_name DotCloud
extends Node3D
## The lidar's dots, drawn a few hundred at a time. Dots that follow each other were mostly
## fired from the same place, so each lot of them lies together, and the ones that are behind
## you or behind walls are not worked through at all. What is on the screen does not change.

const EACH := 250 ## dots to a lot
const DEEP := -9.0 ## metres down to the bottom of everything a beam can hit, and up to the top
const HIGH := 20.0
const SPARE := 0.1 ## the balls have some size too

var fac: Facility ## whose Sight tells what is behind walls
var ball: Mesh
## How many are shown, counting from the first.
var visible_instance_count := 0:
	set(n):
		var was := visible_instance_count
		visible_instance_count = n
		for i in range(mini(was, n) / EACH, mini(_lots.size(), maxi(was, n) / EACH + 1)):
			_lots[i].multimesh.visible_instance_count = clampi(n - i * EACH, 0, EACH)
var _lots: Array[MultiMeshInstance3D] = []
var _cells: Array[Dictionary] = [] ## the cells that the dots of each are in -> Sight's number for them
var _fresh: Array[Dictionary] = [] ## the same, but only for what came since it was last full
var _last := Vector3i.MAX ## cell and lot of the latest dot: the next is mostly there too
var _seen := {} ## what Sight said last
var _all := false

func _init(mesh: Mesh, building: Facility) -> void:
	ball = mesh
	fac = building
	top_level = true
	process_priority = 102 # once Sight has looked

func _another() -> void:
	var m := MultiMeshInstance3D.new()
	m.multimesh = MultiMesh.new()
	m.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	m.multimesh.mesh = ball
	m.multimesh.instance_count = EACH
	m.multimesh.visible_instance_count = clampi(visible_instance_count - _lots.size() * EACH, 0, EACH)
	m.layers = Looks.DATA_LAYER
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(m)
	_lots.append(m)
	_cells.append({})
	_fresh.append({})

## Put dot `i` here. One that is lost goes far below everything, and does not count.
func put(i: int, p: Vector3) -> void:
	var lot := i / EACH
	while lot >= _lots.size():
		_another()
	_lots[lot].multimesh.set_instance_transform(i % EACH, Transform3D(Basis.IDENTITY, p))
	var here := Vector3i(floori(p.x / Facility.CELL), floori(p.z / Facility.CELL), lot)
	if here == _last or p.y <= Lidar.GONE:
		return
	_last = here
	var c := Vector2i(here.x, here.y)
	if _fresh[lot].has(c):
		return
	# Past the hatch it goes by whether that is in view, like the forest
	_fresh[lot][c] = Sight._id(fac.exit_cell if c.y > fac.exit_cell.y else c)
	if not _cells[lot].has(c):
		_cells[lot][c] = _fresh[lot][c]
		_enclose(lot)

## Every dot of the lot this one is in has been put somewhere new: forget where they were.
func settle(i: int) -> void:
	var lot := i / EACH
	_cells[lot] = _fresh[lot]
	_fresh[lot] = {}
	_last = Vector3i.MAX
	_enclose(lot)

func _enclose(lot: int) -> void:
	var r := Rect2i()
	for c: Vector2i in _cells[lot]:
		r = r.merge(Rect2i(c, Vector2i.ONE)) if r.has_area() else Rect2i(c, Vector2i.ONE)
	var from := Vector3(r.position.x * Facility.CELL, DEEP, r.position.y * Facility.CELL)
	_lots[lot].custom_aabb = AABB(from, Vector3(r.size.x * Facility.CELL, HIGH - DEEP, r.size.y * Facility.CELL)).grow(SPARE)
	_look(lot)

func _look(lot: int) -> void:
	var on := fac.sight.everything
	if not on:
		var within := _cells[lot]
		for c: Vector2i in within:
			if fac.sight.seen.has(within[c]):
				on = true
				break
	_lots[lot].visible = on

func _process(_dt: float) -> void:
	if is_same(_seen, fac.sight.seen) and _all == fac.sight.everything:
		return
	_seen = fac.sight.seen
	_all = fac.sight.everything
	for lot in _lots.size():
		_look(lot)

## The same ball without the corners and slivers that SphereMesh has twice over.
static func lean(from: PrimitiveMesh) -> ArrayMesh:
	var a := from.get_mesh_arrays()
	var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var index: PackedInt32Array = a[Mesh.ARRAY_INDEX]
	var which := {}
	var points := PackedVector3Array()
	var normals := PackedVector3Array()
	var out := PackedInt32Array()
	for i in range(0, index.size(), 3):
		var three := PackedInt32Array()
		for k in 3:
			var key := v[index[i + k]].snappedf(1e-5)
			if not which.has(key):
				which[key] = points.size()
				points.append(v[index[i + k]])
				normals.append(a[Mesh.ARRAY_NORMAL][index[i + k]])
			three.append(which[key])
		if three[0] != three[1] and three[1] != three[2] and three[2] != three[0]:
			out.append_array(three)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_INDEX] = out
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	m.surface_set_material(0, from.material)
	return m
