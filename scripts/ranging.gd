class_name Ranging
extends Node3D
## The lidar test room: a cradle to put the lidar in, and a projector that throws
## every dot it has kept onto a screen. Game decides who has the cradle; the rest of
## what happens here is worked out by every computer for itself.
##
## Beside the cradle is a stand for the radar. In there it sweeps by itself, and what it
## finds is drawn over the dots. Either works without the other.
##
## The node stands where four cells meet, with the screen on the wall 4 m along -Z.
## Its furniture follows the same rules as Furniture: wall pieces have their back at
## z = 0, and nothing may touch the global random generator.

const SHEET := Vector2(5.4, 2.48) ## the picture, in metres
const TOP := 2.80 ## of the picture
const SHEET_Z := -3.60
const STAND := Vector3(0, 0, 0.8) ## the pedestal
const DOCK := Vector3(0, 1.20, 0.8) ## where the lidar lies, lens to the screen
const POST := Vector3(-0.95, 0, 0.8) ## the stand for the radar
const SCOPE := Vector3(-0.95, 1.21, 0.8) ## and the radar on it, its face to you
const LENS := Vector3(0, 2.50, 0.22)
const PIXELS := Vector2i(1280, 588)
const ROLLED := 0.10 ## how much of the sheet always hangs out
const SWEEP := 2.6 ## seconds the dots take to come in
# The whole plan for a while, then what is round this room, larger; then all of it
# again, tipped up and swinging to and fro.
const PLAN := 9.0
const TIP := 3.0
const NEAR := 7.0
const SWING := 15.0
const CLOSE := 17.0 ## metres each way in the larger one
const MARK := Color(1.0, 0.66, 0.22)
const PLAN_FAR := Facility.GH * Facility.CELL + 1.0 ## dots past the hatch do not count for the framing

var game: Game
var index := 0 ## its place in Facility.rangings
var cradle := Cradle.new()
var stand := Cradle.new()
var on := false ## the projector runs: either of them is in
var lidar_in := false
var radar_in := false
var radar_dead := false ## its battery is empty
var echoes: Array[Dictionary] = [] ## {node, kind, age, life}: what it has found
var holder := 0 ## whose dots these are
var shown := 0 ## how many are on the screen
var fan := 0.0 ## each of these goes from 0 (off) to 1, one after the other
var drop := 0.0
var lamp := 0.0
var collapse := 0.0
var clock := 0.0 ## since the dots began to come in
var box := AABB()
var view := SubViewport.new()
var cam := Camera3D.new()
var _known := -1 ## which state of our own lidar is on show
var _lost := PackedByteArray() ## a teammate's dots that are gone again, one bit each
var _of := 0 ## and how many dots that was about
var _dots := MeshInstance3D.new()
var _dot_mat := _look("ranging_dots")
var _worth := MeshInstance3D.new() ## those on valuables once more, in amber
var _worth_mat := _look("ranging_worth")
var _screen_mat := _look("ranging_screen")
var _beam_mat := _look("ranging_beam")
var _sheet := MeshInstance3D.new()
var _batten: Node3D
var _hung := StaticBody3D.new() ## the part of the sheet the lidar can hit
var _beam := MeshInstance3D.new()
var _light := SpotLight3D.new()
var _leak := OmniLight3D.new()
var _seen := VisibleOnScreenNotifier3D.new()
var _unit := MeshInstance3D.new() ## the lidar, while it is docked
var _you := Node3D.new()
var _ring: MeshInstance3D
var _count := Label.new()
var _whir: AudioStreamPlayer3D
var _glass := StandardMaterial3D.new() ## the lens
var _ready_lamp := StandardMaterial3D.new()
var _noise_in := 0.0
var _far := 1.0 ## from here to the furthest dot
var _odd := false
var _inner := AABB() ## round the dots alone
var _scope := MeshInstance3D.new() ## the radar, while it is docked
var _aerial := MeshInstance3D.new()
var _hand := MeshInstance3D.new() ## its sweep, in the picture
var _swept := 0.0 ## seconds it has been sweeping
var _radar_lamp := StandardMaterial3D.new()
var _hang := 0.0 ## where the sheet was last put

## What you put it in. It knows who may.
class Cradle extends StaticBody3D:
	var room: Ranging
	var radar := false
	var other: Cradle ## they stand side by side: the one you look at more squarely has the say

	func _holder() -> int:
		return room.game.docked(room.index, radar)

	func _offers() -> bool:
		var p := room.game.player
		return _holder() == p.peer_id or _holder() == 0 and (p.has_radar() if radar else p.has_lidar())

	func _squarely() -> float:
		var p := room.game.player
		var to := (global_position - p.global_position).slide(Vector3.UP)
		return to.normalized().dot(-p.global_basis.z) if to.length() < 2.4 else -1.0

	func prompt() -> String:
		var g := room.game
		if g == null or not g.player.alive or not _offers() or (other._offers() and other._squarely() > _squarely()):
			return ""
		return "[%s] %s %s" % [Settings.key("interact"), "DOCK" if _holder() == 0 else "TAKE", "RADAR" if radar else "LIDAR"]

	func interact(g: Game) -> void:
		g.request_dock(_holder() == 0, radar)

static func _look(id: String) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/%s.gdshader" % id)
	return m

# --- Putting it together ---

## Called while the building is made. Finds a stretch of wall for the screen that has
## no doorway in it, and furnishes the rest of the room around that.
static func furnish(f: Facility) -> void:
	for room in f.rooms:
		if room.kind != Facility.Kind.RANGING:
			continue
		var after := randi() # some engine nodes draw random numbers too, but only with a real screen
		var spot := _wall_for_screen(f, room.rect)
		var r := Ranging.new()
		f.add_child(r)
		r.position = f._corner_pos(spot[0])
		r.rotation.y = atan2(-spot[1].x, -spot[1].y)
		r.index = f.rangings.size()
		f.rangings.append(r)
		_shell(f, room.rect)
		_stand_round(f, room.rect, spot[0], spot[1])
		seed(after)

## The two cells on the far side of a corner, seen from there.
static func _front(o: Vector2i, d: Vector2i) -> Array[Vector2i]:
	var side := Vector2i(-d.y, d.x)
	var out: Array[Vector2i] = []
	for c: Vector2i in [o, o - Vector2i.ONE, o - Vector2i.RIGHT, o - Vector2i.DOWN]:
		var to := Vector2(c) + Vector2(0.5, 0.5) - Vector2(o)
		if to.dot(d) > 0.0:
			out.append(c)
	out.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return Vector2(a).dot(side) < Vector2(b).dot(side))
	return out

## [where four cells meet, the way to the screen]
static func _wall_for_screen(f: Facility, rect: Rect2i) -> Array[Vector2i]:
	var best: Array[Vector2i] = [rect.position + Vector2i.ONE, Vector2i.UP]
	var most := -1
	for x in range(1, rect.size.x):
		for y in range(1, rect.size.y):
			var o := rect.position + Vector2i(x, y)
			for d in Facility.DIRS:
				var whole := _front(o, d).filter(func(c: Vector2i) -> bool: return f.wall_dirs(c).has(d)).size()
				# A blank wall first of all, and then room to stand back from it
				var worth := whole * 100 + _depth_behind(rect, o, d)
				if worth > most:
					most = worth
					best = [o, d]
	return best

