class_name CrawlHatch
extends Node3D
## A way into the maintenance tunnels: a lid in the floor of a hallway, or, `below`, the
## ladder under it. Walked over like any other piece of floor. It only looks and asks;
## going through is up to Player.climb, and for the entity to Monster.
##
## Under the lid there is a real shaft, WELL metres of it, which a camera can sink into.
## It glows by itself, as the lamps down there do, and nothing else up here is lit by it.

const WELL := 2.4
const HOLE := 0.46 ## radius of the shaft
const GAP := 1.1 ## width of the square left out of the floor for it
const PLATE := 1.3
const LID := 0.445
const OPEN := 1.9 ## how far the lid swings, in radians
const LIFT := 0.45 ## seconds to push it up
const FLOOD := 0.8 ## how full the tunnels are when the water begins to come up the shaft

static var _meshes := {}

var index := 0 ## the same for the lid and its ladder
var below := false
var ways: Crawlways
var lid: Node3D ## on its hinge
var _under: Node3D ## the same one, from below
var _glowing: Array[MeshInstance3D] = []
var _water: MeshInstance3D
var _tween: Tween

func _ready() -> void:
	add_to_group("interactable")

## The other end of it.
func other() -> CrawlHatch:
	return ways.hatches[index] if below else ways.ladders[index]

## The entity is coming through.
func taken() -> bool:
	return ways.beast != null and ways.beast.fills(self)

func prompt() -> String:
	if taken():
		return ""
	if below:
		return "[%s] Climb out" % Settings.key("interact")
	return "Flooded" if ways.flooded() else "[%s] Climb down" % Settings.key("interact")

func interact(game: Game) -> void:
	if not taken() and (below or not ways.flooded()):
		game.player.climb(self)

# --- The lid ---

## Open it and let it fall shut again, on this computer. Everybody has to call it. It is
## the same lid from above and from below, so either end will do. `hard` is for the
## entity: it flies open, and slams. `hold` is how long it stays open.
func swing(hard := false, hold := -1.0) -> void:
	if below:
		other().swing(hard, hold)
		return
	if lid == null:
		return
	if hold < 0.0:
		hold = Tuning.ENTITY_CRAWL_TIME if hard else Tuning.CRAWL_TIME - LIFT
	if _tween:
		_tween.kill()
	_tween = create_tween()
	if hard:
		_tween.tween_method(_turn, lid.rotation.z, OPEN * 1.12, 0.10)
		_tween.tween_method(_turn, OPEN * 1.12, OPEN * 0.94, 0.12)
		_tween.tween_method(_turn, OPEN * 0.94, OPEN, 0.10)
		_tween.tween_interval(hold)
		_tween.tween_method(_turn, OPEN, 0.0, 0.22).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		_tween.tween_method(_turn, 0.0, 0.16, 0.07).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		_tween.tween_method(_turn, 0.16, 0.0, 0.08).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	else:
		_tween.tween_method(_turn, lid.rotation.z, OPEN, LIFT).set_trans(Tween.TRANS_QUAD)
		_tween.tween_interval(hold)
		_tween.tween_method(_turn, OPEN, 0.0, 0.5).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)

func _turn(a: float) -> void:
	lid.rotation.z = a
	_under.rotation.z = a

# --- What it looks like ---

func dress() -> void:
	var fac := ways.fac
	var c := fac.cell_of(position)
	var stand := Node3D.new() # with the hinge to a wall, if there is one
	add_child(stand)
	var walls := fac.wall_dirs(c)
	var d: Vector2i = walls[0] if not walls.is_empty() else Vector2i.LEFT
	stand.rotation.y = atan2(d.y, -d.x)
	_floor(fac, c)
	var frame := _put(stand, _frame())
	Kit.scannable(frame, Kit.outline(frame.mesh))
	_glowing.append(_put(stand, _well()))
	_water = _put(stand, _pool())
	_water.visible = false
	_glowing.append(_water)
	var haze := _put(stand, _haze())
	_glowing.append(haze)
	lid = _hinge(stand)
	Kit.scannable(lid.get_child(0), Kit.outline(_lid(false)))
	# Its number, for the signs down there
	var number := Heavy.big(str(index + 1), 0.17, Color(0.80, 0.76, 0.66), 0.28)
	stand.add_child(number)
	number.position = Vector3(0.54, 0.034, 0.52)
	number.rotation = Vector3(-PI / 2, PI / 2, 0)
	number.layers = Looks.FLOOR_LAYER
	for m: GeometryInstance3D in find_children("*", "GeometryInstance3D", true, false):
		if m.get_parent() != self: # the floor is hidden like any other
			fac.sight._add(m, PackedInt32Array([Sight._id(c)]), Sight.FIXTURE)
	# And from below
	var top := Node3D.new()
	ways.look.cells[c].add_child(top)
	top.basis = ways.look.cells[c].basis.inverse() * Basis(Vector3.UP, stand.rotation.y)
	top.position.y = Crawlways.HEIGHT + CrawlLook.SHAFT
	_under = _hinge(top)
	_put(top, _ring())

