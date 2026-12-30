class_name Furniture
## Everything standing around in the building. Each kind is modelled once and
## shared. Wall pieces have their back at z = 0 and stick out along +Z; pieces
## marked "centre" stand on their origin.
##
## Modelling must never touch the global random generator: that one lays out the
## map, and has to give the same numbers to every player.

## Wall pieces the entity can crawl over, and how far they stick out.
const FLAT := {"handrail": 0.12, "window": 0.2, "extinguisher": 0.2, "pilaster": 0.27, "niche": 0.36, "pipes": 0.2, "wedges": 0.2, "fusebox": 0.25, "screens": 0.1,
	"seats": 0.05, "bin": 0.05, "trolley": 0.05, "gurney": 0.05} # low enough to pass over

static var _made := {}

static func make(kind: String, variant := 0) -> StaticBody3D:
	var key := "%s %d" % [kind, variant]
	if not _made.has(key):
		var rng := RandomNumberGenerator.new()
		rng.seed = hash(key)
		var k := Kit.new()
		_call(kind, k, rng, variant)
		var built := k.mesh()
		_made[key] = [built, k.solids, Kit.outline(built)]
	var body := StaticBody3D.new()
	Kit.fit(body, _made[key][0], _made[key][1])
	Kit.scannable(body, _made[key][2])
	return body

## Give an existing node the looks (and shapes) of a kind.
static func dress(node: Node3D, kind: String) -> void:
	var donor := make(kind)
	for child in donor.get_children():
		donor.remove_child(child)
		node.add_child(child)
	if node is CollisionObject3D:
		node.set_meta("stand_in", true)
	donor.free()

static func _call(kind: String, k: Kit, rng: RandomNumberGenerator, v: int) -> void:
	match kind:
		"bench": _bench(k, rng)
		"cabinet": _cabinet(k, rng)
		"lockers": _lockers(k, rng)
		"rack": _rack(k, rng, 0.0)
		"shelves": _shelves(k, rng)
		"vessel": _vessel(k, rng)
		"gas": _gas(k, rng)
		"gurney": _gurney(k)
		"trolley": _trolley(k, rng)
		"seats": _seats(k)
		"extinguisher": _extinguisher(k)
		"cooler": _cooler(k)
		"bin": _bin(k)
		"screens": _screens(k, v)
		"desk": _desk(k, v)
		"island": _island(k, rng)
		"rack_row": _rack_row(k, rng)
		"pallet": _pallet(k, rng)
		"pump": _pump(k)
		"column": _column(k)
		"counter": _counter(k, v)
		"cryo": _cryo(k, v)
		"generator": _generator(k)
		"pilaster": _pilaster(k)
		"niche": _niche(k)
		"ducts": _ducts(k)
		"pipes": _pipes(k)
		"fusebox": _fusebox(k)
		"window": _window(k)
		"handrail": _handrail(k)
		"ceiling": _ceiling(k)
		"frame": _frame(k)
		"bulkhead": _bulkhead(k)
		"hatch": _hatch(k)
		"hatch_wheel": _hatch_wheel(k)
		"hatch_bolts": _hatch_bolts(k)
		"battery": _battery(k)
		"panel": _panel(k)
		"horn": _horn(k)
		"wedges": _wedges(k)
		"subject": _subject(k)
		"portal": _portal(k)
		"console": _console(k, v)
		"chair": _chair(k, Vector3.ZERO, 0.0)

# Shared looks
static func _white() -> Material: return Looks.paint(Color(0.72, 0.74, 0.75), 0.35)
static func _pale() -> Material: return Looks.paint(Color(0.50, 0.54, 0.56), 0.4)
static func _dark() -> Material: return Looks.paint(Color(0.055, 0.06, 0.065), 0.5)
static func _steel() -> Material: return Looks.paint(Color(0.50, 0.52, 0.54), 0.28, 0.85)
static func _teal() -> Material: return Looks.paint(Color(0.05, 0.27, 0.34), 0.4)
static func _orange() -> Material: return Looks.paint(Color(0.62, 0.24, 0.04), 0.45)
static func _yellow() -> Material: return Looks.paint(Color(0.62, 0.46, 0.05), 0.45)
static func _red() -> Material: return Looks.paint(Color(0.48, 0.04, 0.03), 0.35)
static func _glass() -> Material: return Looks.paint(Color(0.45, 0.62, 0.66, 0.28), 0.06)

# --- Laboratory ---

static func _cupboards(k: Kit, from: float, to: float, depth: float, z0 := 0.0) -> void:
	k.box(Vector3((from + to) / 2, 0.47, z0 + depth / 2), Vector3(to - from, 0.78, depth - 0.04), _pale(), true)
	k.box(Vector3((from + to) / 2, 0.04, z0 + depth / 2 - 0.03), Vector3(to - from - 0.02, 0.08, depth - 0.1), _dark())
	var n := maxi(1, roundi((to - from) / 0.55))
	var w := (to - from) / n
	for i in n:
		var x := from + w * (i + 0.5)
		if i % 3 == 1: # drawers
			for d in 3:
				k.box(Vector3(x, 0.72 - d * 0.25, z0 + depth - 0.012), Vector3(w - 0.03, 0.22, 0.025), _white())
				k.box(Vector3(x, 0.76 - d * 0.25, z0 + depth + 0.012), Vector3(0.16, 0.016, 0.02), _steel())
		else:
			k.box(Vector3(x, 0.47, z0 + depth - 0.012), Vector3(w - 0.03, 0.72, 0.025), _white())
			k.box(Vector3(x + w * 0.36, 0.62, z0 + depth + 0.012), Vector3(0.016, 0.2, 0.02), _steel())
	k.box(Vector3((from + to) / 2, 0.89, z0 + depth / 2), Vector3(to - from + 0.04, 0.05, depth + 0.04), Looks.paint(Color(0.13, 0.14, 0.15), 0.22), true)

static func _microscope(k: Kit, p: Vector3) -> void:
	k.box(p + Vector3(0, 0.02, 0), Vector3(0.16, 0.04, 0.22), _white())
	k.box(p + Vector3(0, 0.19, -0.08), Vector3(0.05, 0.32, 0.06), _white())
	k.box(p + Vector3(0, 0.13, 0.0), Vector3(0.13, 0.015, 0.13), _dark())
	var lean := Basis(Vector3.RIGHT, 0.5)
	k.cyl(p + Vector3(0, 0.33, 0.0), 0.022, 0.2, _dark(), false, lean)
	k.cyl(p + Vector3(0, 0.22, -0.01), 0.018, 0.1, _steel())
	k.ring(p + Vector3(0.045, 0.12, -0.08), 0.022, 0.006, _dark(), Basis(Vector3.BACK, PI / 2), 12)

static func _glassware(k: Kit, p: Vector3, rng: RandomNumberGenerator, n: int) -> void:
	for i in n:
		var q := p + Vector3(i * 0.1 + rng.randf_range(-0.015, 0.015), 0, rng.randf_range(-0.05, 0.05))
		if rng.randf() < 0.5: # flask
			k.cyl(q + Vector3(0, 0.045, 0), 0.042, 0.09, _glass(), false, Basis(), 0.014, 12)
			k.cyl(q + Vector3(0, 0.11, 0), 0.014, 0.05, _glass(), false, Basis(), -1.0, 8)
		else: # bottle
			k.cyl(q + Vector3(0, 0.06, 0), 0.03, 0.12, Looks.paint(Color(0.22, 0.09, 0.02, 0.8), 0.1), false, Basis(), -1.0, 10)
			k.cyl(q + Vector3(0, 0.135, 0), 0.015, 0.03, _dark(), false, Basis(), -1.0, 8)