static func _depth_behind(rect: Rect2i, o: Vector2i, d: Vector2i) -> int:
	var back := o - rect.position if d.x + d.y > 0 else rect.end - o
	return back.x if d.x != 0 else back.y

## Everything painted black, with a pale grid to measure by.
static func _shell(f: Facility, rect: Rect2i) -> void:
	var black := Looks.paint(Color(0.040, 0.042, 0.045), 0.85)
	var line := Looks.paint(Color(0.23, 0.235, 0.23), 0.95)
	var k := Kit.new()
	var size := Vector3(rect.size.x, 0, rect.size.y) * Facility.CELL
	var mid := Vector3(rect.position.x, 0, rect.position.y) * Facility.CELL + size / 2
	var inner := size - Vector3(1, 0, 1) * Facility.WALL_T
	k.box(mid + Vector3.UP * 0.003, inner + Vector3.UP * 0.01, Looks.paint(Color(0.045, 0.046, 0.048), 0.8), false, Basis(), 0.0)
	k.box(mid + Vector3.UP * (Facility.WALL_H - 0.012), inner + Vector3.UP * 0.024, black, false, Basis(), 0.0)
	for x in rect.size.x:
		for y in rect.size.y:
			var c := rect.position + Vector2i(x, y)
			for d in Facility.DIRS:
				if rect.has_point(c + d):
					continue
				var out := Vector3(d.x, 0, d.y)
				var turn := Basis(Vector3.UP, atan2(-out.x, -out.z)) # +Z into the room
				var face := f.cell_pos(c) + out * (Facility.CELL / 2 - Facility.WALL_T / 2 - 0.015)
				if f.is_open(c, c + d): # round the doorway
					for s: float in [-1.0, 1.0]:
						k.box(face + turn * Vector3(s * 1.56, 1.5, 0), Vector3(0.88, 3.0, 0.03), black, false, turn, 0.0)
					k.box(face + Vector3.UP * (Facility.WALL_H + Facility.DOOR_H + 0.12) / 2, Vector3(2.3, Facility.WALL_H - Facility.DOOR_H - 0.12, 0.03), black, false, turn, 0.0)
					continue
				k.box(face + Vector3.UP * 1.5, Vector3(4.0, 3.0, 0.03), black, false, turn, 0.0)
				for i in 8:
					k.screen(face + turn * Vector3(-1.75 + i * 0.5, 1.5, 0.017), Vector2(0.008, 2.9), line, turn)
				for i in 5:
					k.screen(face + turn * Vector3(0, 0.5 + i * 0.5, 0.017), Vector2(4.0, 0.014 if i == 1 else 0.008), line, turn)
	f._put(k, Vector3.ZERO)

## Along the other walls. One deep thing to a cell at most, and flat charts beside it.
static func _stand_round(f: Facility, rect: Rect2i, o: Vector2i, d: Vector2i) -> void:
	var front := _front(o, d)
	var deep := ["rng_rail", "rng_rack", "dev_bench", "rng_rail", "dev_shelves"]
	var charts := 0
	for near: bool in [true, false]:
		for x in rect.size.x:
			for y in rect.size.y:
				var c := rect.position + Vector2i(x, y)
				if front.has(c) != near:
					continue
				var walls := f.wall_dirs(c)
				var full := near # nothing to stand in the way of the picture
				for w in walls.size():
					if near and walls[w] == d:
						f.used.get_or_add(c, []).append(d)
						f.depth[[c, d]] = 9.0
					elif full or deep.is_empty():
						f._stand("rng_chart", c, w, charts % 3)
						charts += 1
					else:
						f._stand(deep.pop_front(), c, w, 1)
						full = true

func _ready() -> void:
	_model()
	_hang_sheet()
	_make_picture()
	_make_light()
	cradle.room = self
	cradle.position = STAND
	stand.room = self
	stand.radar = true
	stand.position = POST
	cradle.other = stand
	stand.other = cradle
	for c: Cradle in [cradle, stand]:
		c.add_to_group("interactable")
		add_child(c)
	_unit.position = DOCK
	_unit.mesh = ArrayMesh.new()
	_unit.visible = false
	add_child(_unit)
	_scope.position = SCOPE
	_scope.rotation.x = -0.35
	_scope.mesh = ArrayMesh.new()
	_scope.visible = false
	add_child(_scope)
	_aerial.position = Vector3(0, 0.10, -0.035)
	_scope.add_child(_aerial)
	_whir = Sfx.loop_at("projector_fan", self, -60.0, 14.0)
	_whir.position = LENS
	_apply()

