class_name CrawlLook
extends Node3D
## What the maintenance tunnels look like: their lining, pipes, lamps, signs and water.
## Nothing here is solid; that is up to Crawlways. And nothing of it is there at all
## unless the camera is down in them: see show_from, which Sight calls.
##
## Every cell is one of a few meshes, by which ways it goes on, so that whole rows of them
## are drawn in one go. Whatever sticks out stays within 12 cm of the walls, or within
## 6 cm of the roof in the middle: heads go along there.

const H := Crawlways.HEIGHT
const HALF := Crawlways.WIDTH / 2
const END := Facility.CELL / 2
const PIPE := 0.535 ## from the middle to the pipes along the top of both walls
const SHAFT := 2.6 ## how high the shafts go up over the roof, as seen from below
const MOUTH := 0.55 ## half the width of those
const REACH := 5.4 ## of a lamp
const ENERGY := 0.95
const WEAK := 0.5 ## every other lamp has this share of it
const SHAFT_ENERGY := 7.0
const RED := Color(1.0, 0.105, 0.045)
const WAY_UP := Color(1.0, 0.27, 0.11) ## under a hatch it is a little paler than elsewhere

static var _modules := {} ## what they are made for -> mesh. They are the same on every map
static var _mats := {}

var ways: Crawlways
var cells := {} ## cell -> what is drawn there
var lamps := {} ## cell -> its lamp, and the spotlight in the shaft if there is a hatch
var glasses := {} ## cell -> the glass of the same
var seen := {} ## cells in view
var water := MeshInstance3D.new()
var eye_water := MeshInstance3D.new() ## the picture under water
var falls: Array[MeshInstance3D] = [] ## water coming down the shafts
var _from := Vector2i.MAX
var _level := -1.0

func build(w: Crawlways) -> void:
	ways = w
	visible = false
	for c: Vector2i in w.bore:
		_cell(c)
	_signs()
	_fill()

# --- Materials ---

static func _bore(id: String, settings: Dictionary) -> ShaderMaterial:
	if not _mats.has(id):
		var m := _shader(id, "bore")
		for k: String in settings:
			m.set_shader_parameter(k, settings[k])
	return _mats[id]

static func _shader(id: String, file: String) -> ShaderMaterial:
	if not _mats.has(id):
		var m := ShaderMaterial.new()
		m.shader = load("res://shaders/%s.gdshader" % file)
		m.set_shader_parameter("noise_tex", Looks.noise())
		_mats[id] = m
	return _mats[id]

static func _sheet() -> Material: return _bore("sheet", {"paint": Color(0.47, 0.48, 0.47), "ribbed": 1.0, "metal": 0.35, "rust": 0.55})
static func _floor() -> Material: return _bore("floor", {"paint": Color(0.50, 0.49, 0.46), "metal": 0.0, "rust": 0.0, "trodden": 1.0, "rough": 0.8})
static func _iron() -> Material: return _bore("iron", {"paint": Color(0.27, 0.27, 0.275), "metal": 0.4, "rust": 0.7})
static func _lagging() -> Material: return _bore("lagging", {"paint": Color(0.62, 0.60, 0.55), "metal": 0.0, "rust": 0.25, "rough": 0.8, "wrapped": 1.0})
static func _yellow() -> Material: return _bore("yellow", {"paint": Color(0.80, 0.58, 0.16), "metal": 0.0, "rust": 0.45})
static func _ink() -> Material: return Heavy._ink(Color(0.80, 0.76, 0.66), 0.28)
static func glass() -> Material: return _shader("glass", "crawl_lamp")

# --- Building it ---

## A flat piece facing `n`.
static func _sheet_at(k: Kit, at: Vector3, n: Vector3, size: Vector2, mat: Material, up := Vector3.ZERO) -> void:
	if up == Vector3.ZERO:
		up = Vector3.UP if absf(n.y) < 0.5 else Vector3.BACK
	k.screen(at, size, mat, Basis(up.cross(n), up, n))

static func _dir(i: int) -> Vector3:
	var d := Facility.DIRS[posmod(i, 4)]
	return Vector3(d.x, 0, d.y)