static func _tubes(k: Kit, p: Vector3) -> void:
	k.box(p + Vector3(0, 0.05, 0), Vector3(0.24, 0.02, 0.07), _white())
	k.box(p + Vector3(0, 0.01, 0), Vector3(0.24, 0.02, 0.07), _white())
	for i in 7:
		k.cyl(p + Vector3(-0.1 + i * 0.033, 0.07, 0), 0.009, 0.13, _red() if i % 3 == 0 else _glass(), false, Basis(), -1.0, 6)

static func _monitor(k: Kit, p: Vector3, turn: float) -> void:
	var b := Basis(Vector3.UP, turn)
	k.box(p + Vector3(0, 0.012, 0), Vector3(0.24, 0.02, 0.17), _dark(), false, b)
	k.box(p + b * Vector3(0, 0.12, -0.03), Vector3(0.05, 0.2, 0.03), _dark(), false, b)
	k.box(p + b * Vector3(0, 0.33, 0), Vector3(0.56, 0.35, 0.04), _dark(), false, b)
	k.screen(p + b * Vector3(0, 0.335, 0.0215), Vector2(0.52, 0.30), Looks.dead_glass(), b)

static func _bench(k: Kit, rng: RandomNumberGenerator) -> void:
	_cupboards(k, -1.4, 1.4, 0.68)
	k.box(Vector3(0, 1.25, 0.02), Vector3(2.8, 0.66, 0.03), _white()) # splashback
	for y: float in [1.62, 1.98]: # shelves over it
		k.box(Vector3(0, y, 0.16), Vector3(2.7, 0.03, 0.3), _steel(), y < 1.7)
		_glassware(k, Vector3(-1.25, y + 0.015, 0.16), rng, 9)
		_glassware(k, Vector3(0.2, y + 0.015, 0.16), rng, 10)
	for x: float in [-1.3, 0.0, 1.3]:
		k.box(Vector3(x, 1.85, 0.03), Vector3(0.04, 0.6, 0.05), _steel())
	if rng.randf() < 0.5: # sink
		k.box(Vector3(-0.8, 0.917, 0.36), Vector3(0.52, 0.012, 0.4), _steel())
		k.box(Vector3(-0.8, 0.92, 0.36), Vector3(0.44, 0.012, 0.32), _dark())
		k.pipe(Vector3(-0.8, 0.91, 0.12), Vector3(-0.8, 1.2, 0.12), 0.014, _steel())
		k.pipe(Vector3(-0.8, 1.2, 0.12), Vector3(-0.8, 1.2, 0.32), 0.014, _steel())
		k.pipe(Vector3(-0.8, 1.2, 0.32), Vector3(-0.8, 1.14, 0.32), 0.016, _steel())
	else:
		_monitor(k, Vector3(-0.85, 0.915, 0.28), 0.2)
		k.box(Vector3(-0.85, 0.925, 0.53), Vector3(0.42, 0.02, 0.14), _dark())
	_microscope(k, Vector3(0.05, 0.915, 0.36))
	_tubes(k, Vector3(0.45, 0.915, 0.42))
	k.box(Vector3(0.98, 1.06, 0.33), Vector3(0.5, 0.29, 0.42), _white()) # analyser
	k.box(Vector3(0.92, 1.09, 0.545), Vector3(0.28, 0.14, 0.012), _dark())
	for i in 3:
		k.box(Vector3(1.13, 1.14 - i * 0.05, 0.545), Vector3(0.05, 0.025, 0.014), _dark() if i == 0 else _teal())

static func _island(k: Kit, rng: RandomNumberGenerator) -> void:
	_cupboards(k, -0.95, 0.95, 0.5, 0.0)
	var twin := Kit.new() # the same again, back to back
	_cupboards(twin, -0.95, 0.95, 0.5, 0.0)
	for mat: Material in twin._parts:
		var p: Array = twin._parts[mat]
		var x := Transform3D(Basis(Vector3.UP, PI))
		k._add(mat, x * (p[0] as PackedVector3Array), x * (p[1] as PackedVector3Array), p[2], p[3])
	k.solid_box(Vector3(0, 0.46, 0), Vector3(1.94, 0.92, 1.04))
	for x: float in [-0.9, 0.9]:
		k.box(Vector3(x, 1.3, 0), Vector3(0.05, 0.8, 0.05), _steel())
	k.box(Vector3(0, 1.45, 0), Vector3(1.85, 0.03, 0.26), _steel(), true)
	_glassware(k, Vector3(-0.8, 1.465, 0), rng, 16)
	_microscope(k, Vector3(-0.5, 0.915, 0.3))
	_tubes(k, Vector3(0.1, 0.915, 0.3))
	# Centrifuge
	k.cyl(Vector3(0.6, 1.02, 0.24), 0.17, 0.2, _white(), false, Basis(), -1.0, 20)
	k.ball(Vector3(0.6, 1.12, 0.24), Vector3(0.165, 0.05, 0.165), _pale())
	_monitor(k, Vector3(0.45, 0.915, -0.25), PI)
	_glassware(k, Vector3(-0.7, 0.915, -0.3), rng, 7)

static func _cabinet(k: Kit, rng: RandomNumberGenerator) -> void:
	for side: float in [-0.5, 0.5]:
		k.box(Vector3(side, 1.0, 0.0 + 0.22), Vector3(0.94, 2.0, 0.42), _white(), true)
		k.box(Vector3(side, 1.42, 0.434), Vector3(0.78, 0.98, 0.012), _dark())
		for y in 3:
			k.box(Vector3(side, 1.05 + y * 0.32, 0.38), Vector3(0.76, 0.02, 0.1), _steel())
			_glassware(k, Vector3(side - 0.3, 1.06 + y * 0.32, 0.405), rng, 6)
		k.box(Vector3(side, 1.42, 0.452), Vector3(0.8, 1.0, 0.008), _glass())
		k.box(Vector3(side, 0.5, 0.438), Vector3(0.84, 0.78, 0.02), _pale())
		k.box(Vector3(side - signf(side) * 0.36, 1.2, 0.468), Vector3(0.018, 0.24, 0.02), _steel())

static func _lockers(k: Kit, _rng: RandomNumberGenerator) -> void:
	for i in 4:
		var x := -0.72 + i * 0.48
		k.box(Vector3(x, 1.0, 0.24), Vector3(0.465, 1.95, 0.46), _pale(), true)
		k.box(Vector3(x, 1.0, 0.475), Vector3(0.42, 1.88, 0.02), _teal() if i % 2 else _white())
		for s in 4:
			k.box(Vector3(x, 1.72 - s * 0.045, 0.488), Vector3(0.22, 0.012, 0.01), _dark())
		k.box(Vector3(x + 0.15, 1.05, 0.495), Vector3(0.03, 0.12, 0.025), _steel())

