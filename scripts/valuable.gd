class_name Valuable
extends StaticBody3D
## Something worth stealing, lying about. What there is and who has it is up to Loot. Each has
## a shape of its own, since in the dark a few dots are all you get to see of it.

const UP := 0.12 ## the origin is this far above what it lies on, or that would be in the way of a hand

static var _made := {} ## id -> [mesh, shape]

var id := ""
var on_wall := false ## strapped to something, instead of lying there

func _ready() -> void:
	add_to_group("interactable")
	collision_layer = 16 # the lidar sees it, but nobody trips over it
	collision_mask = 0
	var made := model(id, on_wall)
	var m := MeshInstance3D.new()
	m.mesh = made[0]
	add_child(m)
	var c := CollisionShape3D.new()
	c.shape = made[1]
	add_child(c)

func prompt() -> String:
	return "[%s] Take" % Settings.key("interact")

func interact(game: Game) -> void:
	game.loot.request(id)

## Where its dots are, with a little to spare.
func box() -> AABB:
	return (global_transform * (model(id, on_wall)[0] as ArrayMesh).get_aabb()).grow(0.03)

# --- What they look like: on y = 0 here, and facing +Z ---

static func model(what: String, strapped := false) -> Array:
	var key := what + (" up" if strapped else "")
	if not _made.has(key):
		var k := Kit.new()
		match what:
			"documents": _documents(k)
			"blood": _blood(k)
			"blueprints": _blueprints(k)
			"interface": _interface(k)
			"coolant": _coolant(k, strapped)
			"tapes": _tapes(k)
			"usb": _usb(k)
			"pda": _pda(k)
			"drive": _drive(k)
			"collar": _collar(k)
		for mat: Material in k._parts:
			k._parts[mat][0] = Transform3D(Basis(), Vector3.DOWN * UP) * (k._parts[mat][0] as PackedVector3Array)
		var built := k.mesh()
		_made[key] = [built, Kit.outline(built)]
	return _made[key]

static func _steel() -> Material: return Looks.paint(Color(0.50, 0.52, 0.54), 0.28, 0.85, true)
static func _iron() -> Material: return Looks.paint(Color(0.16, 0.165, 0.17), 0.4, 0.8, true)
static func _black() -> Material: return Looks.paint(Color(0.045, 0.046, 0.05), 0.55, 0.0, true)
static func _paper() -> Material: return Looks.paint(Color(0.66, 0.65, 0.58), 0.9, 0.0, true)
static func _red() -> Material: return Looks.paint(Color(0.48, 0.04, 0.03), 0.35, 0.0, true)
static func _ochre() -> Material: return Looks.paint(Color(0.55, 0.38, 0.06), 0.5, 0.0, true)

## A case standing open, papers in it, one hanging over the edge.
static func _documents(k: Kit) -> void:
	var hide := Looks.paint(Color(0.17, 0.095, 0.05), 0.6, 0.0, true)
	var lining := Looks.paint(Color(0.10, 0.09, 0.075), 0.85, 0.0, true)
	k.box(Vector3(0, 0.010, 0.02), Vector3(0.38, 0.02, 0.27), hide, false, Basis(), 0.006)
	for z: float in [-0.108, 0.148]:
		k.box(Vector3(0, 0.035, z), Vector3(0.38, 0.06, 0.014), hide, false, Basis(), 0.005)
	for x: float in [-0.183, 0.183]:
		k.box(Vector3(x, 0.035, 0.02), Vector3(0.014, 0.06, 0.27), hide, false, Basis(), 0.005)
	var lid := Basis(Vector3.RIGHT, -0.22)
	var hinge := Vector3(0, 0.065, -0.112)
	k.box(hinge + lid * Vector3(0, 0.135, 0), Vector3(0.38, 0.27, 0.022), hide, false, lid, 0.006)
	k.box(hinge + lid * Vector3(0, 0.135, 0.013), Vector3(0.34, 0.23, 0.006), lining, false, lid, 0.0)
	for i in 4: # a thick heap of it
		k.box(Vector3(-0.045 + i * 0.006, 0.027 + i * 0.011, 0.018 - i * 0.003), Vector3(0.21, 0.010, 0.225), _paper(), false, Basis(Vector3.UP, (i - 1) * 0.05), 0.0)
	k.box(Vector3(0.125, 0.052, 0.04), Vector3(0.085, 0.012, 0.20), _red(), false, Basis(Vector3.UP, -0.12), 0.0)
	for row in 6: # most of it blacked out
		k.box(Vector3(-0.035 + 0.012 * (row % 2), 0.0665, -0.055 + row * 0.028), Vector3(0.15 - 0.03 * (row % 3), 0.0015, 0.012), _black(), false, Basis(Vector3.UP, 0.1), 0.0)
	for x: float in [-0.12, 0.12]: # its catches
		k.box(Vector3(x, 0.052, 0.158), Vector3(0.035, 0.026, 0.008), _steel(), false, Basis(), 0.002)
	k.pipe(Vector3(-0.05, 0.030, 0.158), Vector3(-0.05, 0.030, 0.19), 0.006, _steel())
	k.pipe(Vector3(0.05, 0.030, 0.158), Vector3(0.05, 0.030, 0.19), 0.006, _steel())
	k.pipe(Vector3(-0.058, 0.030, 0.19), Vector3(0.058, 0.030, 0.19), 0.010, _black())