static func _size(along: Vector3, long: float, across: float, high: float) -> Vector3:
	return along.abs() * long + along.cross(Vector3.UP).abs() * across + Vector3.UP * high

func _cell(c: Vector2i) -> void:
	var open := ways.bore[c] as Array
	var hatch := ways.mouth(c)
	# Turned so that as few different ones as possible are needed
	var best := [99, 9, false]
	var turn := 0
	for r in 4:
		var mask := 0
		for d: Vector2i in open:
			mask |= 1 << (Facility.DIRS.find(d) + r) % 4
		var niche: int = (Facility.DIRS.find(ways.niches[c]) + r) % 4 if ways.niches.has(c) else -1
		if [mask, niche, hatch] < best:
			best = [mask, niche, hatch]
			turn = r
	var at := Crawlways.foot(c)
	var cell := Node3D.new()
	cell.position = at
	cell.rotation.y = turn * PI / 2
	add_child(cell)
	cells[c] = cell
	cell.visible = false
	_put(cell, _module(best[0], best[1], hatch))
	# Straight stretches each get something of their own
	var dice := posmod(c.x * 7 + c.y * 13 + c.x * c.y, 6)
	var closed := range(4).filter(func(i: int) -> bool: return not best[0] & 1 << i)
	if best[0] == 5 and not hatch and best[1] < 0:
		_put(cell, _extra(dice))
	# Its lamp: on a wall where there is one, or else on the roof
	var on := Vector3(0, H - 0.03, 0)
	var out := Vector3.DOWN
	if best[0] == 5:
		var side: int = posmod(best[1] + 2, 4) if best[1] >= 0 else closed[(c.x + c.y) % closed.size()]
		out = -_dir(side)
		on = -out * (HALF - 0.035) + Vector3(0, 0.70, 0)
	elif hatch and not closed.is_empty(): # the middle of the roof is open
		out = -_dir(closed[-1]) # the ladder is on the first
		on = -out * (HALF - 0.035) + Vector3(0, 0.70, 0)
	elif hatch: # a crossing: in a corner of the roof
		on = Vector3(HALF + 0.35, H - 0.03, 0)
	var fitting := _put(cell, _fitting())
	fitting.position = on
	fitting.basis = Basis(Quaternion(Vector3.BACK, out))
	var l := OmniLight3D.new()
	l.light_color = RED
	l.omni_range = REACH
	l.omni_attenuation = 1.3
	l.light_energy = ENERGY
	l.light_specular = 0.7
	l.light_volumetric_fog_energy = 1.4
	l.shadow_enabled = true
	l.shadow_bias = 0.03
	l.omni_shadow_mode = OmniLight3D.SHADOW_DUAL_PARABOLOID
	l.distance_fade_enabled = true
	l.distance_fade_begin = 30.0
	l.distance_fade_length = 8.0
	l.distance_fade_shadow = 9.0
	Graphics.soft(l, 0.05)
	add_child(l)
	l.position = at + cell.basis * (on + out * 0.13)
	l.visible = false
	lamps[c] = [l]
	glasses[c] = [fitting]
	if not hatch:
		return
	var s := SpotLight3D.new()
	s.light_color = WAY_UP
	s.light_energy = SHAFT_ENERGY
	s.light_volumetric_fog_energy = 2.5
	s.spot_range = 5.5
	s.spot_angle = 24.0
	s.spot_attenuation = 0.6
	s.spot_angle_attenuation = 0.5
	s.shadow_enabled = true
	s.distance_fade_enabled = true
	s.distance_fade_begin = 30.0
	s.distance_fade_length = 8.0
	s.distance_fade_shadow = 14.0
	Graphics.soft(s, 0.1)
	add_child(s)
	s.position = at + Vector3(0, H + SHAFT - 0.35, 0)
	s.rotation = Vector3(-PI / 2, cell.rotation.y, 0)
	s.visible = false
	lamps[c].append(s)
	var up := _put(cell, _fitting())
	up.position = Vector3(MOUTH - 0.035, H + SHAFT - 0.7, 0) if closed.is_empty() else -_dir(closed[0]) * (MOUTH - 0.035) + Vector3.UP * (H + SHAFT - 0.7)
	up.basis = Basis(Quaternion(Vector3.BACK, Vector3(-up.position.x, 0, -up.position.z).normalized()))
	glasses[c].append(up)
	var fall := MeshInstance3D.new()
	var pour := CylinderMesh.new()
	pour.top_radius = MOUTH - 0.1
	pour.bottom_radius = MOUTH - 0.16
	pour.height = H + SHAFT
	pour.cap_top = false
	pour.cap_bottom = false
	pour.radial_segments = 10
	fall.mesh = pour
	fall.material_override = _shader("trickle", "crawl_trickle")
	fall.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	fall.position.y = (H + SHAFT) / 2
	fall.visible = false
	cell.add_child(fall)
	falls.append(fall)

