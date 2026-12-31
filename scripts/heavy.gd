class_name Heavy
## The heavy plant, and the raw concrete it stands in: coolant tanks, the
## generator, ribs, trays and scars. Same rules as Furniture, which calls this:
## wall pieces have their back at z = 0, the rest stand on their origin, and
## nothing here may touch the global random generator.

## How far the wall pieces stick out. The entity can crawl over all of these.
const FLAT := {"rib": 0.38, "tray": 0.36, "unit": 0.40, "scar": 0.12, "slab": 0.16}

static func build(kind: String, k: Kit, rng: RandomNumberGenerator, v: int) -> void:
	match kind:
		"cryo":
			match v % 3:
				0: _tank(k)
				1: _tower(k)
				2: _manifold(k)
		"generator": _generator(k)
		"rib": _rib(k)
		"tray": _tray(k)
		"unit": _unit(k)
		"scar": _scar(k, rng)
		"slab": _slab(k)
		"lintel": _lintel(k)
		"lamp_down": _lamp_down(k)
		"lamp_gone": _lamp_gone(k)

# --- Materials: few, and shared, since each one costs a draw call per object ---

static var _mats := {}

static func raw(paint: Color, rust := 0.5, metal := 0.6, rough := 0.45, frost := 0.0) -> ShaderMaterial:
	var key := [paint, rust, metal, rough, frost]
	if not _mats.has(key):
		var m := ShaderMaterial.new()
		m.shader = load("res://shaders/raw.gdshader")
		m.set_shader_parameter("noise_tex", Looks.noise())
		m.set_shader_parameter("paint", paint)
		m.set_shader_parameter("rust", rust)
		m.set_shader_parameter("metal", metal)
		m.set_shader_parameter("rough", rough)
		m.set_shader_parameter("frost", frost)
		_mats[key] = m
	return _mats[key]

static func steel() -> Material: return raw(Color(0.23, 0.24, 0.25), 0.45, 0.65, 0.42)
static func iron() -> Material: return raw(Color(0.085, 0.088, 0.092), 0.35, 0.4, 0.55)
static func lagging() -> Material: return raw(Color(0.33, 0.34, 0.335), 0.30, 0.5, 0.40)
static func cold() -> Material: return raw(Color(0.20, 0.215, 0.23), 0.2, 0.5, 0.45, 1.0)

static func concrete() -> Material:
	if not _mats.has("concrete"):
		_mats["concrete"] = Looks.concrete(Color(0.36, 0.355, 0.34))
	return _mats["concrete"]

static func smear() -> Material:
	if not _mats.has("smear"):
		var m := ShaderMaterial.new()
		m.shader = load("res://shaders/smear.gdshader")
		m.set_shader_parameter("noise_tex", Looks.noise())
		_mats["smear"] = m
	return _mats["smear"]

static var _words := {}

static func _ink(ink: Color, worn: float) -> Material:
	var key := ["ink", ink, worn]
	if not _mats.has(key):
		var m := ShaderMaterial.new()
		m.shader = load("res://shaders/stencil.gdshader")
		m.set_shader_parameter("noise_tex", Looks.noise())
		m.set_shader_parameter("ink", ink)
		m.set_shader_parameter("worn", worn)
		_mats[key] = m
	return _mats[key]

static func _lettering(mesh: Mesh) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.mesh = mesh
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return m

## Small print, flat on a wall and facing +Z. `tall` is in metres.
static func words(text: String, tall: float, ink := Color(0.035, 0.035, 0.04), worn := 0.5) -> MeshInstance3D:
	var key := [text, tall, ink, worn]
	if not _words.has(key):
		var t := TextMesh.new()
		t.font = ThemeDB.fallback_font
		t.text = text
		t.font_size = 64
		t.pixel_size = tall / 46.0 # capitals are about 46 of the 64
		t.depth = 0.0
		t.material = _ink(ink, worn)
		_words[key] = t
	return _lettering(_words[key])