## Cradle, projector and all that joins them, in one piece.
func _model() -> void:
	var steel := Heavy.steel()
	var iron := Heavy.iron()
	var rubber := Looks.paint(Color(0.03, 0.03, 0.032), 0.95)
	var ochre := Looks.paint(Color(0.42, 0.31, 0.05), 0.55)
	var white := Looks.paint(Color(0.50, 0.50, 0.47), 0.9)
	var face := Basis(Vector3.RIGHT, PI / 2)
	var post := Kit.new() # the pedestal, about its own foot
	post.cyl(Vector3(0, 0.03, 0), 0.40, 0.06, iron, false, Basis(), 0.38, 28)
	for i in 8:
		var a := (i + 0.5) * TAU / 8
		post.cyl(Vector3(cos(a) * 0.335, 0.07, sin(a) * 0.335), 0.022, 0.03, steel, false, Basis(), -1.0, 6)
	post.cyl(Vector3(0, 0.11, 0), 0.24, 0.10, iron, false, Basis(), 0.16, 24)
	post.cyl(Vector3(0, 0.50, 0), 0.115, 0.80, steel, false, Basis(), -1.0, 24)
	for y: float in [0.30, 0.72]:
		post.cyl(Vector3(0, y, 0), 0.13, 0.05, iron, false, Basis(), -1.0, 24)
	for x: float in [-0.13, 0.13]: # conduits up its sides
		post.pipe(Vector3(x, 0.10, 0.06), Vector3(x, 0.88, 0.06), 0.02, rubber)
	post.box(Vector3(0, 0.94, 0), Vector3(0.50, 0.10, 0.56), steel, false, Basis(), 0.018)
	post.box(Vector3(0, 0.995, 0), Vector3(0.44, 0.02, 0.50), iron, false, Basis(), 0.004)
	for z: float in [-0.13, 0.10]: # two forks for the lidar, its grip hanging between
		for x: float in [-0.076, 0.076]:
			post.box(Vector3(x, 1.09, z), Vector3(0.026, 0.19, 0.034), steel, false, Basis(), 0.004)
			post.box(Vector3(x * 0.88, 1.18, z), Vector3(0.012, 0.07, 0.038), rubber, false, Basis(), 0.0)
			post.cyl(Vector3(x * 1.35, 1.15, z), 0.018, 0.03, ochre, false, Heavy.SIDE, -1.0, 10) # clamps
	post.box(Vector3(0, 1.045, -0.21), Vector3(0.20, 0.08, 0.05), iron, false, Basis(), 0.006) # reads it through the lens
	post.ring(Vector3(0, 1.20, -0.235), 0.075, 0.013, steel, face, 24)
	post.pipe(Vector3(0, 1.05, -0.235), Vector3(0, 1.13, -0.235), 0.014, steel)
	var desk := Basis(Vector3.RIGHT, 0.6) # a sloping face towards whoever stands there
	post.box(Vector3(0, 0.955, 0.30), Vector3(0.44, 0.15, 0.03), iron, false, desk, 0.006)
	for i in 4:
		post.cyl(Vector3(-0.16 + i * 0.055, 0.965, 0.318), 0.016, 0.024, [ochre, rubber, rubber, steel][i], false, desk * face, -1.0, 12)
	post.box(Vector3(0.125, 0.965, 0.315), Vector3(0.11, 0.07, 0.012), rubber, false, desk, 0.0)
	post.box(Vector3(0.165, 0.925, 0.345), Vector3(0.030, 0.012, 0.006), _ready_lamp, false, desk, 0.0)
	post.solid_box(Vector3(0, 0.60, 0), Vector3(0.52, 1.2, 0.60))
	var built := post.mesh()
	Kit.fit(cradle, built, post.solids)
	Kit.scannable(cradle, Kit.outline(built))
	var side := Kit.new() # the stand for the radar: thinner, bolted on later by somebody else
	side.cyl(Vector3(0, 0.02, 0), 0.22, 0.04, iron, false, Basis(), 0.20, 24)
	for i in 4:
		var a := (i + 0.5) * TAU / 4
		side.cyl(Vector3(cos(a) * 0.17, 0.05, sin(a) * 0.17), 0.018, 0.026, steel, false, Basis(), -1.0, 6)
	side.cyl(Vector3(0, 0.48, 0), 0.045, 0.90, steel, false, Basis(), -1.0, 18)
	side.cyl(Vector3(0, 0.62, 0), 0.056, 0.05, iron, false, Basis(), -1.0, 18)
	side.box(Vector3(0, 0.94, 0), Vector3(0.24, 0.04, 0.20), iron, false, Basis(), 0.008)
	for x: float in [-0.108, 0.108]: # two arms it hangs between by its case
		side.box(Vector3(x, 1.08, -0.02), Vector3(0.022, 0.30, 0.05), steel, false, Basis(), 0.004)
		side.box(Vector3(x * 0.90, 1.20, -0.02), Vector3(0.012, 0.07, 0.055), rubber, false, Basis(), 0.0)
		side.cyl(Vector3(x * 1.17, 1.20, -0.02), 0.018, 0.028, ochre, false, Heavy.SIDE, -1.0, 10)
	side.box(Vector3(0, 0.965, 0.085), Vector3(0.10, 0.05, 0.03), rubber, false, Basis(), 0.004)
	side.box(Vector3(0, 0.970, 0.102), Vector3(0.030, 0.012, 0.006), _radar_lamp, false, Basis(), 0.0)
	var lead: Array[Vector3] = [Vector3(0.04, 0.90, 0), Vector3(0.10, 0.45, 0.02), Vector3(0.18, 0.05, 0.02), Vector3(0.62, 0.035, 0.0)] # across to the cradle
	for i in lead.size() - 1:
		side.pipe(lead[i], lead[i + 1], 0.012, rubber)
	side.solid_box(Vector3(0, 0.62, 0), Vector3(0.28, 1.24, 0.28))
	var beside := side.mesh()
	Kit.fit(stand, beside, side.solids)
	Kit.scannable(stand, Kit.outline(beside))

	var k := Kit.new()
	# The cables cross to a mast, go up it, and along the ceiling to the projector
	k.pipe(Vector3(1.18, 0.0, 0.55), Vector3(1.18, 3.0, 0.55), 0.032, steel)
	k.box(Vector3(1.18, 0.015, 0.55), Vector3(0.18, 0.03, 0.18), iron)
	for y: float in [0.5, 1.5, 2.5]:
		k.box(Vector3(1.18, y, 0.55), Vector3(0.09, 0.05, 0.09), iron, false, Basis(), 0.006)
	var loom: Array[Vector3] = [Vector3(0.22, 0.90, 0.84), Vector3(0.36, 0.40, 0.80), Vector3(0.62, 0.07, 0.70), Vector3(1.04, 0.05, 0.60), Vector3(1.13, 0.40, 0.60), Vector3(1.13, 2.70, 0.60), Vector3(1.02, 2.88, 0.62), Vector3(0.62, 2.80, 0.72), Vector3(0.26, 2.66, 0.86)]
	for n in 3:
		for i in loom.size() - 1:
			var shift := Vector3(0.018 * (n - 1), 0.012 * n, 0.02 * (n - 1))
			k.pipe(loom[i] + shift, loom[i + 1] + shift, 0.011, [rubber, rubber, ochre][n])
	_projector(k, steel, iron, rubber)
	# The roller the screen comes out of
	var w := SHEET.x
	k.box(Vector3(0, 2.90, SHEET_Z), Vector3(w + 0.36, 0.17, 0.20), steel, false, Basis(), 0.02)
	for x: float in [-1.0, 1.0]:
		k.box(Vector3(x * (w / 2 + 0.20), 2.88, SHEET_Z), Vector3(0.10, 0.24, 0.24), iron, false, Basis(), 0.012)
		k.box(Vector3(x * (w / 2 + 0.10), 1.55, SHEET_Z - 0.08), Vector3(0.045, 2.5, 0.05), iron, false, Basis(), 0.004) # guides
		for i in 12: # a levelling staff beside it, black and white by turns
			k.box(Vector3(x * (w / 2 + 0.42), 0.125 + i * 0.25, -3.80), Vector3(0.14, 0.25, 0.05 if i % 2 else 0.09), white if i % 2 else rubber, false, Basis(), 0.0)
	# Metres on the floor, from the lens to the wall
	k.box(Vector3(0, 0.009, -1.45), Vector3(0.05, 0.006, 3.7), white, false, Basis(), 0.0)
	for i in 4:
		var z := LENS.z - 1.0 - i
		k.box(Vector3(0, 0.0095, z), Vector3(0.9 if i % 2 else 0.5, 0.006, 0.05), white, false, Basis(), 0.0)
		k.text(Vector3(0.62, 0.014, z), str(i + 1), 0.22, white, Basis(Vector3.RIGHT, -PI / 2))
	var ring := Vector3(STAND.x, 0.009, STAND.z)
	k.ring(ring, 0.62, 0.02, Looks.paint(Color(0.42, 0.31, 0.05), 0.9), Basis.from_scale(Vector3(1, 0.3, 1)), 40)
	# A cable run along the floor to the foot of the screen, under a tread plate
	k.box(Vector3(-0.42, 0.012, -1.4), Vector3(0.16, 0.024, 3.9), iron, false, Basis(), 0.006)
	k.box(Vector3(-0.42, 0.05, -3.55), Vector3(0.30, 0.10, 0.24), steel)
	var body := StaticBody3D.new()
	add_child(body)
	var whole := k.mesh()
	Kit.fit(body, whole, k.solids)
	Kit.scannable(body, Kit.outline(whole))