static func _gurney(k: Kit) -> void:
	k.box(Vector3(0, 0.80, 0.42), Vector3(1.9, 0.05, 0.64), _steel(), true)
	k.box(Vector3(-0.12, 0.87, 0.42), Vector3(1.6, 0.11, 0.58), Looks.paint(Color(0.10, 0.22, 0.26), 0.55), false, Basis(), 0.04)
	k.box(Vector3(0.78, 0.98, 0.42), Vector3(0.42, 0.11, 0.56), Looks.paint(Color(0.10, 0.22, 0.26), 0.55), false, Basis(Vector3.BACK, 0.7), 0.04)
	for z: float in [0.14, 0.70]:
		k.pipe(Vector3(-0.75, 1.06, z), Vector3(0.45, 1.06, z), 0.014, _steel())
		for x: float in [-0.75, -0.15, 0.45]:
			k.pipe(Vector3(x, 0.82, z), Vector3(x, 1.06, z), 0.010, _steel())
		k.pipe(Vector3(-0.8, 0.12, z), Vector3(0.7, 0.78, z), 0.018, _steel())
		k.pipe(Vector3(0.8, 0.12, z), Vector3(-0.7, 0.78, z), 0.018, _steel())
		for x: float in [-0.82, 0.82]:
			k.cyl(Vector3(x, 0.065, z), 0.065, 0.035, _dark(), false, Basis(Vector3.RIGHT, PI / 2))
	for x: float in [-0.45, 0.2]: # straps, hanging open
		k.box(Vector3(x, 0.93, 0.42), Vector3(0.07, 0.012, 0.6), _dark())
		k.box(Vector3(x, 0.74, 0.735), Vector3(0.07, 0.38, 0.01), _dark())
	k.solid_box(Vector3(0, 0.45, 0.42), Vector3(1.8, 0.7, 0.62))

static func _trolley(k: Kit, rng: RandomNumberGenerator) -> void:
	for y: float in [0.22, 0.56, 0.90]:
		k.box(Vector3(0, y, 0.32), Vector3(0.9, 0.025, 0.5), _steel())
		k.box(Vector3(0, y + 0.035, 0.565), Vector3(0.9, 0.05, 0.012), _steel())
	for x: float in [-0.44, 0.44]:
		for z: float in [0.08, 0.56]:
			k.pipe(Vector3(x, 0.08, z), Vector3(x, 1.02, z), 0.014, _steel())
			k.cyl(Vector3(x, 0.05, z), 0.05, 0.03, _dark(), false, Basis(Vector3.RIGHT, PI / 2), -1.0, 10)
	_glassware(k, Vector3(-0.35, 0.913, 0.3), rng, 7)
	_tubes(k, Vector3(-0.2, 0.573, 0.35))
	k.box(Vector3(0.2, 0.65, 0.3), Vector3(0.28, 0.14, 0.3), _white())
	k.solid_box(Vector3(0, 0.5, 0.32), Vector3(0.92, 1.0, 0.52))

# --- Servers and stores ---

static func _rack(k: Kit, rng: RandomNumberGenerator, z0: float, flip := false) -> void:
	var t := Basis(Vector3.UP, PI) if flip else Basis()
	for i in 4:
		var x := -1.05 + i * 0.7
		k.box(t * Vector3(x, 1.06, z0 + 0.42), Vector3(0.66, 2.1, 0.8), _dark(), true)
		k.box(t * Vector3(x, 2.13, z0 + 0.42), Vector3(0.6, 0.06, 0.7), _steel())
		var y := 0.18
		while y < 1.95:
			var tall := rng.randi_range(1, 3) * 0.088
			var face := _pale() if rng.randf() < 0.25 else _steel()
			k.box(t * Vector3(x, y + tall / 2, z0 + 0.83), Vector3(0.58, tall - 0.012, 0.035), face, false, Basis(), 0.005)
			for d in 5: # vents or drives
				k.box(t * Vector3(x - 0.2 + d * 0.085, y + tall / 2, z0 + 0.851), Vector3(0.066, tall * 0.55, 0.008), _dark(), false, Basis(), 0.002)
			if rng.randf() < 0.55:
				k.box(t * Vector3(x + 0.25, y + tall / 2, z0 + 0.853), Vector3(0.012, 0.012, 0.01), _white(), false, Basis(), 0.0)
			y += tall
		k.box(t * Vector3(x + 0.305, 1.06, z0 + 0.84), Vector3(0.03, 2.0, 0.04), _steel())

static func _rack_row(k: Kit, rng: RandomNumberGenerator) -> void:
	for flip in [false, true]:
		for i in 1:
			_rack(k, rng, -0.1, flip)

static func _shelves(k: Kit, rng: RandomNumberGenerator) -> void:
	for x: float in [-1.3, 0.0, 1.3]:
		for z: float in [0.06, 0.6]:
			k.box(Vector3(x, 1.1, z), Vector3(0.045, 2.2, 0.045), _teal())
	for y: float in [0.12, 0.78, 1.44, 2.08]:
		k.box(Vector3(0, y, 0.33), Vector3(2.64, 0.04, 0.6), _steel())
		var x := -1.2
		while x < 1.1:
			var w := rng.randf_range(0.26, 0.5)
			var h := rng.randf_range(0.2, 0.42)
			match rng.randi() % 5:
				0: # drum
					k.cyl(Vector3(x + 0.17, y + 0.22, 0.33), 0.16, 0.4, _yellow() if rng.randf() < 0.4 else _teal())
					k.ring(Vector3(x + 0.17, y + 0.3, 0.33), 0.16, 0.008, _steel())
					w = 0.36
				1, 2: # sealed case
					k.box(Vector3(x + w / 2, y + 0.02 + h / 2, 0.33), Vector3(w - 0.03, h, 0.46), _pale(), false, Basis(), 0.03)
					k.box(Vector3(x + w / 2, y + 0.02 + h * 0.7, 0.33), Vector3(w - 0.02, 0.02, 0.47), _dark())
					k.box(Vector3(x + w / 2, y + 0.02 + h * 0.4, 0.565), Vector3(w * 0.5, h * 0.3, 0.006), _white())
				3:
					k.box(Vector3(x + w / 2, y + 0.02 + h / 2, 0.33), Vector3(w - 0.03, h, 0.44), Looks.paint(Color(0.30, 0.22, 0.13), 0.85))
			x += w + 0.02
	k.solid_box(Vector3(0, 1.1, 0.33), Vector3(2.66, 2.2, 0.6))

static func _pallet(k: Kit, rng: RandomNumberGenerator) -> void:
	for i in 5:
		k.box(Vector3(-0.6 + i * 0.3, 0.13, 0), Vector3(0.2, 0.025, 1.2), Looks.paint(Color(0.28, 0.2, 0.12), 0.9))
	for z: float in [-0.5, 0.0, 0.5]:
		k.box(Vector3(0, 0.06, z), Vector3(1.4, 0.1, 0.1), Looks.paint(Color(0.28, 0.2, 0.12), 0.9))
	for layer in 2:
		for i in 2:
			for j in 2:
				if layer == 1 and rng.randf() < 0.4:
					continue
				var c := Vector3(-0.35 + i * 0.7, 0.45 + layer * 0.61, -0.3 + j * 0.6)
				k.box(c, Vector3(0.66, 0.58, 0.56), _pale() if (i + j + layer) % 2 else _teal(), true, Basis(), 0.035)
				k.box(c + Vector3(0, 0.12, 0), Vector3(0.68, 0.025, 0.58), _dark())
				for s: float in [-0.2, 0.2]:
					k.box(c + Vector3(s, 0.13, 0.29), Vector3(0.07, 0.1, 0.02), _steel())

