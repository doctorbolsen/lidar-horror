class_name Deluge
extends Node3D
## The sprinklers, once they are on: water falling in the whole building, and the puddles
## it slowly leaves. A child of the facility.
##
## All of it follows from the map, one seed and the seconds since it began, so everybody
## has the same puddles without a word being sent. Nothing falls by script: the shaders
## move every drop and grow every puddle, and only cells in view are drawn at all.
##
## Water is loud, however carefully you step. So there is always a dry way: before any
## puddle is laid, winding paths are found through every cell, every doorway and up to
## everything you can use, and the puddles are fitted in beside them.

const GRID := 0.25 ## metres between the points the dry ways are found on
const PER_CELL := int(Facility.CELL / GRID)
const LOOK := 0.15 ## seconds between looks at how far off everything is
const SHARES: Array[float] = [1.0, 0.45, 0.15] ## of the drops in a cell: near, further, far off
const NEAR: Array[float] = [9.0, 20.0, 45.0] ## metres up to which those go
const HEAD := Vector3(0.95, 0.0, 0.95) ## from the middle of a cell to its sprinkler

var fac: Facility
var age := 0.0 ## seconds of rain, as the game counts them: puddles go by this
var clock := 0.0 ## the same, but it goes on while the run is ending: falling goes by this
var puddles: Array[Dictionary] = [] ## {at: Vector2, r: full size, start, long}
var running := true ## false in the hush before the alarm
var water := 1.0 ## 0 dry, 1 at full force
var laid := false ## they have all been laid out
var lanes := PackedVector2Array() ## points along the dry ways, for the tests
var _by_cell := {} ## cell -> the puddles that reach into it
var _falls: Array[Array] = [] ## [middle of the cell, MultiMeshInstance3D, which share it has now]
var _rained := {} ## cell -> how high its sprinkler is
var _rng := RandomNumberGenerator.new()
var _shapes: Array[Array] = []
var _ways := AStarGrid2D.new()
var _kept := {} ## cell -> points of the dry ways in it
var _look := 0.0
var _until := 0
var _rain_mat := _material("rain")
var _drop_mat := _material("struck_drop")
var _drops: MultiMesh
var _next_drop := 0

static var _meshes := {}

# --- The sprinkler heads, which are there from the start ---

## One in every cell, unless something else takes up the ceiling there.
static func fit_heads(f: Facility) -> void:
	var k := Kit.new()
	var brass := Looks.paint(Color(0.46, 0.40, 0.28), 0.4, 0.9)
	k.cyl(Vector3(0, -0.006, 0), 0.055, 0.012, brass, false, Basis(), -1.0, 14)
	k.cyl(Vector3(0, -0.035, 0), 0.016, 0.06, brass, false, Basis(), -1.0, 8)
	for s: float in [-1.0, 1.0]:
		k.box(Vector3(s * 0.02, -0.085, 0), Vector3(0.005, 0.055, 0.008), brass, false, Basis(), 0.0)
	k.cyl(Vector3(0, -0.085, 0), 0.006, 0.045, Looks.paint(Color(0.5, 0.03, 0.02), 0.15), false, Basis(), -1.0, 6)
	k.cyl(Vector3(0, -0.115, 0), 0.032, 0.005, brass, false, Basis(), -1.0, 12)
	var heads := MultiMesh.new()
	heads.transform_format = MultiMesh.TRANSFORM_3D
	heads.mesh = k.mesh()
	var at: Array[Transform3D] = []
	var tall := rained_on(f)
	for c: Vector2i in tall:
		if c != f.lair:
			at.append(Transform3D(Basis(), middle(c) + _turn(c) * HEAD + Vector3.UP * tall[c]))
	heads.instance_count = at.size()
	for i in at.size():
		heads.set_instance_transform(i, at[i])
	var m := MultiMeshInstance3D.new()
	m.multimesh = heads
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	f.add_child(m)
	_warm(f)

