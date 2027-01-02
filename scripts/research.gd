class_name Research
## The device room by the way out, and what they were making there: the lidar, the
## radar, and the ones that did not work. Same rules as Furniture, which calls this:
## wall pieces have their back at z = 0, and nothing may touch the global random
## generator.

const CRADLE := Vector3(0, 1.17, 0.36) ## where the lidar lies on its bench, lens to the wall
const EYEPIECE := Transform3D(Basis(Vector3(1, 0, 0), Vector3(0, 0.825, -0.565), Vector3(0, 0.565, 0.825)), Vector3(0.315, 0.995, 0.43)) ## where the eyepiece lies beside it, leaning back
const CONTACT := Vector3(-0.068, 1.128, 0.415) ## the hinge of the switch that somebody else added
const TELLTALE := Vector3(-0.150, 1.0975, 0.462) ## and its little lamp
const SPRUNG := -1.25 ## how far the switch falls over once nothing holds it
const DIAL := 0.047 ## radius of the radar's screen

static func build(kind: String, k: Kit, rng: RandomNumberGenerator, v: int) -> void:
	match kind:
		"dev_shelves": _shelves(k, rng)
		"dev_bench": _bench(k, rng, v)
		"dev_cases": _cases(k)
		"dev_cradle": _cradle(k)

static func _card() -> Material: return Looks.paint(Color(0.36, 0.34, 0.28), 0.9)
static func _olive() -> Material: return Looks.paint(Color(0.13, 0.14, 0.10), 0.6)
static func _brass() -> Material: return Looks.paint(Color(0.42, 0.30, 0.10), 0.35, 0.8)
static func _lens() -> Material: return Looks.paint(Color(0.02, 0.03, 0.05), 0.05)

## A steel bench on legs: a top, a shelf under it, and a board behind.
static func _table(k: Kit, wide: float, deep: float) -> void:
	k.box(Vector3(0, 0.90, deep / 2), Vector3(wide, 0.05, deep), Heavy.steel(), false, Basis(), 0.006)
	k.box(Vector3(0, 0.84, deep - 0.03), Vector3(wide - 0.04, 0.09, 0.03), Heavy.iron(), false, Basis(), 0.004)
	k.box(Vector3(0, 0.24, deep / 2), Vector3(wide - 0.1, 0.03, deep - 0.1), Heavy.iron(), false, Basis(), 0.0)
	for x: float in [-wide / 2 + 0.05, wide / 2 - 0.05]:
		for z: float in [0.05, deep - 0.05]:
			k.box(Vector3(x, 0.44, z), Vector3(0.05, 0.88, 0.05), Heavy.iron(), false, Basis(), 0.0)
	k.solid_box(Vector3(0, 0.46, deep / 2), Vector3(wide, 0.92, deep))

## Sheets of paper pinned up anyhow, some with a drawing.
static func _notes(k: Kit, at: Vector3, wide: float, tall: float, n: int, rng: RandomNumberGenerator) -> void:
	k.box(at, Vector3(wide, tall, 0.02), Looks.paint(Color(0.16, 0.12, 0.08), 0.9), false, Basis(), 0.0)
	for x: float in [-1.0, 1.0]:
		k.box(at + Vector3(x * wide / 2, 0, 0.004), Vector3(0.025, tall + 0.02, 0.03), Heavy.iron(), false, Basis(), 0.0)
	for i in n:
		var turn := Basis(Vector3.BACK, rng.randf_range(-0.12, 0.12))
		var p := at + Vector3((float(i) + 0.5) / n * (wide - 0.16) - (wide - 0.16) / 2, rng.randf_range(-0.2, 0.2) * tall, 0.013 + i * 0.0012)
		var s := Vector2(0.15, 0.21) if rng.randf() < 0.7 else Vector2(0.25, 0.18)
		k.box(p, Vector3(s.x, s.y, 0.001), _card(), false, turn, 0.0)
		var ink := Looks.paint(Color(0.05, 0.05, 0.06), 0.95)
		for line in 5:
			k.box(p + turn * Vector3(rng.randf_range(-0.02, 0.0), s.y * (0.36 - line * 0.09), 0.0012), Vector3(s.x * rng.randf_range(0.4, 0.75), 0.004, 0.0005), ink, false, turn, 0.0)
		if rng.randf() < 0.6:
			k.ring(p + turn * Vector3(0, -s.y * 0.26, 0.001), s.y * 0.14, 0.0015, ink, turn * Basis(Vector3.RIGHT, PI / 2), 14)

## One that did not work: a box with something staring out of it.
static func _prototype(k: Kit, at: Vector3, rng: RandomNumberGenerator) -> void:
	var face := Basis(Vector3.RIGHT, PI / 2)
	var w := rng.randf_range(0.16, 0.26)
	var h := rng.randf_range(0.12, 0.22)
	var skin: Material = [Heavy.steel(), _olive(), Heavy.iron()][rng.randi() % 3]
	match rng.randi() % 4:
		0: # lenses, one, two or four
			k.box(at + Vector3(0, h / 2, 0), Vector3(w, h, 0.24), skin)
			var n := rng.randi_range(1, 3)
			for i in n:
				var p := at + Vector3((i - (n - 1) / 2.0) * w / n, h * 0.55, 0.14)
				k.cyl(p, w / n * 0.38, 0.06, Heavy.iron(), false, face)
				k.cyl(p + Vector3(0, 0, 0.026), w / n * 0.28, 0.012, _lens(), false, face)
		1: # a dish on a stalk
			k.box(at + Vector3(0, 0.05, 0), Vector3(w, 0.10, 0.2), skin)
			k.pipe(at + Vector3(0, 0.1, 0), at + Vector3(0, 0.2, 0.02), 0.012, Heavy.steel())
			k.cyl(at + Vector3(0, 0.24, 0.05), 0.03, 0.05, _brass(), false, Basis(Vector3.RIGHT, PI / 2 - 0.3), 0.11, 18)
		2: # bare coils
			k.box(at + Vector3(0, 0.02, 0), Vector3(w + 0.06, 0.04, 0.24), Heavy.iron())
			for i in 3:
				k.cyl(at + Vector3((i - 1) * w * 0.36, 0.11, 0), 0.032, 0.13, _brass(), false, Basis(), -1.0, 12)
			k.box(at + Vector3(0, 0.05, 0.09), Vector3(w * 0.8, 0.02, 0.05), Looks.paint(Color(0.05, 0.12, 0.07), 0.5), false, Basis(), 0.0)
		3: # still in its box
			k.box(at + Vector3(0, h / 2, 0), Vector3(w, h, 0.26), _card(), false, Basis(), 0.004)
			k.box(at + Vector3(0, h / 2, 0), Vector3(w * 0.25, h + 0.004, 0.264), Looks.paint(Color(0.24, 0.2, 0.13), 0.85), false, Basis(), 0.0)