func _put(to: Node3D, mesh: Mesh) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.mesh = mesh
	to.add_child(m)
	return m

## `open` has a bit for each way in the order of Facility.DIRS. `niche` is the side with a
## recess, or -1.
static func _module(open: int, niche: int, hatch: bool) -> Mesh:
	var key := [open, niche, hatch]
	if _modules.has(key):
		return _modules[key]
	var k := Kit.new()
	var straight := open == 5 or open == 10
	var wide := HALF * 2
	_sheet_at(k, Vector3.ZERO, Vector3.UP, Vector2(wide, wide), _floor())
	if hatch:
		_shaft(k, open)
	else:
		_sheet_at(k, Vector3(0, H, 0), Vector3.DOWN, Vector2(wide, wide), _sheet())
	for i in 4:
		var out := _dir(i)
		var side := out.cross(Vector3.UP)
		if open & 1 << i:
			var long := END - HALF
			var mid := out * (HALF + long / 2)
			var flat := (out * long + side * wide).abs()
			_sheet_at(k, mid, Vector3.UP, Vector2(flat.x, flat.z), _floor())
			_sheet_at(k, mid + Vector3.UP * H, Vector3.DOWN, Vector2(flat.x, flat.z), _sheet())
			for s: float in [-1.0, 1.0]:
				_side(k, mid + side * s * HALF, -side * s, long)
			_rib(k, out, 1.5)
			_rib(k, out, 0.5 if straight else 0.72)
		elif niche == i:
			_recess(k, out, side)
		else:
			_side(k, out * HALF, -out, wide)
		# The pipes go round every corner, inside or outside
		for s: float in [-1.0, 1.0]:
			var from := out * PIPE + side * s * PIPE
			var to := out * END + side * s * PIPE if open & 1 << i else out * PIPE
			k.pipe(from + Vector3.UP * 0.975, to + Vector3.UP * 0.975, 0.066, _lagging())
			k.pipe(from * 1.0 + side * s * 0.065 + Vector3.UP * 0.885, to + (side * s * 0.065 if open & 1 << i else Vector3.ZERO) + Vector3.UP * 0.885, 0.018, _iron())
	if not straight:
		for a: float in [-1.0, 1.0]:
			for b: float in [-1.0, 1.0]: # elbows
				k.ball(Vector3(a * PIPE, 0.975, b * PIPE), Vector3.ONE * 0.076, _iron(), 10)
	_modules[key] = k.mesh()
	return _modules[key]

## A piece of wall, with the concrete it stands on.
static func _side(k: Kit, at: Vector3, n: Vector3, long: float) -> void:
	_sheet_at(k, at + Vector3.UP * H / 2, n, Vector2(long, H), _sheet())
	k.box(at + n * 0.012 + Vector3.UP * 0.12, _size(n.cross(Vector3.UP), long, 0.045, 0.24), _floor(), false, Basis(), 0.012)
	var slope := (n + Vector3.UP).normalized()
	_sheet_at(k, at + n * 0.065 + Vector3.UP * 0.03, slope, Vector2(long, 0.09), _floor(), (Vector3.UP - n).normalized())