# --- Plant ---

static func _gauge(k: Kit, p: Vector3) -> void:
	k.cyl(p, 0.06, 0.03, _white(), false, Basis(Vector3.RIGHT, PI / 2))
	k.ring(p + Vector3(0, 0, 0.012), 0.06, 0.008, _steel(), Basis(Vector3.RIGHT, PI / 2), 16)
	k.box(p + Vector3(0.012, 0.012, 0.018), Vector3(0.006, 0.06, 0.004), _red(), false, Basis(Vector3.BACK, -0.7), 0.0)

static func _valve(k: Kit, p: Vector3, r := 0.1) -> void:
	k.ring(p, r, 0.012, _red(), Basis(Vector3.RIGHT, PI / 2), 18)
	for i in 3:
		k.box(p, Vector3(r * 1.9, 0.014, 0.014), _red(), false, Basis(Vector3.BACK, i * PI / 3))
	k.pipe(p, p - Vector3(0, 0, 0.1), 0.012, _steel())

static func _vessel(k: Kit, _rng: RandomNumberGenerator) -> void:
	k.cyl(Vector3(-0.35, 1.05, 0.48), 0.42, 1.3, _white(), true, Basis(), -1.0, 24)
	k.ball(Vector3(-0.35, 1.7, 0.48), Vector3(0.42, 0.2, 0.42), _white(), 24)
	k.ball(Vector3(-0.35, 0.4, 0.48), Vector3(0.42, 0.18, 0.42), _white(), 24)
	for y: float in [0.62, 1.05, 1.5]:
		k.ring(Vector3(-0.35, y, 0.48), 0.42, 0.018, _steel())
	for a in 3:
		var d := Vector3(cos(a * TAU / 3), 0, sin(a * TAU / 3)) * 0.3
		k.pipe(Vector3(-0.35, 0, 0.48) + d, Vector3(-0.35, 0.45, 0.48) + d, 0.03, _steel())
	k.pipe(Vector3(-0.35, 1.85, 0.48), Vector3(-0.35, 2.4, 0.48), 0.05, _teal())
	k.pipe(Vector3(-0.35, 2.4, 0.48), Vector3(0.6, 2.4, 0.48), 0.05, _teal())
	k.pipe(Vector3(0.6, 2.4, 0.48), Vector3(0.6, 0.75, 0.48), 0.05, _teal())
	k.box(Vector3(0.6, 0.38, 0.45), Vector3(0.55, 0.76, 0.6), _pale(), true)
	k.cyl(Vector3(0.6, 0.45, 0.78), 0.16, 0.12, _steel(), false, Basis(Vector3.RIGHT, PI / 2))
	_gauge(k, Vector3(-0.35, 1.25, 0.915))
	_valve(k, Vector3(0.6, 1.4, 0.62))

static func _gas(k: Kit, _rng: RandomNumberGenerator) -> void:
	for i in 4:
		var x := -0.6 + i * 0.4
		var c := [_teal(), _orange(), _pale(), _teal()][i] as Material
		k.cyl(Vector3(x, 0.72, 0.24), 0.14, 1.36, c, true, Basis(), -1.0, 18)
		k.ball(Vector3(x, 1.4, 0.24), Vector3(0.14, 0.12, 0.14), c, 18)
		k.cyl(Vector3(x, 1.56, 0.24), 0.03, 0.14, _steel())
		k.ring(Vector3(x, 1.6, 0.24), 0.05, 0.009, _steel(), Basis(), 12)
	for y: float in [0.55, 1.1]:
		k.box(Vector3(0, y, 0.40), Vector3(1.7, 0.05, 0.02), _steel())
	k.pipe(Vector3(-0.75, 1.75, 0.08), Vector3(0.75, 1.75, 0.08), 0.02, _steel())

static func _pump(k: Kit) -> void:
	k.box(Vector3(0, 0.08, 0), Vector3(1.8, 0.16, 1.0), _dark(), true)
	var side := Basis(Vector3.BACK, PI / 2)
	k.cyl(Vector3(-0.35, 0.55, 0), 0.34, 0.9, _teal(), true, side, -1.0, 24)
	for i in 7:
		k.ring(Vector3(-0.72 + i * 0.12, 0.55, 0), 0.35, 0.014, _steel(), side)
	k.cyl(Vector3(0.45, 0.55, 0), 0.42, 0.34, _white(), true, side, -1.0, 24)
	k.cyl(Vector3(0.1, 0.55, 0), 0.07, 0.4, _steel(), false, side)
	k.pipe(Vector3(0.45, 0.9, 0), Vector3(0.45, 3.0, 0), 0.1, _pale(), true)
	k.pipe(Vector3(0.6, 0.55, 0), Vector3(0.9, 0.55, 0), 0.1, _pale())
	k.pipe(Vector3(0.9, 0.55, 0), Vector3(0.9, 0.0, 0), 0.1, _pale())
	k.ring(Vector3(0.45, 1.2, 0), 0.13, 0.03, _steel())
	k.ring(Vector3(0.45, 2.2, 0), 0.13, 0.03, _steel())
	_gauge(k, Vector3(0.45, 1.5, 0.12))
	_valve(k, Vector3(0.45, 1.85, 0.2), 0.14)

# --- Offices, halls, lobby ---

static func _chair(k: Kit, p: Vector3, turn: float) -> void:
	var b := Basis(Vector3.UP, turn)
	k.box(p + Vector3(0, 0.47, 0), Vector3(0.46, 0.08, 0.46), _dark(), false, b, 0.03)
	k.box(p + b * Vector3(0, 0.8, 0.23), Vector3(0.42, 0.5, 0.06), _dark(), false, b, 0.03)
	k.pipe(p + Vector3(0, 0.1, 0), p + Vector3(0, 0.45, 0), 0.025, _steel())
	for i in 5:
		var d := Vector3(cos(i * TAU / 5), 0, sin(i * TAU / 5)) * 0.26
		k.pipe(p + Vector3(0, 0.12, 0), p + d + Vector3(0, 0.06, 0), 0.016, _steel())
		k.ball(p + d + Vector3(0, 0.03, 0), Vector3.ONE * 0.03, _dark(), 8)

static func _desk(k: Kit, v: int) -> void:
	k.box(Vector3(0, 0.74, 0), Vector3(1.7, 0.045, 0.8), _white(), true)
	k.box(Vector3(-0.58, 0.36, 0), Vector3(0.44, 0.7, 0.68), _pale(), true)
	for d in 3:
		k.box(Vector3(-0.58, 0.58 - d * 0.22, 0.345), Vector3(0.4, 0.2, 0.02), _white())
		k.box(Vector3(-0.58, 0.62 - d * 0.22, 0.36), Vector3(0.14, 0.014, 0.02), _steel())
	k.box(Vector3(0.8, 0.36, 0), Vector3(0.05, 0.7, 0.7), _pale(), true)
	_monitor(k, Vector3(0.1, 0.763, -0.15), 0.0)
	_monitor(k, Vector3(-0.52, 0.763, -0.1), 0.45)
	k.box(Vector3(0.1, 0.775, 0.17), Vector3(0.42, 0.02, 0.14), _dark())
	k.box(Vector3(0.45, 0.768, 0.12), Vector3(0.21, 0.008, 0.297), _white(), false, Basis(Vector3.UP, 0.3), 0.0)
	k.cyl(Vector3(0.68, 0.81, -0.1), 0.04, 0.09, _teal(), false, Basis(), -1.0, 12)
	_chair(k, Vector3(0.2, 0, 0.62), 0.5 + v)