static func _shelves(k: Kit, rng: RandomNumberGenerator) -> void:
	for x: float in [-1.35, 0.0, 1.35]:
		for z: float in [0.04, 0.44]:
			k.box(Vector3(x, 1.1, z), Vector3(0.05, 2.2, 0.05), Heavy.iron(), false, Basis(), 0.0)
	for i in 4:
		var y: float = [0.14, 0.72, 1.22, 1.72][i]
		k.box(Vector3(0, y, 0.24), Vector3(2.74, 0.035, 0.44), Heavy.steel(), false, Basis(), 0.004)
		k.box(Vector3(0, y + 0.03, 0.455), Vector3(2.7, 0.045, 0.008), Heavy.iron(), false, Basis(), 0.0)
		var x := -1.12
		while x < 1.2:
			if rng.randf() < 0.82:
				_prototype(k, Vector3(x, y + 0.02, 0.24), rng)
				k.box(Vector3(x, y + 0.03, 0.461), Vector3(0.09, 0.03, 0.002), _card(), false, Basis(), 0.0) # its number
			x += rng.randf_range(0.36, 0.46)
	k.box(Vector3(0, 2.18, 0.24), Vector3(2.74, 0.03, 0.44), Heavy.steel(), false, Basis(), 0.004)
	k.box(Vector3(-0.7, 2.29, 0.24), Vector3(0.6, 0.18, 0.36), _olive())
	k.box(Vector3(0.5, 2.26, 0.22), Vector3(0.42, 0.12, 0.3), _card(), false, Basis(Vector3.UP, 0.15), 0.004)
	k.solid_box(Vector3(0, 1.15, 0.24), Vector3(2.76, 2.3, 0.46))

static func _bench(k: Kit, rng: RandomNumberGenerator, v: int) -> void:
	_table(k, 2.7, 0.62)
	_notes(k, Vector3(-0.35 if v == 0 else 0.4, 1.62, 0.02), 1.5, 0.66, 7, rng)
	var face := Basis(Vector3.RIGHT, PI / 2)
	if v == 0: # one of them in pieces on a mat
		k.box(Vector3(-0.1, 0.928, 0.36), Vector3(0.8, 0.006, 0.44), Looks.paint(Color(0.05, 0.10, 0.08), 0.9), false, Basis(), 0.0)
		k.box(Vector3(-0.2, 0.985, 0.33), Vector3(0.11, 0.10, 0.24), Heavy.steel(), false, Basis(Vector3.UP, 0.5))
		k.cyl(Vector3(0.06, 0.95, 0.40), 0.036, 0.04, Heavy.iron(), false, Basis(), -1.0, 20)
		k.cyl(Vector3(0.18, 0.94, 0.30), 0.028, 0.014, _lens(), false, Basis(), -1.0, 20)
		for i in 9:
			k.cyl(Vector3(rng.randf_range(-0.05, 0.25), 0.935, rng.randf_range(0.2, 0.55)), 0.006, 0.008, _brass(), false, Basis(), -1.0, 6)
		k.pipe(Vector3(-0.42, 0.94, 0.5), Vector3(-0.28, 0.94, 0.53), 0.008, Looks.paint(Color(0.4, 0.05, 0.03), 0.6)) # a screwdriver
		k.pipe(Vector3(-0.28, 0.94, 0.53), Vector3(-0.17, 0.94, 0.555), 0.003, Heavy.steel())
		# A vice
		k.box(Vector3(0.95, 0.97, 0.42), Vector3(0.16, 0.10, 0.22), Heavy.iron())
		k.box(Vector3(0.95, 1.06, 0.36), Vector3(0.18, 0.09, 0.05), Heavy.steel())
		k.box(Vector3(0.95, 1.06, 0.47), Vector3(0.18, 0.09, 0.05), Heavy.steel())
		k.pipe(Vector3(0.95, 0.98, 0.52), Vector3(0.95, 0.98, 0.60), 0.012, Heavy.steel())
	else: # and one being tested
		k.box(Vector3(-0.75, 1.09, 0.26), Vector3(0.46, 0.33, 0.40), _olive())
		k.screen(Vector3(-0.83, 1.12, 0.462), Vector2(0.24, 0.19), Looks.dead_glass())
		for i in 6:
			k.cyl(Vector3(-0.60 + (i % 2) * 0.05, 1.18 - (i / 2) * 0.07, 0.465), 0.015, 0.02, Heavy.iron(), false, face)
		k.cyl(Vector3(0.05, 0.99, 0.32), 0.07, 0.13, _brass(), false, Basis(), -1.0, 20)
		k.pipe(Vector3(-0.52, 1.0, 0.45), Vector3(-0.02, 0.95, 0.40), 0.006, Looks.paint(Color(0.35, 0.04, 0.03), 0.6))
		k.pipe(Vector3(-0.52, 0.96, 0.45), Vector3(0.02, 0.94, 0.42), 0.006, Heavy.iron())
		k.box(Vector3(0.62, 0.95, 0.36), Vector3(0.24, 0.05, 0.31), _card(), false, Basis(Vector3.UP, -0.2), 0.0)
		k.box(Vector3(0.64, 0.985, 0.35), Vector3(0.23, 0.02, 0.30), _card(), false, Basis(Vector3.UP, 0.1), 0.0)
		k.cyl(Vector3(1.05, 0.975, 0.4), 0.036, 0.10, Heavy.steel(), false, Basis(), -1.0, 16) # a mug
	k.box(Vector3(0.6, 0.40, 0.3), Vector3(0.5, 0.28, 0.36), _olive())
	k.box(Vector3(-0.5, 0.36, 0.3), Vector3(0.4, 0.2, 0.36), _card(), false, Basis(), 0.004)
	# A work lamp on an arm. It died with the rest.
	k.pipe(Vector3(-1.2, 0.92, 0.12), Vector3(-1.05, 1.32, 0.16), 0.010, Heavy.steel())
	k.pipe(Vector3(-1.05, 1.32, 0.16), Vector3(-0.80 if v == 0 else -1.15, 1.42, 0.38), 0.010, Heavy.steel())
	k.cyl(Vector3(-0.78 if v == 0 else -1.16, 1.39, 0.40), 0.07, 0.10, Heavy.iron(), false, Basis(Vector3.RIGHT, 0.3), 0.03, 16)