## Tubes in a carrier, with a handle over them.
static func _blood(k: Kit) -> void:
	var white := Looks.paint(Color(0.60, 0.62, 0.62), 0.4, 0.0, true)
	var blood := Looks.paint(Color(0.20, 0.008, 0.008), 0.2, 0.0, true)
	k.box(Vector3(0, 0.012, 0), Vector3(0.34, 0.024, 0.15), white, false, Basis(), 0.005)
	k.box(Vector3(0, 0.095, 0), Vector3(0.34, 0.010, 0.15), white, false, Basis(), 0.003)
	for x: float in [-0.163, 0.163]:
		k.box(Vector3(x, 0.14, 0), Vector3(0.014, 0.26, 0.05), white, false, Basis(), 0.003)
	k.pipe(Vector3(-0.168, 0.265, 0), Vector3(0.168, 0.265, 0), 0.014, _steel())
	for i in 5:
		for z: float in [-0.038, 0.038]:
			if i == 3 and z > 0.0:
				continue # one is missing
			var at := Vector3(-0.116 + i * 0.058, 0, z)
			k.cyl(at + Vector3.UP * 0.088, 0.017, 0.13, blood, false, Basis(), -1.0, 12)
			k.cyl(at + Vector3.UP * 0.166, 0.020, 0.032, _red() if i % 2 else white, false, Basis(), -1.0, 12)

## A rolled tube with caps on its ends and a strap to carry it by, lying along X.
static func _blueprints(k: Kit) -> void:
	var card := Looks.paint(Color(0.30, 0.235, 0.14), 0.85, 0.0, true)
	var blue := Looks.paint(Color(0.05, 0.12, 0.30), 0.85, 0.0, true)
	var along := Basis(Vector3.BACK, PI / 2)
	k.cyl(Vector3(0.01, 0.047, 0), 0.040, 0.46, card, false, along, -1.0, 20)
	k.cyl(Vector3(-0.225, 0.047, 0), 0.047, 0.05, _black(), false, along, -1.0, 20)
	k.cyl(Vector3(0.262, 0.047, 0), 0.032, 0.07, blue, false, along, -1.0, 16) # the other cap is off
	k.cyl(Vector3(0.262, 0.047, 0), 0.016, 0.085, _paper(), false, along, -1.0, 12)
	for x: float in [-0.13, 0.13]:
		k.cyl(Vector3(x, 0.047, 0), 0.043, 0.022, _steel(), false, along, -1.0, 20)
	var was := Vector3(-0.13, 0.085, 0)
	for i in range(1, 13): # the strap stands up in a bow
		var t := i / 12.0
		var p := Vector3(lerpf(-0.13, 0.13, t), 0.085 + 0.10 * sin(PI * t), -0.02 * sin(PI * t))
		k.box((was + p) / 2, Vector3(was.distance_to(p) + 0.005, 0.005, 0.024), _black(), false, Basis(Quaternion(Vector3.RIGHT, (p - was).normalized())), 0.0)
		was = p