## A control desk under the observation window. Variant 1 has been smashed.
static func _console(k: Kit, v: int) -> void:
	k.box(Vector3(0, 0.36, 0.34), Vector3(2.9, 0.72, 0.52), _pale(), true)
	k.box(Vector3(0, 0.05, 0.36), Vector3(2.8, 0.1, 0.56), _dark())
	var slope := Basis(Vector3.RIGHT, 0.28)
	k.box(Vector3(0, 0.76, 0.36), Vector3(3.0, 0.05, 0.68), _white(), true, slope, 0.02)
	for i in 3:
		var x := -0.95 + i * 0.95
		if v == 1 and i == 1: # torn open, wires out
			k.box(Vector3(x, 0.785, 0.36), Vector3(0.62, 0.03, 0.4), _dark(), false, slope)
			k.box(Vector3(x + 0.1, 0.98, 0.44), Vector3(0.6, 0.02, 0.4), _steel(), false, Basis(Vector3.BACK, 0.75) * slope)
			for j in 5:
				k.pipe(Vector3(x - 0.2 + j * 0.09, 0.78, 0.36), Vector3(x - 0.26 + j * 0.13, 0.95 + (j % 3) * 0.06, 0.46), 0.007, [_red(), _dark(), _yellow()][j % 3])
			continue
		k.box(Vector3(x, 0.79, 0.27), Vector3(0.6, 0.02, 0.26), _dark(), false, slope)
		k.box(Vector3(x, 0.802, 0.27), Vector3(0.54, 0.01, 0.21), Looks.dead_glass(), false, slope, 0.002)
		for j in 14:
			k.box(Vector3(x - 0.27 + (j % 7) * 0.09, 0.775 - (j / 7) * 0.025, 0.47 + (j / 7) * 0.09), Vector3(0.05, 0.04, 0.05), _red() if j == 3 * i else _dark(), false, slope, 0.006)
	for x: float in [-1.2, 0.0, 1.2]:
		k.box(Vector3(x, 0.4, 0.605), Vector3(0.7, 0.5, 0.02), _white())

static func _seats(k: Kit) -> void:
	for i in 3:
		var x := -0.62 + i * 0.62
		k.box(Vector3(x, 0.44, 0.34), Vector3(0.54, 0.06, 0.48), _teal(), false, Basis(), 0.025)
		k.box(Vector3(x, 0.72, 0.1), Vector3(0.54, 0.46, 0.05), _teal(), false, Basis(Vector3.RIGHT, -0.15), 0.025)
	k.box(Vector3(0, 0.38, 0.3), Vector3(1.8, 0.05, 0.08), _steel())
	for x: float in [-0.75, 0.75]:
		k.box(Vector3(x, 0.19, 0.3), Vector3(0.05, 0.38, 0.4), _steel())
	k.solid_box(Vector3(0, 0.4, 0.3), Vector3(1.86, 0.8, 0.56))

static func _extinguisher(k: Kit) -> void:
	k.box(Vector3(0, 1.0, 0.02), Vector3(0.34, 0.85, 0.03), _white())
	k.cyl(Vector3(0, 0.95, 0.13), 0.085, 0.46, _red(), true, Basis(), -1.0, 18)
	k.ball(Vector3(0, 1.18, 0.13), Vector3(0.085, 0.07, 0.085), _red())
	k.box(Vector3(0, 1.29, 0.14), Vector3(0.05, 0.06, 0.12), _dark())
	k.pipe(Vector3(0.05, 1.27, 0.15), Vector3(0.11, 0.85, 0.15), 0.012, _dark())
	k.box(Vector3(0, 1.62, 0.02), Vector3(0.22, 0.22, 0.012), _red())

static func _cooler(k: Kit) -> void:
	k.box(Vector3(0, 0.5, 0.2), Vector3(0.34, 1.0, 0.36), _white(), true, Basis(), 0.03)
	k.cyl(Vector3(0, 1.22, 0.2), 0.14, 0.36, _glass(), true, Basis(), -1.0, 18)
	k.cyl(Vector3(0, 1.03, 0.2), 0.06, 0.06, _pale())
	k.box(Vector3(0, 0.8, 0.39), Vector3(0.24, 0.2, 0.02), _dark())
	k.box(Vector3(-0.05, 0.82, 0.41), Vector3(0.03, 0.05, 0.05), _teal())
	k.box(Vector3(0.05, 0.82, 0.41), Vector3(0.03, 0.05, 0.05), _red())

static func _bin(k: Kit) -> void:
	k.cyl(Vector3(-0.2, 0.36, 0.26), 0.2, 0.72, _steel(), true, Basis(), 0.22, 18)
	k.ring(Vector3(-0.2, 0.72, 0.26), 0.215, 0.014, _dark())
	k.box(Vector3(0.3, 0.32, 0.26), Vector3(0.42, 0.64, 0.4), _yellow(), true, Basis(), 0.03) # sharps
	k.box(Vector3(0.3, 0.66, 0.26), Vector3(0.45, 0.05, 0.43), _red(), false, Basis(), 0.02)

static func _screens(k: Kit, v: int) -> void:
	k.box(Vector3(0, 1.65, 0.05), Vector3(1.5, 0.86, 0.08), _dark())
	k.screen(Vector3(0, 1.65, 0.092), Vector2(1.42, 0.78), Looks.dead_glass())
	k.box(Vector3(0, 1.16, 0.06), Vector3(0.3, 0.06, 0.1), _steel())

static func _counter(k: Kit, v: int) -> void:
	# A horseshoe reception desk, open at the back
	for part: Array in [[Vector3(0, 0, 0.62), Vector3(1.9, 1.05, 0.34)], [Vector3(-0.82, 0, 0.0), Vector3(0.26, 1.05, 1.0)], [Vector3(0.82, 0, 0.0), Vector3(0.26, 1.05, 1.0)]]:
		var c: Vector3 = part[0]
		var s: Vector3 = part[1]
		k.box(c + Vector3.UP * s.y / 2, s, _white(), true, Basis(), 0.03)
		k.box(c + Vector3.UP * (s.y + 0.02), s * Vector3(1, 0, 1) + Vector3(0.06, 0.05, 0.06), _dark())
		k.box(c + Vector3.UP * 0.55, s * Vector3(1, 0, 1) + Vector3(0.012, 0.1, 0.012), _teal())
	k.box(Vector3(0, 0.74, 0.32), Vector3(1.4, 0.04, 0.36), _pale())
	_monitor(k, Vector3(-0.3, 0.76, 0.33), PI)
	_chair(k, Vector3(0.1, 0, -0.15), PI + 0.4)

static func _column(k: Kit) -> void:
	k.box(Vector3(0, 1.5, 0), Vector3(0.62, 3.0, 0.62), _white(), true, Basis(), 0.07)
	k.box(Vector3(0, 0.09, 0), Vector3(0.68, 0.18, 0.68), _dark(), false, Basis(), 0.03)
	k.box(Vector3(0, 1.06, 0), Vector3(0.632, 0.11, 0.632), _teal(), false, Basis(), 0.07)
	k.box(Vector3(0, 2.86, 0), Vector3(0.74, 0.28, 0.74), _pale(), false, Basis(), 0.05)