## Transit cases, stacked where there was room.
static func _cases(k: Kit) -> void:
	for c: Array in [[Vector3(-0.72, 0.29, 0.30), Vector3(1.0, 0.56, 0.52), 0.0], [Vector3(-0.68, 0.80, 0.28), Vector3(0.86, 0.42, 0.46), 0.05], [Vector3(-0.78, 1.16, 0.27), Vector3(0.56, 0.26, 0.40), -0.10], [Vector3(0.42, 0.37, 0.30), Vector3(0.92, 0.72, 0.52), -0.03], [Vector3(0.36, 0.89, 0.28), Vector3(0.70, 0.30, 0.42), 0.08]]:
		var turn := Basis(Vector3.UP, c[2])
		var s: Vector3 = c[1]
		k.box(c[0], s, _olive(), false, turn, 0.02)
		k.box(c[0] + Vector3(0, s.y * 0.2, 0), s * Vector3(1.0, 0, 1.0) + Vector3(0.008, 0.02, 0.008), Heavy.iron(), false, turn, 0.0)
		for x: float in [-0.3, 0.3]: # catches
			k.box(c[0] + turn * Vector3(x * s.x, s.y * 0.17, s.z / 2 + 0.008), Vector3(0.05, 0.08, 0.02), Heavy.steel(), false, turn, 0.003)
		k.box(c[0] + turn * Vector3(0, -s.y * 0.1, s.z / 2 + 0.01), Vector3(0.16, 0.025, 0.025), Heavy.iron(), false, turn, 0.004)
		k.text(c[0] + turn * Vector3(0, -s.y * 0.32, s.z / 2 + 0.003), "FRAGILE - SITE 9", 0.05, Looks.paint(Color(0.55, 0.54, 0.48), 0.95), turn)
	k.solid_box(Vector3(-0.72, 0.65, 0.30), Vector3(1.02, 1.3, 0.54))
	k.solid_box(Vector3(0.42, 0.52, 0.30), Vector3(0.94, 1.04, 0.54))

## The bench at the end, with a charging cradle for the only one that worked.
static func _cradle(k: Kit) -> void:
	_table(k, 1.8, 0.62)
	var c := CRADLE
	var rubber := Looks.paint(Color(0.03, 0.03, 0.032), 0.95)
	k.box(Vector3(c.x, 0.945, c.z), Vector3(0.34, 0.045, 0.42), Heavy.iron(), false, Basis(), 0.01)
	for z: float in [-0.10, 0.108]: # two forks, with the grip hanging between
		for x: float in [-0.072, 0.072]:
			k.box(Vector3(c.x + x, 1.055, c.z + z), Vector3(0.022, 0.20, 0.03), Heavy.steel(), false, Basis(), 0.004)
			k.box(Vector3(c.x + x * 0.89, c.y - 0.02, c.z + z), Vector3(0.012, 0.07, 0.034), rubber, false, Basis(), 0.0)
		k.box(Vector3(c.x, c.y - 0.066, c.z + z), Vector3(0.15, 0.022, 0.03), Heavy.steel(), false, Basis(), 0.004)
	k.box(Vector3(c.x + 0.125, 0.985, c.z + 0.14), Vector3(0.05, 0.04, 0.07), rubber) # its charger
	k.box(Vector3(c.x + 0.125, 1.006, c.z + 0.155), Vector3(0.012, 0.006, 0.012), Looks.paint(Color(0.2, 0.25, 0.1), 0.4), false, Basis(), 0.0)
	k.pipe(Vector3(c.x + 0.16, 0.98, c.z), Vector3(0.45, 0.94, 0.10), 0.009, rubber)
	k.pipe(Vector3(0.45, 0.94, 0.10), Vector3(0.45, 1.40, 0.05), 0.009, rubber)
	k.box(Vector3(0.45, 1.50, 0.05), Vector3(0.24, 0.32, 0.09), Heavy.steel())
	k.cyl(Vector3(0.45, 1.56, 0.10), 0.045, 0.02, _card(), false, Basis(Vector3.RIGHT, PI / 2), -1.0, 18)
	k.box(Vector3(0.45, 1.565, 0.112), Vector3(0.004, 0.035, 0.002), rubber, false, Basis(Vector3.BACK, 0.5), 0.0)
	# A tray of foam cut to shape, for the eyepiece
	var foam := Looks.paint(Color(0.30, 0.31, 0.31), 0.95)
	var e := EYEPIECE.origin
	k.box(Vector3(e.x, 0.931, e.z), Vector3(0.23, 0.012, 0.17), Heavy.steel(), false, Basis(), 0.003)
	k.box(Vector3(e.x, 0.944, e.z), Vector3(0.21, 0.016, 0.15), foam, false, Basis(), 0.004)
	k.box(Vector3(e.x, 0.966, e.z - 0.038), Vector3(0.12, 0.046, 0.03), foam, false, Basis(Vector3.RIGHT, -0.6), 0.004)
	_tampered(k)
	for i in 3: # places for the others, all empty
		var x := -0.66 + i * 0.19
		k.box(Vector3(x, 0.95, 0.24), Vector3(0.13, 0.05, 0.24), Heavy.iron())
		k.box(Vector3(x, 0.978, 0.24), Vector3(0.07, 0.01, 0.17), rubber, false, Basis(), 0.0)
	k.box(Vector3(-0.35, 1.52, 0.03), Vector3(0.72, 0.42, 0.03), Heavy.iron(), false, Basis(), 0.004)
	k.text(Vector3(-0.35, 1.61, 0.047), "OPTICAL RANGING", 0.062, Looks.paint(Color(0.55, 0.54, 0.48), 0.95))
	k.text(Vector3(-0.35, 1.47, 0.047), "SIGN OUT EVERY UNIT", 0.042, Looks.paint(Color(0.55, 0.54, 0.48), 0.95))
	k.box(Vector3(0.66, 0.935, 0.38), Vector3(0.22, 0.02, 0.30), _card(), false, Basis(Vector3.UP, -0.25), 0.0) # the book to sign