## A computer that has never drawn rain needs a second to learn how. That had better be
## now, while the map is being built, than when it starts: so one dry cell of it stands by
## the way out for a moment, with nothing in it to be seen.
static func _warm(f: Facility) -> void:
	var ball := SphereMesh.new()
	ball.radial_segments = 6
	ball.rings = 2
	var drop := _pool(ball, 1)
	drop.set_instance_custom_data(0, Color(-100, 0, 0, 0))
	var pool := _pool(PlaneMesh.new(), 1)
	pool.set_instance_custom_data(0, Color(1e6, 1, 1, 0))
	for what: Array in [[_streaks(2), _material("rain")], [drop, _material("struck_drop")], [pool, f.puddle_mat]]:
		var m := MultiMeshInstance3D.new()
		m.multimesh = what[0]
		m.material_override = what[1]
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		m.custom_aabb = AABB(Vector3(-2, 0, -2), Vector3(4, 3, 4))
		m.position = middle(f.exit_cell + Vector2i.UP)
		f.add_child(m)
		m.add_to_group("rain_warming")

static func _pool(mesh: Mesh, many: int) -> MultiMesh:
	var m := MultiMesh.new()
	m.transform_format = MultiMesh.TRANSFORM_3D
	m.use_custom_data = true
	m.mesh = mesh
	m.instance_count = many
	return m

static func _material(id: String) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/%s.gdshader" % id)
	return m

## Every cell that water falls in -> how high up it starts. Over the pits as well, but not
## in the tunnels, whose roof keeps it out.
static func rained_on(f: Facility) -> Dictionary:
	var out := {}
	for c: Vector2i in f.cells + f.voids.keys():
		if not f.tunnels.has(c):
			out[c] = Facility.ROOF if f._space(c) == Facility.Kind.GENERATOR else Facility.WALL_H
	return out

static func middle(c: Vector2i) -> Vector3:
	return Vector3(c.x + 0.5, 0, c.y + 0.5) * Facility.CELL

## Cells are turned this way and that, or the same drops would fall in all of them.
static func _turn(c: Vector2i) -> Basis:
	return Basis(Vector3.UP, posmod(c.x * 7 + c.y * 5 + c.x * c.y, 4) * PI / 2)

# --- Coming on ---

## Off, or on again. What is in the air already still comes down.
func run(on: bool) -> void:
	if on == running:
		return
	running = on
	_rain_mat.set_shader_parameter("on_again" if on else "off", clock)
	if not on:
		_rain_mat.set_shader_parameter("on_again", 1e9)

func begin(f: Facility, layout_seed: int) -> void:
	fac = f
	_rng.seed = layout_seed
	_rained = rained_on(f)
	for n in f.get_children():
		if n.is_in_group("rain_warming"):
			n.queue_free()
	_make_drops()
	_measure()
	_open_up()

## The rest takes some frames, which nobody notices: not all sprinklers open at the same
## moment anyway, and no puddle begins for a while yet.
func _open_up() -> void:
	_until = Time.get_ticks_usec() + Tuning.DELUGE_BUDGET
	var first := _rained.keys() # those around you
	var eye := get_viewport().get_camera_3d()
	if eye:
		first.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return middle(a).distance_squared_to(eye.global_position) < middle(b).distance_squared_to(eye.global_position))
	for c: Vector2i in first:
		var pit := fac.is_catwalk(fac._space(c))
		for i in 2 if pit else 1: # it falls further there, so the same drops look fewer
			var m := MultiMeshInstance3D.new()
			m.multimesh = _streaks(0)
			m.material_override = _rain_mat
			m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			m.layers = Looks.FLOOR_LAYER # no need to see it twice
			var bottom := -Facility.PIT if pit else 0.0
			var top: float = _rained[c] - 0.12
			m.custom_aabb = AABB(Vector3(-2, bottom, -2), Vector3(4, top - bottom, 4))
			m.transform = Transform3D(_turn(c) * Basis(Vector3.UP, i * PI / 2), middle(c))
			add_child(m)
			m.set_instance_shader_parameter("top", top)
			m.set_instance_shader_parameter("bottom", bottom)
			m.set_instance_shader_parameter("late", randf_range(0.0, Tuning.DELUGE_OPENING))
			_falls.append([m.position, m, 0])
			fac.sight._add(m, PackedInt32Array([Sight._id(c)]), m.layers)
		await _breathe()
	_lay()