## Strokes of the big stencil on a grid 2 wide and 4 high, with its bridges.
const STROKES := {
	"A": [[0, 0, 0, 4], [2, 0, 2, 4], [0.5, 4, 1.5, 4], [0.5, 2, 1.5, 2]],
	"B": [[0, 0, 0, 4], [0.5, 4, 1.6, 4], [0.5, 2, 1.6, 2], [0.5, 0, 1.6, 0], [2, 0.4, 2, 1.6], [2, 2.4, 2, 3.6]],
	"C": [[0, 0, 0, 1.7], [0, 2.3, 0, 4], [0.5, 4, 2, 4], [0.5, 0, 2, 0]],
	"E": [[0, 0, 0, 4], [0.5, 4, 2, 4], [0.5, 2, 1.5, 2], [0.5, 0, 2, 0]], # no D: it reads as a nought
	"0": [[0, 0, 0, 1.7], [0, 2.3, 0, 4], [2, 0, 2, 1.7], [2, 2.3, 2, 4], [0.5, 4, 1.5, 4], [0.5, 0, 1.5, 0]],
	"1": [[1, 0, 1, 4], [0.4, 3.6, 0.6, 3.6]],
	"2": [[0, 4, 1.5, 4], [2, 2.4, 2, 4], [0.5, 2, 2, 2], [0, 0, 0, 2], [0.5, 0, 2, 0]],
	"3": [[0, 4, 1.5, 4], [2, 2.3, 2, 4], [0.5, 2, 1.5, 2], [2, 0, 2, 1.7], [0, 0, 1.5, 0]],
	"4": [[0, 2, 0, 4], [0.5, 2, 1.5, 2], [2, 0, 2, 4]],
	"5": [[0.5, 4, 2, 4], [0, 2, 0, 4], [0.5, 2, 1.5, 2], [2, 0, 2, 1.7], [0, 0, 1.5, 0]],
}

## Letters as tall as a child. Only the ones in STROKES.
static func big(text: String, tall: float, ink := Color(0.035, 0.035, 0.04), worn := 0.3) -> MeshInstance3D:
	var key := ["big", text, tall, ink, worn]
	if not _words.has(key):
		var k := Kit.new()
		var unit := tall / 4.8
		var thick := unit * 0.8
		for i in text.length():
			var left := (i - (text.length() - 1) / 2.0) * unit * 3.7 - unit
			for s: Array in STROKES[text[i]]:
				var a := Vector3(left + s[0] * unit, (s[1] - 2.0) * unit, 0)
				var b := Vector3(left + s[2] * unit, (s[3] - 2.0) * unit, 0)
				k.screen((a + b) / 2, Vector2(absf(b.x - a.x) + thick, absf(b.y - a.y) + thick), _ink(ink, worn))
		_words[key] = k.mesh()
	return _lettering(_words[key])

# --- Coolant ---

const SIDE := Basis(Vector3(0, 1, 0), Vector3(-1, 0, 0), Vector3(0, 0, 1)) ## lays a cylinder along X, its top towards -X

## Bolted joint in a pipe that runs along `turn`'s Y.
static func _flange(k: Kit, at: Vector3, r: float, turn := Basis(), bolts := 8) -> void:
	k.cyl(at, r, 0.07, iron(), false, turn, -1.0, 18)
	for i in bolts:
		var a := i * TAU / bolts
		k.cyl(at + turn * Vector3(cos(a) * r * 0.82, 0, sin(a) * r * 0.82), 0.018, 0.11, iron(), false, turn, -1.0, 6)

static func _wheel(k: Kit, at: Vector3, r: float, turn := Basis()) -> void:
	k.ring(at, r, 0.016, iron(), turn, 16)
	for i in 3:
		k.box(at, Vector3(r * 1.9, 0.02, 0.025), iron(), false, turn * Basis(Vector3.UP, i * PI / 3), 0.0)
	k.cyl(at - turn * Vector3(0, 0.08, 0), 0.022, 0.18, iron(), false, turn, -1.0, 8)

## Kerb of concrete around whatever may leak.
static func _bund(k: Kit, x: float, z: float) -> void:
	for s: float in [-1.0, 1.0]:
		k.box(Vector3(0, 0.05, s * z), Vector3(x * 2 + 0.12, 0.10, 0.12), concrete(), false, Basis(), 0.02)
		k.box(Vector3(s * x, 0.05, 0), Vector3(0.12, 0.10, z * 2), concrete(), false, Basis(), 0.02)