## What does not belong there: a cheap box clamped to the cradle, with a switch that
## the lidar holds shut, and wires twisted together by hand that go into the wall.
static func _tampered(k: Kit) -> void:
	var z := CRADLE.z
	var plastic := Looks.paint(Color(0.46, 0.43, 0.35), 0.85)
	var tape := Looks.paint(Color(0.05, 0.13, 0.26), 0.85)
	var solder := Looks.paint(Color(0.40, 0.41, 0.42), 0.4, 0.85)
	var copper := Looks.paint(Color(0.62, 0.28, 0.12), 0.35, 0.8)
	var yellow := Looks.paint(Color(0.62, 0.46, 0.06), 0.7)
	var white := Looks.paint(Color(0.55, 0.55, 0.52), 0.7)
	var red := Looks.paint(Color(0.45, 0.05, 0.03), 0.7)
	var askew := Basis(Vector3.UP, 0.16) * Basis(Vector3.BACK, 0.07)
	k.box(Vector3(-0.135, 1.060, z + 0.095), Vector3(0.072, 0.048, 0.100), plastic, false, askew, 0.005)
	k.box(Vector3(-0.135, 1.060, z + 0.075), Vector3(0.075, 0.051, 0.022), tape, false, askew, 0.002)
	k.box(Vector3(-0.182, 1.058, z + 0.100), Vector3(0.018, 0.046, 0.028), Looks.paint(Color(0.05, 0.05, 0.055), 0.6), false, askew, 0.003) # a battery
	k.box(Vector3(-0.182, 1.078, z + 0.100), Vector3(0.019, 0.014, 0.029), copper, false, askew, 0.002)
	k.cyl(Vector3(TELLTALE.x, TELLTALE.y - 0.008, TELLTALE.z), 0.006, 0.012, Heavy.iron(), false, Basis(), -1.0, 10)
	for y: float in [1.044, 1.074]: # hose clamps, round the leg of the cradle
		k.ring(Vector3(-0.074, y, z + 0.108), 0.021, 0.0035, solder, Basis(Vector3.BACK, 0.10), 18)
		k.box(Vector3(-0.094, y, z + 0.124), Vector3(0.014, 0.011, 0.016), solder, false, Basis(), 0.002)
	# The switch: an arm, a hinge, and a strip that would stand where the lidar is
	k.box(Vector3(-0.092, 1.105, z + 0.062), Vector3(0.010, 0.055, 0.012), solder, false, Basis(Vector3.BACK, -0.75), 0.001)
	k.cyl(CONTACT, 0.005, 0.026, solder, false, Basis(Vector3.RIGHT, PI / 2), -1.0, 10)
	_strip(k, Transform3D(Basis(Vector3.BACK, SPRUNG), CONTACT))
	# Wires, over the bench and up to a plate prised off the wall
	_wire(k, [Vector3(-0.140, 1.050, z + 0.05), Vector3(-0.165, 1.020, z - 0.01), Vector3(-0.186, 0.935, z - 0.06), Vector3(-0.196, 0.932, 0.14), Vector3(-0.180, 0.950, 0.05), Vector3(-0.190, 1.06, 0.022), Vector3(-0.170, 1.135, 0.012)], 0.0036, yellow)
	_wire(k, [Vector3(-0.128, 1.045, z + 0.05), Vector3(-0.150, 1.035, z - 0.03), Vector3(-0.200, 0.935, z - 0.03), Vector3(-0.182, 0.933, 0.18), Vector3(-0.196, 0.945, 0.04), Vector3(-0.160, 1.05, 0.026), Vector3(-0.160, 1.135, 0.012)], 0.0036, white)
	_wire(k, [Vector3(-0.092, 1.10, z + 0.055), Vector3(-0.118, 1.115, z + 0.04), Vector3(-0.140, 1.085, z + 0.075)], 0.0026, red)
	_wire(k, [Vector3(-0.115, 1.042, z + 0.145), Vector3(-0.105, 0.985, z + 0.165), Vector3(-0.02, 0.973, z + 0.170), Vector3(0.07, 0.975, z + 0.155), Vector3(0.115, 0.99, z + 0.165)], 0.0032, red) # it runs off their own charger
	for joint: Vector3 in [Vector3(-0.194, 0.937, 0.20), Vector3(-0.187, 0.938, 0.165)]:
		k.ball(joint, Vector3(0.009, 0.008, 0.019), tape, 8)
	for i in 3: # bare ends
		k.pipe(Vector3(-0.191 + i * 0.003, 0.944, 0.183), Vector3(-0.200 + i * 0.008, 0.958, 0.176), 0.0010, copper)
	k.box(Vector3(-0.165, 1.150, 0.004), Vector3(0.090, 0.120, 0.008), Looks.paint(Color(0.012, 0.012, 0.014), 0.95), false, Basis(), 0.0)
	for x: float in [-0.047, 0.047]:
		k.box(Vector3(-0.165 + x, 1.150, 0.006), Vector3(0.008, 0.130, 0.014), Heavy.iron(), false, Basis(), 0.002)
	for y: float in [-0.063, 0.063]:
		k.box(Vector3(-0.165, 1.150 + y, 0.006), Vector3(0.102, 0.008, 0.014), Heavy.iron(), false, Basis(), 0.002)
	k.box(Vector3(-0.098, 1.120, 0.022), Vector3(0.100, 0.130, 0.004), Heavy.steel(), false, Basis(Vector3.UP, -0.22) * Basis(Vector3.BACK, -0.62), 0.001) # hanging by one screw
	k.cyl(Vector3(-0.119, 1.205, 0.020), 0.005, 0.020, solder, false, Basis(Vector3.RIGHT, PI / 2), -1.0, 8)

static func _wire(k: Kit, points: Array[Vector3], thick: float, mat: Material) -> void:
	for i in points.size() - 1:
		k.pipe(points[i], points[i + 1], thick, mat)
		k.ball(points[i + 1], Vector3.ONE * thick, mat, 8)

## A springy strip of metal, standing on its hinge.
static func _strip(k: Kit, x: Transform3D) -> void:
	var bright := Looks.paint(Color(0.62, 0.50, 0.26), 0.35, 0.85, true)
	k.box(x * Vector3(0, 0.026, 0), Vector3(0.0016, 0.052, 0.013), bright, false, x.basis, 0.0)
	k.box(x * Vector3(-0.003, 0.054, 0), Vector3(0.007, 0.006, 0.013), bright, false, x.basis, 0.001)