## Drops for one cell, as many as that share of them. Every cell uses the same few meshes.
static func _streaks(which: int) -> MultiMesh:
	if not _meshes.has(which):
		var dice := RandomNumberGenerator.new()
		dice.seed = 77
		var quad := QuadMesh.new()
		quad.size = Vector2.ONE
		var m := _pool(quad, roundi(Tuning.DELUGE_DROPS * SHARES[which]))
		for i in m.instance_count: # the first ones are the same in all of them
			m.set_instance_transform(i, Transform3D())
			m.set_instance_custom_data(i, Color(dice.randf_range(-1, 1), dice.randf_range(-1, 1), dice.randf(), float(i) / Tuning.DELUGE_DROPS))
		_meshes[which] = m
	return _meshes[which]

func _process(dt: float) -> void:
	clock += dt
	water = move_toward(water, 1.0 if running else 0.0, dt * (4.0 if running else 1.5))
	_rain_mat.set_shader_parameter("clock", clock)
	_drop_mat.set_shader_parameter("clock", clock)
	_look -= dt
	var eye := get_viewport().get_camera_3d()
	if _look > 0.0 or eye == null:
		return
	_look = LOOK
	_rain_mat.set_shader_parameter("share", 1.0 if Settings.gfx.haze else Tuning.DELUGE_LOW)
	for f in _falls:
		var d := maxf(0.0, eye.global_position.distance_to(f[0]) - 2.9) # its nearest corner
		var want := 0 if d < NEAR[0] else (1 if d < NEAR[1] else 2)
		f[1].visible = d < NEAR[2]
		if want != f[2]:
			f[2] = want
			f[1].multimesh = _streaks(want)

## Called every frame by the game, with its own count of the seconds.
func grow(secs: float) -> void:
	age = secs
	fac.puddle_mat.set_shader_parameter("rain_age", age)
	fac.puddle_mat.set_shader_parameter("rain", water * smoothstep(0.0, Tuning.DELUGE_OPENING, age))

# --- Laying out the puddles ---

## What stands on the floor. Done at once, while it is the same for everybody.
func _measure() -> void:
	for s: CollisionShape3D in fac.find_children("*", "CollisionShape3D", true, false):
		var on := s.get_parent() as CollisionObject3D
		if on == null or not on.collision_layer & 1 or on is AnimatableBody3D or on is Battery or on.is_queued_for_deletion():
			continue
		var size := Vector3.ZERO
		if s.shape is BoxShape3D:
			size = s.shape.size
		elif s.shape is CylinderShape3D:
			size = Vector3(s.shape.radius * 2, s.shape.height, s.shape.radius * 2)
		else:
			continue
		var at := fac.global_transform.affine_inverse() * s.global_transform
		var box := at * AABB(-size / 2, size)
		if box.end.y > 0.12 and box.position.y < 1.75:
			_shapes.append([at, size, box])