## A pressure tank on its side, in two concrete cradles.
static func _tank(k: Kit) -> void:
	var r := 0.68
	var y := 1.12
	k.cyl(Vector3(0, y, 0), r, 1.75, lagging(), false, SIDE, -1.0, 28)
	for s: float in [-1.0, 1.0]:
		for part: Array in [[0.95, 0.16, r, r * 0.72], [1.06, 0.08, r * 0.72, r * 0.3]]: # rounded ends
			k.cyl(Vector3(s * part[0], y, 0), part[3] if s > 0.0 else part[2], part[1], steel(), false, SIDE, part[2] if s > 0.0 else part[3], 28)
		k.cyl(Vector3(s * 0.86, y, 0), r + 0.045, 0.06, iron(), false, SIDE, -1.0, 28)
		# Cradle: a block with the tank sunk into it
		k.box(Vector3(s * 0.55, 0.30, 0), Vector3(0.34, 0.60, 1.30), concrete(), false, Basis(), 0.03)
		for z: float in [-0.56, 0.56]:
			k.box(Vector3(s * 0.55, 0.70, z), Vector3(0.34, 0.46, 0.24), concrete(), false, Basis(Vector3.RIGHT, -signf(z) * 0.35), 0.03)
	for x: float in [-0.35, 0.35]: # straps over the lagging
		k.cyl(Vector3(x, y, 0), r + 0.012, 0.05, iron(), false, SIDE, -1.0, 28)
	# Neck, relief valve and the line up to the roof. This is the cold end.
	k.cyl(Vector3(0.55, 1.88, 0), 0.17, 0.26, cold(), false, Basis(), -1.0, 16)
	_flange(k, Vector3(0.55, 2.02, 0), 0.23)
	k.cyl(Vector3(0.55, 2.32, 0), 0.10, 0.62, cold(), false, Basis(), -1.0, 14)
	_wheel(k, Vector3(0.55, 2.2, 0.32), 0.13, Basis(Vector3.RIGHT, PI / 2))
	k.cyl(Vector3(-0.45, 1.92, 0), 0.05, 0.30, iron(), false, Basis(), -1.0, 10)
	k.box(Vector3(-0.45, 2.08, 0), Vector3(0.26, 0.09, 0.09), iron())
	# Drain underneath, with its valve
	k.cyl(Vector3(0, 0.36, 0), 0.08, 0.30, cold(), false, Basis(), -1.0, 12)
	k.pipe(Vector3(0, 0.22, 0), Vector3(0, 0.22, 0.80), 0.06, cold())
	_wheel(k, Vector3(0, 0.42, 0.72), 0.10)
	# Gauges on a plate
	k.box(Vector3(-0.1, 1.2, r + 0.03), Vector3(0.42, 0.34, 0.08), iron())
	for x: float in [-0.20, 0.0]:
		k.cyl(Vector3(x, 1.24, r + 0.08), 0.065, 0.02, lagging(), false, Basis(Vector3.RIGHT, PI / 2), -1.0, 14)
	_bund(k, 1.2, 0.86)
	k.solid_box(Vector3(0, 0.95, 0), Vector3(2.2, 1.9, 1.36))

## A tall column in a steel skirt, strapped, with a ladder up the back.
static func _tower(k: Kit) -> void:
	var r := 0.60
	k.box(Vector3(0, 0.09, 0), Vector3(1.55, 0.18, 1.55), concrete(), false, Basis(), 0.03)
	k.cyl(Vector3(0, 0.42, 0), r + 0.10, 0.50, iron(), false, Basis(), r, 24)
	k.cyl(Vector3(0, 1.42, 0), r, 1.55, lagging(), false, Basis(), -1.0, 28)
	k.cyl(Vector3(0, 2.29, 0), r, 0.20, steel(), false, Basis(), r * 0.62, 28)
	for y: float in [0.72, 1.24, 1.76, 2.18]:
		k.cyl(Vector3(0, y, 0), r + 0.03, 0.06, iron(), false, Basis(), -1.0, 28)
	for i in 8: # gussets on the skirt
		var t := Basis(Vector3.UP, i * TAU / 8)
		k.box(t * Vector3(r + 0.10, 0.34, 0), Vector3(0.16, 0.34, 0.03), iron(), false, t, 0.0)
	_flange(k, Vector3(0, 2.42, 0), 0.26)
	k.cyl(Vector3(0, 2.55, 0), 0.11, 0.30, cold(), false, Basis(), -1.0, 14)
	# A frozen fill line up one side
	k.pipe(Vector3(r + 0.16, 0.16, 0), Vector3(r + 0.16, 2.62, 0), 0.075, cold())
	for y: float in [0.6, 1.5]:
		_flange(k, Vector3(r + 0.16, y, 0), 0.13, Basis(), 6)
	_wheel(k, Vector3(r + 0.16, 1.05, 0.22), 0.12, Basis(Vector3.RIGHT, PI / 2))
	for x: float in [-0.17, 0.17]:
		k.pipe(Vector3(x, 0.18, -r - 0.17), Vector3(x, 2.45, -r - 0.17), 0.018, iron())
	for i in 8:
		k.pipe(Vector3(-0.17, 0.40 + i * 0.28, -r - 0.17), Vector3(0.17, 0.40 + i * 0.28, -r - 0.17), 0.012, iron())
	_bund(k, 0.98, 0.98)
	k.solid_box(Vector3(0, 0.3, 0), Vector3(1.4, 0.6, 1.4))
	var s := CylinderShape3D.new()
	s.radius = r + 0.05
	s.height = 2.4
	k.solids.append([s, Transform3D(Basis(), Vector3(0, 1.3, 0))])

