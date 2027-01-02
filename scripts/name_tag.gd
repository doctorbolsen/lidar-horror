class_name NameTag
## A player's name as they want it written: in their colour and with one of the effects in
## Profiles.guises. Everything that writes a name on the screen does it here. Whatever the
## effect, a name is exactly as wide as without one.

const BREATH := 5.0 ## seconds for the slow fade to go out and come back
const FAINT := 0.2 ## it never gets as weak as this
const ICE := Color(0.88, 0.97, 1.0)
const EM := 64 ## the size at which the shapes of letters are looked at
const STEP := 1.6 ## and how finely, in the same measure
const KEPT := 64 ## names of which the dots or the frost are remembered
const LETTERS := 400 ## and letters

static var _shapes := {} ## [face, glyph] -> what it covers
static var _meshes := {} ## [face, name, size, effect] -> ArrayMesh, the least used first
static var _spot: ImageTexture

## Write it. `at` is where the baseline begins, as in draw_string. For an effect that moves,
## whoever calls this has to redraw every frame. `edge` is how wide a dark rim it gets, for
## where there is no telling what is behind it.
static func write(on: CanvasItem, font: Font, at: Vector2, text: String, px: int, col: Color, guise := "", edge := 0) -> void:
	if guise == "fade":
		col.a *= breath()
	if edge > 0:
		_rim(on, font, at, text, px, edge, Color(0, 0, 0, col.a))
	match guise:
		"glow":
			var far := maxf(px * 0.62, 11.0)
			for ring: Array in [[1.0, 0.07], [0.68, 0.10], [0.42, 0.16], [0.2, 0.30]]:
				_rim(on, font, at, text, px, maxi(2, roundi(far * ring[0])), Color(col, col.a * ring[1]))
			_plain(on, font, at, text, px, Color(col.lerp(Color.WHITE, 0.55), col.a))
		"frost":
			_rim(on, font, at, text, px, maxi(3, px / 6), Color(col, col.a * 0.45))
			_plain(on, font, at, text, px, Color(col.lerp(ICE, 0.55), col.a))
			_lay(on, font, at, text, px, Color(1, 1, 1, col.a), guise)
		"outline":
			_rim(on, font, at, text, px, clampi(roundi(px * 0.2), 4, 8), col)
			_plain(on, font, at, text, px, Color(0.01, 0.012, 0.014, col.a))
		"dots":
			_plain(on, font, at, text, px, Color(col, col.a * 0.3)) # what the dots are on
			_lay(on, font, at, text, px, Color(col.lerp(Color.WHITE, 0.25), col.a), guise)
		_:
			_plain(on, font, at, text, px, col)

## The slow fade, now: 1 is all there. The name and the route on the map go by the same.
static func breath() -> float:
	var t := fmod(Time.get_ticks_msec() / 1000.0, BREATH) / BREATH
	return lerpf(FAINT, 1.0, smoothstep(-0.1, 0.6, 0.5 + 0.5 * cos(t * TAU)))

static func _plain(on: CanvasItem, font: Font, at: Vector2, text: String, px: int, col: Color) -> void:
	on.draw_string(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, px, col)

static func _rim(on: CanvasItem, font: Font, at: Vector2, text: String, px: int, wide: int, col: Color) -> void:
	on.draw_string_outline(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, px, wide, col)

# --- Dots and frost: worked out once for each name, and then drawn in one go ---

static func _lay(on: CanvasItem, font: Font, at: Vector2, text: String, px: int, col: Color, guise: String) -> void:
	var id := [font.get_instance_id(), text, px, guise]
	var mesh: ArrayMesh = _meshes.get(id)
	_meshes.erase(id) # the last one used goes to the end
	if mesh == null:
		mesh = _mesh(font, text, px, guise == "frost")
		while _meshes.size() >= KEPT:
			_meshes.erase(_meshes.keys()[0])
	_meshes[id] = mesh
	if mesh.get_surface_count() > 0:
		on.draw_mesh(mesh, _round(), Transform2D(0.0, at), col)