func _lay() -> void:
	var area := fac.bounds()
	var ground := fac.cells.filter(func(c: Vector2i) -> bool: return not fac.is_catwalk(fac.kind_at(c)))
	_ways.region = Rect2i(area.position * PER_CELL, area.size * PER_CELL)
	_ways.cell_size = Vector2.ONE * GRID
	_ways.offset = Vector2.ONE * GRID / 2
	_ways.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	_ways.update()
	_ways.fill_solid_region(_ways.region)
	for c: Vector2i in ground:
		_ways.fill_solid_region(Rect2i(c * PER_CELL, Vector2i.ONE * PER_CELL), false)
	for s in _shapes:
		_block(s[0], s[1], s[2])
		await _breathe()
	_shapes.clear()
	# Some ground is harder going than other ground, so that the ways wind about
	var whim := FastNoiseLite.new()
	whim.seed = int(_rng.seed) & 0x7fffffff
	whim.frequency = 0.1
	for c: Vector2i in ground:
		for x in PER_CELL:
			for y in PER_CELL:
				var p := c * PER_CELL + Vector2i(x, y)
				_ways.set_point_weight_scale(p, 1.0 + Tuning.DELUGE_WIND * maxf(0.0, 0.5 + whim.get_noise_2d(p.x, p.y)))
		await _breathe()
	# From somewhere in each cell to somewhere in the next
	var stops := {}
	for c: Vector2i in ground:
		stops[c] = _clear_near(c, Vector2(_rng.randf_range(-1.1, 1.1), _rng.randf_range(-1.1, 1.1)) if not fac.tunnels.has(c) else Vector2.ZERO)
	var bare := {} ## cells where no way could be found: nothing is laid there
	for c: Vector2i in ground:
		for n in fac.ways(c):
			if fac.is_catwalk(fac.kind_at(n)): # as far as the edge of it
				if not _keep(stops[c], _edge(c, n - c, 0)):
					bare[c] = true
			elif fac.cid(n) > fac.cid(c): # wherever there is room on the line between them
				var off := 0 if fac.is_door(c, n) or fac.tunnels.has(c) or fac.tunnels.has(n) else _rng.randi_range(-4, 4)
				if _ways.is_point_solid(_edge(c, n - c, off)) or _ways.is_point_solid(_edge(n, c - n, off)):
					off = 0
				if not _keep(stops[c], _edge(c, n - c, off)) or not _keep(stops[n], _edge(n, c - n, off)):
					bare[c] = true
					bare[n] = true
		await _breathe()
	for p in _of_use():
		var c := fac.cell_of(p)
		if stops.has(c):
			_keep(stops[c], _clear_near(c, Vector2(p.x, p.z) - Vector2(middle(c).x, middle(c).z)))
	ground.erase(fac.exit_cell)
	for c: Vector2i in ground:
		if not fac.tunnels.has(c) and not bare.has(c):
			for i in Tuning.DELUGE_TRIES:
				_try(c)
		await _breathe()
	_ways = null
	_kept.clear()
	_draw_puddles()
	laid = true

## Leave the rest for the next frame if this one has had enough.
func _breathe() -> void:
	if Time.get_ticks_usec() > _until:
		await get_tree().process_frame
		_until = Time.get_ticks_usec() + Tuning.DELUGE_BUDGET

## Nobody's middle can get nearer to this than a body's width.
func _block(at: Transform3D, size: Vector3, box: AABB) -> void:
	const BODY := 0.38
	var from := Vector2i(((Vector2(box.position.x, box.position.z) - Vector2.ONE * BODY) / GRID - Vector2.ONE * 0.5).ceil())
	var to := Vector2i(((Vector2(box.end.x, box.end.z) + Vector2.ONE * BODY) / GRID - Vector2.ONE * 0.5).floor()) + Vector2i.ONE
	var all := Rect2i(from, to - from).intersection(_ways.region)
	if all.get_area() <= 0:
		return
	if absf(at.basis.x.normalized().x * at.basis.x.normalized().z) < 0.01: # square on
		_ways.fill_solid_region(all)
		return
	var back := at.affine_inverse()
	for x in range(all.position.x, all.end.x):
		for y in range(all.position.y, all.end.y):
			var p := back * Vector3((x + 0.5) * GRID, at.origin.y, (y + 0.5) * GRID)
			if absf(p.x) < size.x / 2 + BODY and absf(p.z) < size.z / 2 + BODY:
				_ways.set_point_solid(Vector2i(x, y))