## A frame round the bore, so far out.
static func _rib(k: Kit, out: Vector3, far: float) -> void:
	var side := out.cross(Vector3.UP)
	for s: float in [-1.0, 1.0]:
		k.box(out * far + side * s * (HALF - 0.035) + Vector3.UP * H / 2, _size(out, 0.10, 0.075, H), _iron(), false, Basis(), 0.008)
		k.box(out * far + side * s * (HALF - 0.055) + Vector3.UP * 0.05, _size(out, 0.18, 0.09, 0.10), _iron(), false, Basis(), 0.008)
		k.box(out * far + side * s * PIPE + Vector3.UP * 0.975, _size(out, 0.06, 0.150, 0.150), _iron(), false, Basis(), 0.008) # the clamp
		for y: float in [0.30, 0.55, 0.78]:
			k.cyl(out * far + side * s * (HALF - 0.075) + Vector3.UP * y, 0.017, 0.016, _iron(), false, Basis(Quaternion(Vector3.UP, side)), -1.0, 6)
	k.box(out * far + Vector3.UP * (H - 0.024), _size(out, 0.10, HALF * 2, 0.055), _iron(), false, Basis(), 0.008)

static func _recess(k: Kit, out: Vector3, side: Vector3) -> void:
	var wide := HALF * 2
	var deep := Crawlways.NICHE
	var mid := out * (HALF + deep / 2)
	var flat := (out * deep + side * wide).abs()
	_sheet_at(k, mid, Vector3.UP, Vector2(flat.x, flat.z), _floor())
	_sheet_at(k, mid + Vector3.UP * H, Vector3.DOWN, Vector2(flat.x, flat.z), _sheet())
	_side(k, out * (HALF + deep), -out, wide)
	for s: float in [-1.0, 1.0]:
		_side(k, mid + side * s * HALF, -side * s, deep)
		k.box(out * (HALF + 0.03) + side * s * (HALF - 0.02) + Vector3.UP * H / 2, _size(out, 0.08, 0.05, H), _iron(), false, Basis(), 0.008)
	k.box(out * (HALF + 0.03) + Vector3.UP * (H - 0.018), _size(out, 0.08, wide, 0.045), _iron(), false, Basis(), 0.008)
	# What it was made for: a valve, and the pipe it is on
	var back := out * (HALF + deep)
	k.pipe(back - out * 0.06 + side * 0.34, back - out * 0.06 + side * 0.34 + Vector3.UP * H, 0.045, _lagging())
	k.cyl(back - out * 0.06 + side * 0.34 + Vector3.UP * 0.62, 0.065, 0.10, _iron())
	k.ring(back - out * 0.13 + side * 0.34 + Vector3.UP * 0.62, 0.085, 0.011, _yellow(), Basis(Quaternion(Vector3.UP, out)), 18)
	k.box(back - out * 0.04 - side * 0.25 + Vector3.UP * 0.66, _size(out, 0.08, 0.34, 0.42), _iron(), false, Basis(), 0.012)
	k.box(back - out * 0.085 - side * 0.25 + Vector3.UP * 0.66, _size(out, 0.012, 0.28, 0.36), _sheet(), false, Basis(), 0.004)

## Up to a hatch: its ladder comes down the first closed side, if there is one.
static func _shaft(k: Kit, open: int) -> void:
	var rim := (HALF + MOUTH) / 2
	var edge := HALF - MOUTH
	var wall := 0
	while wall < 3 and open & 1 << wall:
		wall += 1
	var foot := H - 0.06 if open & 1 << wall else 0.1
	for i in 4:
		var out := _dir(i)
		var side := out.cross(Vector3.UP)
		var flat := (out * edge + side * HALF * 2).abs()
		_sheet_at(k, out * rim + Vector3.UP * H, Vector3.DOWN, Vector2(flat.x, flat.z), _sheet())
		_sheet_at(k, out * MOUTH + Vector3.UP * (H + SHAFT / 2), -out, Vector2(MOUTH * 2, SHAFT), _sheet())
		k.box(out * (MOUTH - 0.012) + Vector3.UP * (H + 0.02), _size(out, 0.05, MOUTH * 2, 0.10), _yellow(), false, Basis(), 0.01) # where you would hit your head
		k.box(out * (MOUTH - 0.01) + Vector3.UP * (H + 1.3), _size(out, 0.04, MOUTH * 2, 0.06), _iron(), false, Basis(), 0.01)
	var out := _dir(wall)
	var side := out.cross(Vector3.UP)
	var at := out * 0.45
	for s: float in [-1.0, 1.0]:
		k.box(at + side * s * 0.21 + Vector3.UP * (foot + H + SHAFT - 0.1) / 2, _size(out, 0.05, 0.016, H + SHAFT - 0.1 - foot), _yellow(), false, Basis(), 0.004)
	var y := foot + 0.12
	while y < H + SHAFT - 0.15:
		k.pipe(at - side * 0.21 + Vector3.UP * y, at + side * 0.21 + Vector3.UP * y, 0.014, _yellow())
		y += 0.26