static func strip() -> ArrayMesh:
	var k := Kit.new()
	_strip(k, Transform3D())
	return k.mesh()

# --- What you hold ---

## What lets you see the dots: a pane for both eyes in a thin frame, and the board
## that draws on it. Seen from behind, as you wear it.
static func eyepiece() -> ArrayMesh:
	var k := Kit.new()
	var dark := Looks.paint(Color(0.055, 0.06, 0.065), 0.55, 0.0, true)
	var case := Looks.paint(Color(0.15, 0.16, 0.14), 0.6, 0.0, true)
	var steel := Looks.paint(Color(0.40, 0.41, 0.42), 0.4, 0.85, true)
	var rubber := Looks.paint(Color(0.03, 0.03, 0.032), 0.95)
	var green := Looks.paint(Color(0.03, 0.16, 0.08), 0.5, 0.0, true)
	var gold := Looks.paint(Color(0.62, 0.45, 0.14), 0.35, 0.85, true)
	k.box(Vector3(0, 0.038, 0), Vector3(0.172, 0.010, 0.018), case, false, Basis(), 0.003) # the brow
	k.box(Vector3(0, 0.0445, 0.002), Vector3(0.110, 0.004, 0.012), steel, false, Basis(), 0.001)
	k.box(Vector3(0, 0.036, 0.014), Vector3(0.150, 0.010, 0.012), rubber, false, Basis(), 0.004) # soft, against the forehead
	for x: float in [-1.0, 1.0]:
		k.box(Vector3(x * 0.082, 0.004, 0), Vector3(0.008, 0.066, 0.014), case, false, Basis(), 0.003)
		k.box(Vector3(x * 0.047, -0.036, 0), Vector3(0.070, 0.006, 0.010), case, false, Basis(), 0.002)
		k.pipe(Vector3(x * 0.013, -0.035, 0), Vector3(x * 0.006, -0.018, 0.002), 0.003, steel) # over the nose
		k.ball(Vector3(x * 0.011, -0.024, 0.008), Vector3(0.0035, 0.008, 0.005), rubber, 8)
		k.box(Vector3(x * 0.088, 0.014, 0.016), Vector3(0.006, 0.020, 0.034), dark, false, Basis(), 0.002) # stubs of the arms
		for y: float in [0.034, -0.022]:
			k.cyl(Vector3(x * 0.082, y, 0.008), 0.0028, 0.003, steel, false, Basis(Vector3.RIGHT, PI / 2), -1.0, 6)
	k.pipe(Vector3(-0.006, -0.018, 0.002), Vector3(0.006, -0.018, 0.002), 0.003, steel)
	k.screen(Vector3(0, 0.001, -0.002), Vector2(0.158, 0.068), Looks.paint(Color(0.35, 0.75, 0.68, 0.11), 0.06))
	k.box(Vector3(0.044, 0.006, 0.0), Vector3(0.020, 0.016, 0.004), Looks.paint(Color(0.55, 0.85, 0.80, 0.16), 0.05), false, Basis(), 0.001) # a prism before one eye
	# The board, bare, on top at the left
	k.box(Vector3(-0.046, 0.054, 0.002), Vector3(0.066, 0.024, 0.0025), green, false, Basis(), 0.0)
	k.box(Vector3(-0.052, 0.055, 0.005), Vector3(0.016, 0.013, 0.004), dark, false, Basis(), 0.0005)
	k.box(Vector3(-0.030, 0.058, 0.0045), Vector3(0.009, 0.007, 0.003), dark, false, Basis(), 0.0005)
	for i in 6:
		k.box(Vector3(-0.0585 + i * 0.0026, 0.0465, 0.0045), Vector3(0.0012, 0.003, 0.002), gold, false, Basis(), 0.0)
		k.box(Vector3(-0.034 + i * 0.0028, 0.0490, 0.0040), Vector3(0.0014, 0.0024, 0.0016), gold if i % 2 else steel, false, Basis(), 0.0)
	for x: float in [-0.076, -0.016]:
		k.cyl(Vector3(x, 0.062, 0.004), 0.0022, 0.003, steel, false, Basis(Vector3.RIGHT, PI / 2), -1.0, 8)
	k.box(Vector3(-0.082, 0.052, 0.003), Vector3(0.010, 0.013, 0.010), dark, false, Basis(), 0.001) # a socket, and a cable cut short
	for at: Array in [[Vector3(-0.087, 0.052, 0.003), Vector3(-0.098, 0.046, 0.006)], [Vector3(-0.098, 0.046, 0.006), Vector3(-0.102, 0.028, 0.010)], [Vector3(-0.102, 0.028, 0.010), Vector3(-0.099, 0.008, 0.012)]]:
		k.pipe(at[0], at[1], 0.0032, rubber)
		k.ball(at[1], Vector3.ONE * 0.0032, rubber, 8)
	k.cyl(Vector3(-0.0985, 0.002, 0.0125), 0.0050, 0.014, steel, false, Basis(), -1.0, 10)
	return k.mesh()