## Each piece lies on the floor, so the puddles do not mirror it, and none has a shadow.
func _put(to: Node3D, mesh: Mesh) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.mesh = mesh
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	m.layers = Looks.FLOOR_LAYER
	to.add_child(m)
	return m

func _hinge(to: Node3D) -> Node3D:
	var n := Node3D.new()
	to.add_child(n)
	n.position = Vector3(-0.5, 0.034, 0)
	_put(n, _lid()).position = Vector3(0.5, 0, 0)
	return n

## Facility leaves this cell out of its floor: the same again, with a hole in it.
func _floor(fac: Facility, c: Vector2i) -> void:
	var body := StaticBody3D.new()
	add_child(body)
	var middle := StaticBody3D.new() # lidar beams are lost in the shaft
	middle.set_meta("stand_in", true)
	add_child(middle)
	_solid(middle, Vector3(0, -0.1, 0), Vector3(GAP, 0.2, GAP))
	var wide := (Facility.CELL - GAP) / 2
	for side: float in [-1.0, 1.0]:
		for p: Array in [[Vector3(side * (GAP + wide) / 2, -0.1, 0), Vector3(wide, 0.2, Facility.CELL)], [Vector3(0, -0.1, side * (GAP + wide) / 2), Vector3(GAP, 0.2, wide)]]:
			var m := Props.mesh(self, p[0], p[1], fac.floor_mat)
			m.layers = Looks.FLOOR_LAYER
			_solid(body, p[0], p[1])
			fac.sight._add(m, PackedInt32Array([Sight._id(c)]), m.layers)

func _solid(body: Node3D, at: Vector3, size: Vector3) -> void:
	var s := CollisionShape3D.new()
	var b := BoxShape3D.new()
	b.size = size
	s.shape = b
	s.position = at
	body.add_child(s)

static func _round_to_square(k: Kit, y: float, inner: float, half: float, mat: Material, down := false) -> void:
	const SIDES := 48
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var uv := PackedVector2Array()
	var index := PackedInt32Array()
	for i in SIDES + 1:
		var a := TAU * i / SIDES
		var way := Vector3(cos(a), 0, sin(a))
		v.append(way * inner + Vector3.UP * y)
		v.append(way * (half / maxf(absf(way.x), absf(way.z)) if half > 0.0 else -half) + Vector3.UP * y)
		for j in 2:
			n.append(Vector3.DOWN if down else Vector3.UP)
			uv.append(Vector2.ZERO)
		if i < SIDES:
			index.append_array([i * 2, i * 2 + 1, i * 2 + 2, i * 2 + 2, i * 2 + 1, i * 2 + 3])
	if down:
		index.reverse()
	k._add(mat, v, n, uv, index)

static func _frame() -> Mesh:
	if not _meshes.has("frame"):
		var k := Kit.new()
		var steel := Heavy.raw(Color(0.42, 0.42, 0.40), 0.5, 0.2, 0.5)
		var h := PLATE / 2
		_round_to_square(k, 0.03, HOLE, h, steel)
		for i in 4:
			var out := CrawlLook._dir(i)
			CrawlLook._sheet_at(k, out * h + Vector3.UP * 0.015, out, Vector2(PLATE, 0.03), steel)
			var corner := out * (h - 0.09) + out.cross(Vector3.UP) * (h - 0.09)
			k.cyl(corner + Vector3.UP * 0.036, 0.024, 0.016, Heavy.iron(), false, Basis(), -1.0, 6)
		k.ring(Vector3(0, 0.03, 0), HOLE + 0.012, 0.014, Heavy.iron(), Basis(), 40)
		for s: float in [-1.0, 1.0]: # the hinge
			k.pipe(Vector3(-0.505, 0.042, s * 0.10), Vector3(-0.505, 0.042, s * 0.22), 0.020, Heavy.iron())
		_meshes["frame"] = k.mesh()
	return _meshes["frame"]

## What is round the lid, from below.
static func _ring() -> Mesh:
	if not _meshes.has("ring"):
		var k := Kit.new()
		_round_to_square(k, 0.0, HOLE, PLATE / 2, CrawlLook._iron(), true)
		_meshes["ring"] = k.mesh()
	return _meshes["ring"]