## Where the lines meet: a fat header, valves in a row, and a pump beside it.
static func _manifold(k: Kit) -> void:
	k.box(Vector3(0, 0.14, 0), Vector3(2.05, 0.28, 1.25), concrete(), false, Basis(), 0.03)
	for x: float in [-0.75, 0.75]:
		k.box(Vector3(x, 0.55, -0.1), Vector3(0.14, 0.60, 0.44), iron())
	k.cyl(Vector3(0, 0.98, -0.1), 0.27, 1.90, cold(), false, SIDE, -1.0, 22)
	for x: float in [-0.97, 0.97]:
		_flange(k, Vector3(x, 0.98, -0.1), 0.35, SIDE, 10)
	for i in 3:
		var x := -0.62 + i * 0.62
		k.cyl(Vector3(x, 1.95, -0.1), 0.13, 1.40, lagging() if i != 1 else cold(), false, Basis(), -1.0, 16)
		_flange(k, Vector3(x, 1.36, -0.1), 0.20, Basis(), 6)
		_flange(k, Vector3(x, 1.86, -0.1), 0.20, Basis(), 6)
		k.box(Vector3(x, 1.61, -0.1), Vector3(0.32, 0.30, 0.32), iron(), false, Basis(), 0.04)
		_wheel(k, Vector3(x, 1.61, 0.26), 0.17, Basis(Vector3.RIGHT, PI / 2))
	# Pump and motor on the front of the plinth
	k.cyl(Vector3(-0.35, 0.54, 0.38), 0.20, 0.62, steel(), false, SIDE, -1.0, 18)
	for i in 5:
		k.cyl(Vector3(-0.58 + i * 0.115, 0.54, 0.38), 0.225, 0.02, iron(), false, SIDE, -1.0, 18)
	k.cyl(Vector3(0.22, 0.54, 0.38), 0.24, 0.24, iron(), false, SIDE, -1.0, 18)
	k.pipe(Vector3(0.22, 0.54, 0.38), Vector3(0.62, 0.54, 0.38), 0.09, steel())
	k.pipe(Vector3(0.62, 0.54, 0.38), Vector3(0.62, 0.95, -0.05), 0.09, steel())
	k.solid_box(Vector3(0, 0.55, 0), Vector3(2.05, 1.1, 1.25))
	k.solid_box(Vector3(0, 1.75, -0.1), Vector3(1.65, 1.6, 0.5))

