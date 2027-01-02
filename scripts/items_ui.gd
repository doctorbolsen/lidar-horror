class_name ItemsUI
extends Control
## The other page of the achievements: everything that can be carried out of there. What was
## ever found stands in its recess, lit, with more to read about it. Of the rest there is
## only the shape, and a hint. FeatsUI has the sheet, the plates on top and Back.

const COLUMNS := 5
const NAME := 15 ## its letters
const BUTTON := 28.0
const TEXT := 17
const TEXT_LINE := 25.0
const BAR := 8.0
const WHEEL := 3 ## lines
const UNWRITTEN := "To be added."
## What a plain editor may put in that no face has, and what to write instead.
const SPELT := {"\t": "    ", "→": "->", "←": "<-", "‐": "-", "‑": "-", "‒": "-", "―": "—", "′": "'", "″": "\"", "\u2002": " ", "\u2003": " ", "\u2009": " ", "\u202f": " "}
## How the oldest editors write what is not in ASCII, from 0x80.
const OLD := "€?‚ƒ„…†‡ˆ‰Š‹Œ?Ž??‘’“”•–—˜™š›œ?žŸ"

var area := Rect2() ## the part of the sheet that is ours
var choice := 0 ## one of them, or how many there are for Back
var reading := "" ## the one being read about
var top := 0 ## its first line that shows
var lines: Array[String] = []
var stage: Stage ## only while the page is open

static func ids() -> Array:
	return Loot.ITEMS.keys()

static func found() -> int:
	return ids().filter(Feats.knows).size()

func _init() -> void:
	visible = false
	mouse_filter = MOUSE_FILTER_IGNORE

func open() -> void:
	visible = true
	choice = 0
	reading = ""

## Nothing of it is drawn, or even there, until the next time.
func close() -> void:
	visible = false
	reading = ""
	if stage:
		stage.queue_free()
		stage = null

func back() -> int:
	return ids().size()

# --- Reading ---

func read(id: String) -> void:
	if not Feats.knows(id):
		return
	reading = id
	top = 0
	lines = []
	MenuRows.tick(self, "key")

func put_down() -> void:
	choice = ids().find(reading)
	reading = ""
	MenuRows.tick(self, "key")

## The text about one, as its author left it in res://lore.
static func text_of(id: String, folder := "res://lore") -> String:
	var path := folder.path_join(id + ".txt")
	if not Loot.ITEMS.has(id) or not FileAccess.file_exists(path):
		return UNWRITTEN
	var said := plain(FileAccess.get_file_as_bytes(path))
	return said if said else UNWRITTEN

## Whatever some editor made of it, in letters that we have.
static func plain(raw: PackedByteArray) -> String:
	var text := ""
	if raw.size() >= 2 and (raw[0] == 0xFF and raw[1] == 0xFE or raw[0] == 0xFE and raw[1] == 0xFF):
		text = raw.get_string_from_utf16()
	elif _utf8(raw):
		text = raw.get_string_from_utf8()
	else:
		for b in raw:
			text += OLD[b - 0x80] if b >= 0x80 and b < 0xA0 else String.chr(b)
	text = text.replace("\r\n", "\n").replace("\r", "\n")
	var out := ""
	for l in text:
		var at := l.unicode_at(0)
		if l == "\n" or Style.BODY.has_char(at):
			out += l
		elif SPELT.has(l):
			out += SPELT[l]
		elif at >= 32 and not (at >= 0x300 and at < 0x370 or at >= 0x200B and at < 0x2010 or at == 0xFE0F or at == 0xFEFF): # those cannot be seen
			out += "?"
	return out.strip_edges()

static func _utf8(raw: PackedByteArray) -> bool:
	var more := 0
	for b in raw:
		if more > 0:
			if b & 0xC0 != 0x80:
				return false
			more -= 1
		elif b >= 0x80:
			more = 1 if b & 0xE0 == 0xC0 else 2 if b & 0xF0 == 0xE0 else 3 if b & 0xF8 == 0xF0 else 9
			if more == 9:
				return false
	return more == 0