## The lidar itself: a grip, a lens, and a little screen to see it by.
static func lidar() -> ArrayMesh:
	var k := Kit.new()
	var dark := Looks.paint(Color(0.055, 0.06, 0.065), 0.55, 0.0, true)
	var case := Looks.paint(Color(0.15, 0.16, 0.14), 0.6, 0.0, true)
	var yellow := Looks.paint(Color(0.42, 0.31, 0.05), 0.55, 0.0, true)
	var steel := Looks.paint(Color(0.40, 0.41, 0.42), 0.4, 0.85, true)
	var face := Basis(Vector3.RIGHT, PI / 2)
	k.box(Vector3.ZERO, Vector3(0.11, 0.10, 0.24), case, false, Basis(), 0.010)
	k.box(Vector3(0, 0.0, -0.085), Vector3(0.118, 0.106, 0.018), yellow, false, Basis(), 0.004)
	for z in 6: # cooling fins: it runs hot
		k.box(Vector3(0, 0.058, -0.055 + z * 0.021), Vector3(0.086, 0.022, 0.007), steel, false, Basis(), 0.002)
	for x: float in [-0.046, 0.046]:
		k.box(Vector3(x, 0.0, 0.118), Vector3(0.012, 0.096, 0.016), dark, false, Basis(), 0.004) # guards beside the screen
		for y: float in [-0.041, 0.041]:
			k.cyl(Vector3(x, y, 0.127), 0.0042, 0.004, steel, false, face, -1.0, 6)
		k.pipe(Vector3(x, 0.036, -0.10), Vector3(x, 0.036, -0.215), 0.005, steel) # a cage round the lens
		k.pipe(Vector3(x, -0.036, -0.10), Vector3(x, -0.036, -0.215), 0.005, steel)
		k.pipe(Vector3(x, -0.036, -0.213), Vector3(x, 0.036, -0.213), 0.005, steel)
	for y: float in [-0.036, 0.036]:
		k.pipe(Vector3(-0.046, y, -0.213), Vector3(0.046, y, -0.213), 0.005, steel)
	k.cyl(Vector3(0, 0, -0.15), 0.036, 0.08, steel, false, face, -1.0, 24)
	k.ring(Vector3(0, 0, -0.19), 0.036, 0.007, dark, face)
	k.cyl(Vector3(0, 0, -0.188), 0.028, 0.006, Looks.glow(Color(0.75, 0.85, 1.0)), false, face, -1.0, 20)
	k.box(Vector3(0, -0.12, 0.05), Vector3(0.042, 0.17, 0.06), dark, false, Basis(Vector3.RIGHT, 0.25), 0.010)
	k.box(Vector3(0, -0.11, 0.05), Vector3(0.047, 0.05, 0.066), Looks.paint(Color(0.24, 0.23, 0.20), 0.85, 0.0, true), false, Basis(Vector3.RIGHT, 0.25), 0.012) # tape
	k.pipe(Vector3(-0.05, 0.02, -0.09), Vector3(-0.066, -0.03, 0.0), 0.005, dark) # a cable that has been mended
	k.pipe(Vector3(-0.066, -0.03, 0.0), Vector3(-0.05, -0.04, 0.09), 0.005, dark)
	k.cyl(Vector3(0.066, 0.0, 0.03), 0.020, 0.025, steel, false, Basis(Vector3.BACK, PI / 2), -1.0, 12)
	k.box(Vector3(0.083, -0.018, 0.03), Vector3(0.008, 0.055, 0.014), steel, false, Basis(), 0.003) # the crank
	k.cyl(Vector3(0.100, -0.04, 0.03), 0.009, 0.03, dark, false, Basis(Vector3.BACK, PI / 2))
	k.screen(Vector3(0, 0.012, 0.1215), Vector2(0.074, 0.050), Looks.crt(Color(0.25, 0.6, 0.45), 3.0))
	k.box(Vector3(0.030, -0.034, 0.121), Vector3(0.008, 0.008, 0.004), Looks.glow(Color(1.0, 0.25, 0.1)), false, Basis(), 0.0)
	return k.mesh()

## The radar: a tube set in a cast case, with a turning aerial (see `sweep`).
static func radar() -> ArrayMesh:
	var k := Kit.new()
	var dark := Looks.paint(Color(0.055, 0.06, 0.065), 0.55, 0.0, true)
	var case := Looks.paint(Color(0.16, 0.155, 0.13), 0.6, 0.0, true)
	var steel := Looks.paint(Color(0.40, 0.41, 0.42), 0.4, 0.85, true)
	var red := Looks.paint(Color(0.32, 0.05, 0.03), 0.6, 0.0, true)
	var face := Basis(Vector3.RIGHT, PI / 2)
	k.box(Vector3(0, 0, -0.035), Vector3(0.15, 0.145, 0.075), case, false, Basis(), 0.012)
	k.cyl(Vector3(0, 0.008, -0.075), 0.055, 0.05, case, false, face, 0.035, 20)
	k.ring(Vector3(0, 0.008, 0.004), DIAL + 0.007, 0.007, steel, face, 32)
	k.cyl(Vector3(0, 0.008, 0.0), DIAL, 0.006, Looks.paint(Color(0.018, 0.008, 0.007), 0.25, 0.0, true), false, face, -1.0, 32)
	for x: float in [-0.064, 0.064]:
		for y: float in [-0.061, 0.061]:
			k.cyl(Vector3(x, y, 0.004), 0.0055, 0.006, steel, false, face, -1.0, 6)
	for i in 3:
		k.cyl(Vector3(-0.036 + i * 0.036, -0.059, 0.006), 0.007, 0.012, [red, dark, dark][i], false, face, -1.0, 12)
	k.box(Vector3(0, 0.088, -0.035), Vector3(0.05, 0.03, 0.05), dark, false, Basis(), 0.006) # the aerial turns on this
	k.box(Vector3(0.082, 0.02, -0.035), Vector3(0.018, 0.08, 0.05), dark, false, Basis(), 0.005)
	k.pipe(Vector3(0.088, -0.02, -0.02), Vector3(0.06, -0.10, -0.02), 0.005, dark)
	k.box(Vector3(0, -0.14, -0.03), Vector3(0.042, 0.15, 0.052), dark, false, Basis(Vector3.RIGHT, 0.12), 0.010)
	k.box(Vector3(0, -0.13, -0.03), Vector3(0.047, 0.05, 0.057), Looks.paint(Color(0.24, 0.23, 0.20), 0.85, 0.0, true), false, Basis(Vector3.RIGHT, 0.12), 0.012)
	return k.mesh()

static func aerial() -> ArrayMesh:
	var k := Kit.new()
	var steel := Looks.paint(Color(0.40, 0.41, 0.42), 0.4, 0.85, true)
	k.pipe(Vector3.ZERO, Vector3(0, 0.035, 0), 0.005, steel)
	k.box(Vector3(0, 0.045, 0), Vector3(0.12, 0.024, 0.008), steel, false, Basis(), 0.003)
	for x: float in [-0.058, 0.058]:
		k.box(Vector3(x, 0.045, 0.006), Vector3(0.008, 0.03, 0.02), steel, false, Basis(), 0.002)
	return k.mesh()