## Where teeth have been: a few ragged punctures and gouges, their edges bent out
## bright. `out` is the way the surface faces.
static func bite(to: Node3D, at: Vector3, out: Vector3) -> void:
	if _teeth.is_empty():
		var rng := RandomNumberGenerator.new()
		rng.seed = 11
		var hole := Looks.paint(Color(0.004, 0.004, 0.005), 0.95)
		var torn := Looks.metal(Color(0.24, 0.245, 0.25), -100.0, 0.25)
		for n in 4:
			var k := Kit.new()
			for row: float in [-1.0, 1.0]: # upper and lower teeth
				for i in 5:
					var p := Vector3((i - 2) * 0.052 + rng.randf_range(-0.01, 0.01), row * (0.075 - 0.008 * (i - 2) * (i - 2)), 0.0)
					var tall := rng.randf_range(0.035, 0.095)
					k.box(p, Vector3(0.026, tall, 0.012), hole)
					for s: float in [-1.0, 1.0]:
						var turn := Basis.from_euler(Vector3(rng.randf_range(-0.2, 0.2), s * 0.6, rng.randf_range(-0.15, 0.15)))
						k.box(p + Vector3(s * 0.014, 0, 0.006), Vector3(0.004, tall * rng.randf_range(0.5, 1.0), 0.013), torn, false, turn, 0.0)
			_teeth.append(k.mesh())
	var m := MeshInstance3D.new()
	m.mesh = _teeth.pick_random()
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	to.add_child(m)
	var facing := Basis.looking_at(-out, Vector3.UP if absf(out.y) < 0.9 else Vector3.RIGHT)
	m.global_transform = Transform3D(facing * Basis(Vector3.BACK, randf_range(-0.5, 0.5)), at)

static var _teeth: Array[Mesh] = []

# --- The generator: from the bottom of the pit into the roof ---
# Nothing walks nearer than 4.3 m to its middle.

static func _generator(k: Kit) -> void:
	# Foundation: a stepped block, and the spiral casing the shaft comes out of
	k.cyl(Vector3(0, -5.3, 0), 3.65, 1.4, concrete(), true, Basis(), 3.5, 12)
	k.ring(Vector3(0, -3.55, 0), 2.55, 0.92, steel(), Basis(), 32)
	k.cyl(Vector3(2.4, -3.55, -1.8), 0.92, 4.0, steel(), false, Basis(Vector3.RIGHT, PI / 2), -1.0, 22)
	for z: float in [-0.9, -2.2]:
		k.cyl(Vector3(2.4, -3.55, z), 1.08, 0.12, iron(), false, Basis(Vector3.RIGHT, PI / 2), -1.0, 22)
	k.cyl(Vector3(0, -2.2, 0), 2.3, 4.0, concrete(), true, Basis(), -1.0, 24)
	for i in 12: # concrete fins carry the drum
		var t := Basis(Vector3.UP, i * TAU / 12)
		k.box(t * Vector3(2.55, -1.5, 0), Vector3(1.0, 3.2, 0.42), concrete(), false, t, 0.03)
	k.cyl(Vector3(0, 0.22, 0), 3.15, 0.36, concrete(), false, Basis(), -1.0, 36)
	# The stator drum: ribbed plate steel, bolted together out of three rings
	k.cyl(Vector3(0, 1.75, 0), 2.72, 2.75, iron(), true, Basis(), -1.0, 36)
	for y: float in [0.5, 1.75, 3.0]:
		k.cyl(Vector3(0, y, 0), 3.02, 0.20, steel(), false, Basis(), -1.0, 40)
	for i in 24:
		var t := Basis(Vector3.UP, (i + 0.5) * TAU / 24)
		k.box(t * Vector3(2.86, 1.75, 0), Vector3(0.30, 2.35, 0.09), steel(), false, t, 0.0)
		for y: float in [0.5, 3.0]:
			k.box(t * Vector3(3.03, y, 0), Vector3(0.09, 0.12, 0.12), iron(), false, t, 0.0)
		if i % 2: # louvres, black behind
			var u := Basis(Vector3.UP, i * TAU / 24)
			for j in 5:
				k.box(u * Vector3(2.76, 2.0 + j * 0.16, 0), Vector3(0.12, 0.03, 0.52), steel(), false, u * Basis(Vector3.BACK, 0.6), 0.0)
	# Bolted lid, stepping in towards the shaft
	k.cyl(Vector3(0, 3.3, 0), 2.85, 0.42, steel(), false, Basis(), 2.05, 36)
	k.cyl(Vector3(0, 3.72, 0), 1.95, 0.46, iron(), false, Basis(), -1.0, 30)
	k.cyl(Vector3(0, 4.1, 0), 1.85, 0.34, steel(), false, Basis(), 1.15, 30)
	for i in 4: # lifting lugs, and shackles as big as your head
		var t := Basis(Vector3.UP, i * TAU / 4 + 0.4)
		k.box(t * Vector3(2.35, 3.62, 0), Vector3(0.45, 0.42, 0.14), iron(), false, t, 0.02)
		k.ring(t * Vector3(2.38, 3.92, 0), 0.16, 0.035, iron(), t * Basis(Vector3.RIGHT, PI / 2), 14)
	# Exciter stack: cooling fins one over the other up to the roof
	k.cyl(Vector3(0, 5.5, 0), 0.85, 3.0, iron(), true, Basis(), -1.0, 24)
	for i in 11:
		k.cyl(Vector3(0, 4.42 + i * 0.21, 0), 1.28, 0.06, steel(), false, Basis(), -1.0, 26)
	for i in 3: # bushings leaning outwards, with bars up into the dark
		var t := Basis(Vector3.UP, i * TAU / 3 + PI / 6)
		var lean := t * Basis(Vector3.BACK, -0.42)
		var foot := t * Vector3(1.55, 4.0, 0)
		for j in 7:
			k.cyl(foot + lean * Vector3(0, 0.15 + j * 0.2, 0), 0.24 if j % 2 == 0 else 0.17, 0.10, lagging(), false, lean, -1.0, 16)
		k.cyl(foot + lean * Vector3(0, 0.75, 0), 0.10, 1.7, iron(), false, lean, -1.0, 12)
		var tip := foot + lean * Vector3(0, 1.62, 0)
		k.pipe(tip, Vector3(tip.x, 7.0, tip.z), 0.06, iron())
	for i in 6: # oil and steam lines hugging the drum
		var t := Basis(Vector3.UP, i * TAU / 6 + 0.26)
		k.pipe(t * Vector3(3.25, -5.0, 0), t * Vector3(3.25, 3.35, 0), 0.13, lagging() if i % 2 else steel())
		k.pipe(t * Vector3(3.25, 3.35, 0), t * Vector3(1.8, 3.95, 0), 0.13, lagging() if i % 2 else steel())
		for y: float in [-3.0, -0.8, 1.2]:
			k.cyl(t * Vector3(3.25, y, 0), 0.20, 0.08, iron(), false, Basis(), -1.0, 12)
	# A plate facing whoever comes in, for its number
	k.box(Vector3(0, 1.75, 2.98), Vector3(1.7, 1.15, 0.10), iron(), false, Basis(), 0.02)