## Slung from the ceiling: a cast case with one big lens, two small ones and a chimney.
func _projector(k: Kit, steel: Material, iron: Material, rubber: Material) -> void:
	var face := Basis(Vector3.RIGHT, PI / 2)
	var c := LENS + Vector3(0, 0.02, 0.56)
	k.box(c, Vector3(0.62, 0.30, 0.82), steel, false, Basis(), 0.03)
	k.box(c + Vector3(0, -0.165, 0.05), Vector3(0.50, 0.05, 0.60), iron, false, Basis(), 0.012)
	k.box(c + Vector3(0, 0, -0.42), Vector3(0.56, 0.25, 0.04), iron, false, Basis(), 0.01)
	k.box(Vector3(0, 2.965, c.z), Vector3(0.80, 0.05, 1.0), iron, false, Basis(), 0.01)
	for x: float in [-0.36, 0.36]:
		for z: float in [-0.34, 0.34]:
			k.pipe(c + Vector3(x, -0.12, z), Vector3(x, 2.96, c.z + z), 0.012, iron)
		k.box(c + Vector3(x * 0.95, -0.12, 0), Vector3(0.07, 0.03, 0.78), iron, false, Basis(), 0.004)
		for i in 9: # vents down both sides
			k.box(c + Vector3(signf(x) * 0.312, 0.02, -0.24 + i * 0.06), Vector3(0.012, 0.17, 0.022), rubber, false, Basis(), 0.0)
	var tilt := Basis(Vector3.RIGHT, PI / 2 - 0.2) # looking slightly down
	k.cyl(LENS + Vector3(0, 0.02, 0.07), 0.105, 0.20, iron, false, tilt, -1.0, 28)
	k.cyl(LENS + Vector3(0, 0.0, 0.0), 0.120, 0.06, steel, false, tilt, -1.0, 28)
	k.cyl(LENS + Vector3(0, -0.002, -0.028), 0.092, 0.012, _glass, false, tilt, -1.0, 28)
	for x: float in [-0.20, 0.20]:
		k.cyl(LENS + Vector3(x, 0.03, 0.09), 0.050, 0.12, iron, false, face, -1.0, 18)
		k.cyl(LENS + Vector3(x, 0.03, 0.03), 0.040, 0.012, Looks.paint(Color(0.02, 0.03, 0.05), 0.05), false, face, -1.0, 18)
	k.cyl(c + Vector3(0.12, 0.22, 0.22), 0.09, 0.22, iron, false, Basis(), -1.0, 18)
	k.box(c + Vector3(0, -0.02, 0.425), Vector3(0.40, 0.16, 0.02), rubber, false, Basis(), 0.0)

func _hang_sheet() -> void:
	var quad := QuadMesh.new()
	quad.size = SHEET
	quad.center_offset = Vector3(0, -SHEET.y / 2, 0)
	_sheet.mesh = quad
	_sheet.material_override = _screen_mat
	_sheet.position = Vector3(0, TOP, SHEET_Z)
	_sheet.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_sheet)
	_screen_mat.set_shader_parameter("noise_tex", Looks.noise())
	_screen_mat.set_shader_parameter("picture", view.get_texture())
	var k := Kit.new()
	k.box(Vector3.ZERO, Vector3(SHEET.x + 0.12, 0.07, 0.05), Looks.paint(Color(0.055, 0.06, 0.065), 0.5, 0.0, true), false, Basis(), 0.012)
	k.ring(Vector3(0, -0.07, 0), 0.04, 0.008, Looks.paint(Color(0.40, 0.41, 0.42), 0.4, 0.85, true), Basis(Vector3.RIGHT, PI / 2), 14)
	_batten = MeshInstance3D.new()
	(_batten as MeshInstance3D).mesh = k.mesh()
	add_child(_batten)
	_hung.collision_layer = 16
	_hung.collision_mask = 0
	var c := CollisionShape3D.new()
	c.shape = BoxShape3D.new()
	c.shape.size = Vector3(SHEET.x, SHEET.y, 0.03)
	c.position.y = -SHEET.y / 2
	_hung.add_child(c)
	_hung.position = _sheet.position
	add_child(_hung)

## The world inside the picture.
func _make_picture() -> void:
	view.own_world_3d = true
	view.size = PIXELS
	view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	view.positional_shadow_atlas_size = 0
	add_child(view)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color.BLACK
	view.add_child(env)
	cam.fov = 26.0
	cam.near = 1.0
	cam.far = 900.0
	view.add_child(cam)
	_dots.material_override = _dot_mat
	_dots.custom_aabb = AABB(Vector3(-100, -20, -100), Vector3(400, 60, 400))
	_dot_mat.set_shader_parameter("tall", float(PIXELS.y))
	_dots.mesh = ArrayMesh.new()
	view.add_child(_dots)
	_worth.material_override = _worth_mat
	_worth.custom_aabb = _dots.custom_aabb
	_worth_mat.set_shader_parameter("tall", float(PIXELS.y))
	_worth_mat.render_priority = 1
	view.add_child(_worth)
	var ink := Looks.glow(MARK)
	var k := Kit.new() # you: a pin on the map
	k.ball(Vector3(0, 1.5, 0), Vector3.ONE * 0.5, ink, 12)
	k.pipe(Vector3.ZERO, Vector3(0, 1.5, 0), 0.10, ink)
	var pin := MeshInstance3D.new()
	pin.mesh = k.mesh()
	_you.add_child(pin)
	k = Kit.new()
	k.ring(Vector3(0, 0.1, 0), 1.0, 0.09, ink, Basis(), 32)
	_ring = MeshInstance3D.new()
	_ring.mesh = k.mesh()
	_you.add_child(_ring)
	view.add_child(_you)
	_hand.mesh = _fan()
	var glow := _bright()
	glow.vertex_color_use_as_albedo = true
	_hand.material_override = glow
	_hand.visible = false
	view.add_child(_hand)
	_count.add_theme_font_override("font", Style.DIAL)
	_count.add_theme_font_size_override("font_size", 30)
	_count.add_theme_color_override("font_color", Color(0.50, 0.68, 0.70))
	_count.position = Vector2(34, PIXELS.y - 62)
	view.add_child(_count)

## Something in the picture that shines, whatever lies on top of it.
static func _bright() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.no_depth_test = true
	return m