## Cut into lines no wider than this. An empty one stands between paragraphs.
static func fold(text: String, wide: float, px: int, font: Font = Style.BODY) -> Array[String]:
	var out: Array[String] = []
	for given in text.split("\n"):
		if given.strip_edges() == "":
			if out and out[-1] != "":
				out.append("")
			continue
		out.append("")
		for word in given.strip_edges(false).split(" "):
			var longer: String = word if out[-1] == "" else out[-1] + " " + word
			if Style.wide_of(longer, px, font) <= wide:
				out[-1] = longer
				continue
			if out[-1].strip_edges() != "":
				out.append("")
			out[-1] = word
			while Style.wide_of(out[-1], px, font) > wide and out[-1].length() > 1: # no word is that long, but who knows
				var n := out[-1].length() - 1
				while n > 1 and Style.wide_of(out[-1].left(n), px, font) > wide:
					n -= 1
				var rest := out[-1].substr(n)
				out[-1] = out[-1].left(n)
				out.append(rest)
	return out

func _big() -> Rect2:
	return Rect2(area.position, Vector2(minf(400.0, area.size.x * 0.4), minf(area.size.y, 560.0)))

## Where the text goes: a dark window, and the lines in it.
func _pane() -> Rect2:
	var x := _big().end.x + Style.GAP * 2
	return Rect2(x, area.position.y, area.end.x - x, _big().size.y)

func _page() -> Rect2:
	return _pane().grow_individual(-20, -14, -12, -14)

func fits() -> int:
	return int(_page().size.y / TEXT_LINE)

func scroll(by: int) -> void:
	top = clampi(top + by, 0, maxi(0, lines.size() - fits()))

# --- Looking about ---

func _cell(i: int) -> Rect2:
	var each := (area.size + Vector2.ONE * Style.GAP) / Vector2(COLUMNS, ceili(back() / float(COLUMNS)))
	each.y = minf(each.y, 380.0)
	return Rect2(area.position + Vector2(i % COLUMNS, i / COLUMNS) * each, each - Vector2.ONE * Style.GAP)

func _well(i: int) -> Rect2:
	var c := _cell(i)
	return Rect2(c.position + Vector2(8, 8), c.size - Vector2(16, 8 + 82))

func _button(i: int) -> Rect2:
	var c := _cell(i)
	return Rect2(c.position.x + 8, c.end.y - 8 - BUTTON, c.size.x - 16, BUTTON)

func point(at: Vector2) -> void:
	if reading:
		return
	for i in back():
		if _cell(i).has_point(at):
			move_to(i)

func move_to(i: int) -> void:
	if i != choice:
		choice = i
		MenuRows.tick(self)

func step(d: Vector2i) -> void:
	if reading:
		scroll(d.y)
	elif d.x != 0:
		if choice < back() and choice % COLUMNS + d.x in range(COLUMNS):
			move_to(mini(choice + d.x, back() - 1))
	elif choice == back():
		move_to(0 if d.y > 0 else back() - COLUMNS)
	elif choice + d.y * COLUMNS in range(back()):
		move_to(choice + d.y * COLUMNS)
	else:
		move_to(back())

## What FeatsUI does not see to itself.
func hear(e: InputEvent) -> void:
	if e is InputEventMouseButton and e.pressed and e.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		if reading:
			scroll(WHEEL if e.button_index == MOUSE_BUTTON_WHEEL_DOWN else -WHEEL)
	elif e is InputEventKey and e.pressed and e.keycode in [KEY_PAGEUP, KEY_PAGEDOWN]:
		if reading:
			scroll((fits() - 1) * (1 if e.keycode == KEY_PAGEDOWN else -1))
	elif MenuRows.way(e) != Vector2i.ZERO:
		step(MenuRows.way(e))
	elif reading or choice == back():
		pass
	elif MenuRows.enter(e) or MenuRows.click(e) and _cell(choice).has_point(MenuRows.pointer):
		read(ids()[choice])