## Rings and a cross on the tube, faint.
static func dial() -> ArrayMesh:
	var k := Kit.new()
	var line := Looks.glow(Color(0.20, 0.03, 0.02))
	for i in 3:
		k.ring(Vector3.ZERO, DIAL * (i + 1) / 3.2, 0.0007, line, Basis(Vector3.RIGHT, PI / 2), 32)
	k.box(Vector3.ZERO, Vector3(DIAL * 1.9, 0.0008, 0.0004), line, false, Basis(), 0.0)
	k.box(Vector3.ZERO, Vector3(0.0008, DIAL * 1.9, 0.0004), line, false, Basis(), 0.0)
	return k.mesh()

## The hand of the sweep, from the middle up.
static func sweep() -> ArrayMesh:
	var k := Kit.new()
	k.box(Vector3(0, DIAL * 0.46, 0), Vector3(0.0022, DIAL * 0.92, 0.0004), Looks.glow(Color(1.0, 0.22, 0.12)), false, Basis(), 0.0)
	for i in 5: # what it leaves behind
		k.box(Basis(Vector3.BACK, 0.09 * (i + 1)) * Vector3(0, DIAL * 0.46, 0), Vector3(0.003, DIAL * 0.92, 0.0003), Looks.glow(Color(0.34, 0.06, 0.035) * (1.0 - i * 0.18)), false, Basis(Vector3.BACK, 0.09 * (i + 1)), 0.0)
	return k.mesh()

## Glove, cuff, sleeve and skin of each of the eight thieves, as in make_thieves.py.
const HANDS := [
	[Color(0.050, 0.046, 0.046), Color(0.030, 0.030, 0.033), Color(0.040, 0.040, 0.044), Color(0.36, 0.25, 0.20)],
	[Color(0.060, 0.050, 0.042), Color(0.085, 0.085, 0.090), Color(0.110, 0.110, 0.115), Color(0.43, 0.31, 0.24)],
	[Color(0.044, 0.045, 0.050), Color(0.060, 0.068, 0.055), Color(0.088, 0.100, 0.080), Color(0.28, 0.18, 0.125)],
	[Color(0.070, 0.045, 0.080), Color(0.050, 0.045, 0.060), Color(0.105, 0.062, 0.150), Color(0.47, 0.35, 0.29)],
	[Color(0.050, 0.046, 0.046), Color(0.110, 0.016, 0.020), Color(0.170, 0.022, 0.028), Color(0.47, 0.35, 0.29)],
	[Color(0.044, 0.045, 0.050), Color(0.250, 0.092, 0.022), Color(0.290, 0.110, 0.028), Color(0.43, 0.31, 0.24)],
	[Color(0.060, 0.050, 0.042), Color(0.120, 0.220, 0.025), Color(0.170, 0.310, 0.035), Color(0.28, 0.18, 0.125)],
	[Color(0.070, 0.045, 0.080), Color(0.200, 0.062, 0.010), Color(0.520, 0.165, 0.016), Color(0.36, 0.25, 0.20)]]

## A fingerless glove closed round a grip that stands at the origin, and the sleeve
## behind. `number` is the player's, from 1. With `pinch` it is finger and thumb on
## the right edge of something thin instead.
## `part` is HAND or ARM if the two have to bend at the wrist.
enum { WHOLE, HAND, ARM }
const WRISTS: Array[Vector3] = [Vector3(0.050, -0.055, 0.062), Vector3(0.094, -0.098, 0.052)] ## closed, and pinching
const ELBOWS: Array[Vector3] = [Vector3(0.150, -0.270, 0.330), Vector3(0.200, -0.290, 0.320)]

static func glove(number := 1, pinch := false, part := WHOLE) -> ArrayMesh:
	var k := Kit.new()
	var look: Array = HANDS[posmod(number - 1, HANDS.size())]
	var hide := Looks.paint(look[0], 0.9, 0.0, true)
	var worn := Looks.paint(look[1], 0.92, 0.0, true)
	var cloth := Looks.paint(look[2], 0.95 if number not in [4, 8] else 0.5, 0.0, true)
	var skin := Looks.paint(look[3], 0.92, 0.0, true)
	var fingers := []
	for i in 4:
		var y := 0.036 - i * 0.024
		fingers.append([Vector3(0.046, y, -0.018), Vector3(0.028, y - 0.002, -0.046), Vector3(-0.014, y - 0.004, -0.050), Vector3(-0.035, y - 0.004, -0.024)])
	var thumb := [Vector3(0.040, 0.012, 0.040), Vector3(0.012, 0.036, 0.048), Vector3(-0.024, 0.044, 0.030)]
	var wrist := WRISTS[int(pinch)]
	var elbow := ELBOWS[int(pinch)]
	if part == ARM:
		k.ball(wrist, Vector3.ONE * 0.039, worn, 12)
		_sleeve(k, wrist, elbow, worn, cloth)
		return k.mesh()
	if pinch:
		fingers = [
			[Vector3(0.066, -0.004, -0.016), Vector3(0.046, 0.016, -0.036), Vector3(0.016, 0.012, -0.030), Vector3(-0.004, 0.004, -0.016)],
			[Vector3(0.070, -0.026, -0.018), Vector3(0.046, -0.010, -0.042), Vector3(0.016, -0.012, -0.034), Vector3(-0.002, -0.016, -0.017)],
			[Vector3(0.072, -0.048, -0.014), Vector3(0.046, -0.036, -0.036), Vector3(0.024, -0.042, -0.024), Vector3(0.028, -0.050, -0.004)],
			[Vector3(0.072, -0.068, -0.006), Vector3(0.050, -0.060, -0.026), Vector3(0.032, -0.064, -0.014), Vector3(0.038, -0.070, 0.004)]]
		thumb = [Vector3(0.062, -0.040, 0.034), Vector3(0.030, -0.022, 0.030), Vector3(0.0, -0.004, 0.017)]
		k.ball(Vector3(0.076, -0.040, 0.008), Vector3(0.024, 0.044, 0.034), hide)
		k.ball(Vector3(0.076, -0.058, 0.024), Vector3(0.026, 0.036, 0.030), hide)
	else:
		k.ball(Vector3(0.038, 0.0, 0.012), Vector3(0.024, 0.050, 0.044), hide)
		k.ball(Vector3(0.036, -0.03, 0.030), Vector3(0.026, 0.036, 0.034), hide)
	for joints: Array in fingers:
		for j in 3:
			k.pipe(joints[j], joints[j + 1], 0.0118 - j * 0.0012, hide if j == 0 else skin)
			k.ball(joints[j], Vector3.ONE * (0.0128 - j * 0.0011), hide if j < 2 else skin, 8)
		k.pipe(joints[1], joints[1].lerp(joints[2], 0.3), 0.0122, hide) # cut off here
		k.ball(joints[3], Vector3.ONE * 0.0092, skin, 8)
	for j in 2:
		k.pipe(thumb[j], thumb[j + 1], 0.0135 - j * 0.0018, hide if j == 0 else skin)
		k.ball(thumb[j + 1], Vector3.ONE * (0.0130 - j * 0.0014), hide if j == 0 else skin, 8)
	k.pipe(Vector3(0.040, -0.025, 0.032) if not pinch else Vector3(0.078, -0.056, 0.022), wrist, 0.031, hide)
	if part == WHOLE:
		_sleeve(k, wrist, elbow, worn, cloth)
	return k.mesh()