## The hand of the sweep, lying flat and pointing along -Z, with what trails behind it;
## and a thin circle as far as it reaches.
static func _fan() -> ArrayMesh:
	var s := SurfaceTool.new()
	s.begin(Mesh.PRIMITIVE_TRIANGLES)
	var red: Color = Radar.LOOKS[Radar.PULSE][0]
	var far := Vector3.FORWARD * Tuning.DOCK_RADAR_RANGE
	for i in 31: # a bright edge, and then fainter and fainter
		s.set_color(Color(red * (0.34 * pow(1.0 - (i - 1) / 30.0, 2.0) if i > 0 else 0.8), 1.0))
		var from := 0.012 + (i - 1) * 0.03 if i > 0 else 0.0
		for p: Vector3 in [Vector3.ZERO, far.rotated(Vector3.UP, from), far.rotated(Vector3.UP, 0.012 + i * 0.03)]:
			s.add_vertex(p)
	s.set_color(Color(red * 0.28, 1.0))
	for i in 90:
		var a := far.rotated(Vector3.UP, i * TAU / 90)
		var b := far.rotated(Vector3.UP, (i + 1) * TAU / 90)
		for p: Vector3 in [a, b, b * 0.992, a, b * 0.992, a * 0.992]:
			s.add_vertex(p)
	return s.commit()

func _make_light() -> void:
	# The beam: the picture on its way to the screen, seen in the dust. A stack of thin
	# sheets, each carrying its own line of it.
	var fine := SurfaceTool.new()
	fine.begin(Mesh.PRIMITIVE_TRIANGLES)
	var z := SHEET_Z + 0.03
	for i in 13:
		var y := TOP - SHEET.y * (i + 0.5) / 13.0
		for p: Vector3 in [LENS, Vector3(-SHEET.x / 2, y, z), Vector3(SHEET.x / 2, y, z)]:
			fine.add_vertex(p)
	for i in 9:
		var x := SHEET.x * ((i + 0.5) / 9.0 - 0.5)
		for p: Vector3 in [LENS, Vector3(x, TOP, z), Vector3(x, TOP - SHEET.y, z)]:
			fine.add_vertex(p)
	_beam.mesh = fine.commit()
	_beam.material_override = _beam_mat
	_beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_beam)
	_beam_mat.set_shader_parameter("picture", view.get_texture())
	_beam_mat.set_shader_parameter("noise_tex", Looks.noise())
	_beam_mat.set_shader_parameter("lens", LENS)
	_beam_mat.set_shader_parameter("top_left", Vector3(-SHEET.x / 2, TOP, z))
	_beam_mat.set_shader_parameter("sheet", SHEET)
	# What comes back off the screen. This is what gives you away through the door.
	_light.light_color = Color(0.62, 0.84, 0.90)
	_light.spot_range = 15.0
	_light.spot_angle = 82.0
	_light.spot_angle_attenuation = 0.5
	_light.spot_attenuation = 0.9
	Graphics.soft(_light, 0.5)
	_light.light_specular = 0.3
	_light.light_volumetric_fog_energy = 0.7
	_light.shadow_enabled = true
	_light.position = Vector3(0, 1.75, SHEET_Z + 0.25)
	_light.rotation.y = PI
	add_child(_light)
	_leak.light_color = Color(1.0, 0.72, 0.42)
	_leak.omni_range = 1.5
	_leak.position = LENS + Vector3(0, 0.1, 0.5)
	_leak.light_specular = 0.0
	add_child(_leak)
	_glass.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_ready_lamp.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_radar_lamp.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_seen.aabb = AABB(Vector3(-SHEET.x / 2, 0.2, SHEET_Z), Vector3(SHEET.x, 2.7, 4.0))
	add_child(_seen)

# --- Docking ---

## Somebody has put a lidar in, or (0) it is out again.
func dock(by: int) -> void:
	var was := lidar_in
	lidar_in = by != 0
	if lidar_in:
		holder = by
		_known = -1
		_lost.clear()
		_of = 0
		clock = 0.0
		_refresh()
		if _unit.mesh.get_surface_count() == 0:
			_unit.mesh = Research.lidar()
		Sfx.play_at("dock", self, to_global(DOCK), -2.0, 20.0)
	elif was:
		if radar_in: # the picture goes on without them; otherwise they fade with it
			_load(PackedVector3Array())
		Sfx.play_at("dock", self, to_global(DOCK), -5.0, 18.0, 1.2)
	_unit.visible = lidar_in
	_power()

## The same for a radar, on the stand.
func dock_radar(by: int) -> void:
	var was := radar_in
	radar_in = by != 0
	radar_dead = false
	if radar_in:
		_swept = 0.0
		if not lidar_in:
			clock = 0.0
			_load(PackedVector3Array())
		if _scope.mesh.get_surface_count() == 0:
			_scope.mesh = Research.radar()
			_aerial.mesh = Research.aerial()
		Sfx.play_at("dock", self, to_global(SCOPE), -2.0, 20.0, 1.1)
	elif was:
		Sfx.play_at("dock", self, to_global(SCOPE), -5.0, 18.0, 1.3)
		for e in echoes:
			e.node.queue_free()
		echoes.clear()
	_scope.visible = radar_in
	_frame()
	_power()

## The projector starts with the first of them, and stops after the last.
func _power() -> void:
	var was := on
	on = lidar_in or radar_in
	if on and not was:
		collapse = 0.0
		lamp = 0.0
		_noise_in = 1.0
		Sfx.play_at("projector_start", self, to_global(LENS), -9.0, 18.0)
		add_to_group("radar_contact") # it has a motor
	elif was and not on:
		Sfx.play_at("projector_stop", self, to_global(LENS), -10.0, 16.0)
		remove_from_group("radar_contact")

## The docked radar has found something.
func echo(at: Vector3, kind: int) -> void:
	if not radar_in:
		return
	for e in echoes.filter(func(e: Dictionary) -> bool: return e.at == at): # a panel, once more
		e.node.queue_free()
		echoes.erase(e)
	var node := Node3D.new()
	view.add_child(node)
	node.position = at
	var ink := _bright()
	var pin := MeshInstance3D.new()
	if kind == Radar.PULSE: # round and ringing for what has a pulse, square for what is bolted down
		pin.mesh = SphereMesh.new()
		var ring := MeshInstance3D.new()
		ring.mesh = TorusMesh.new()
		ring.mesh.inner_radius = 0.86
		ring.mesh.outer_radius = 1.0
		ring.material_override = ink
		node.add_child(ring)
	else:
		pin.mesh = BoxMesh.new()
	pin.material_override = ink
	node.add_child(pin)
	node.move_child(pin, 0)
	echoes.append({"node": node, "at": at, "kind": kind, "age": 0.0, "life": Radar.life(kind), "ink": ink})
	_draw_echo(echoes.back())
	if kind == Radar.PULSE:
		Sfx.play_at("ping", self, to_global(SCOPE), -8.0, 18.0)

func _draw_echo(e: Dictionary) -> void:
	var left: float = 1.0 - e.age / e.life
	e.ink.albedo_color = Color(Radar.LOOKS[e.kind][0] * 1.3, left)
	e.node.scale = Vector3.ONE * cam.position.distance_to(e.at) * 0.013
	if e.kind == Radar.PULSE:
		(e.node.get_child(1) as Node3D).scale = Vector3.ONE * lerpf(1.0, 2.8, minf(1.0, e.age / 1.2))