static func _fitting() -> Mesh:
	if not _modules.has("fitting"):
		var k := Kit.new() # its back at z = 0, facing +Z
		k.box(Vector3(0, 0, 0.0), Vector3(0.24, 0.13, 0.03), _iron(), false, Basis(), 0.01)
		k.ball(Vector3(0, 0, 0.015), Vector3(0.085, 0.042, 0.045), glass(), 12)
		for x: float in [-0.06, 0.0, 0.06]:
			for s: float in [-1.0, 1.0]:
				k.pipe(Vector3(x, s * 0.055, 0.01), Vector3(x, s * 0.035, 0.065), 0.004, _iron())
			k.pipe(Vector3(x, -0.035, 0.065), Vector3(x, 0.035, 0.065), 0.004, _iron())
		k.pipe(Vector3(-0.10, 0, 0.066), Vector3(0.10, 0, 0.066), 0.004, _iron())
		_modules["fitting"] = k.mesh()
	return _modules["fitting"]

## For a straight stretch along X. Each has its odd side at +Z or -Z.
static func _extra(which: int) -> Mesh:
	var key := "extra %d" % which
	if _modules.has(key):
		return _modules[key]
	var k := Kit.new()
	var dice := RandomNumberGenerator.new()
	dice.seed = 40 + which
	var side := 1.0 if which % 2 else -1.0
	# Cables hang from rib to rib, lower here and there
	for n in 2 + which % 2:
		var z := (-side if n == 2 else side) * (0.47 - n % 2 * 0.03)
		for i in 4:
			var low := dice.randf_range(0.03, 0.13)
			var last := Vector3(-2.0 + i, 0.93, z)
			for j in range(1, 7):
				var t := j / 6.0
				var next := Vector3(-2.0 + i + t, 0.93 - low * 4.0 * t * (1.0 - t), z)
				k.pipe(last, next, 0.009, _iron())
				last = next
	match which:
		1, 4: # a junction box, and what goes into it
			k.box(Vector3(0.95, 0.56, side * (HALF - 0.045)), Vector3(0.30, 0.38, 0.09), _iron(), false, Basis(), 0.012)
			k.box(Vector3(0.95, 0.56, side * (HALF - 0.094)), Vector3(0.24, 0.32, 0.012), _sheet(), false, Basis(), 0.004)
			for x: float in [0.87, 0.95, 1.03]:
				k.pipe(Vector3(x, 0.74, side * 0.60), Vector3(x, 0.93, side * 0.56), 0.012, _iron())
		2: # the lagging has burst
			for i in 9:
				var x := -1.05 + i * 0.05
				k.ball(Vector3(x, 0.955 - absf(sin(i * 1.7)) * 0.02, side * PIPE), Vector3(0.05, 0.065 + 0.012 * sin(i * 2.3), 0.07), _lagging(), 8)
			for i in 5:
				var x := -1.0 + i * 0.09
				k.shard(Vector3(x, 0.92, side * 0.50), Vector3(x + 0.05, 0.92, side * 0.53), Vector3(x + dice.randf_range(-0.03, 0.06), dice.randf_range(0.70, 0.82), side * 0.53), _lagging())
		3, 5: # it came through here
			_claws(k, Vector3(dice.randf_range(-1.2, 0.3), 0.62, side * (HALF - 0.004)), side, dice)
			_claws(k, Vector3(dice.randf_range(0.5, 1.2), 0.50, -side * (HALF - 0.004)), -side, dice)
	if which == 0: # a cable tray that has let go
		k.box(Vector3(0.9, 0.80, side * 0.56), Vector3(1.1, 0.012, 0.12), _iron(), false, Basis(Vector3.BACK, -0.16), 0.003)
		for s: float in [-1.0, 1.0]:
			k.box(Vector3(0.9, 0.82, side * 0.56 + s * 0.06), Vector3(1.1, 0.045, 0.008), _iron(), false, Basis(Vector3.BACK, -0.16), 0.002)
	_modules[key] = k.mesh()
	return _modules[key]