## A soft round spot. Its middle is solid.
static func _round() -> ImageTexture:
	if _spot == null:
		var img := Image.create_empty(16, 16, false, Image.FORMAT_RGBA8)
		for y in 16:
			for x in 16:
				img.set_pixel(x, y, Color(1, 1, 1, 1.0 - smoothstep(3.0, 7.5, Vector2(x - 7.5, y - 7.5).length())))
		_spot = ImageTexture.create_from_image(img)
	return _spot

static func _mesh(font: Font, text: String, px: int, frost: bool) -> ArrayMesh:
	var v := PackedVector2Array()
	var uv := PackedVector2Array()
	var ink := PackedColorArray()
	var spot := func(c: Vector2, r: float, col: Color) -> void:
		for q: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, -1), Vector2(1, 1), Vector2(-1, 1)]:
			v.append(c + q * r)
			uv.append(q * 0.5 + Vector2(0.5, 0.5))
			ink.append(col)
	var spike := func(from: Vector2, half: float, to: Vector2) -> void:
		for q: Array in [[from - Vector2(half, 0), 0.95], [from + Vector2(half, 0), 0.95], [to, 0.5]]:
			v.append(q[0])
			uv.append(Vector2(0.5, 0.5))
			ink.append(Color(ICE, q[1]))
	var ts := TextServerManager.get_primary_interface()
	var line := ts.create_shaped_text()
	ts.shaped_text_add_string(line, text, font.get_rids(), px)
	var pen := 0.0
	var k := float(px) / EM
	for g: Dictionary in ts.shaped_text_get_glyphs(line):
		var at: Vector2 = Vector2(pen, 0) + g.offset
		pen += g.advance * g.repeat
		if not g.font_rid.is_valid():
			continue
		var shape := _shape(ts, g.font_rid, g.index)
		if shape.is_empty():
			continue
		if not frost:
			var pitch := clampf(px * 0.10, 1.65, 3.2)
			for p in _scatter(shape, pitch / k):
				spot.call(at + p * k, pitch * 0.68, Color.WHITE)
			continue
		# Rime, thickest where it has settled, and icicles. The same on the same letter always
		var rng := RandomNumberGenerator.new()
		rng.seed = g.index * 977 + 5
		for p in _scatter(shape, maxf(1.3 / k, 4.0)):
			var high := inverse_lerp(shape.low, shape.top, p.y)
			if rng.randf() < 0.15 + 0.8 * high:
				spot.call(at + p * k, maxf(0.8, px * 0.045) * rng.randf_range(0.8, 1.3), Color(1, 1, 1, 0.35 + 0.6 * high))
		var next := -99.0
		for p: Vector2 in shape.under:
			if p.x >= next:
				next = p.x + rng.randf_range(5.5, 11.0)
				var long := maxf(px * rng.randf_range(0.07, 0.24), 1.6)
				spike.call(at + p * k - Vector2(0, 0.5), maxf(0.6, px * 0.032), at + p * k + Vector2(0, long))
		next = -99.0
		for p: Vector2 in shape.over:
			if p.x >= next:
				next = p.x + rng.randf_range(6.0, 13.0)
				var long := maxf(px * rng.randf_range(0.05, 0.12), 1.2)
				spike.call(at + p * k + Vector2(0, 0.5), maxf(0.6, px * 0.035), at + p * k + Vector2(rng.randf_range(-0.5, 0.5) * long, -long))
	ts.free_rid(line)
	var mesh := ArrayMesh.new()
	if v:
		var a := []
		a.resize(Mesh.ARRAY_MAX)
		a[Mesh.ARRAY_VERTEX] = v
		a[Mesh.ARRAY_TEX_UV] = uv
		a[Mesh.ARRAY_COLOR] = ink
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	return mesh