func mine() -> bool:
	return lidar_in and game != null and holder == game.player.peer_id

## Our own lidar has lost dots since, or a teammate says theirs has.
func _refresh() -> void:
	if mine():
		if _known == game.player.lidar.changes:
			return
		_known = game.player.lidar.changes
		_load(game.player.lidar.kept())
		if game.co_op():
			var note := game.player.lidar.lost()
			if note.count(0) < note.size():
				game.share_lost(game.player.lidar.count, note)
		return
	_load(survivors(game.record.others.get(holder, PackedVector3Array()), _of, _lost))

func told_lost(by: int, of: int, bits: PackedByteArray) -> void:
	if lidar_in and by == holder and not mine():
		_of = of
		_lost = bits
		_refresh()

## Everybody has every teammate's dots, but not which of them have been washed away,
## garbled or forgotten since. `bits` has one for each of the newest `of`, oldest first.
static func survivors(all: PackedVector3Array, of: int, bits: PackedByteArray) -> PackedVector3Array:
	all = all.slice(-(of if of > 0 else Tuning.LIDAR_MAX_DOTS))
	if bits.is_empty():
		return all
	var out := PackedVector3Array()
	var late := of - all.size()
	for i in all.size():
		var n := i + late
		if n >> 3 >= bits.size() or bits[n >> 3] >> (n & 7) & 1 == 0:
			out.append(all[i])
	return out

func _load(points: PackedVector3Array) -> void:
	var amber := game.record.amber if game else {}
	if not amber.is_empty(): # nor those on something that has been taken
		points = PackedVector3Array(Array(points).filter(func(p: Vector3) -> bool: return amber.get(p, true)))
	shown = points.size()
	var here := global_position
	_inner = AABB(here, Vector3.ZERO).grow(9.0)
	_inner.position.y = 0.0
	_inner.size.y = Facility.WALL_H
	_far = 20.0
	for p in points:
		if p.z < PLAN_FAR:
			_inner = _inner.expand(Vector3(p.x, clampf(p.y, 0.0, Facility.WALL_H), p.z))
		_far = maxf(_far, here.distance_to(p))
	_frame()
	_dots.mesh = ArrayMesh.new()
	_worth.mesh = null
	if points.is_empty():
		return
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = points
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_POINTS, a)
	_dots.mesh = m
	if amber.is_empty():
		return
	a[Mesh.ARRAY_VERTEX] = PackedVector3Array(Array(points).filter(func(p: Vector3) -> bool: return amber.has(p)))
	if a[Mesh.ARRAY_VERTEX].is_empty():
		return
	var w := ArrayMesh.new()
	w.add_surface_from_arrays(Mesh.PRIMITIVE_POINTS, a)
	_worth.mesh = w

## What the picture has to hold: the dots, and as much of the building as the radar reaches.
func _frame() -> void:
	box = _inner
	if radar_in and game:
		var all := game.facility.bounds()
		var r := Tuning.DOCK_RADAR_RANGE
		var reach := Rect2(global_position.x - r, global_position.z - r, r * 2, r * 2).intersection(Rect2(Vector2(all.position) * Facility.CELL, Vector2(all.size) * Facility.CELL))
		box = box.merge(AABB(Vector3(reach.position.x, 0, reach.position.y), Vector3(reach.size.x, Facility.WALL_H, reach.size.y)))

# --- While it runs ---

func _physics_process(dt: float) -> void:
	if not on or game == null or game.state != Game.State.PLAY:
		return
	if mine(): # it sits on its charger, under the fan
		var l := game.player.lidar
		l.charge = minf(1.0, l.charge + dt / Tuning.DOCK_CHARGE_TIME)
		l.heat = maxf(0.0, l.heat - dt / Tuning.DOCK_COOL_TIME)
	_noise_in -= dt
	if _noise_in <= 0.0 and multiplayer.is_server():
		_noise_in = Tuning.PROJECTOR_NOISE_EVERY
		if not game.unnoticed(game.players.get(holder)):
			NoiseBus.emit_noise(global_position, Tuning.NOISE_PROJECTOR, not game.escaping) # by then only one more machine

func _process(dt: float) -> void:
	if on and game.state != Game.State.PLAY:
		dock(0)
		dock_radar(0)
	if not on and fan <= 0.0 and drop <= 0.0:
		return
	if radar_in:
		if not radar_dead:
			_swept += dt
			_aerial.rotation.y = -TAU * _swept / Tuning.RADAR_SWEEP_TIME
		for e in echoes:
			e.age += dt
			if e.age >= e.life:
				e.node.queue_free()
		echoes = echoes.filter(func(e: Dictionary) -> bool: return e.age < e.life)
	if on:
		_refresh_own()
		fan = move_toward(fan, 1.0, dt / 2.2)
		if fan > 0.15:
			drop = move_toward(drop, 1.0, dt / 1.5)
		if drop >= 1.0:
			if lamp == 0.0:
				Sfx.play_at("lamp_strike", self, to_global(LENS), -10.0, 16.0)
			lamp = move_toward(lamp, 1.0, dt / 1.3)
		if lamp > 0.55:
			clock += dt
	else:
		collapse = move_toward(collapse, 1.0, dt / 0.5)
		if collapse >= 1.0:
			lamp = 0.0
			drop = move_toward(drop, 0.0, dt / 2.4)
		fan = move_toward(fan, 0.0, dt / 3.6)
	_apply()

func _refresh_own() -> void:
	if mine() and _known != game.player.lidar.changes:
		_refresh()

func _apply() -> void:
	var now := Time.get_ticks_msec() / 1000.0
	var hang := lerpf(ROLLED, 1.0, smoothstep(0.0, 1.0, drop))
	if hang != _hang: # moving things for nothing would have every shadow drawn again
		_hang = hang
		_sheet.scale.y = hang
		_batten.position = Vector3(0, TOP - SHEET.y * hang, SHEET_Z)
		_hung.scale.y = hang
	# Strikes orange, and takes a moment to come up white. Never quite steady.
	var bright := lamp * lamp * (0.96 + 0.04 * sin(now * 9.0) * sin(now * 3.7))
	var gone := smoothstep(0.75, 1.0, collapse)
	for m: ShaderMaterial in [_screen_mat, _beam_mat]:
		m.set_shader_parameter("lamp", bright * (1.0 - gone))
		m.set_shader_parameter("collapse", collapse)
	_screen_mat.set_shader_parameter("hang", hang)
	_screen_mat.set_shader_parameter("sharp", smoothstep(0.35, 1.0, lamp))
	_beam.visible = lamp > 0.01
	_light.visible = lamp > 0.01
	_light.light_energy = 2.5 * bright * lerpf(0.35, 1.0, progress()) * (1.0 - smoothstep(0.0, 0.6, collapse) * 0.85) * (1.0 - gone)
	_leak.visible = lamp > 0.01
	_leak.light_energy = 0.35 * bright * (1.0 - gone)
	_glass.albedo_color = Color(0.015, 0.02, 0.03).lerp(Color(0.95, 1.0, 1.0), bright * (1.0 - gone))
	_ready_lamp.albedo_color = Color(0.30, 0.75, 0.40) if lidar_in else Color(0.62, 0.30, 0.05)
	_radar_lamp.albedo_color = (Color(0.80, 0.08, 0.04) if radar_dead else Color(0.30, 0.75, 0.40)) if radar_in else Color(0.62, 0.30, 0.05)
	if fan > 0.0:
		if not _whir.playing:
			_whir.play()
		_whir.volume_db = lerpf(-40.0, -18.0, sqrt(fan))
		_whir.pitch_scale = lerpf(0.35, 1.0, fan)
	elif _whir.playing:
		_whir.stop()
	_draw_picture()