# --- Echo test chamber ---

## A wall of foam ridges, turned this way and that, to swallow every echo.
static func _wedges(k: Kit) -> void:
	var foam := Looks.paint(Color(0.06, 0.063, 0.07), 0.95)
	k.box(Vector3(0, 1.48, 0.03), Vector3(3.99, 2.94, 0.05), foam, false, Basis(), 0.0)
	for x in 9:
		for y in 6:
			var turn := Basis(Vector3.BACK, PI / 2 if (x + y) % 2 else 0.0)
			for i: float in [-0.115, 0.115]:
				var at := Vector3((x - 4) * 0.443, 0.27 + y * 0.485, 0.05) + turn * Vector3(0, i, 0)
				k.box(at, Vector3(0.44, 0.162, 0.162), foam, false, turn * Basis(Vector3.RIGHT, PI / 4), 0.0)

## One chair, bolted down, and microphones pointed at it.
static func _subject(k: Kit) -> void:
	k.box(Vector3(0, 0.03, 0), Vector3(0.7, 0.06, 0.7), _steel())
	_chair(k, Vector3(0, 0.03, 0), 0.0)
	for x: float in [-0.27, 0.27]: # arm rests, with straps
		k.box(Vector3(x, 0.72, 0.0), Vector3(0.06, 0.04, 0.42), _dark())
		k.box(Vector3(x, 0.745, -0.1), Vector3(0.09, 0.02, 0.06), _orange())
		k.pipe(Vector3(x, 0.5, 0.1), Vector3(x, 0.71, 0.1), 0.014, _steel())
	for i in 3:
		var way := Vector3.FORWARD.rotated(Vector3.UP, (i - 1) * 0.8)
		var foot := way * 0.72
		k.pipe(foot, foot + Vector3.UP * 1.25, 0.012, _steel())
		k.ring(foot + Vector3.UP * 0.01, 0.11, 0.012, _dark())
		k.pipe(foot + Vector3.UP * 1.25, way * 0.55 + Vector3.UP * 1.2, 0.022, _dark())
	k.solid_box(Vector3(0, 0.65, -0.1), Vector3(1.0, 1.3, 1.1))

# --- Coolant ---

static func _cryo(k: Kit, v: int) -> void:
	var r := 0.62
	var skin := Looks.frost() if v != 1 else _white()
	# Finely divided, so the frost can really push it out of shape
	var body := CylinderMesh.new()
	body.top_radius = r
	body.bottom_radius = r
	body.height = 1.7
	body.radial_segments = 56
	body.rings = 40
	k._place(body.get_mesh_arrays(), Transform3D(Basis(), Vector3(0, 1.2, 0)), skin)
	var dome := SphereMesh.new()
	dome.radial_segments = 56
	dome.rings = 28
	for y: float in [2.05, 0.35]:
		k._place(dome.get_mesh_arrays(), Transform3D(Basis.from_scale(Vector3(r * 2, 0.5, r * 2)), Vector3(0, y, 0)), skin)
	for y: float in [0.75, 1.65]:
		k.ring(Vector3(0, y, 0), r + 0.01, 0.028, _steel())
	for i in 4:
		var d := Vector3(cos(i * PI / 2 + 0.78), 0, sin(i * PI / 2 + 0.78)) * 0.48
		k.pipe(d, d + Vector3.UP * 0.4, 0.045, _steel())
	k.pipe(Vector3(0, 2.25, 0), Vector3(0, 3.0, 0), 0.07, _steel())
	k.ring(Vector3(0, 2.45, 0), 0.1, 0.025, _steel())
	k.pipe(Vector3(0.3, 2.2, 0), Vector3(0.3, 2.7, 0), 0.025, _steel())
	k.box(Vector3(0, 1.25, r + 0.05), Vector3(0.36, 0.44, 0.06), _dark())
	k.box(Vector3(0, 1.36, r + 0.085), Vector3(0.24, 0.09, 0.008), Looks.dead_glass())
	_gauge(k, Vector3(-0.08, 1.15, r + 0.09))
	_valve(k, Vector3(0, 0.7, r + 0.16), 0.11)
	k.solid_box(Vector3(0, 0.3, 0), Vector3(0.9, 0.6, 0.9))
	var s := CylinderShape3D.new()
	s.radius = r + 0.03
	s.height = 2.4
	k.solids.append([s, Transform3D(Basis(), Vector3(0, 1.3, 0))])

# --- The generator: three storeys of it, from the pit to the roof ---

static func _generator(k: Kit) -> void:
	k.cyl(Vector3(0, -5.2, 0), 3.0, 1.6, _dark(), true, Basis(), 2.7, 40)
	k.cyl(Vector3(0, -2.0, 0), 1.75, 5.0, _pale(), true, Basis(), -1.0, 40)
	k.cyl(Vector3(0, 1.55, 0), 2.35, 2.1, _white(), true, Basis(), -1.0, 48)
	k.cyl(Vector3(0, 0.35, 0), 1.75, 0.3, _steel(), false, Basis(), 2.35, 48)
	k.cyl(Vector3(0, 2.8, 0), 2.35, 0.4, _pale(), false, Basis(), 1.5, 48)
	k.cyl(Vector3(0, 5.0, 0), 1.2, 4.2, _pale(), true, Basis(), -1.0, 32)
	for y: float in [0.62, 2.46]:
		k.ring(Vector3(0, y, 0), 2.36, 0.09, _teal(), Basis(), 48)
	for i in 14: # copper windings, seen through slots
		var a := i * TAU / 14
		var t := Basis(Vector3.UP, -a)
		k.box(t * Vector3(2.36, 1.55, 0), Vector3(0.1, 1.3, 0.32), _dark(), false, t)
		for j in 6:
			k.box(t * Vector3(2.4, 1.05 + j * 0.2, 0), Vector3(0.06, 0.1, 0.28), Looks.paint(Color(0.50, 0.21, 0.07), 0.3, 0.8), false, t, 0.02)
		if i % 2 == 0:
			k.box(t * Vector3(2.42, 0.86, 0.0), Vector3(0.03, 0.03, 0.2), _dark(), false, t, 0.0)
	for i in 8:
		var a := i * TAU / 8 + 0.2
		var d := Vector3(cos(a), 0, sin(a))
		k.pipe(d * 1.95 + Vector3.DOWN * 5.0, d * 1.95 + Vector3.UP * 0.3, 0.13, _steel() if i % 2 else _orange())
		k.pipe(d * 1.35 + Vector3.UP * 2.8, d * 1.35 + Vector3.UP * 7.0, 0.09, _steel())
	for y in 6:
		k.ring(Vector3(0, 3.4 + y * 0.55, 0), 1.24, 0.07, _dark(), Basis(), 36)
	for y in 5:
		k.ring(Vector3(0, -4.0 + y * 0.8, 0), 1.8, 0.08, _steel(), Basis(), 40)

# --- What breaks up the hallway walls. Nothing sticks out more than 0.4 m ---

static func _pilaster(k: Kit) -> void: # a rib that runs up the wall and along the ceiling
	for x: float in [-1.35, 1.35]:
		k.box(Vector3(x, 1.5, 0.12), Vector3(0.36, 3.0, 0.26), _white(), true, Basis(), 0.05)
		k.box(Vector3(x, 1.5, 0.255), Vector3(0.12, 2.6, 0.02), _teal())
		k.box(Vector3(x, 0.09, 0.14), Vector3(0.42, 0.18, 0.3), _dark(), false, Basis(), 0.03)
		k.box(Vector3(x, 2.78, 0.3), Vector3(0.36, 0.44, 0.6), _white(), false, Basis(Vector3.RIGHT, 0.65), 0.04)