## The part that goes over the face, off a head that has no eyes: two lenses out in front,
## and needles behind.
static func _interface(k: Kit) -> void:
	var olive := Looks.paint(Color(0.15, 0.16, 0.14), 0.6, 0.0, true)
	var brass := Looks.paint(Color(0.62, 0.28, 0.12), 0.35, 0.8, true)
	var glass := Looks.paint(Color(0.02, 0.03, 0.05), 0.25, 0.0, true)
	var face := Basis(Vector3.RIGHT, PI / 2)
	for i in 13: # the mask, bent round
		var turn := Basis(Vector3.UP, deg_to_rad(-90.0 + i * 15.0))
		k.box(turn * Vector3(0, 0.10, 0.135) + Vector3(0, 0, -0.02), Vector3(0.040, 0.15 if absi(i - 6) < 5 else 0.09, 0.014), olive, false, turn, 0.003)
		for y: float in [0.035, 0.165]:
			if absi(i - 6) < 5:
				k.box(turn * Vector3(0, y, 0.138) + Vector3(0, 0, -0.02), Vector3(0.042, 0.016, 0.024), _steel(), false, turn, 0.003)
		if i > 1 and i < 11:
			for row in 3:
				k.cyl(turn * Vector3(0, 0.065 + row * 0.035, 0.100) + Vector3(0, 0, -0.02), 0.0035, 0.055, brass, false, turn * face, -1.0, 6)
	for s: float in [-1.0, 1.0]:
		k.cyl(Vector3(s * 0.058, 0.105, 0.155), 0.045, 0.10, _steel(), false, face, -1.0, 22)
		k.cyl(Vector3(s * 0.058, 0.105, 0.205), 0.049, 0.016, _black(), false, face, -1.0, 22)
		k.cyl(Vector3(s * 0.058, 0.105, 0.211), 0.036, 0.012, glass, false, face, -1.0, 20)
		k.cyl(Vector3(s * 0.140, 0.10, -0.02), 0.030, 0.028, _iron(), false, Basis(Vector3.BACK, PI / 2), -1.0, 16) # pivots
	var was := Vector3(0.0, 0.17, 0.11)
	for i in range(1, 9): # its lead, torn off
		var t := i / 8.0
		var p := Vector3(0.06 * sin(t * 4.0), lerpf(0.18, 0.012, t * t), lerpf(0.11, -0.17, t))
		k.pipe(was, p, 0.010, _black())
		was = p

## A flask under pressure, with a wheel on top. Strapped, it hangs from a bracket behind it.
static func _coolant(k: Kit, strapped: bool) -> void:
	var white := Looks.paint(Color(0.62, 0.68, 0.70), 0.35, 0.0, true)
	var blue := Looks.paint(Color(0.03, 0.30, 0.40), 0.4, 0.0, true)
	k.cyl(Vector3(0, 0.015, 0), 0.080, 0.03, _black(), false, Basis(), -1.0, 24)
	k.cyl(Vector3(0, 0.13, 0), 0.085, 0.20, white, false, Basis(), -1.0, 24)
	k.cyl(Vector3(0, 0.13, 0), 0.087, 0.05, blue, false, Basis(), -1.0, 24)
	k.ball(Vector3(0, 0.23, 0), Vector3(0.085, 0.045, 0.085), white, 24)
	k.cyl(Vector3(0, 0.285, 0), 0.022, 0.05, _steel(), false, Basis(), -1.0, 12)
	k.ring(Vector3(0, 0.318, 0), 0.050, 0.009, _red(), Basis(), 20)
	for i in 2:
		k.box(Vector3(0, 0.318, 0), Vector3(0.095, 0.010, 0.012), _red(), false, Basis(Vector3.UP, i * PI / 2), 0.0)
	k.pipe(Vector3(0, 0.285, 0), Vector3(0.065, 0.285, 0), 0.010, _steel())
	for a in 3: # a guard round the valve
		var way := Vector3.BACK.rotated(Vector3.UP, a * TAU / 3)
		k.pipe(Vector3(0, 0.235, 0) + way * 0.072, Vector3(0, 0.335, 0) + way * 0.072, 0.006, _steel())
	k.ring(Vector3(0, 0.335, 0), 0.072, 0.007, _steel(), Basis(), 24)
	if not strapped:
		return
	k.box(Vector3(0, 0.13, -0.110), Vector3(0.13, 0.30, 0.03), _iron(), false, Basis(), 0.005)
	k.box(Vector3(0, -0.008, -0.02), Vector3(0.19, 0.016, 0.20), _iron(), false, Basis(), 0.003)
	for y: float in [0.06, 0.20]:
		k.cyl(Vector3(0, y, 0), 0.089, 0.018, _iron(), false, Basis(), -1.0, 24)
		k.box(Vector3(0, y, -0.09), Vector3(0.11, 0.018, 0.03), _iron(), false, Basis(), 0.0)