## How far the dots have come in, 0 to 1.
func progress() -> float:
	return clampf(clock / SWEEP, 0.0, 1.0)

func _draw_picture() -> void:
	var eye := get_viewport().get_camera_3d() if is_inside_tree() else null
	if lamp <= 0.0 or eye == null or not _seen.is_on_screen() or eye.global_position.distance_to(global_position) > 40.0:
		return
	_odd = not _odd
	if not _odd: # thirty times a second will do
		return
	view.render_target_update_mode = SubViewport.UPDATE_ONCE
	aim(clock)
	for m: ShaderMaterial in [_dot_mat, _worth_mat]:
		m.set_shader_parameter("origin", global_position)
		m.set_shader_parameter("front", (_far + 6.0) * pow(progress(), 1.6) if clock < SWEEP else 1e6)
	_hand.visible = radar_in and not radar_dead
	_hand.position = global_position * Vector3(1, 0, 1) + Vector3.UP * 0.2
	_hand.rotation.y = -TAU * fmod(_swept / Tuning.RADAR_SWEEP_TIME, 1.0)
	for e in echoes:
		_draw_echo(e)
	_count.visible = lidar_in
	var p := progress()
	_count.text = str(roundi(shown * p)) if shown > 0 else "0"
	var me := game.watched if game.watched else game.player
	_you.position = me.global_position
	var beat := fmod(clock, 1.1) / 1.1
	_you.get_child(0).visible = beat < 0.6
	_you.scale = Vector3.ONE * cam.position.distance_to(_you.position) * 0.012
	_ring.scale = Vector3.ONE * lerpf(0.6, 2.6, beat)
	_ring.visible = beat < 0.8

## Turn the camera in the picture to where it is at this moment, just far enough off
## to have everything in it.
func aim(time: float) -> void:
	var t := fmod(time, PLAN + NEAR + SWING + TIP * 3.0)
	var close := smoothstep(PLAN, PLAN + TIP, t) * (1.0 - smoothstep(PLAN + TIP + NEAR, PLAN + TIP * 2.0 + NEAR, t))
	t -= PLAN + TIP + NEAR # tips up while it draws back
	var up := smoothstep(0.0, TIP, t) * (1.0 - smoothstep(TIP + SWING, TIP * 2.0 + SWING, t))
	var pitch := lerpf(PI / 2, 0.66, up)
	# A tall building lies on its side: the screen is wide
	var yaw := (PI / 2 if box.size.z > box.size.x * 1.15 else 0.0) + 0.75 * up * sin(TAU * clampf((t - TIP * 0.5) / (SWING + TIP), 0.0, 1.0))
	var back := Vector3(sin(yaw) * cos(pitch), sin(pitch), cos(yaw) * cos(pitch))
	var right := Vector3(cos(yaw), 0, -sin(yaw))
	var turn := Basis(right, back.cross(right), back)
	var middle := box.get_center()
	var high := tan(deg_to_rad(cam.fov / 2)) * 0.94
	var wide := high * PIXELS.x / PIXELS.y
	var far := 10.0
	for i in 8:
		var q := (box.get_endpoint(i) - middle) * turn
		far = maxf(far, q.z + maxf(absf(q.x) / wide, absf(q.y) / high))
	far = lerpf(far, minf(far, CLOSE / high), close)
	cam.transform = Transform3D(turn, middle.lerp(global_position, close) + back * far)

# --- What stands along the walls ---

static func build(kind: String, k: Kit, rng: RandomNumberGenerator, v: int) -> void:
	match kind:
		"rng_chart": _chart(k, v)
		"rng_rail": _rail(k)
		"rng_rack": _rack(k, rng)

static func _black() -> Material: return Looks.paint(Color(0.02, 0.02, 0.022), 0.92)
static func _white() -> Material: return Looks.paint(Color(0.55, 0.55, 0.52), 0.9)

## Things to aim at. They stand proud of their board, so that dots can tell them apart.
static func _chart(k: Kit, v: int) -> void:
	var face := Basis(Vector3.RIGHT, PI / 2)
	var c := Vector3(0, 1.55, 0.03)
	k.box(c, Vector3(1.7, 1.7, 0.04), _white(), false, Basis(), 0.004)
	for s: float in [-1.0, 1.0]:
		k.box(c + Vector3(s * 0.87, 0, 0.01), Vector3(0.05, 1.79, 0.07), Heavy.iron(), false, Basis(), 0.004)
		k.box(c + Vector3(0, s * 0.87, 0.01), Vector3(1.79, 0.05, 0.07), Heavy.iron(), false, Basis(), 0.004)
	match v:
		0: # a star of wedges
			for i in 16:
				var a := i * TAU / 16.0
				var b := a + TAU / 32.0
				k.shard(c + Vector3(0, 0, 0.05), c + Vector3(cos(a), sin(a), 0) * 0.72 + Vector3(0, 0, 0.05), c + Vector3(cos(b), sin(b), 0) * 0.72 + Vector3(0, 0, 0.05), _black())
			k.ring(c + Vector3(0, 0, 0.04), 0.74, 0.02, _black(), face, 40)
		1: # checks, every other one a block
			for x in 6:
				for y in 6:
					if (x + y) % 2:
						k.box(c + Vector3((x - 2.5) * 0.26, (y - 2.5) * 0.26, 0.05), Vector3(0.26, 0.26, 0.07), _black(), false, Basis(), 0.0)
		2: # bars, finer and finer, and a grey scale of steps
			var y := 0.62
			for row in 6:
				var thick := 0.075 - row * 0.011
				for i in 5:
					k.box(c + Vector3(-0.62 + i * thick * 2.0, y - thick * 2.5, 0.03), Vector3(thick, thick * 5.0, 0.03), _black(), false, Basis(), 0.0)
					k.box(c + Vector3(0.36, y - i * thick, 0.03), Vector3(thick * 6.0, thick * 0.5, 0.03), _black(), false, Basis(), 0.0)
				y -= thick * 5.0 - row * 0.012
			for i in 7:
				k.box(c + Vector3(-0.66 + i * 0.22, -0.72, 0.03 + i * 0.012), Vector3(0.22, 0.14, 0.03 + i * 0.024), Looks.paint(Color.WHITE * (0.03 + i * 0.08), 0.9), false, Basis(), 0.0)
	k.text(c + Vector3(0.62, -0.99, 0.0), ["T-1", "T-2", "T-3"][v], 0.10, _white())