static func _niche(k: Kit) -> void: # the wall swells out around a recessed bay
	for x: float in [-1.42, 1.42]:
		k.box(Vector3(x, 1.5, 0.17), Vector3(0.9, 3.0, 0.36), _white(), true, Basis(), 0.06)
		k.box(Vector3(x, 1.06, 0.352), Vector3(0.88, 0.1, 0.012), _teal())
		k.box(Vector3(x, 0.09, 0.19), Vector3(0.92, 0.18, 0.36), _dark(), false, Basis(), 0.03)
		k.box(Vector3(x - signf(x) * 0.46, 1.4, 0.2), Vector3(0.03, 2.1, 0.3), _steel())
	k.box(Vector3(0, 2.62, 0.17), Vector3(2.0, 0.76, 0.36), _white(), true, Basis(), 0.06)
	k.box(Vector3(0, 2.23, 0.2), Vector3(1.5, 0.03, 0.12), _pale()) # dead lamp
	k.box(Vector3(0, 0.2, 0.17), Vector3(1.96, 0.4, 0.34), _pale(), true, Basis(), 0.04)
	k.box(Vector3(0, 0.44, 0.19), Vector3(1.94, 0.09, 0.36), _teal(), false, Basis(), 0.04) # seat
	k.box(Vector3(0, 1.45, 0.02), Vector3(0.9, 0.6, 0.02), _dark())

static func _ducts(k: Kit) -> void: # a square duct dropping out of the ceiling
	k.box(Vector3(0, 2.68, 0.26), Vector3(3.68, 0.42, 0.5), _steel(), true, Basis(), 0.03)
	for i in 5:
		k.box(Vector3(-1.6 + i * 0.8, 2.68, 0.26), Vector3(0.05, 0.48, 0.56), _steel(), false, Basis(), 0.01)
	k.box(Vector3(0.6, 1.35, 0.17), Vector3(0.5, 2.3, 0.34), _steel(), true, Basis(), 0.03)
	for i in 6:
		k.box(Vector3(0.6, 0.45 + i * 0.05, 0.345), Vector3(0.36, 0.022, 0.02), _dark())
	k.box(Vector3(-0.9, 2.455, 0.26), Vector3(0.7, 0.02, 0.34), _dark())

static func _pipes(k: Kit) -> void:
	for i in 4:
		var y := 2.72 - i * 0.17
		var m := [_teal(), _steel(), _orange(), _pale()][i] as Material
		k.pipe(Vector3(-1.84, y, 0.12), Vector3(1.84, y, 0.12), 0.055 + 0.015 * (i % 2), m, i == 0)
		k.ring(Vector3(-0.9 + i * 0.35, y, 0.12), 0.075, 0.018, _steel(), Basis(Vector3.BACK, PI / 2), 14)
	k.pipe(Vector3(0.9, 2.21, 0.12), Vector3(0.9, 0.0, 0.12), 0.055, _pale(), true)
	_valve(k, Vector3(0.9, 1.25, 0.28), 0.13)
	_gauge(k, Vector3(0.9, 1.6, 0.19))
	for x: float in [-1.6, 0.0, 1.6]:
		k.box(Vector3(x, 2.46, 0.04), Vector3(0.05, 0.75, 0.06), _dark())

static func _fusebox(k: Kit) -> void:
	k.box(Vector3(-0.3, 1.45, 0.12), Vector3(0.9, 1.3, 0.24), _pale(), true, Basis(), 0.03)
	k.box(Vector3(-0.3, 1.45, 0.245), Vector3(0.8, 1.2, 0.02), _white())
	k.box(Vector3(0.02, 1.45, 0.27), Vector3(0.03, 0.18, 0.03), _dark())
	k.box(Vector3(-0.42, 1.78, 0.258), Vector3(0.2, 0.18, 0.006), _yellow())
	k.box(Vector3(0.55, 1.5, 0.08), Vector3(0.4, 0.55, 0.16), _dark(), true)
	for i in 6:
		k.box(Vector3(0.45 + (i % 2) * 0.18, 1.66 - (i / 2) * 0.16, 0.17), Vector3(0.06, 0.07, 0.03), _red() if i == 3 else _pale())
	for x: float in [-0.55, -0.3, -0.05, 0.55]:
		k.pipe(Vector3(x, 2.05, 0.08), Vector3(x, 3.0, 0.08), 0.022, _steel())

static func _window(k: Kit) -> void: # black glass: somebody could be behind it
	k.box(Vector3(0, 1.6, 0.05), Vector3(2.5, 1.25, 0.12), _steel(), true, Basis(), 0.03)
	k.box(Vector3(0, 1.6, 0.115), Vector3(2.3, 1.05, 0.012), Looks.paint(Color(0.004, 0.006, 0.007), 0.03))
	for x: float in [-0.38, 0.38]:
		k.box(Vector3(x, 1.6, 0.125), Vector3(0.05, 1.05, 0.03), _steel())
	k.box(Vector3(0, 0.95, 0.12), Vector3(2.6, 0.05, 0.22), _white())

static func _handrail(k: Kit) -> void:
	k.pipe(Vector3(-1.75, 0.92, 0.1), Vector3(1.75, 0.92, 0.1), 0.028, _steel())
	for x: float in [-1.5, -0.5, 0.5, 1.5]:
		k.box(Vector3(x, 0.9, 0.05), Vector3(0.05, 0.05, 0.1), _steel())
	k.box(Vector3(0.6, 1.75, 0.02), Vector3(1.1, 0.7, 0.03), _white()) # notice board
	for i in 5:
		k.box(Vector3(0.22 + (i % 3) * 0.34, 1.88 - (i / 3) * 0.3, 0.04), Vector3(0.21, 0.27, 0.004), _pale() if i % 2 else _yellow(), false, Basis(Vector3.BACK, (i - 2) * 0.03), 0.0)

## A heavy frame where a hallway squeezes down into a service tunnel.
static func _portal(k: Kit) -> void:
	for x: float in [-1.0, 1.0]:
		k.box(Vector3(x, 1.08, 0), Vector3(0.24, 2.16, 0.3), _yellow(), false, Basis(), 0.04)
	k.box(Vector3(0, 2.12, 0), Vector3(2.24, 0.24, 0.3), _yellow(), false, Basis(), 0.04)
	k.box(Vector3(0, 2.13, 0.156), Vector3(1.1, 0.14, 0.01), _dark())

static func _ceiling(k: Kit) -> void:
	k.box(Vector3(0, 2.985, 0), Vector3(1.3, 0.04, 0.42), _steel())
	k.box(Vector3(0, 2.962, 0), Vector3(1.2, 0.02, 0.32), _pale())
	k.box(Vector3(1.2, 2.97, 0.9), Vector3(0.36, 0.05, 0.36), _white()) # vent
	for i in 4:
		k.box(Vector3(1.2, 2.94, 0.78 + i * 0.08), Vector3(0.3, 0.02, 0.03), _dark())