## The nearest place to this one in the cell where you can stand.
func _clear_near(c: Vector2i, from: Vector2) -> Vector2i:
	var want := (from + Vector2.ONE * Facility.CELL / 2) / GRID - Vector2.ONE * 0.5
	var best := c * PER_CELL + Vector2i.ONE * (PER_CELL / 2)
	var best_d := INF
	for x in PER_CELL:
		for y in PER_CELL:
			var d := want.distance_squared_to(Vector2(x, y))
			if d < best_d and not _ways.is_point_solid(c * PER_CELL + Vector2i(x, y)):
				best_d = d
				best = c * PER_CELL + Vector2i(x, y)
	return best

## The last point in this cell on the way over to the next, so far from the middle.
func _edge(c: Vector2i, d: Vector2i, off: int) -> Vector2i:
	return c * PER_CELL + Vector2i.ONE * (PER_CELL / 2) + d * (PER_CELL / 2) - d.max(Vector2i.ZERO) + Vector2i(absi(d.y), absi(d.x)) * off

func _keep(a: Vector2i, b: Vector2i) -> bool:
	var way := _ways.get_point_path(a, b)
	for p in way:
		_kept.get_or_add(Vector2i((p / Facility.CELL).floor()), {})[p] = true
		lanes.append(p)
	return not way.is_empty()

## Where you may want to stand still.
func _of_use() -> Array[Vector3]:
	var out: Array[Vector3] = []
	for all: Array in [fac.panels, fac.boards, fac.speakers]:
		for n: Node3D in all:
			out.append(n.position + n.basis.z * 0.6)
	for r in fac.rangings:
		out.append(fac.to_local(r.cradle.global_position))
	if fac.clone_lab:
		out.append(fac.to_local(fac.clone_lab.global_position))
	out.append_array(fac.goods)
	return out

func _try(c: Vector2i) -> void:
	var at := (Vector2(c) + Vector2(_rng.randf(), _rng.randf())) * Facility.CELL
	var r := _rng.randf_range(Tuning.DELUGE_SIZE.x, Tuning.DELUGE_SIZE.y)
	var start := _rng.randf_range(Tuning.DELUGE_FIRST, Tuning.DELUGE_LAST)
	var long := _rng.randf_range(Tuning.DELUGE_SPREAD.x, Tuning.DELUGE_SPREAD.y)
	for x: int in [c.x, c.x - 1, c.x + 1]: # its own cell rules most of them out
		for y: int in [c.y, c.y - 1, c.y + 1]:
			var n := Vector2i(x, y)
			if not fac.room_of.has(n) or fac.tunnels.has(n) or fac.is_catwalk(fac.kind_at(n)):
				if fac.tunnels.has(n) or fac.voids.has(n) or fac.room_of.has(n): # not over a pit, nor under the lining
					var corner := Vector2(n) * Facility.CELL
					r = minf(r, at.distance_to(at.clamp(corner, corner + Vector2.ONE * Facility.CELL)) / 1.3)
				continue
			if r < Tuning.DELUGE_SIZE.x:
				return
			for p: Vector2 in _kept.get(n, {}):
				r = minf(r, at.distance_to(p) - Tuning.DELUGE_DRY)
	if fac.crawl:
		for h in fac.crawl.hatches: # a lid lies clear of them
			r = minf(r, at.distance_to(Vector2(h.position.x, h.position.z)) - 0.9)
	for p in fac.goods:
		r = minf(r, at.distance_to(Vector2(p.x, p.z)) - Tuning.DELUGE_DRY)
	for o in puddles.slice(-12): # two in the same spot are one
		if o.at.distance_to(at) < maxf(o.r, r):
			return
	if r < Tuning.DELUGE_SIZE.x:
		return
	var box := Rect2(at - Vector2.ONE * r, Vector2.ONE * r * 2)
	for x in range(floori(box.position.x / Facility.CELL), floori(box.end.x / Facility.CELL) + 1):
		for y in range(floori(box.position.y / Facility.CELL), floori(box.end.y / Facility.CELL) + 1):
			_by_cell.get_or_add(Vector2i(x, y), []).append(puddles.size())
	puddles.append({at = at, r = r, start = start, long = long})