# --- On hallway walls. Nothing sticks out more than 0.4 m ---

## Two deep concrete fins with splayed feet, and a beam's end over each.
static func _rib(k: Kit) -> void:
	for x: float in [-1.25, 1.25]:
		k.box(Vector3(x, 1.5, 0.18), Vector3(0.46, 3.0, 0.36), concrete(), true, Basis(), 0.03)
		k.box(Vector3(x, 0.16, 0.19), Vector3(0.62, 0.32, 0.38), concrete(), false, Basis(), 0.05)
		k.box(Vector3(x, 2.72, 0.32), Vector3(0.46, 0.60, 0.62), concrete(), false, Basis(Vector3.RIGHT, 0.6), 0.03)
		k.box(Vector3(x, 1.5, 0.365), Vector3(0.10, 2.3, 0.02), iron(), false, Basis(), 0.0) # a chase for cable
	k.box(Vector3(0, 2.86, 0.14), Vector3(2.1, 0.28, 0.28), concrete(), false, Basis(), 0.03)
	k.pipe(Vector3(-1.05, 2.60, 0.07), Vector3(1.05, 2.60, 0.07), 0.035, steel())

## Cable tray on brackets, sagging under what was pulled through it.
static func _tray(k: Kit) -> void:
	for z: float in [0.05, 0.33]:
		k.box(Vector3(0, 2.60, z), Vector3(3.68, 0.10, 0.02), steel(), false, Basis(), 0.0)
	for i in 13:
		k.box(Vector3(-1.8 + i * 0.3, 2.56, 0.19), Vector3(0.05, 0.02, 0.28), steel(), false, Basis(), 0.0)
	for x: float in [-1.35, 0.0, 1.35]:
		k.box(Vector3(x, 2.52, 0.18), Vector3(0.05, 0.05, 0.36), iron())
		k.box(Vector3(x, 2.76, 0.025), Vector3(0.05, 0.50, 0.05), iron())
	for i in 5:
		k.pipe(Vector3(-1.84, 2.62 + (i % 2) * 0.03, 0.09 + i * 0.05), Vector3(1.84, 2.62 + (i % 3) * 0.025, 0.09 + i * 0.05), 0.026, iron())
	for i in 4: # conduits running down to a junction box
		k.pipe(Vector3(0.62 + i * 0.075, 2.6, 0.05), Vector3(0.62 + i * 0.075, 1.75, 0.05), 0.022, steel())
	k.box(Vector3(0.73, 1.48, 0.10), Vector3(0.52, 0.60, 0.20), steel(), true, Basis(), 0.02)
	k.box(Vector3(0.73, 1.48, 0.205), Vector3(0.44, 0.52, 0.015), iron())
	k.pipe(Vector3(0.73, 1.18, 0.07), Vector3(0.73, 0.0, 0.07), 0.04, steel())
	# One cable has come out, and hangs
	var last := Vector3(-1.1, 2.6, 0.33)
	for i in 5:
		var next := Vector3(-1.0 + i * 0.16, 2.6 - float([0.55, 0.85, 0.9, 0.6, 0.0][i]), 0.30)
		k.pipe(last, next, 0.02, iron())
		last = next