## Four furrows side by side in the wall, torn to the bright steel.
static func _claws(k: Kit, at: Vector3, side: float, dice: RandomNumberGenerator) -> void:
	var bright := Looks.paint(Color(0.85, 0.83, 0.80), 0.35, 0.5)
	var black := Looks.paint(Color(0.012, 0.01, 0.01), 0.85)
	var lean := dice.randf_range(0.15, 0.4)
	for i in 4:
		var from := at + Vector3(dice.randf_range(-0.05, 0.05), 0.12 - i * 0.075, 0)
		var long := dice.randf_range(0.45, 0.75) * (1.0 - absf(i - 1.3) * 0.15)
		var to := from + Vector3(long, -long * lean, 0)
		var wide := Vector3(0, dice.randf_range(0.007, 0.012), 0)
		var mid := from.lerp(to, 0.35)
		for edge: Array in [[wide * 1.7, black, 0.0], [wide, bright, 0.002]]:
			var off := Vector3(0, 0, -side * edge[2])
			k.shard(from + off, mid + edge[0] + off, mid - edge[0] + off, edge[1])
			k.shard(to + off, mid + edge[0] + off, mid - edge[0] + off, edge[1])

# --- Signs ---

const NAMED := 3 ## hatches on one sign at most, the nearest

## Which hatch lies which way, wherever there is a choice; and at each ladder its number.
func _signs() -> void:
	for c: Vector2i in ways.bore:
		var open := ways.bore[c] as Array
		var hatch := ways.mouth(c)
		if open.size() < 3 and not hatch:
			continue
		var k := Kit.new()
		var lead := {} # way -> numbers of the hatches it leads to
		var order := range(ways.ladders.size())
		var far := {}
		for i: int in order:
			far[i] = ways.path(Crawlways.foot(c), ways.ladders[i].position)
		var many := order.size() > Crawlways.CORNERS
		if many:
			order.sort_custom(func(a: int, b: int) -> bool: return far[a].size() < far[b].size() or far[a].size() == far[b].size() and a < b)
		var named := {}
		for i: int in order:
			var way: PackedVector3Array = far[i]
			if way.size() > 2: # this cell, the next, ...
				var d := Vector2i(roundi(signf(way[1].x - way[0].x)), roundi(signf(way[1].z - way[0].z)))
				if many and named.get(d, 0) < NAMED:
					lead[d] = (lead[d] + " " if lead.has(d) else "") + str(i + 1)
				elif not many:
					lead[d] = lead.get(d, "") + str(i + 1)
				named[d] = named.get(d, 0) + 1
		for d: Vector2i in open:
			var out := Vector3(d.x, 0, d.y)
			var side := out.cross(Vector3.UP)
			if not lead.has(d):
				continue
			# Over the mouth, for whoever is in the middle
			if open.size() > 2:
				var at := out * (HALF + 0.02) + Vector3.UP * (H - 0.07)
				k.box(at, _size(out, 0.03, 0.62, 0.14), _iron(), false, Basis(), 0.006)
				_write(k, at - out * 0.017, -out, lead[d], 0.10, 0)
				# and on the walls beside it, for whoever comes along
				for s: float in [-1.0, 1.0]:
					var n := side * s
					var on := out * 1.11 - n * (HALF - 0.003) + Vector3.UP * 0.58
					_write(k, on, n, lead[d], 0.20, 1 if n.cross(Vector3.UP).dot(out) < 0.0 else -1)
		for i in 4: # facing you at the end of a side way
			var out := _dir(i)
			var d := Facility.DIRS[i]
			if open.has(d) or open.size() != 3:
				continue
			var right := Vector3.UP.cross(-out)
			for s: int in [-1, 1]:
				var to := Vector2i(roundi(right.x), roundi(right.z)) * s
				if lead.has(to):
					_write(k, out * (HALF - 0.003) + right * s * 0.30 + Vector3.UP * 0.56, -out, lead[to], 0.24, s)
		if hatch:
			var number := str(_index(c) + 1)
			for d: Vector2i in open: # as you come up to it, from wherever
				var out := Vector3(d.x, 0, d.y)
				var side := out.cross(Vector3.UP)
				for s: float in [-1.0, 1.0]:
					_write(k, out * 1.0 - side * s * (HALF - 0.003) + Vector3.UP * 0.56, side * s, number, 0.36, 2)
			for i in 4:
				if not open.has(Facility.DIRS[i]) and i != _ladder_side(c):
					_write(k, _dir(i) * (HALF - 0.003) + Vector3.UP * 0.34, -_dir(i), number, 0.36, 2)
		if k._parts.is_empty():
			continue
		var m := _put(cells[c], k.mesh())
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		m.basis = cells[c].basis.inverse()