## Boxes of it standing in a row, and an open reel leaning against them.
static func _tapes(k: Kit) -> void:
	var brown := Looks.paint(Color(0.085, 0.045, 0.03), 0.5, 0.0, true)
	for i in 3:
		var tilt := Basis(Vector3.RIGHT, -0.06 * (i + 1))
		k.box(Vector3(0.012 * (i - 1), 0.135, -0.055 - i * 0.046), Vector3(0.27, 0.265, 0.034), [_paper(), _black(), _ochre()][i], false, tilt, 0.003)
	k.box(Vector3(0, 0.16, -0.033), Vector3(0.15, 0.06, 0.003), _red(), false, Basis(Vector3.RIGHT, -0.06), 0.0)
	var on := Transform3D(Basis(Vector3.RIGHT, PI / 2 - 0.36), Vector3(0.03, 0.128, 0.035)) # its axis is Y
	for y: float in [-0.013, 0.013]: # two flanges, three windows in each
		k.ring(on * Vector3(0, y, 0), 0.118, 0.014, _steel(), on.basis * Basis.from_scale(Vector3(1, 0.22, 1)), 32)
		for i in 3:
			var turn := on.basis * Basis(Vector3.UP, i * TAU / 3)
			k.box(on.origin + turn * Vector3(0.068, y, 0), Vector3(0.10, 0.004, 0.042), _steel(), false, turn, 0.0)
	k.cyl(on.origin, 0.038, 0.034, _steel(), false, on.basis, -1.0, 20)
	k.ring(on.origin, 0.060, 0.015, brown, on.basis * Basis.from_scale(Vector3(1, 0.75, 1)), 28) # not much on it
	var was := on * Vector3(0.10, 0, 0.055)
	for i in range(1, 9): # and the end of it on the floor
		var t := i / 8.0
		var p := (on * Vector3(0.10, 0, 0.055)).lerp(Vector3(0.20, 0.006, 0.13), t) + Vector3(0.025 * sin(t * 5.0), 0, 0)
		p.y = maxf(0.006, p.y)
		k.box((was + p) / 2, Vector3(was.distance_to(p) + 0.003, 0.002, 0.012), brown, false, Basis(Quaternion(Vector3.RIGHT, (p - was).normalized())), 0.0)
		was = p

## The kind that survives being dropped, on a loop of cord, with a tag.
static func _usb(k: Kit) -> void:
	k.box(Vector3(0.0, 0.024, 0), Vector3(0.16, 0.046, 0.075), _black(), false, Basis(), 0.010)
	for i in 4:
		k.box(Vector3(-0.045 + i * 0.030, 0.024, 0), Vector3(0.012, 0.052, 0.081), _ochre(), false, Basis(), 0.003)
	k.box(Vector3(0.105, 0.024, 0), Vector3(0.056, 0.022, 0.048), _steel(), false, Basis(), 0.002)
	for z: float in [-0.011, 0.011]:
		k.box(Vector3(0.112, 0.0355, z), Vector3(0.012, 0.002, 0.010), _black(), false, Basis(), 0.0)
	k.ring(Vector3(-0.090, 0.026, 0), 0.020, 0.005, _steel(), Basis(Vector3.RIGHT, 0.3), 16)
	k.ring(Vector3(-0.165, 0.010, 0.0), 0.062, 0.007, _red(), Basis.from_scale(Vector3(1.0, 1.0, 0.85)), 28)
	k.box(Vector3(-0.155, 0.018, 0.085), Vector3(0.10, 0.005, 0.055), _paper(), false, Basis(Vector3.UP, 0.35) * Basis(Vector3.BACK, 0.06), 0.0)
	k.box(Vector3(-0.155, 0.022, 0.085), Vector3(0.070, 0.002, 0.008), _black(), false, Basis(Vector3.UP, 0.35) * Basis(Vector3.BACK, 0.06), 0.0)