## Plant bolted to the wall: a louvred box as tall as you, and its ducts.
static func _unit(k: Kit) -> void:
	k.box(Vector3(-0.2, 0.09, 0.19), Vector3(1.9, 0.18, 0.38), concrete(), false, Basis(), 0.02)
	k.box(Vector3(-0.2, 1.18, 0.19), Vector3(1.75, 2.0, 0.36), steel(), true, Basis(), 0.025)
	for x: float in [-0.62, 0.22]:
		k.box(Vector3(x, 1.42, 0.372), Vector3(0.70, 1.15, 0.02), iron(), false, Basis(), 0.0)
		for i in 9:
			k.box(Vector3(x, 0.95 + i * 0.118, 0.378), Vector3(0.66, 0.075, 0.012), steel(), false, Basis(Vector3.RIGHT, 0.5), 0.0)
	for x: float in [-0.98, -0.2, 0.58]:
		k.box(Vector3(x, 1.18, 0.38), Vector3(0.05, 1.98, 0.02), iron(), false, Basis(), 0.0)
	k.box(Vector3(-0.62, 2.60, 0.18), Vector3(0.62, 0.82, 0.32), steel(), false, Basis(), 0.02)
	for y: float in [2.3, 2.62, 2.94]:
		k.box(Vector3(-0.62, y, 0.18), Vector3(0.68, 0.05, 0.36), iron(), false, Basis(), 0.0)
	k.pipe(Vector3(0.3, 2.18, 0.16), Vector3(0.3, 3.0, 0.16), 0.08, lagging())
	k.pipe(Vector3(1.15, 0.0, 0.14), Vector3(1.15, 3.0, 0.14), 0.10, lagging(), true)
	for y: float in [0.5, 1.5, 2.5]:
		k.cyl(Vector3(1.15, y, 0.14), 0.135, 0.07, iron(), false, Basis(), -1.0, 14)
	k.pipe(Vector3(0.66, 1.0, 0.14), Vector3(1.15, 1.0, 0.14), 0.06, iron())

## Cladding torn away: bare concrete, bent bars, and claw marks to the bone.
static func _scar(k: Kit, rng: RandomNumberGenerator) -> void:
	var hole: Array[Vector3] = []
	var middle := Vector3(-0.1, 1.45, 0.012)
	for i in 34: # a ragged patch, roughly the shape of the sheets that came off
		var a := i * TAU / 34
		var square := minf(1.0 / maxf(absf(cos(a)), 0.01), 1.0 / maxf(absf(sin(a)), 0.01))
		hole.append(middle + Vector3(cos(a) * 1.12, sin(a) * 0.98, 0) * lerpf(1.0, square, 0.75) * rng.randf_range(0.78, 1.08))
	for i in 34:
		var a := hole[i]
		var b := hole[(i + 1) % 34]
		k.shard(middle, a, b, concrete())
		if rng.randf() < 0.6: # the edge of the sheet curls out
			k.shard(a, b, (a + b) / 2 + (middle - (a + b) / 2) * 0.12 + Vector3(0, 0, rng.randf_range(0.03, 0.11)), steel())
	for i in 4:
		var x := -0.7 + i * 0.38
		k.pipe(Vector3(x, 0.75, 0.03), Vector3(x + rng.randf_range(-0.08, 0.08), 2.15, 0.04), 0.011, iron())
	for y: float in [1.1, 1.75]:
		k.pipe(Vector3(-0.85, y, 0.05), Vector3(0.7, y + 0.06, 0.05), 0.011, iron())
	var black := Looks.paint(Color(0.006, 0.005, 0.005), 0.9)
	for set_of in 2: # four claws, dragged down and across
		var from := Vector3(-1.3 + set_of * 1.35, 2.35 - set_of * 0.3, 0.018)
		for claw in 4:
			var long := rng.randf_range(0.9, 1.4)
			var way := Vector3(0.32, -1.0, 0).normalized()
			k.box(from + Vector3(claw * 0.11, claw % 2 * 0.07, 0) + way * long / 2, Vector3(0.028, long, 0.01), black, false, Basis(Vector3.BACK, 0.31), 0.0)