func _index(c: Vector2i) -> int:
	for i in ways.ladders.size():
		if ways.ladders[i].position.is_equal_approx(Crawlways.foot(c)):
			return i
	return 0

## The side of the cell with the ladder on it, as an index into DIRS.
func _ladder_side(c: Vector2i) -> int:
	var turn := roundi(cells[c].rotation.y / (PI / 2))
	for i in 4: # the first closed one of the mesh, before it was turned
		if not ways.bore[c].has(Facility.DIRS[posmod(i - turn, 4)]):
			return posmod(i - turn, 4)
	return posmod(3 - turn, 4)

## Stencilled figures on a wall that faces `n`, and an arrow: -1 to the left of them, 1 to
## the right, 2 over them, pointing up, 0 none.
func _write(k: Kit, at: Vector3, n: Vector3, text: String, tall: float, arrow: int) -> void:
	var right := Vector3.UP.cross(n)
	var turn := Basis(right, Vector3.UP, n)
	var unit := tall / 4.8
	var step := unit * 3.4
	for i in text.length():
		var mid := (i - (text.length() - 1) / 2.0) * step - unit
		for s: Array in Heavy.STROKES.get(text[i], []): # a space has none
			var a := Vector2(mid + s[0] * unit, (s[1] - 2.0) * unit)
			var b := Vector2(mid + s[2] * unit, (s[3] - 2.0) * unit)
			var p := (a + b) / 2
			k.screen(at + turn * Vector3(p.x, p.y, 0), Vector2(absf(b.x - a.x), absf(b.y - a.y)) + Vector2.ONE * unit * 0.85, _ink(), turn)
	if arrow == 0:
		return
	var off := Vector3(arrow * (text.length() * step / 2 + unit * 2.6), 0, 0) if arrow < 2 else Vector3(0, tall * 0.5 + unit * 2.0, 0)
	var head := off * (1.0 + unit * 2.0 / off.length())
	var across := Vector3(0, unit * 1.5, 0) if arrow < 2 else Vector3(unit * 1.5, 0, 0)
	k.shard(at + turn * head, at + turn * (off + across), at + turn * (off - across), _ink())
	if arrow < 2:
		k.screen(at + turn * (off * (1.0 - unit * 0.7 / off.length())), Vector2(unit * 1.4, unit * 0.9), _ink(), turn)

# --- The water ---