## All in one go: flat, and dark until something shines on them.
func _draw_puddles() -> void:
	var plane := PlaneMesh.new()
	plane.size = Vector2.ONE * 2
	var mm := _pool(plane, puddles.size())
	for i in puddles.size():
		var p := puddles[i]
		mm.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3(p.r * 1.3, 1, p.r * 1.3)), Vector3(p.at.x, 0.018, p.at.y)))
		mm.set_instance_custom_data(i, Color(p.start, p.long, 1.0, 0.0))
	var m := MultiMeshInstance3D.new()
	m.multimesh = mm
	m.material_override = fac.puddle_mat
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	m.layers = Looks.FLOOR_LAYER
	add_child(m)

# --- Questions ---

## How far this puddle has spread. The same sum is in puddle.gdshader.
func size_of(i: int) -> float:
	var p := puddles[i]
	var k := clampf((age - p.start) / p.long, 0.0, 1.0)
	return p.r * k * (2.0 - k)

func wet(p: Vector3) -> bool:
	var at := Vector2(p.x, p.z)
	for i: int in _by_cell.get(Vector2i((at / Facility.CELL).floor()), []):
		if at.distance_to(puddles[i].at) < size_of(i):
			return true
	return false

## Is there a puddle in front of this camera, close and big enough to show anything?
func in_view(cam: Camera3D, far: float) -> bool:
	if age < Tuning.DELUGE_FIRST:
		return false
	var eye := cam.global_position
	var from := Vector2(eye.x, eye.z)
	var ahead := Vector2(-cam.global_basis.z.x, -cam.global_basis.z.z)
	var c := Vector2i(floori(eye.x / Facility.CELL), floori(eye.z / Facility.CELL))
	var span := ceili(far / Facility.CELL)
	for x in range(c.x - span, c.x + span + 1):
		for y in range(c.y - span, c.y + span + 1):
			if fac.sight.seen.has(Sight._id(Vector2i(x, y))):
				for i: int in _by_cell.get(Vector2i(x, y), []):
					var to: Vector2 = puddles[i].at - from
					var d := to.length()
					if d < far and size_of(i) > 0.15 and (d < 3.0 or to.dot(ahead) > d * 0.3):
						return true
	return false

# --- By lidar ---

func _make_drops() -> void:
	_drop_mat.set_shader_parameter("life", Tuning.DELUGE_DOT_LIFE)
	var ball := SphereMesh.new()
	ball.radius = 0.011
	ball.height = 0.022
	ball.radial_segments = 6
	ball.rings = 2
	ball.material = _drop_mat
	_drops = _pool(ball, 128)
	for i in _drops.instance_count:
		_drops.set_instance_custom_data(i, Color(-100, 0, 0, 0))
	var m := MultiMeshInstance3D.new()
	m.multimesh = _drops
	m.custom_aabb = AABB(Vector3(-10, -10, -10), Vector3(190, 20, 200))
	m.layers = Looks.DATA_LAYER
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(m)

## Now and then a beam meets a drop on its way. Where, or INF if this one did not.
func strike(from: Vector3, to: Vector3) -> Vector3:
	if randf() >= Tuning.DELUGE_STRUCK * water * smoothstep(0.0, Tuning.DELUGE_OPENING, age):
		return Vector3.INF
	var p := from.move_toward(to, randf_range(0.6, 9.0))
	var c := Vector2i(floori(p.x / Facility.CELL), floori(p.z / Facility.CELL))
	if p.is_equal_approx(to) or not _rained.has(c) or p.y > _rained[c]:
		return Vector3.INF
	_drops.set_instance_transform(_next_drop, Transform3D(Basis(), p))
	_drops.set_instance_custom_data(_next_drop, Color(clock, 0.0 if fac.room_of.has(c) and not fac.is_catwalk(fac.kind_at(c)) else -Facility.PIT, 0, 0))
	_next_drop = (_next_drop + 1) % _drops.instance_count
	return p