## Once a frame, from FeatsUI.
func sync(inner: Rect2) -> void:
	if inner != area:
		area = inner
		lines = []
	if stage == null:
		stage = Stage.new()
		add_child(stage)
	if reading:
		if lines.is_empty():
			lines = fold(text_of(reading), _page().size.x - BAR - Style.GAP * 2, TEXT)
		stage.show_these([reading], 1, _big().size)
	else:
		stage.show_these(ids(), COLUMNS, _well(0).size)
	queue_redraw()

func _draw() -> void:
	if stage == null:
		return
	if reading:
		_draw_page()
		return
	for i in back():
		_draw_cell(i)

func _draw_cell(i: int) -> void:
	var id: String = ids()[i]
	var mine := Feats.knows(id)
	var lit := i == choice
	var c := _cell(i)
	Style.plate(self, c, 0.34 if lit else 0.42, i * 5 + 1, lit)
	_recess(_well(i), i, mine)
	var y := _well(i).end.y + 18
	for part in fold(Loot.name_of(id).to_upper(), c.size.x - 20, NAME, Style.HEAD):
		MenuRows.words(self, Vector2(c.get_center().x - Style.wide_of(part, NAME, Style.HEAD) / 2, y), part, NAME, Style.BONE if mine or lit else MenuRows.PALE, Style.HEAD)
		y += 17
	var b := _button(i)
	if mine:
		MenuRows.row(self, b, "LEARN MORE", lit, "", -1.0, 15)
		return
	var hint := fold(Loot.ITEMS[id].hint, c.size.x - 20, Style.SMALL)
	for k in hint.size():
		MenuRows.words(self, Vector2(c.get_center().x - Style.wide_of(hint[k], Style.SMALL) / 2, b.end.y - 4 - (hint.size() - 1 - k) * 17), hint[k], Style.SMALL, MenuRows.AMBER if lit else MenuRows.PALE)

## The hole it stands in: dark behind what is lit, and light behind what is not.
func _recess(r: Rect2, i: int, mine: bool) -> void:
	if mine:
		draw_rect(r, Color(0.022, 0.024, 0.023))
	else:
		draw_texture_rect(_haze(), r, false)
	draw_texture_rect_region(stage.get_texture(), r, stage.part(i))
	Style.bevel(self, r, true, 2.0)

static var _light: GradientTexture2D

static func _haze() -> Texture2D:
	if _light == null:
		_light = GradientTexture2D.new()
		_light.gradient = Gradient.new()
		_light.gradient.colors = PackedColorArray([Color(0.46, 0.48, 0.45), Color(0.15, 0.155, 0.15)])
		_light.fill = GradientTexture2D.FILL_RADIAL
		_light.fill_from = Vector2(0.5, 0.5)
		_light.fill_to = Vector2(0.5, 1.08)
		_light.width = 256
		_light.height = 256
	return _light

func _draw_page() -> void:
	var big := _big()
	_recess(big, 0, true)
	var page := _page()
	draw_rect(_pane(), Color(0.022, 0.024, 0.023))
	Style.bevel(self, _pane(), true, 2.0)
	for i in mini(fits(), lines.size() - top):
		MenuRows.words(self, page.position + Vector2(0, 19 + i * TEXT_LINE), lines[top + i], TEXT, MenuRows.PALE)
	if lines.size() > fits():
		var bar := Rect2(page.end.x - BAR, page.position.y, BAR, page.size.y)
		draw_rect(bar, Color(0.02, 0.02, 0.02))
		Style.bevel(self, bar, true, 1.0)
		Style.plate(self, Rect2(bar.position + Vector2(0, bar.size.y * top / lines.size()), Vector2(BAR, bar.size.y * fits() / lines.size())), 0.8, 2)