static func _frame(k: Kit) -> void: # lines a 2 m doorway; does not narrow it
	for x: float in [-1.06, 1.06]:
		k.box(Vector3(x, 1.33, 0), Vector3(0.13, 2.68, 0.38), _steel(), false, Basis(), 0.02)
	k.box(Vector3(0, 2.71, 0), Vector3(2.25, 0.13, 0.38), _steel(), false, Basis(), 0.02)
	for z: float in [-0.196, 0.196]:
		k.box(Vector3(0, 2.71, z), Vector3(0.5, 0.08, 0.006), _teal())

# --- The exit ---

static func _bulkhead(k: Kit) -> void:
	var steel := Looks.metal(Color(0.34, 0.36, 0.37))
	for x: float in [-1.7, 1.7]:
		k.box(Vector3(x, 1.5, 0), Vector3(0.6, 3.0, 0.5), steel, true, Basis(), 0.03)
	k.box(Vector3(0, 2.92, 0), Vector3(3.0, 0.2, 0.5), steel, true, Basis(), 0.03)
	for x: float in [-1.0, 1.0]: # corners, to round the opening off
		k.box(Vector3(x * 1.22, 2.62, 0), Vector3(0.9, 0.42, 0.46), steel, true, Basis(Vector3.BACK, -x * 0.78), 0.03)
		k.box(Vector3(x * 1.25, 0.16, 0), Vector3(0.62, 0.3, 0.46), steel, false, Basis(Vector3.BACK, x * 0.6), 0.03)
	k.ring(Vector3(0, 1.42, -0.2), 1.46, 0.12, _yellow(), Basis(Vector3.RIGHT, PI / 2), 48)
	for i in 16:
		var a := i * TAU / 16
		k.cyl(Vector3(cos(a) * 1.46, 1.42 + sin(a) * 1.46, -0.31), 0.045, 0.05, _dark(), false, Basis(Vector3.RIGHT, PI / 2), -1.0, 6)
	k.box(Vector3(0, 2.93, -0.27), Vector3(0.7, 0.13, 0.04), Looks.paint(Color(0.03, 0.22, 0.10), 0.4))
	for x: float in [-1.75, 1.75]:
		k.box(Vector3(x, 1.5, -0.27), Vector3(0.16, 0.5, 0.05), _red())

static func _hatch(k: Kit) -> void: # origin on the hinge
	var steel := Looks.metal(Color(0.30, 0.32, 0.33))
	var face := Basis(Vector3.RIGHT, PI / 2)
	k.cyl(Vector3(1.4, 0, 0), 1.36, 0.34, steel, true, face, -1.0, 48)
	k.cyl(Vector3(1.4, 0, -0.2), 1.12, 0.1, _pale(), false, face, -1.0, 48)
	k.ring(Vector3(1.4, 0, -0.18), 1.24, 0.06, _steel(), face, 48)
	k.cyl(Vector3(1.4, 0, -0.27), 0.34, 0.08, _steel(), false, face, -1.0, 28)
	for i in 8: # stiffeners
		var a := i * TAU / 8 + PI / 8
		k.box(Vector3(1.4 + cos(a) * 0.73, sin(a) * 0.73, -0.255), Vector3(0.68, 0.11, 0.07), _teal(), false, Basis(Vector3.BACK, a))
	for y: float in [-0.6, 0.6]:
		k.cyl(Vector3(0, y, -0.05), 0.11, 0.42, _steel())
		k.box(Vector3(0.2, y, -0.12), Vector3(0.45, 0.24, 0.1), _steel())

static func _hatch_wheel(k: Kit) -> void:
	var face := Basis(Vector3.RIGHT, PI / 2)
	k.ring(Vector3(0, 0, -0.1), 0.42, 0.035, _red(), face, 32)
	for i in 3:
		k.box(Vector3(0, 0, -0.1), Vector3(0.84, 0.045, 0.045), _red(), false, Basis(Vector3.BACK, i * PI / 3))
	k.cyl(Vector3(0, 0, -0.04), 0.08, 0.2, _steel(), false, face)

static func _hatch_bolts(k: Kit) -> void:
	for i in 8:
		var a := i * TAU / 8
		k.pipe(Vector3(cos(a), sin(a), 0) * 0.9 + Vector3(0, 0, -0.27), Vector3(cos(a), sin(a), 0) * 1.5 + Vector3(0, 0, -0.27), 0.065, _steel())

# --- Things the player uses ---

static func _battery(k: Kit) -> void:
	for x: float in [-0.08, 0.08]:
		k.cyl(Vector3(x, 0, 0), 0.07, 0.24, _dark(), false, Basis(), -1.0, 18)
		k.cyl(Vector3(x, 0.02, 0), 0.072, 0.1, _yellow(), false, Basis(), -1.0, 18)
		k.cyl(Vector3(x, 0.135, 0), 0.025, 0.03, _steel(), false, Basis(), -1.0, 10)
	k.box(Vector3(0, -0.1, 0), Vector3(0.32, 0.04, 0.17), _pale())
	k.box(Vector3(0, 0.075, 0.075), Vector3(0.05, 0.03, 0.012), Looks.glow(Color(0.1, 0.55, 0.15)), false, Basis(), 0.0)
	k.solid_box(Vector3.ZERO, Vector3(0.32, 0.26, 0.18))

static func _panel(k: Kit) -> void:
	k.box(Vector3.ZERO, Vector3(0.82, 1.02, 0.2), _yellow(), true, Basis(), 0.04)
	k.box(Vector3(0, 0, 0.1), Vector3(0.72, 0.92, 0.05), _dark(), false, Basis(), 0.03)
	k.box(Vector3(-0.06, 0.2, 0.13), Vector3(0.46, 0.34, 0.03), _pale())
	k.screen(Vector3(-0.06, 0.2, 0.147), Vector2(0.4, 0.28), Looks.crt(Color(0.32, 0.10, 0.04), 5.0, 1.0))
	for i in 12:
		k.box(Vector3(-0.22 + (i % 3) * 0.09, -0.1 - (i / 3) * 0.085, 0.135), Vector3(0.07, 0.065, 0.03), _steel(), false, Basis(), 0.01)
	k.box(Vector3(0.18, -0.2, 0.15), Vector3(0.16, 0.26, 0.07), _red(), false, Basis(), 0.02)
	k.box(Vector3(0.18, -0.14, 0.21), Vector3(0.05, 0.16, 0.06), _steel())
	for x: float in [-0.28, 0.0, 0.28]:
		k.pipe(Vector3(x, 0.5, 0), Vector3(x, 1.68, 0), 0.028, _steel())
	k.solid_box(Vector3(0, 0, 0.1), Vector3(0.8, 1.0, 0.16))

static func _horn(k: Kit) -> void:
	var face := Basis(Vector3.RIGHT, PI / 2)
	k.box(Vector3(0, 0, -0.04), Vector3(0.24, 0.3, 0.14), _pale(), false, Basis(), 0.02)
	k.cyl(Vector3(0, 0, 0.12), 0.07, 0.26, _orange(), false, face, 0.24, 24)
	k.ring(Vector3(0, 0, 0.25), 0.24, 0.018, _orange(), face, 28)
	k.cyl(Vector3(0, 0, 0.16), 0.05, 0.12, _dark(), false, face, -1.0, 14)
	k.pipe(Vector3(0, 0.12, -0.05), Vector3(0, 0.6, -0.05), 0.018, _steel())
	k.solid_box(Vector3(0, 0, 0.06), Vector3(0.45, 0.45, 0.36))