## From an elbow up to the shoulder: a metre of it along -z, to be made as long as it is.
static func upper_arm(number := 1) -> ArrayMesh:
	var k := Kit.new()
	var cloth := Looks.paint(HANDS[posmod(number - 1, HANDS.size())][2], 0.95 if number not in [4, 8] else 0.5, 0.0, true)
	for i in 6:
		k.pipe(Vector3(0, 0, -i / 6.0), Vector3(0, 0, -(i + 1) / 6.0), 0.050 + i * 0.002, cloth)
	return k.mesh()

static func _sleeve(k: Kit, wrist: Vector3, elbow: Vector3, worn: Material, cloth: Material) -> void:
	k.pipe(wrist, wrist.lerp(elbow, 0.16), 0.040, worn) # the cuff
	for i in 7: # a sleeve too long for them, pushed up in folds
		var at := wrist.lerp(elbow, 0.12 + 0.145 * i)
		k.pipe(at, wrist.lerp(elbow, 0.12 + 0.145 * (i + 1)), 0.045, cloth)
		k.ball(at + Vector3(0.004 * (i % 2), 0, 0), Vector3(0.053, 0.053, 0.053) * (1.0 + 0.05 * (i % 3)), cloth, 12)

# --- What locks, somewhere else, when you take it ---

## A bare wall, and on it the housing of the exit's release: a lever behind a shutter.
static func release(k: Kit) -> void:
	k.box(Vector3(0, 0, -0.15), Vector3(7, 4, 0.3), Heavy.concrete(), false, Basis(), 0.0)
	var x := 0.46
	k.box(Vector3(x, -0.02, 0.03), Vector3(0.72, 0.92, 0.06), Heavy.iron(), false, Basis(), 0.01)
	for s: float in [-0.35, 0.35]: # the rails it runs in
		k.box(Vector3(x + s, -0.02, 0.13), Vector3(0.07, 0.92, 0.20), Heavy.steel(), false, Basis(), 0.01)
	k.box(Vector3(x, 0.49, 0.15), Vector3(0.80, 0.16, 0.28), Heavy.steel(), false, Basis(), 0.014) # and rolls up into
	k.box(Vector3(x, -0.49, 0.13), Vector3(0.80, 0.07, 0.22), Heavy.steel(), false, Basis(), 0.012)
	k.box(Vector3(x, 0.665, 0.11), Vector3(0.80, 0.17, 0.21), Heavy.iron(), false, Basis(), 0.012) # a lamp with a word on it
	k.box(Vector3(x, 0.665, 0.216), Vector3(0.74, 0.125, 0.008), Looks.paint(Color(0.012, 0.010, 0.010), 0.25), false, Basis(), 0.0)
	var red := Looks.paint(Color(0.38, 0.04, 0.025), 0.5)
	k.box(Vector3(x, -0.12, 0.085), Vector3(0.18, 0.42, 0.05), Heavy.steel(), false, Basis(), 0.008)
	k.box(Vector3(x, -0.12, 0.112), Vector3(0.045, 0.34, 0.006), Heavy.iron(), false, Basis(), 0.0)
	k.pipe(Vector3(x, -0.18, 0.10), Vector3(x, 0.03, 0.155), 0.016, Heavy.steel())
	k.box(Vector3(x, 0.05, 0.155), Vector3(0.17, 0.05, 0.05), red, false, Basis(), 0.014)
	k.text(Vector3(x, 0.24, 0.065), "EXIT RELEASE", 0.085, Looks.paint(Color(0.55, 0.54, 0.48), 0.95))
	for s: float in [-1.0, 1.0]: # the bolts come out of these
		for y: float in [0.20, -0.22]:
			k.box(Vector3(x + s * 0.52, y, 0.13), Vector3(0.15, 0.13, 0.20), Heavy.iron(), false, Basis(), 0.012)
	k.text(Vector3(-0.46, -0.72, 0.004), "EXIT LOCKDOWN  3", 0.12, Looks.paint(Color(0.46, 0.34, 0.07), 0.95))
	k.pipe(Vector3(-1.6, -0.95, 0.05), Vector3(1.8, -0.95, 0.05), 0.035, Heavy.steel())
	k.pipe(Vector3(-0.05, 0.0, 0.05), Vector3(0.10, 0.0, 0.05), 0.024, Heavy.steel())

## Hangs from its top edge, so that it can be drawn down.
static func shutter(k: Kit) -> void:
	for i in 9:
		k.box(Vector3(0, -0.05 - i * 0.094, 0), Vector3(0.63, 0.088, 0.028), Heavy.steel(), false, Basis(Vector3.RIGHT, 0.10), 0.010)
	k.box(Vector3(0, -0.835, 0.012), Vector3(0.63, 0.05, 0.05), Looks.paint(Color(0.45, 0.33, 0.05), 0.55), false, Basis(), 0.008)

## Points left.
static func bolt(k: Kit) -> void:
	k.cyl(Vector3(-0.05, 0, 0), 0.030, 0.22, Looks.paint(Color(0.40, 0.41, 0.42), 0.35, 0.85), false, Basis(Vector3.BACK, PI / 2), -1.0, 16)
	k.cyl(Vector3(-0.165, 0, 0), 0.030, 0.02, Looks.paint(Color(0.40, 0.41, 0.42), 0.35, 0.85), false, Basis(Vector3.BACK, PI / 2), 0.022, 16)

static func sign_words() -> ArrayMesh:
	var k := Kit.new()
	k.text(Vector3.ZERO, "LOCKDOWN", 0.115, Looks.glow(Color(1.0, 0.10, 0.05)))
	return k.mesh()