## A world of its own with the real things in it, side by side before one camera, so that all
## of them are a single picture. Gone with the page.
class Stage extends SubViewport:
	const TILT := 0.42 ## seen a little from above
	const FULL := 0.86 ## how much of its recess one may take up
	const TURN := 0.35 ## radians a second
	static var _reach := {} ## id -> [its middle, how far it reaches from the axis it turns about, half its height]

	var cam := Camera3D.new()
	var _showing := []
	var _columns := 1
	var _cell := Vector2.ONE
	var _on: Array[Node3D] = []
	var _known: Array[bool] = []
	var _clock := 0.0

	func _init() -> void:
		own_world_3d = true
		transparent_bg = true
		msaa_3d = Viewport.MSAA_4X
		positional_shadow_atlas_size = 0
		render_target_update_mode = SubViewport.UPDATE_ALWAYS
		var env := WorldEnvironment.new()
		env.environment = Environment.new()
		env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		env.environment.ambient_light_color = Color(0.75, 0.82, 0.9)
		env.environment.ambient_light_energy = 0.55
		add_child(env)
		for l: Array in [[Vector3(-0.9, -0.5, 0), 2.4, Color(1.0, 0.95, 0.86)], [Vector3(-0.35, 1.1, 0), 0.9, Color(0.7, 0.82, 1.0)], [Vector3(-0.5, 2.7, 0), 1.6, Color(0.8, 0.9, 1.0)]]:
			var lamp := DirectionalLight3D.new()
			lamp.rotation = l[0]
			lamp.light_energy = l[1]
			lamp.light_color = l[2]
			add_child(lamp)
		cam.projection = Camera3D.PROJECTION_ORTHOGONAL
		cam.position.z = 5.0
		cam.far = 10.0
		add_child(cam)

	## Each gets a cell of this size on the screen.
	func show_these(which: Array, columns: int, cell: Vector2) -> void:
		var rows := ceili(which.size() / float(columns))
		var sharp := get_window().get_screen_transform().get_scale().y if DisplayServer.get_name() != "headless" else 1.0
		var want := Vector2i((cell * Vector2(columns, rows) * sharp).round())
		if want != size:
			size = want
		if which == _showing and cell == _cell:
			return
		_showing = which.duplicate()
		_columns = columns
		_cell = cell
		cam.size = rows
		for n in _on:
			n.queue_free()
		_on.clear()
		_known.clear()
		for i in which.size():
			var id: String = which[i]
			var wide := cell.x / cell.y
			var middle := Node3D.new()
			middle.position = Vector3((i % columns - (columns - 1) / 2.0) * wide, (rows - 1) / 2.0 - i / columns, 0)
			middle.rotation.x = TILT
			var reach := _measure(id)
			var high: float = reach[2] * cos(TILT) + reach[1] * sin(TILT)
			middle.scale = Vector3.ONE * minf(wide / reach[1], 1.0 / high) * FULL / 2.0
			var turn := Node3D.new()
			middle.add_child(turn)
			var m := MeshInstance3D.new()
			m.mesh = Valuable.model(id)[0]
			m.position = -reach[0]
			if not Feats.knows(id):
				var dark := StandardMaterial3D.new()
				dark.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
				dark.albedo_color = Color.BLACK
				m.material_override = dark
			turn.add_child(m)
			add_child(middle)
			_on.append(turn)
			_known.append(Feats.knows(id))
		_process(0.0)

	static func _measure(id: String) -> Array:
		if not _reach.has(id):
			var mesh: ArrayMesh = Valuable.model(id)[0]
			var at := mesh.get_aabb().get_center()
			var far := 0.0
			for i in mesh.get_surface_count():
				for v: Vector3 in mesh.surface_get_arrays(i)[Mesh.ARRAY_VERTEX]:
					far = maxf(far, Vector2(v.x - at.x, v.z - at.z).length())
			_reach[id] = [at, far, mesh.get_aabb().size.y / 2.0]
		return _reach[id]

	## Where the i-th is in the picture.
	func part(i: int) -> Rect2:
		var rows := ceili(_showing.size() / float(_columns))
		var each := Vector2(size) / Vector2(_columns, rows)
		return Rect2(Vector2(i % _columns, i / _columns) * each, each)

	## They go round slowly. A mere shape only sways, or it would often be none.
	func _process(dt: float) -> void:
		_clock += dt
		for i in _on.size():
			_on[i].rotation.y = 0.5 + (_clock * TURN if _known[i] else 0.45 * sin(_clock * 0.7 + i))