## Solid round the edge, and a grating in the middle. The lidar's beams slip through that:
## to them it is a ring, a hole and the wheel in it (`bars` false).
static func _lid(bars := true) -> Mesh:
	var key := "lid" if bars else "lid by lidar"
	if not _meshes.has(key):
		var k := Kit.new()
		var steel := Heavy.raw(Color(0.42, 0.42, 0.40), 0.5, 0.2, 0.5)
		var iron := Heavy.iron()
		var yellow := Looks.paint(Color(0.55, 0.38, 0.06), 0.6, 0.0, true)
		const OPENING := 0.31
		var mid := (LID + OPENING) / 2
		const PARTS := 24
		for i in PARTS: # bevelled segments make a ring you can also see from below
			var a := TAU * (i + 0.5) / PARTS
			k.box(Vector3(cos(a) * mid, 0, sin(a) * mid), Vector3(LID - OPENING, 0.028, TAU * LID / PARTS * 1.02), steel, false, Basis(Vector3.UP, -a), 0.0)
		k.ring(Vector3(0, 0.012, 0), LID - 0.006, 0.013, iron, Basis(), 40)
		k.ring(Vector3(0, 0.012, 0), OPENING, 0.010, iron, Basis(), 32)
		for i in 7 if bars else 0:
			var z := (i - 3) * 0.082
			k.box(Vector3(0, -0.002, z), Vector3(2.0 * sqrt(OPENING * OPENING - z * z), 0.030, 0.026), iron, false, Basis(), 0.004)
		if bars:
			k.box(Vector3(0, -0.004, 0), Vector3(0.03, 0.026, OPENING * 2), iron, false, Basis(), 0.003)
		for i in 8:
			var a := TAU * (i + 0.5) / 8
			k.cyl(Vector3(cos(a) * mid, 0.018, sin(a) * mid), 0.016, 0.014, iron, false, Basis(), -1.0, 6)
		# A wheel to undo it, low enough to step on, and a grip at the edge
		k.ring(Vector3(0, 0.048, 0), 0.125, 0.011, yellow, Basis(), 24)
		k.cyl(Vector3(0, 0.030, 0), 0.030, 0.05, yellow)
		for i in 3:
			var a := TAU * i / 3
			k.pipe(Vector3(0, 0.045, 0), Vector3(cos(a) * 0.125, 0.048, sin(a) * 0.125), 0.008, yellow)
		for s: float in [-1.0, 1.0]:
			k.pipe(Vector3(mid, 0.01, s * 0.09), Vector3(mid, 0.050, s * 0.09), 0.010, yellow)
		k.pipe(Vector3(mid, 0.050, -0.095), Vector3(mid, 0.050, 0.095), 0.010, yellow)
		_meshes[key] = k.mesh()
	return _meshes[key]

static func _glow(what: float) -> Material:
	var key := "glow %d" % what
	if not _meshes.has(key):
		var m := ShaderMaterial.new()
		m.shader = load("res://shaders/hatch_well.gdshader")
		m.set_shader_parameter("noise_tex", Looks.noise())
		m.set_shader_parameter("deep", WELL)
		m.set_shader_parameter("what", what)
		_meshes[key] = m
	return _meshes[key]

static func _well() -> Mesh:
	if not _meshes.has("well"):
		var k := Kit.new()
		const SIDES := 28
		for i in SIDES: # seen from inside
			var a := TAU * (i + 0.5) / SIDES
			var out := Vector3(cos(a), 0, sin(a))
			CrawlLook._sheet_at(k, out * HOLE + Vector3.UP * (0.03 - WELL) / 2, -out, Vector2(TAU * HOLE / SIDES * 1.03, WELL + 0.03), _glow(0))
		_round_to_square(k, -WELL, 0.001, -HOLE, _glow(1))
		for s: float in [-1.0, 1.0]:
			k.box(Vector3(-0.36, -WELL / 2 - 0.1, s * 0.17), Vector3(0.04, WELL - 0.2, 0.014), _glow(2), false, Basis(), 0.0)
		for i in 9:
			k.pipe(Vector3(-0.36, -0.22 - i * 0.26, -0.17), Vector3(-0.36, -0.22 - i * 0.26, 0.17), 0.013, _glow(2))
		_meshes["well"] = k.mesh()
	return _meshes["well"]

static func _pool() -> Mesh:
	if not _meshes.has("pool"):
		var k := Kit.new()
		_round_to_square(k, 0.0, 0.001, -HOLE, _glow(3))
		_meshes["pool"] = k.mesh()
	return _meshes["pool"]

static func _haze() -> Mesh:
	if not _meshes.has("haze"):
		var c := CylinderMesh.new()
		c.bottom_radius = 0.27
		c.top_radius = 0.42
		c.height = 0.8
		c.cap_top = false
		c.cap_bottom = false
		c.radial_segments = 24
		c.rings = 1
		var k := Kit.new()
		var m := ShaderMaterial.new()
		m.shader = load("res://shaders/hatch_haze.gdshader")
		k._place(c.get_mesh_arrays(), Transform3D(Basis(), Vector3.UP * 0.44), m)
		_meshes["haze"] = k.mesh()
	return _meshes["haze"]

func _process(_dt: float) -> void:
	if below or lid == null or not ways.fac.sight.everything and not ways.fac.sight.seen.has(Sight._id(ways.fac.cell_of(position))):
		return
	var lit := ways.glow(ways.fac.cell_of(position))
	for m in _glowing:
		m.set_instance_shader_parameter("lit", lit)
	var risen := clampf((ways.level - FLOOD) / (1.0 - FLOOD), 0.0, 1.0)
	_water.visible = risen > 0.0
	_water.position.y = lerpf(-WELL, -0.055, risen)