func _fill() -> void:
	var k := Kit.new()
	var mat := _shader("water", "crawl_water")
	var wide := HALF * 2
	for c: Vector2i in ways.bore:
		var at := Crawlways.foot(c) * Vector3(1, 0, 1)
		_sheet_at(k, at, Vector3.UP, Vector2(wide, wide), mat)
		for d in Facility.DIRS:
			var out := Vector3(d.x, 0, d.y)
			var deep := END - HALF if ways.bore[c].has(d) else Crawlways.NICHE if ways.niches.get(c) == d else 0.0
			if deep > 0.0:
				var flat := (out * deep + out.cross(Vector3.UP) * wide).abs()
				_sheet_at(k, at + out * (HALF + deep / 2), Vector3.UP, Vector2(flat.x, flat.z), mat)
	water.mesh = k.mesh()
	water.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	water.visible = false
	add_child(water)
	var all := QuadMesh.new()
	all.size = Vector2.ONE
	eye_water.mesh = all
	var under := _shader("under", "crawl_under")
	under.render_priority = 100
	eye_water.material_override = under
	eye_water.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	eye_water.custom_aabb = AABB(Vector3.ONE * -1e4, Vector3.ONE * 2e4)
	eye_water.visible = false
	add_child(eye_water)

func _flow() -> void:
	if ways.level != _level:
		_level = ways.level
		var top := ways.surface()
		water.visible = _level > 0.0
		water.position.y = top
		(_mats["water"] as ShaderMaterial).set_shader_parameter("deep", _level * H)
		for id: String in ["sheet", "floor", "iron", "lagging", "yellow"]:
			_bore(id, {}).set_shader_parameter("water", top if _level > 0.0 else -100.0)
		(_mats["under"] as ShaderMaterial).set_shader_parameter("surface", top)
		_shader("trickle", "crawl_trickle").set_shader_parameter("much", smoothstep(0.0, 0.03, _level) * smoothstep(1.0, 0.97, _level))
		for f in falls:
			f.visible = _level > 0.0 and _level < 1.0
	var eye := get_viewport().get_camera_3d()
	eye_water.visible = eye != null and _level > 0.0 and eye.global_position.y < ways.surface() + 0.12

# --- What is in view ---

## Called by Sight whenever the camera has moved. `below` is whether it is down here.
func show_from(eye: Vector3, below: bool) -> void:
	visible = below
	if not below:
		return
	var c := Vector2i(floori(eye.x / Facility.CELL), floori(eye.z / Facility.CELL))
	if c == _from:
		return
	_from = c
	seen = view_from(c)
	var light := seen.duplicate() # lamps shine in from just round a corner, too
	for s: Vector2i in seen:
		for d: Vector2i in ways.bore[s]:
			light[s + d] = true
	for s: Vector2i in cells:
		cells[s].visible = seen.has(s)
		for l: Light3D in lamps[s]:
			l.visible = light.has(s)
	_breathe()

## Straight on every way, and one cell into whatever goes off from there: the bore is too
## narrow to see any more of those.
func view_from(c: Vector2i) -> Dictionary:
	if not ways.bore.has(c): # in the rock
		return ways.bore.duplicate()
	var out := {c: true}
	for d: Vector2i in ways.bore[c]:
		var at := c
		while ways.bore[at].has(d):
			at += d
			out[at] = true
			for o: Vector2i in ways.bore[at]:
				out[at + o] = true
	return out

func _process(_dt: float) -> void:
	if visible:
		_breathe()
		_flow()

## Strong ones and weak ones in turn, so that there is some dark between them.
static func strength(c: Vector2i) -> float:
	return WEAK if (c.x + c.y) % 2 else 1.0

func _breathe() -> void:
	for c: Vector2i in lamps:
		var l: Array = lamps[c]
		if not l[0].visible:
			continue
		var lit := ways.glow(c)
		l[0].light_energy = ENERGY * lit * strength(c)
		glasses[c][0].set_instance_shader_parameter("lit", lit)
		if l.size() > 1: # the way up never gets quite so dim
			var up := lerpf(0.5, 1.0, lit)
			l[1].light_energy = SHAFT_ENERGY * up
			glasses[c][1].set_instance_shader_parameter("lit", up)
	if eye_water.visible:
		(_mats["under"] as ShaderMaterial).set_shader_parameter("lit", ways.glow(_from))