## A bare slab of the original wall. Facility paints the sector on it.
static func _slab(k: Kit) -> void:
	k.box(Vector3(0, 1.5, 0.06), Vector3(3.3, 3.0, 0.12), concrete(), true, Basis(), 0.03)
	for x: float in [-1.45, 1.45]:
		k.box(Vector3(x, 1.5, 0.13), Vector3(0.12, 3.0, 0.04), steel(), false, Basis(), 0.0)
		for i in 6:
			k.cyl(Vector3(x, 0.3 + i * 0.48, 0.15), 0.022, 0.03, iron(), false, Basis(Vector3.RIGHT, PI / 2), -1.0, 6)

# --- Overhead, and round doorways ---

## Weight over a doorway: a slab across the top, a pier on each side.
static func _lintel(k: Kit) -> void:
	k.box(Vector3(0, 2.89, 0), Vector3(3.0, 0.20, 0.78), concrete(), false, Basis(), 0.03)
	for x: float in [-1.32, 1.32]:
		k.box(Vector3(x, 1.40, 0), Vector3(0.36, 2.80, 0.50), concrete(), false, Basis(), 0.03)
		k.box(Vector3(x, 2.70, 0), Vector3(0.36, 0.26, 0.66), concrete(), false, Basis(), 0.05)

## A lamp that has let go at one end. Off to the side, over nobody's path.
static func _lamp_down(k: Kit) -> void:
	k.box(Vector3(0, 2.985, 0), Vector3(1.3, 0.03, 0.42), iron(), false, Basis(), 0.0)
	var tilt := Basis(Vector3.BACK, -0.42) * Basis(Vector3.RIGHT, 0.12)
	var at := Vector3(0.05, 2.68, 1.15)
	k.box(at, Vector3(1.25, 0.06, 0.36), steel(), false, tilt)
	k.box(at + tilt * Vector3(0, -0.035, 0), Vector3(1.1, 0.02, 0.26), iron(), false, tilt, 0.0)
	k.pipe(at + tilt * Vector3(-0.6, 0.03, 0.1), Vector3(-0.55, 3.0, 1.2), 0.008, iron())
	k.pipe(at + tilt * Vector3(0.5, 0.03, -0.1), Vector3(0.35, 2.72, 1.05), 0.008, iron())
	k.pipe(Vector3(0.35, 2.72, 1.05), Vector3(0.45, 3.0, 1.0), 0.008, iron())
	k.box(Vector3(1.2, 2.97, 0.9), Vector3(0.36, 0.05, 0.36), steel())

## And one that is gone, with the roof open where it was.
static func _lamp_gone(k: Kit) -> void:
	k.box(Vector3(0, 2.990, 0), Vector3(1.35, 0.02, 0.5), Looks.paint(Color(0.004, 0.004, 0.004), 1.0), false, Basis(), 0.0)
	for i in 3:
		var x := -0.45 + i * 0.42
		k.pipe(Vector3(x, 3.0, 0.12), Vector3(x + 0.06, 2.82 - i * 0.03, 0.16), 0.007, iron())
	for s: float in [-1.0, 1.0]:
		k.box(Vector3(0, 2.96, s * 0.26), Vector3(1.36, 0.07, 0.02), steel(), false, Basis(), 0.0)
	k.box(Vector3(1.2, 2.97, 0.9), Vector3(0.36, 0.05, 0.36), iron())