## What a letter covers, on a grid: {from, wide, tall, deep (how far in from the edge, 0 is
## outside), top, low, over and under (where snow would lie, and where drops would hang)}.
static func _shape(ts: TextServer, face: RID, glyph: int) -> Dictionary:
	var id := [face, glyph]
	if _shapes.has(id):
		return _shapes[id]
	var out := {}
	var rings := _rings(ts.font_get_glyph_contours(face, EM, glyph))
	if rings:
		var box := Rect2(rings[0][0], Vector2.ZERO)
		for ring in rings:
			for p in ring:
				box = box.expand(p)
		var wide := ceili(box.size.x / STEP) + 2
		var tall := ceili(box.size.y / STEP) + 2
		var from := box.position - Vector2.ONE * STEP * 0.5
		var deep := PackedInt32Array()
		deep.resize(wide * tall)
		for y in range(1, tall - 1):
			# Where this line goes in and out of the letter
			var cuts := PackedFloat32Array()
			var level := from.y + y * STEP
			for ring in rings:
				var a := ring[-1]
				for b in ring:
					if (a.y > level) != (b.y > level):
						cuts.append(a.x + (level - a.y) / (b.y - a.y) * (b.x - a.x))
					a = b
			cuts.sort()
			for i in range(0, cuts.size() - 1, 2):
				for x in range(maxi(1, ceili((cuts[i] - from.x) / STEP)), mini(wide - 2, floori((cuts[i + 1] - from.x) / STEP)) + 1):
					deep[y * wide + x] = 99
		for i in range(wide, deep.size() - wide):
			if deep[i]:
				deep[i] = mini(deep[i], 1 + mini(deep[i - 1], deep[i - wide]))
		for i in range(deep.size() - wide - 1, wide, -1):
			if deep[i]:
				deep[i] = mini(deep[i], 1 + mini(deep[i + 1], deep[i + wide]))
		var over := PackedVector2Array()
		var under := PackedVector2Array()
		for x in range(1, wide - 1):
			for y in range(tall - 2, 0, -1): # the lowest edge in each column
				if deep[y * wide + x]:
					under.append(from + Vector2(x, y) * STEP)
					break
			for y in range(1, tall - 1):
				if deep[y * wide + x]:
					over.append(from + Vector2(x, y) * STEP)
					break
		out = {from = from, wide = wide, tall = tall, deep = deep, top = box.position.y, low = box.end.y, over = over, under = under}
	if _shapes.size() >= LETTERS:
		_shapes.erase(_shapes.keys()[0])
	_shapes[id] = out
	return out

## The outlines of a letter as closed lines of points, y downwards.
static func _rings(got: Dictionary) -> Array[PackedVector2Array]:
	var out: Array[PackedVector2Array] = []
	if not got.has("points"):
		return out
	var from := 0
	for last: int in got.contours:
		var pts: PackedVector3Array = got.points.slice(from, last + 1)
		from = last + 1
		if pts.size() < 3:
			continue
		var ring := PackedVector2Array()
		for i in pts.size():
			var p := Vector2(pts[i].x, pts[i].y)
			if pts[i].z == TextServer.CONTOUR_CURVE_TAG_ON:
				ring.append(p)
			else: # a handle: halfway to it from between its neighbours is near enough
				var a := pts[i - 1]
				var b := pts[(i + 1) % pts.size()]
				ring.append(p * 0.5 + Vector2(a.x + b.x, a.y + b.y) * 0.25)
		out.append(ring)
	return out

## Dots all over a letter, no two closer than `apart`, as a scan would leave them: first along the
## middle of each stroke, so that thin ones stay whole, and then outwards.
static func _scatter(shape: Dictionary, apart: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	var deep: PackedInt32Array = shape.deep.duplicate()
	var wide: int = shape.wide
	var tall: int = shape.tall
	var layers := {}
	for i in deep.size():
		if deep[i]:
			if not layers.has(deep[i]):
				layers[deep[i]] = PackedInt32Array()
			layers[deep[i]].append(i)
	var order := layers.keys()
	order.sort()
	order.reverse()
	var reach := int(apart / STEP)
	for layer: int in order:
		for i: int in layers[layer]:
			if deep[i] == 0:
				continue
			var x := i % wide
			var y := i / wide
			out.append(shape.from + Vector2(x, y) * STEP)
			for v in range(maxi(0, y - reach), mini(tall - 1, y + reach) + 1):
				for u in range(maxi(0, x - reach), mini(wide - 1, x + reach) + 1):
					if Vector2(u - x, v - y).length() * STEP < apart:
						deep[v * wide + u] = 0
	return out