## On its back, the glass starred and a corner gone, propped on its own cover.
static func _pda(k: Kit) -> void:
	var lean := Basis(Vector3.RIGHT, 0.42)
	var at := Vector3(0, 0.062, 0)
	var shell := Looks.paint(Color(0.20, 0.215, 0.21), 0.5, 0.0, true)
	k.box(Vector3(0.02, 0.022, -0.085), Vector3(0.15, 0.044, 0.10), _black(), false, Basis(Vector3.UP, 0.2), 0.006) # its cradle
	k.box(at, Vector3(0.17, 0.030, 0.25), shell, false, lean, 0.010)
	for z: float in [-0.118, 0.118]:
		k.box(at + lean * Vector3(0, 0.002, z), Vector3(0.178, 0.036, 0.028), _ochre(), false, lean, 0.007)
	k.box(at + lean * Vector3(0, 0.016, -0.025), Vector3(0.138, 0.004, 0.150), Looks.paint(Color(0.012, 0.016, 0.018), 0.25, 0.0, true), false, lean, 0.0)
	for i in 7: # cracks, from where it landed
		var a := 0.35 + i * 0.27
		var way := Vector3(-cos(a), 0, sin(a))
		var long := 0.05 + 0.022 * ((i * 3) % 4)
		k.box(at + lean * (Vector3(0.060, 0.0185, -0.090) + way * long / 2), Vector3(long, 0.001, 0.0022), _paper(), false, lean * Basis(Quaternion(Vector3.RIGHT, way)), 0.0)
	for i in 4:
		k.cyl(at + lean * Vector3(-0.054 + i * 0.036, 0.018, 0.078), 0.012, 0.010, _black() if i != 1 else _red(), false, lean, -1.0, 12)
	k.pipe(at + lean * Vector3(0.070, 0.006, -0.12), at + lean * Vector3(0.070, 0.006, -0.20), 0.008, _black()) # aerial
	k.box(Vector3(-0.145, 0.008, 0.055), Vector3(0.085, 0.008, 0.12), shell, false, Basis(Vector3.UP, 0.5), 0.002) # the lid of its battery
	k.pipe(Vector3(0.13, 0.006, -0.04), Vector3(0.155, 0.006, 0.12), 0.005, _steel())

## Pulled out of its rack, handle first, its cables still on it.
static func _drive(k: Kit) -> void:
	k.box(Vector3(0, 0.055, 0), Vector3(0.24, 0.10, 0.30), _iron(), false, Basis(), 0.006)
	k.box(Vector3(0, 0.055, 0.155), Vector3(0.27, 0.11, 0.014), _steel(), false, Basis(), 0.003)
	for x: float in [-0.095, 0.095]:
		k.pipe(Vector3(x, 0.055, 0.155), Vector3(x, 0.055, 0.205), 0.008, _steel())
	k.pipe(Vector3(-0.103, 0.055, 0.205), Vector3(0.103, 0.055, 0.205), 0.011, _black())
	for i in 4: # the disks in it
		k.box(Vector3(-0.085 + i * 0.057, 0.109, -0.02), Vector3(0.040, 0.014, 0.20), _steel() if i != 2 else _ochre(), false, Basis(), 0.004)
	for c in 2:
		var was := Vector3(-0.05 + c * 0.1, 0.06, -0.15)
		for i in range(1, 8):
			var t := i / 7.0
			var p := Vector3(-0.05 + c * 0.1 + (0.5 - c) * -0.14 * t * t, lerpf(0.06, 0.010, minf(1.0, t * 1.7)) + 0.03 * sin(t * PI), -0.15 - 0.09 * sin(t * 2.4))
			k.pipe(was, p, 0.011, [_black(), _ochre()][c])
			was = p

## As thick as the neck it is for. Undone, with what it does on the inside.
static func _collar(k: Kit) -> void:
	var brass := Looks.paint(Color(0.62, 0.28, 0.12), 0.35, 0.8, true)
	for i in 19: # open on one side
		var turn := Basis(Vector3.UP, deg_to_rad(28.0 + i * 16.9))
		k.box(turn * Vector3(0, 0.050, 0.155), Vector3(0.050, 0.075, 0.016), _black(), false, turn, 0.002)
		for y: float in [0.012, 0.088]:
			k.box(turn * Vector3(0, y, 0.156), Vector3(0.052, 0.012, 0.024), _steel(), false, turn, 0.002)
		if i % 3 == 1:
			k.cyl(turn * Vector3(0, 0.050, 0.137), 0.008, 0.026, brass, false, turn * Basis(Vector3.RIGHT, PI / 2), -1.0, 8)
	k.box(Vector3(0, 0.070, -0.190), Vector3(0.11, 0.13, 0.055), _ochre(), false, Basis(), 0.010) # what makes it sound
	k.cyl(Vector3(0, 0.080, -0.222), 0.034, 0.016, _black(), false, Basis(Vector3.RIGHT, PI / 2), -1.0, 20)
	k.pipe(Vector3(0.040, 0.13, -0.19), Vector3(0.055, 0.24, -0.20), 0.006, _black())
	for s: float in [-1.0, 1.0]: # the clasp
		var turn := Basis(Vector3.UP, s * deg_to_rad(20.0))
		k.box(turn * Vector3(0, 0.050, 0.158), Vector3(0.018, 0.050, 0.034), _steel(), false, turn, 0.003)