## A rail with carriages, and on each a shape whose size somebody knew exactly.
static func _rail(k: Kit) -> void:
	var steel := Heavy.steel()
	var iron := Heavy.iron()
	for x: float in [-1.1, 1.1]:
		k.box(Vector3(x, 0.39, 0.32), Vector3(0.10, 0.78, 0.10), iron)
		k.box(Vector3(x, 0.02, 0.32), Vector3(0.26, 0.04, 0.42), iron, false, Basis(), 0.006)
	k.box(Vector3(0, 0.80, 0.32), Vector3(2.7, 0.05, 0.22), steel, false, Basis(), 0.006)
	for z: float in [0.25, 0.39]:
		k.pipe(Vector3(-1.32, 0.855, z), Vector3(1.32, 0.855, z), 0.018, steel)
	for i in 27: # a rule along the front
		k.box(Vector3(-1.3 + i * 0.1, 0.80, 0.434), Vector3(0.006, 0.045 if i % 5 == 0 else 0.022, 0.004), _white(), false, Basis(), 0.0)
	for i in 5:
		var x: float = [-1.12, -0.62, -0.05, 0.52, 1.10][i]
		k.box(Vector3(x, 0.895, 0.32), Vector3(0.20, 0.05, 0.24), iron, false, Basis(), 0.008)
		k.pipe(Vector3(x, 0.92, 0.32), Vector3(x, 1.10, 0.32), 0.016, steel)
		var p := Vector3(x, 1.24, 0.32)
		match i:
			0: k.ball(p, Vector3.ONE * 0.16, _white(), 24)
			1: # steps
				for s in 5:
					k.box(p + Vector3(0, -0.12 + s * 0.06, -s * 0.03), Vector3(0.26, 0.06, 0.30 - s * 0.06), _white(), false, Basis(), 0.0)
			2: # a plate with a hole through it
				for s: float in [-1.0, 1.0]:
					k.box(p + Vector3(s * 0.16, 0.05, 0), Vector3(0.12, 0.44, 0.02), _white(), false, Basis(), 0.0)
					k.box(p + Vector3(0, 0.05 + s * 0.16, 0), Vector3(0.20, 0.12, 0.02), _white(), false, Basis(), 0.0)
			3: k.cyl(p + Vector3(0, 0.03, 0), 0.17, 0.36, _white(), false, Basis(), 0.0, 24)
			4: # a corner of mirrors
				var turn := Basis(Vector3.UP, PI / 4)
				for b: Basis in [turn, turn * Basis(Vector3.UP, PI / 2)]:
					k.box(p + b * Vector3(0, 0.02, -0.12), Vector3(0.24, 0.28, 0.012), Looks.paint(Color(0.50, 0.52, 0.54), 0.28, 0.85), false, b, 0.0)
				k.box(p + Vector3(0, -0.12, 0), Vector3(0.24, 0.012, 0.24), steel, false, turn, 0.0)
	k.solid_box(Vector3(0, 0.55, 0.32), Vector3(2.7, 1.1, 0.34))

## What drives it all: two bays of instruments, with the cables left hanging.
static func _rack(k: Kit, rng: RandomNumberGenerator) -> void:
	var iron := Heavy.iron()
	var steel := Heavy.steel()
	var face := Basis(Vector3.RIGHT, PI / 2)
	var olive := Looks.paint(Color(0.13, 0.14, 0.10), 0.6)
	for bay in 2:
		var x := -0.42 + bay * 0.84
		k.box(Vector3(x, 1.03, 0.28), Vector3(0.80, 2.06, 0.54), iron, false, Basis(), 0.012)
		for s: float in [-0.37, 0.37]:
			k.box(Vector3(x + s, 1.03, 0.565), Vector3(0.035, 2.0, 0.03), steel, false, Basis(), 0.004)
		var y := 0.14
		var row := 0
		while y < 1.90:
			var tall: float = [0.30, 0.18, 0.12, 0.24][(row + bay) % 4]
			k.box(Vector3(x, y + tall / 2, 0.57), Vector3(0.69, tall - 0.012, 0.03), [olive, steel, iron, olive][(row * 3 + bay) % 4], false, Basis(), 0.004)
			var front := Vector3(x, y + tall / 2, 0.588)
			match (row + bay) % 4:
				0: # a scope
					k.cyl(front + Vector3(-0.17, 0, 0.005), 0.105, 0.03, iron, false, face, -1.0, 24)
					k.cyl(front + Vector3(-0.17, 0, 0.016), 0.088, 0.02, Looks.dead_glass(), false, face, -1.0, 24)
					for i in 6:
						k.cyl(front + Vector3(0.05 + (i % 3) * 0.09, 0.055 - (i / 3) * 0.11, 0.012), 0.022, 0.03, Looks.paint(Color(0.03, 0.03, 0.032), 0.95), false, face, -1.0, 12)
				1: # sockets, some still in use
					for i in 12:
						k.cyl(front + Vector3(-0.28 + (i % 6) * 0.11, 0.035 - (i / 6) * 0.07, 0.004), 0.013, 0.012, _black(), false, face, -1.0, 8)
					for i in 2:
						var a := front + Vector3(rng.randi_range(-2, 2) * 0.11, 0.035, 0.01)
						var b := front + Vector3(rng.randi_range(-2, 2) * 0.11, -0.035, 0.01)
						var low := (a + b) / 2 + Vector3(0, -0.22, 0.07)
						var lead := Looks.paint([Color(0.42, 0.31, 0.05), Color(0.35, 0.04, 0.03)][i], 0.6)
						k.pipe(a, low, 0.008, lead)
						k.pipe(low, b, 0.008, lead)
				2: # vents
					for i in 14:
						k.box(front + Vector3(-0.28 + i * 0.043, 0, 0), Vector3(0.018, tall * 0.55, 0.006), _black(), false, Basis(), 0.0)
				3: # meters
					for i in 3:
						k.box(front + Vector3(-0.21 + i * 0.21, 0.02, 0.004), Vector3(0.16, 0.12, 0.012), _white(), false, Basis(), 0.003)
						k.box(front + Vector3(-0.21 + i * 0.21, 0.01, 0.012), Vector3(0.004, 0.08, 0.002), _black(), false, Basis(Vector3.BACK, rng.randf_range(-0.7, 0.7)), 0.0)
			y += tall
			row += 1
	for i in 5: # up into the ceiling
		var x := -0.5 + i * 0.09
		k.pipe(Vector3(x, 2.05, 0.2), Vector3(x + 0.05, 3.0, 0.14), 0.017, _black())
	k.solid_box(Vector3(0, 1.03, 0.30), Vector3(1.66, 2.06, 0.58))
