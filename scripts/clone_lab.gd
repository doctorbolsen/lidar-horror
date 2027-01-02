class_name CloneLab
extends Node3D
## The cloning chamber, near the entity's own. In co-op a caught teammate can be grown
## again here from what is left of them. This node is the room and the machine: how it
## looks, moves and sounds. The rules are in Game (see request_clone).
##
## The big tank stands where four cells meet, and opens along +Z; the beam pump is on
## its -X side and the intake on the other. Whatever moves hangs under this node. All
## that stands still belongs to the building, which leaves it out when nobody sees it.
## Its wall pieces follow the rules of Furniture: their back is at z = 0, and nothing may
## touch the global random generator.

const FLOOR := 0.42 ## of the big tank
const TALL := 2.0 ## its glass
const ROUND := 0.52 ## the fluid in it
const DOOR := Vector2(-62, 62) ## the part of the glass that swings away, in degrees from +Z
const SWING := 2.35
const INTAKE := Vector3(1.18, 0, 0.42)
const PUMP := Vector3(-1.16, 0, -0.10)
const BEAM := Vector3(0, 1.52, 0) ## what the pump rocks on, from PUMP
const STROKE := 0.24 ## how far it rocks
const LOUD := -6.0 ## the pump at full speed, in dB: no louder than what the entity hears of it
const FILL := 5.5 ## seconds it takes to fill
const DRAIN := 4.5
const DIM := 0.32 ## how much light is left on a body that waits
const MURK := Color(0.52, 0.49, 0.25)
const OLD_MURK := Color(0.215, 0.20, 0.115)
const VAT := 0.44 ## radius of the small tanks
const VAT_FLOOR := 0.50
const VAT_TALL := 1.52
const BANKS: Array[Array] = [["reach", "lump", "slump"], ["fold", "", "branch"], ["", "small", ""]] ## what is in the small tanks

var game: Game ## null until a run begins
var out_spot := Vector3.ZERO ## where the new one stands when the tank opens, in the building's frame
var out_yaw := 0.0 ## and which way they face
var left := 0.0 ## seconds until it is done; 0 when idle
var whole := 0.0 ## seconds it takes in all
var number := 0 ## which player is in the tank, or 0
var keeps := false ## what grows now is to stay in there: see hold
var waiting := false ## and there it is, in the dim light, with the pump at rest
var intake := Intake.new()

# Where everything is, each from 0 to 1
var door := 0.0 ## open
var level := 0.0 ## full
var glow := 0.0
var grow := 0.0
var run := 0.0 ## how hard the pump works
var lid := 1.0 ## the intake: open
var _turn := 0.0 ## of the pump, in strokes
var _still := false ## nothing has changed since it was last drawn
var _cells := PackedInt32Array() ## from where it can be seen
var _show := Node3D.new()
var _door := Node3D.new()
var _beam := Node3D.new()
var _wheel := Node3D.new()
var _rams: Array[Node3D] = []
var _rods: Array[Node3D] = []
var _crank := Node3D.new() ## from the wheel up to the beam
var _steaming := 0.0
var _lid := Node3D.new()
var _needle := Node3D.new()
var _fluid: MeshInstance3D
var _bubbles := MeshInstance3D.new()
var _body := MeshInstance3D.new()
var _form := StaticBody3D.new() ## the body, for the lidar
var _light := OmniLight3D.new()
var _steam := FogVolume.new()
var _loop: AudioStreamPlayer3D
var _fluid_mat := _look("vat_fluid")
var _flesh_mat := _look("vat_flesh")
var _bubble_mat := _look("vat_bubbles")
var _hose_mat := _look("vat_hose")
var _ready_lamp := StandardMaterial3D.new()

## What the remains go into, with the control on it.
class Intake extends StaticBody3D:
	var lab: CloneLab

	func prompt() -> String:
		return lab.prompt()

	func interact(g: Game) -> void:
		lab.interact(g)

# --- What the rules use ---

## Somebody has put remains in: it starts, and takes this long.
## `keep`: nobody is to step out at the end of it. Then hold() follows, not done().
func begin(player_number: int, seconds: float, keep := false) -> void:
	number = player_number
	keeps = keep
	waiting = false
	whole = seconds
	left = seconds
	level = 0.0
	grow = 0.0
	_still = false
	_loop.play()
	Sfx.play_at("clone_start", self, to_global(PUMP + Vector3.UP), -5.0, 32.0)
	add_to_group("radar_contact") # it has a motor

## The tank opens and they step out.
func done() -> void:
	if number:
		Sfx.play_at("clone_open", self, to_global(Vector3(0, 1.4, 0.5)), -3.0, 30.0)
	_stop()
	grow = 0.0 # whoever was in it stands in front of it now
	_steaming = 1.0
	door = maxf(door, 0.01)

## The body is whole, and nobody is in it yet. The pump stops, and the tank stays full.
func hold() -> void:
	waiting = true
	left = 0.0
	remove_from_group("radar_contact")

## Somebody comes to in there: it drains round them. done() opens it.
func rouse() -> void:
	Sfx.play_at("clone_drain", self, to_global(Vector3(0, 0.6, 0)), 0.0, 40.0)
	_stop()
	number = -1 # so that the glass makes its sound when it opens
	grow = 0.0 # you do not see yourself from the inside
	glow = 1.0

## It stops with nobody in it.
func cancel() -> void:
	if number:
		Sfx.play_at("clone_drain", self, to_global(Vector3(0, 0.6, 0)), 0.0, 40.0)
	_stop()

func _stop() -> void:
	number = 0
	keeps = false
	waiting = false
	left = 0.0
	_still = false
	remove_from_group("radar_contact")
	if game and game.player: # the dots on what grew here
		game.player.lidar.forget(AABB(global_position + Vector3(-ROUND, FLOOR, -ROUND), Vector3(ROUND * 2, TALL, ROUND * 2)))

## For Player.find_interactable; the control beside the tank does the same.
func prompt() -> String:
	return game.clone_prompt() if game else ""

func interact(g: Game) -> void:
	g.request_clone()

# --- Where it all goes ---

static func _look(id: String) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/%s.gdshader" % id)
	if id != "vat_bubbles":
		m.set_shader_parameter("noise_tex", Looks.noise())
	return m

## Called while the building is made.
static func furnish(f: Facility) -> void:
	for room in f.rooms:
		if room.kind != Facility.Kind.CLONING:
			continue
		var after := randi() # some engine nodes draw random numbers too, but only with a real screen
		var spot := _place(f, room.rect)
		var front := Vector3(spot[1].x, 0, spot[1].y)
		var lab := CloneLab.new()
		lab.position = f._corner_pos(spot[0])
		lab.rotation.y = atan2(front.x, front.z)
		f.add_child(lab)
		f.clone_lab = lab
		lab.out_spot = lab.position + front * 1.5
		lab.out_yaw = lab.rotation.y + PI # a player looks along -Z
		for x in room.rect.size.x:
			for y in room.rect.size.y:
				var c := room.rect.position + Vector2i(x, y)
				lab._cells.append(Sight._id(c))
				for n in f.ways(c): # and the light through its doors
					lab._cells.append(Sight._id(n))
		f._put(lab._standing(), lab.position, lab.basis)
		_spares(f, f._corner_pos(spot[0] + spot[1]), lab.basis)
		_overhead(f, room.rect, lab.transform)
		_stand_round(f, room.rect, spot[1])
		seed(after)

## [where four cells meet, the way the tank opens]: the end of the room with fewer doors
## behind it, looking down its length.
static func _place(f: Facility, rect: Rect2i) -> Array[Vector2i]:
	var long := Vector2i.RIGHT if rect.size.x > rect.size.y else Vector2i.DOWN
	var doors := [0, 0]
	for x in rect.size.x:
		for y in rect.size.y:
			var c := rect.position + Vector2i(x, y)
			var along := x if long.x else y
			if along != 1:
				doors[along / 2] += f.ways(c).filter(func(n: Vector2i) -> bool: return not rect.has_point(n)).size()
	var first := rect.position + Vector2i.ONE
	var out: Array[Vector2i] = [first, long]
	if doors[1] < doors[0]:
		out = [first + long, -long]
	return out

## Along the walls: one deep thing to a cell, on the long walls if it can be, with the
## tanks first; and flat things beside them.
static func _stand_round(f: Facility, rect: Rect2i, front: Vector2i) -> void:
	var deep := ["cln_bank", "cln_bank", "cln_jars", "cln_bank", "cln_bench", "gas"]
	var flat := ["cln_board", "fusebox", "pipes", "screens"]
	var bank := 0
	var full := {}
	for ends: bool in [false, true]:
		for x in rect.size.x:
			for y in rect.size.y:
				var c := rect.position + Vector2i(x, y)
				var walls := f.wall_dirs(c)
				for w in walls.size():
					if (absi(walls[w].x) == absi(front.x)) != ends:
						continue
					if full.has(c) or deep.is_empty():
						if not flat.is_empty():
							f._stand(flat.pop_front(), c, w)
						continue
					full[c] = true
					var kind: String = deep.pop_front()
					f._stand(kind, c, w, bank if kind == "cln_bank" else 0)
					var node := f.get_child(-1) as StaticBody3D
					if kind == "cln_bank":
						_fill_bank(node, bank)
						bank += 1
					elif kind == "cln_jars":
						_fill_jars(node)

func _ready() -> void:
	add_child(_show)
	_hoses()
	_moving_parts()
	_tank()
	_intake()
	_light.light_color = Color(0.90, 0.84, 0.50)
	_light.omni_range = 6.0
	_light.omni_attenuation = 1.3
	Graphics.soft(_light, 0.3)
	_light.light_specular = 0.0 # it is outside the glass, and would show in it
	_light.light_volumetric_fog_energy = 0.8
	_light.shadow_enabled = true # or it would shine through the walls
	_light.position = Vector3(0, 1.15, 0.80)
	_show.add_child(_light)
	_steam.shape = RenderingServer.FOG_VOLUME_SHAPE_ELLIPSOID
	_steam.size = Vector3(2.6, 1.7, 2.6)
	var fog := FogMaterial.new()
	fog.albedo = Color(0.7, 0.75, 0.6)
	fog.edge_fade = 0.7
	_steam.material = fog
	_steam.position = Vector3(0, 0.6, 0.9)
	_steam.visible = false
	_show.add_child(_steam)
	_loop = Sfx.loop_at("clone_run", self, LOUD, 32.0)
	_loop.position = PUMP + Vector3.UP
	_apply()

# --- The machine ---

static func _enamel() -> Material: return Looks.paint(Color(0.34, 0.37, 0.33), 0.5)
static func _bare() -> Material: return Looks.paint(Color(0.50, 0.52, 0.54), 0.28, 0.85)
static func _rubber() -> Material: return Looks.paint(Color(0.03, 0.03, 0.032), 0.95)
static func _ochre() -> Material: return Looks.paint(Color(0.42, 0.31, 0.05), 0.55)

## A point on a circle, in degrees from +Z.
static func _on(deg: float, r: float, y := 0.0) -> Vector3:
	return Vector3(sin(deg_to_rad(deg)) * r, y, cos(deg_to_rad(deg)) * r)

## Everything about it that never moves.
func _standing() -> Kit:
	var k := Kit.new()
	var steel := Heavy.steel()
	var iron := Heavy.iron()
	# The foot of the tank: concrete, a cast drum on it, and a ring of clamps
	k.cyl(Vector3(0, 0.07, 0), 0.98, 0.14, Heavy.concrete(), false, Basis(), 0.94, 40)
	k.cyl(Vector3(0, 0.24, 0), 0.80, 0.20, iron, false, Basis(), 0.72, 40)
	k.cyl(Vector3(0, 0.36, 0), 0.70, 0.12, _enamel(), false, Basis(), -1.0, 40)
	k.cyl(Vector3(0, FLOOR - 0.005, 0), 0.50, 0.03, iron, false, Basis(), -1.0, 32)
	k.ring(Vector3(0, FLOOR, 0), 0.625, 0.045, steel, Basis(), 40)
	for i in 20:
		var turn := Basis(Vector3.UP, i * TAU / 20)
		k.box(turn * Vector3(0, 0.30, 0.755), Vector3(0.06, 0.15, 0.07), steel, false, turn, 0.008)
		k.cyl(turn * Vector3(0, 0.16, 0.87), 0.022, 0.05, steel, false, Basis(), -1.0, 6)
	# The head: the same again, upside down, and its throat going up through the roof
	var top := FLOOR + TALL
	k.ring(Vector3(0, top, 0), 0.625, 0.045, steel, Basis(), 40)
	k.cyl(Vector3(0, top + 0.09, 0), 0.70, 0.16, _enamel(), false, Basis(), -1.0, 40)
	k.cyl(Vector3(0, top + 0.27, 0), 0.72, 0.22, iron, false, Basis(), 0.50, 40)
	k.cyl(Vector3(0, top + 0.48, 0), 0.40, 0.24, steel, false, Basis(), -1.0, 28)
	k.cyl(Vector3(0, top - 0.015, 0), 0.50, 0.03, iron, false, Basis(), -1.0, 32)
	for i in 16:
		var turn := Basis(Vector3.UP, (i + 0.5) * TAU / 16)
		k.box(turn * Vector3(0, top + 0.09, 0.71), Vector3(0.05, 0.18, 0.05), steel, false, turn, 0.008)
	for deg: float in [90.0, 142.0, -142.0, -90.0]: # posts between the two
		var turn := Basis(Vector3.UP, deg_to_rad(deg))
		k.box(_on(deg, 0.72, FLOOR + TALL / 2), Vector3(0.11, TALL + 0.1, 0.07), _enamel(), false, turn, 0.012)
		k.box(_on(deg, 0.765, FLOOR + TALL / 2), Vector3(0.03, TALL, 0.03), iron, false, turn, 0.004)
		for y: float in [0.62, 1.42, 2.22]:
			k.box(_on(deg, 0.74, y), Vector3(0.16, 0.09, 0.11), iron, false, turn, 0.01)
	for y: float in [1.09, 1.76]: # hoops round the back of the glass
		for i in 10:
			var a := 95.0 + i * 17.0
			k.pipe(_on(a, 0.70, y), _on(a + 17.0, 0.70, y), 0.018, steel)
	# The step they come down
	k.box(Vector3(0, 0.10, 0.98), Vector3(0.95, 0.03, 0.42), Heavy.steel(), false, Basis(), 0.004)
	for i in 11:
		k.box(Vector3(-0.42 + i * 0.084, 0.125, 0.98), Vector3(0.018, 0.02, 0.40), iron, false, Basis(), 0.0)
	for x: float in [-0.46, 0.46]:
		k.box(Vector3(x, 0.06, 0.98), Vector3(0.03, 0.12, 0.42), iron, false, Basis(), 0.004)
	k.text(Vector3(0, 0.355, 0.703), "00", 0.09, Looks.paint(Color(0.02, 0.02, 0.022), 0.9))
	# A drain round it, and a gutter to the back
	k.ring(Vector3(0, 0.004, 0), 1.10, 0.05, iron, Basis.from_scale(Vector3(1, 0.12, 1)), 44)
	k.solid_box(Vector3(0, 0.07, 0), Vector3(1.3, 0.14, 1.3))
	var solid := CylinderShape3D.new()
	solid.radius = 0.80
	solid.height = 3.0
	k.solids.append([solid, Transform3D(Basis(), Vector3(0, 1.5, 0))])
	_bottles(k)
	_pump_bed(k)
	return k

## Three pressure bottles behind the tank, joined by a header.
func _bottles(k: Kit) -> void:
	var iron := Heavy.iron()
	k.box(Vector3(0.05, 0.08, -1.20), Vector3(1.62, 0.16, 0.56), Heavy.concrete(), false, Basis(), 0.02)
	for i in 3:
		var p := Vector3(-0.46 + i * 0.51, 0, -1.20)
		var paint: Material = [_enamel(), Heavy.lagging(), _enamel()][i]
		k.cyl(p + Vector3.UP * 0.92, 0.20, 1.24, paint, false, Basis(), -1.0, 24)
		k.ball(p + Vector3.UP * 1.54, Vector3(0.20, 0.13, 0.20), paint, 24)
		k.ball(p + Vector3.UP * 0.30, Vector3(0.20, 0.12, 0.20), paint, 24)
		for y: float in [0.55, 1.28]:
			k.cyl(p + Vector3.UP * y, 0.215, 0.05, iron, false, Basis(), -1.0, 24)
		for a in 3:
			k.pipe(p + _on(a * 120.0, 0.15, 0.14), p + _on(a * 120.0, 0.15, 0.36), 0.022, iron)
		Heavy._flange(k, p + Vector3.UP * 1.70, 0.075, Basis(), 6)
		k.pipe(p + Vector3.UP * 1.62, p + Vector3.UP * 2.02, 0.038, Heavy.steel())
		Heavy._wheel(k, p + Vector3(0, 1.86, 0.10), 0.07, Basis(Vector3.RIGHT, PI / 2))
	k.pipe(Vector3(-0.60, 2.02, -1.20), Vector3(0.70, 2.02, -1.20), 0.06, Heavy.steel())
	k.pipe(Vector3(0.05, 2.02, -1.20), Vector3(0.05, 2.62, -1.20), 0.06, Heavy.steel())
	k.pipe(Vector3(0.05, 2.62, -1.20), Vector3(0.05, 2.62, -0.45), 0.06, Heavy.steel())
	k.solid_box(Vector3(0.05, 1.0, -1.20), Vector3(1.55, 2.0, 0.46))

## The pump's bed, cylinders, posts and motor. What moves is in _moving_parts.
func _pump_bed(k: Kit) -> void:
	var iron := Heavy.iron()
	var steel := Heavy.steel()
	var o := PUMP
	k.box(o + Vector3(0, 0.09, 0), Vector3(0.66, 0.18, 1.66), Heavy.concrete(), false, Basis(), 0.03)
	k.box(o + Vector3(0, 0.22, 0), Vector3(0.52, 0.10, 1.50), iron, false, Basis(), 0.015)
	for s: float in [-1.0, 1.0]:
		var c := o + Vector3(0, 0, s * 0.55)
		k.cyl(c + Vector3.UP * 0.54, 0.165, 0.56, _enamel(), false, Basis(), -1.0, 24)
		for y: float in [0.29, 0.79]:
			k.cyl(c + Vector3.UP * y, 0.205, 0.05, iron, false, Basis(), -1.0, 24)
			for i in 8:
				k.cyl(c + _on(i * 45.0, 0.18, y + 0.03), 0.014, 0.05, steel, false, Basis(), -1.0, 6)
		k.cyl(c + Vector3.UP * 0.85, 0.075, 0.09, steel, false, Basis(), -1.0, 16) # gland
		k.pipe(c + Vector3(0.10, 0.36, 0), c + Vector3(0.33, 0.36, 0), 0.06, iron)
		Heavy._flange(k, c + Vector3(0.30, 0.36, 0), 0.10, Heavy.SIDE, 6)
		for x: float in [-0.17, 0.17]: # an A-frame each side carries the beam
			k.pipe(o + Vector3(x, 0.27, s * 0.26), o + BEAM + Vector3(x, 0, 0), 0.032, steel)
	for x: float in [-0.17, 0.17]:
		k.box(o + BEAM + Vector3(x, 0, 0), Vector3(0.07, 0.15, 0.17), iron, false, Basis(), 0.015)
		k.pipe(o + Vector3(x, 0.80, -0.17), o + Vector3(x, 0.80, 0.17), 0.02, steel)
	# The motor, low in the middle, and its gearbox out to the wheel
	var side := Heavy.SIDE
	k.cyl(o + Vector3(0.04, 0.46, 0), 0.155, 0.36, iron, false, side, -1.0, 22)
	for i in 7:
		k.cyl(o + Vector3(-0.09 + i * 0.045, 0.46, 0), 0.178, 0.012, steel, false, side, -1.0, 22)
	k.box(o + Vector3(-0.16, 0.46, 0), Vector3(0.10, 0.30, 0.26), _enamel(), false, Basis(), 0.02)
	k.box(o + Vector3(0.08, 0.66, 0), Vector3(0.18, 0.09, 0.14), iron, false, Basis(), 0.01)
	k.solid_box(o + Vector3(0, 0.85, 0), Vector3(0.62, 1.7, 1.60))

func _part(to: Node3D, k: Kit, shadow := true) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.mesh = k.mesh()
	if not shadow:
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	to.add_child(m)
	return m

## The rocking beam, the two rams on its ends, and the wheel that drives it.
func _moving_parts() -> void:
	var steel := Looks.paint(Color(0.40, 0.41, 0.42), 0.4, 0.85, true)
	var iron := Looks.paint(Color(0.075, 0.078, 0.082), 0.5, 0.0, true)
	var paint := Looks.paint(Color(0.42, 0.31, 0.05), 0.5, 0.0, true)
	var k := Kit.new()
	for x: float in [-0.085, 0.085]: # two plates, deeper in the middle
		k.box(Vector3(x, 0, 0), Vector3(0.028, 0.20, 0.62), paint, false, Basis(), 0.006)
		for s: float in [-1.0, 1.0]:
			k.box(Vector3(x, -0.004, s * 0.43), Vector3(0.028, 0.13, 0.34), paint, false, Basis(Vector3.RIGHT, s * 0.06), 0.006)
	for z: float in [-0.55, -0.28, 0.0, 0.28, 0.55]:
		k.cyl(Vector3(0, 0, z), 0.034 if z else 0.05, 0.25 if z else 0.40, steel, false, Heavy.SIDE, -1.0, 16)
	_beam.position = PUMP + BEAM
	_show.add_child(_beam)
	_part(_beam, k)
	for s: float in [-1.0, 1.0]:
		k = Kit.new() # the ram itself, bright with oil, and its crosshead
		k.cyl(Vector3(0, -0.24, 0), 0.042, 0.62, steel, false, Basis(), -1.0, 18)
		k.box(Vector3(0, 0.09, 0), Vector3(0.12, 0.10, 0.12), iron, false, Basis(), 0.014)
		k.cyl(Vector3(0, 0.09, 0), 0.024, 0.19, steel, false, Heavy.SIDE, -1.0, 12)
		var ram := Node3D.new()
		_show.add_child(ram)
		_part(ram, k, false)
		_rams.append(ram)
		k = Kit.new() # links from there to the beam
		for x: float in [-0.05, 0.05]:
			k.box(Vector3(x, 0, 0), Vector3(0.016, 0.38, 0.045), iron, false, Basis(), 0.004)
		var rod := Node3D.new()
		_show.add_child(rod)
		_part(rod, k, false)
		_rods.append(rod)
	k = Kit.new() # a flywheel with a bite out of its balance
	k.ring(Vector3.ZERO, 0.36, 0.035, iron, Heavy.SIDE, 36)
	k.cyl(Vector3.ZERO, 0.07, 0.10, steel, false, Heavy.SIDE, -1.0, 18)
	for i in 5:
		var turn := Basis(Vector3.RIGHT, i * TAU / 5)
		k.box(turn * Vector3(0, 0.19, 0), Vector3(0.035, 0.32, 0.055), iron, false, turn, 0.006)
	k.box(Vector3(0, -0.27, 0), Vector3(0.05, 0.10, 0.26), paint, false, Basis(), 0.01)
	_wheel.position = PUMP + Vector3(-0.27, 0.62, 0)
	_show.add_child(_wheel)
	_part(_wheel, k)
	k = Kit.new()
	k.box(Vector3.ZERO, Vector3(0.022, 0.92, 0.05), steel, false, Basis(), 0.005)
	for y: float in [-0.45, 0.45]:
		k.cyl(Vector3(0, y, 0), 0.045, 0.045, iron, false, Heavy.SIDE, -1.0, 16)
	_show.add_child(_crank)
	_part(_crank, k, false)

## A tube of glass with an inside to look at, from one angle to another.
static func _pane(r: float, y0: float, y1: float, from: float, to: float) -> ArrayMesh:
	var s := SurfaceTool.new()
	s.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := maxi(3, int((to - from) / 9.0))
	for i in n + 1:
		var deg := lerpf(from, to, float(i) / n)
		for y: float in [y0, y1]:
			s.set_normal(_on(deg, 1.0))
			s.set_uv(Vector2(deg_to_rad(deg) * r, y - y0))
			s.add_vertex(_on(deg, r, y))
	for i in n:
		for j: int in [0, 1, 3, 0, 3, 2]:
			s.add_index(i * 2 + j)
	return s.commit()

static func _see_through(to: Node3D, mesh: Mesh, mat: Material, order := 0) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.mesh = mesh
	m.material_override = mat
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mat.render_priority = order
	to.add_child(m)
	return m

func _tank() -> void:
	var glass := _look("vat_glass")
	glass.set_shader_parameter("tall", TALL)
	glass.set_shader_parameter("grime", 0.55)
	_see_through(_show, _pane(0.60, FLOOR, FLOOR + TALL, DOOR.y, 360.0 + DOOR.x), glass, 2)
	_door.name = "Door"
	_show.add_child(_door)
	_see_through(_door, _pane(0.635, FLOOR + 0.05, FLOOR + TALL - 0.05, DOOR.x, DOOR.y), glass, 2)
	var k := Kit.new() # its frame, with two grips
	var steel := Looks.paint(Color(0.40, 0.41, 0.42), 0.4, 0.85, true)
	var iron := Looks.paint(Color(0.075, 0.078, 0.082), 0.5, 0.0, true)
	for deg: float in [DOOR.x, DOOR.y]:
		k.box(_on(deg, 0.645, FLOOR + TALL / 2), Vector3(0.055, TALL - 0.02, 0.045), steel, false, Basis(Vector3.UP, deg_to_rad(deg)), 0.008)
		for y: float in [0.75, 2.1]:
			k.box(_on(deg * 0.985, 0.675, y), Vector3(0.08, 0.13, 0.03), iron, false, Basis(Vector3.UP, deg_to_rad(deg)), 0.006)
	for y: float in [FLOOR + 0.045, FLOOR + 0.95, FLOOR + TALL - 0.045]:
		var n := 12
		for i in n:
			var a := lerpf(DOOR.x, DOOR.y, float(i) / n)
			k.pipe(_on(a, 0.648, y), _on(lerpf(DOOR.x, DOOR.y, (i + 1.0) / n), 0.648, y), 0.022 if y != FLOOR + 0.95 else 0.012, steel)
	for y: float in [1.10, 1.50]:
		k.pipe(_on(48.0, 0.64, y), _on(48.0, 0.73, y), 0.012, iron)
	k.pipe(_on(48.0, 0.73, 1.07), _on(48.0, 0.73, 1.53), 0.016, iron)
	_part(_door, k)
	_fluid_mat.set_shader_parameter("murk", MURK)
	_fluid_mat.set_shader_parameter("thick", 0.85)
	_fluid_mat.set_shader_parameter("round", ROUND)
	_fluid_mat.set_shader_parameter("tall", TALL)
	_fluid_mat.set_shader_parameter("stir", 1.0)
	_fluid = _see_through(_show, _pane(ROUND, 0.0, TALL, 0.0, 360.0), _fluid_mat)
	_fluid.position.y = FLOOR
	_body.mesh = _sculpt("person")
	_body.material_override = _flesh_mat
	_body.position.y = FLOOR
	_body.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF # the light stands on this side of it
	_body.scale = Vector3.ONE * 0.97
	_body.extra_cull_margin = 0.5
	_flesh_mat.set_shader_parameter("murk", MURK)
	_flesh_mat.set_shader_parameter("thick", 0.95)
	_flesh_mat.set_shader_parameter("skin", Color(0.60, 0.46, 0.37))
	_flesh_mat.set_shader_parameter("round", ROUND / 0.97)
	_flesh_mat.set_shader_parameter("middle", Vector3(0, 1.30, 0))
	_flesh_mat.set_shader_parameter("drift", 1.0)
	_show.add_child(_body)
	_form.collision_layer = 0
	_form.collision_mask = 0
	var shape := CollisionShape3D.new()
	shape.shape = _rough("person")
	_form.add_child(shape)
	add_child(_form)
	_bubbles.mesh = _froth()
	_bubbles.material_override = _bubble_mat
	_bubbles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_bubbles.position.y = FLOOR
	_bubbles.custom_aabb = AABB(Vector3(-ROUND, 0, -ROUND), Vector3(ROUND * 2, TALL, ROUND * 2))
	_bubble_mat.set_shader_parameter("murk", MURK)
	_bubble_mat.set_shader_parameter("tall", TALL - 0.02)
	_show.add_child(_bubbles)
	# The lidar goes through the glass, but not through the steel of the door
	var ribs := Kit.outline(k.mesh())
	Kit.scannable(_door, ribs)

static func _froth() -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = 4
	var ball := SphereMesh.new()
	ball.radius = 1.0
	ball.height = 2.0
	ball.radial_segments = 7
	ball.rings = 4
	var one := ball.get_mesh_arrays()
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var uv := PackedVector2Array()
	var uv2 := PackedVector2Array()
	var index := PackedInt32Array()
	for i in 110:
		# Most come up in a few strings, the rest anywhere
		var at := _on(rng.randi_range(0, 6) * 51.0, 0.36) + Vector3(rng.randf_range(-0.03, 0.03), 0, rng.randf_range(-0.03, 0.03)) if i % 4 else _on(rng.randf() * 360.0, sqrt(rng.randf()) * 0.44)
		var r := rng.randf_range(0.004, 0.012) * (1.7 if i % 9 == 0 else 1.0)
		var trip := Vector2(rng.randf(), rng.randf_range(0.10, 0.17) + r * 6.0)
		for j: int in one[Mesh.ARRAY_INDEX]:
			index.append(v.size() + j)
		for j in one[Mesh.ARRAY_VERTEX].size():
			v.append(one[Mesh.ARRAY_VERTEX][j] * r + at)
			n.append(one[Mesh.ARRAY_NORMAL][j])
			uv.append(Vector2(at.x, at.z))
			uv2.append(trip)
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = v
	a[Mesh.ARRAY_NORMAL] = n
	a[Mesh.ARRAY_TEX_UV] = uv
	a[Mesh.ARRAY_TEX_UV2] = uv2
	a[Mesh.ARRAY_INDEX] = index
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	return m

## A pedestal with a steel throat, a gauge, and a lever as long as your forearm.
func _intake() -> void:
	intake.lab = self
	intake.position = INTAKE
	intake.rotation.y = 0.30
	intake.add_to_group("interactable")
	var k := Kit.new()
	var steel := Heavy.steel()
	var iron := Heavy.iron()
	var face := Basis(Vector3.RIGHT, PI / 2)
	k.box(Vector3(0, 0.05, 0), Vector3(0.62, 0.10, 0.58), Heavy.concrete(), false, Basis(), 0.02)
	k.box(Vector3(0, 0.44, -0.03), Vector3(0.46, 0.70, 0.42), _enamel(), false, Basis(), 0.03)
	k.box(Vector3(0, 0.44, 0.185), Vector3(0.36, 0.52, 0.02), iron, false, Basis(), 0.006)
	for i in 6:
		k.box(Vector3(0, 0.26 + i * 0.045, 0.198), Vector3(0.26, 0.016, 0.012), steel, false, Basis(Vector3.RIGHT, 0.5), 0.0)
	for x: float in [-0.155, 0.155]:
		for y: float in [0.21, 0.67]:
			k.cyl(Vector3(x, y, 0.198), 0.013, 0.02, steel, false, face, -1.0, 6)
	k.box(Vector3(0, 0.81, 0), Vector3(0.54, 0.07, 0.50), steel, false, Basis(), 0.014)
	# The throat, on its left half: a ring of studs round a hole
	var hole := Vector3(-0.09, 0.90, -0.02)
	k.cyl(hole, 0.165, 0.12, iron, false, Basis(), 0.155, 28)
	k.ring(hole + Vector3.UP * 0.065, 0.135, 0.022, _bare(), Basis(), 28)
	k.cyl(hole + Vector3.UP * 0.062, 0.115, 0.006, Looks.paint(Color(0.006, 0.006, 0.006), 0.95), false, Basis(), -1.0, 24)
	for i in 3: # teeth to pull things down with
		var turn := Basis(Vector3.UP, i * TAU / 3)
		k.box(hole + turn * Vector3(0, 0.062, 0.075), Vector3(0.03, 0.02, 0.07), _bare(), false, turn * Basis(Vector3.RIGHT, 0.4), 0.003)
	# The gauge on a stalk behind it, tipped towards you
	var tip := Basis(Vector3.RIGHT, -0.35)
	var dial := Vector3(0.155, 1.16, -0.10)
	k.pipe(Vector3(0.155, 0.84, -0.14), Vector3(0.155, 1.14, -0.13), 0.022, iron)
	k.cyl(dial, 0.105, 0.05, iron, false, tip * face, -1.0, 28)
	k.ring(dial + tip * Vector3(0, 0, 0.026), 0.098, 0.010, _bare(), tip * face, 28)
	k.cyl(dial + tip * Vector3(0, 0, 0.026), 0.090, 0.004, Looks.paint(Color(0.50, 0.49, 0.42), 0.9), false, tip * face, -1.0, 28)
	var black := Looks.paint(Color(0.02, 0.02, 0.022), 0.92)
	for i in 11:
		var a := lerpf(-2.2, 2.2, i / 10.0)
		k.box(dial + tip * Vector3(sin(a) * 0.072, cos(a) * 0.072, 0.0295), Vector3(0.004 if i % 5 else 0.008, 0.018, 0.002), black, false, tip * Basis(Vector3.BACK, -a), 0.0)
	k.box(Vector3(0.18, 0.86, 0.13), Vector3(0.11, 0.05, 0.11), iron, false, Basis(), 0.01)
	k.box(Vector3(0.18, 0.888, 0.155), Vector3(0.042, 0.010, 0.022), _ready_lamp, false, Basis(), 0.0)
	# Its pipes into the foot of the tank
	for i in 2:
		k.pipe(Vector3(-0.20, 0.34 + i * 0.20, -0.08), Vector3(-0.56, 0.34 + i * 0.02, -0.14 - i * 0.10), 0.045 - i * 0.012, iron)
	k.solid_box(Vector3(0, 0.52, 0), Vector3(0.56, 1.04, 0.52))
	var built := k.mesh()
	Kit.fit(intake, built, k.solids)
	Kit.scannable(intake, Kit.outline(built))
	add_child(intake)
	k = Kit.new() # the hatch, hinged at the back, with a grip across it
	var bright := Looks.paint(Color(0.40, 0.41, 0.42), 0.4, 0.85, true)
	var paint := Looks.paint(Color(0.42, 0.31, 0.05), 0.5, 0.0, true)
	k.cyl(Vector3(0, 0.012, 0.165), 0.150, 0.035, bright, false, Basis(), 0.140, 28)
	for x: float in [-0.07, 0.07]:
		k.pipe(Vector3(x, 0.02, 0.19), Vector3(x, 0.07, 0.19), 0.011, paint)
	k.pipe(Vector3(-0.08, 0.07, 0.19), Vector3(0.08, 0.07, 0.19), 0.014, paint)
	k.cyl(Vector3(0, 0, 0), 0.020, 0.16, bright, false, Heavy.SIDE, -1.0, 12)
	_lid.position = hole + Vector3(0, 0.080, -0.165)
	intake.add_child(_lid)
	_part(_lid, k, false)
	k = Kit.new()
	k.box(Vector3(0, 0.030, 0), Vector3(0.006, 0.085, 0.003), Looks.paint(Color(0.40, 0.03, 0.02), 0.92), false, Basis(), 0.0)
	k.cyl(Vector3.ZERO, 0.011, 0.008, black, false, face, -1.0, 12)
	_needle.transform = Transform3D(tip, dial + tip * Vector3(0, 0, 0.034))
	var pivot := Node3D.new()
	intake.add_child(pivot)
	pivot.transform = _needle.transform
	_needle.transform = Transform3D()
	pivot.add_child(_needle)
	_part(_needle, k, false)
	_ready_lamp.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED

## Thick hoses, hanging in their own weight from one joint to another.
func _hoses() -> void:
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = PackedVector3Array()
	a[Mesh.ARRAY_NORMAL] = PackedVector3Array()
	a[Mesh.ARRAY_TEX_UV] = PackedVector2Array()
	a[Mesh.ARRAY_INDEX] = PackedInt32Array()
	var p := PUMP
	_hose(a, 0.062, [p + Vector3(0.34, 0.36, 0.55), p + Vector3(0.44, 0.16, 0.62), Vector3(-0.72, 0.16, 0.56), Vector3(-0.60, 0.26, 0.42)])
	_hose(a, 0.062, [p + Vector3(0.34, 0.36, -0.55), p + Vector3(0.46, 0.14, -0.62), Vector3(-0.72, 0.14, -0.60), Vector3(-0.56, 0.26, -0.44)])
	_hose(a, 0.075, [Vector3(-0.36, 2.86, -0.10), Vector3(-0.86, 2.80, -0.30), Vector3(-1.00, 2.05, -0.80), Vector3(-0.96, 1.10, -1.06), Vector3(-0.66, 0.42, -1.14)])
	_hose(a, 0.075, [Vector3(0.36, 2.86, -0.10), Vector3(0.90, 2.76, -0.22), Vector3(1.06, 1.95, -0.62), Vector3(1.02, 0.95, -0.85), Vector3(0.76, 0.28, -0.42)])
	_hose(a, 0.050, [Vector3(0.28, 2.86, 0.24), Vector3(0.74, 2.74, 0.34), Vector3(1.24, 2.15, 0.22), Vector3(1.36, 1.35, 0.06), Vector3(1.27, 0.74, 0.18)])
	var m := MeshInstance3D.new()
	m.mesh = ArrayMesh.new()
	m.mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	m.material_override = _hose_mat
	_show.add_child(m)
	Kit.scannable(self, m.mesh.create_trimesh_shape())

static func _hose(a: Array, r: float, through: Array[Vector3]) -> void:
	var curve := Curve3D.new()
	for i in through.size():
		var pull := (through[mini(i + 1, through.size() - 1)] - through[maxi(i - 1, 0)]) / 5.0
		curve.add_point(through[i], -pull, pull)
	var long := curve.get_baked_length()
	var n := int(long / 0.045)
	var side := Vector3.UP
	for i in n + 1:
		var at := long * i / n
		var way := (curve.sample_baked(minf(long, at + 0.02), true) - curve.sample_baked(maxf(0.0, at - 0.02), true)).normalized()
		if absf(side.dot(way)) > 0.98:
			side = way.cross(Vector3.RIGHT)
		side = (side - way * side.dot(way)).normalized()
		var up := way.cross(side)
		for j in 13:
			var out := side * cos(j * TAU / 12) + up * sin(j * TAU / 12)
			var v: int = a[Mesh.ARRAY_VERTEX].size()
			a[Mesh.ARRAY_VERTEX].append(curve.sample_baked(at, true) + out * r * (1.22 if i < 3 or i > n - 3 else 1.0)) # a collar at each end
			a[Mesh.ARRAY_NORMAL].append(out)
			a[Mesh.ARRAY_TEX_UV].append(Vector2(at, j / 12.0))
			if i > 0 and j > 0:
				a[Mesh.ARRAY_INDEX].append_array([v, v - 13, v - 1, v - 1, v - 13, v - 14])

# --- The failures ---

static var _models := {}

## One of the things in models/clones.glb.
static func _sculpt(id: String) -> Mesh:
	if _models.is_empty():
		var all: Node = load("res://models/clones.glb").instantiate()
		for m: MeshInstance3D in all.find_children("*", "MeshInstance3D", true, false):
			_models[String(m.name)] = m.mesh
		all.free()
	return _models[id]

static func _rough(id: String) -> Shape3D:
	if not _models.has(id + " shape"):
		_models[id + " shape"] = _sculpt(id + "_rough").create_trimesh_shape()
	return _models[id + " shape"]

## What stands along the walls. The glass and what is behind it come later, one by one.
static func build(kind: String, k: Kit, rng: RandomNumberGenerator, v: int) -> void:
	match kind:
		"cln_bank": _bank(k, v)
		"cln_jars": _jar_rack(k)
		"cln_board": _board(k, rng)
		"cln_bench": _table(k)

static func _vat_at(i: int) -> Vector3:
	return Vector3((i - 1) * 1.10, VAT_FLOOR, 0.56)

## Three tanks on one plinth, with everything that kept them going.
static func _bank(k: Kit, v: int) -> void:
	var steel := Heavy.steel()
	var iron := Heavy.iron()
	var ink := Looks.paint(Color(0.55, 0.53, 0.46), 0.9)
	k.box(Vector3(0, 0.12, 0.52), Vector3(3.36, 0.24, 1.02), Heavy.concrete(), false, Basis(), 0.03)
	k.box(Vector3(0, 0.30, 0.10), Vector3(3.26, 0.14, 0.18), iron, false, Basis(), 0.01)
	for i in 3:
		var o := _vat_at(i) * Vector3(1, 0, 1)
		var top := VAT_FLOOR + VAT_TALL
		k.cyl(o + Vector3.UP * 0.33, 0.50, 0.20, iron, false, Basis(), -1.0, 32)
		k.cyl(o + Vector3.UP * 0.455, 0.52, 0.07, _enamel(), false, Basis(), -1.0, 32)
		k.cyl(o + Vector3.UP * (VAT_FLOOR - 0.005), 0.42, 0.02, iron, false, Basis(), -1.0, 24)
		k.cyl(o + Vector3.UP * (top + 0.035), 0.52, 0.07, _enamel(), false, Basis(), -1.0, 32)
		k.cyl(o + Vector3.UP * (top + 0.14), 0.49, 0.15, iron, false, Basis(), 0.30, 32)
		k.cyl(o + Vector3.UP * (top - 0.005), 0.42, 0.02, iron, false, Basis(), -1.0, 24)
		k.cyl(o + Vector3.UP * (top + 0.33), 0.075, 0.30, steel, false, Basis(), -1.0, 14)
		Heavy._flange(k, o + Vector3.UP * (top + 0.24), 0.15, Basis(), 8)
		for deg: float in [90.0, 180.0, -90.0]:
			k.pipe(o + _on(deg, 0.495, 0.42), o + _on(deg, 0.495, top + 0.05), 0.020, steel)
		for j in 12:
			k.cyl(o + _on(j * 30.0, 0.485, top + 0.08), 0.014, 0.03, steel, false, Basis(), -1.0, 6)
			k.cyl(o + _on(j * 30.0, 0.485, 0.50), 0.014, 0.03, steel, false, Basis(), -1.0, 6)
		k.box(o + Vector3(0, 0.33, 0.505), Vector3(0.26, 0.13, 0.03), Looks.paint(Color(0.02, 0.02, 0.022), 0.6), false, Basis(), 0.006) # its number
		k.text(o + Vector3(0, 0.33, 0.522), str([17, 22, 38][v % 3] + i), 0.095, ink)
		k.box(o + Vector3(0.30, 0.33, 0.44), Vector3(0.10, 0.12, 0.10), steel, false, Basis(Vector3.UP, 0.6), 0.01) # a valve box, and its wheel
		Heavy._wheel(k, o + Vector3(0.335, 0.33, 0.51), 0.05, Basis(Vector3.UP, 0.6) * Basis(Vector3.RIGHT, PI / 2))
		k.pipe(o + Vector3(0.36, 0.30, 0.38), o + Vector3(0.55, 0.30, 0.10), 0.022, iron)
		k.pipe(o + Vector3(0.55, 0.30, 0.10), o + Vector3(0.55, 0.30, -0.40), 0.022, iron)
		var solid := CylinderShape3D.new()
		solid.radius = 0.50
		solid.height = 2.4
		k.solids.append([solid, Transform3D(Basis(), o + Vector3.UP * 1.2)])
	k.pipe(Vector3(-1.64, 2.52, 0.56), Vector3(1.64, 2.52, 0.56), 0.095, Heavy.lagging())
	for x: float in [-1.60, -0.55, 0.55, 1.60]:
		k.cyl(Vector3(x, 2.52, 0.56), 0.125, 0.06, iron, false, Heavy.SIDE, -1.0, 16)
		k.box(Vector3(x, 2.68, 0.28), Vector3(0.05, 0.06, 0.62), iron, false, Basis(), 0.006)
	for x: float in [-0.55, 0.55]: # behind them, up the wall
		k.pipe(Vector3(x, 0.24, 0.14), Vector3(x, 3.0, 0.14), 0.055, steel)
		k.box(Vector3(x, 1.35, 0.14), Vector3(0.22, 0.34, 0.20), _enamel(), false, Basis(), 0.015)
		for i in 3:
			k.cyl(Vector3(x - 0.05 + i * 0.05, 1.42, 0.245), 0.013, 0.02, iron, false, Basis(Vector3.RIGHT, PI / 2), -1.0, 10)
	k.solid_box(Vector3(0, 0.12, 0.52), Vector3(3.36, 0.24, 1.02))

static func _fill_bank(node: Node3D, v: int) -> void:
	for i in 3:
		var what: String = BANKS[v % 3][i]
		var cracked := what == "slump"
		var dry := v % 3 == 2 and what == ""
		# Two of them are still lit, from below, by whatever current is left
		var lit: float = {"reach": 1.5, "fold": 1.25}.get(what, 0.0)
		var o := _vat_at(i)
		var glass := _look("vat_glass")
		glass.set_shader_parameter("tall", VAT_TALL)
		glass.set_shader_parameter("grime", 1.15 if cracked else 0.85)
		if cracked:
			glass.set_shader_parameter("hole", Vector3(0.05, 0.80, 0.125))
		_see_through(node, _pane(VAT + 0.02, 0.0, VAT_TALL, -180.0, 180.0), glass, 2).position = o
		if not dry:
			var fluid := _look("vat_fluid")
			fluid.set_shader_parameter("murk", OLD_MURK)
			fluid.set_shader_parameter("thick", 1.7)
			fluid.set_shader_parameter("round", VAT)
			fluid.set_shader_parameter("tall", VAT_TALL)
			fluid.set_shader_parameter("level", 0.045 if cracked else [0.95, 0.90, 0.93][i])
			fluid.set_shader_parameter("glow", lit)
			_see_through(node, _pane(VAT, 0.0, VAT_TALL, -180.0, 180.0), fluid).position = o
		if what == "":
			continue
		var it := MeshInstance3D.new()
		var size := 0.62 if what == "small" else 0.93
		it.mesh = _sculpt("lump" if what == "small" else what)
		var flesh := _look("vat_flesh")
		flesh.set_shader_parameter("murk", OLD_MURK)
		flesh.set_shader_parameter("thick", 0.9)
		flesh.set_shader_parameter("skin", Color(0.44, 0.40, 0.34) if not cracked else Color(0.20, 0.165, 0.12))
		flesh.set_shader_parameter("round", VAT / size)
		flesh.set_shader_parameter("level", 0.0 if cracked else 1.42 / size)
		flesh.set_shader_parameter("glow", lit * 0.35) # black against what glows behind it
		it.material_override = flesh
		it.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		it.transform = Transform3D(Basis(Vector3.UP, 0.5 if what == "small" else 0.0) * Basis.from_scale(Vector3.ONE * size), o + (Vector3(0, 0.35, 0.10) if what == "small" else Vector3.ZERO))
		node.add_child(it)
		var body := StaticBody3D.new() # the lidar looks through the glass
		body.collision_layer = 16
		body.collision_mask = 0
		var c := CollisionShape3D.new()
		c.shape = _rough("lump" if what == "small" else what)
		body.add_child(c)
		body.transform = it.transform
		node.add_child(body)
		if cracked: # what ran out has dried on the floor, among the glass
			var k := Kit.new()
			var rng := RandomNumberGenerator.new()
			rng.seed = 9
			var dark := Looks.paint(Color(0.060, 0.052, 0.034), 0.19)
			for n in 22:
				k.ball(Vector3(o.x + rng.randfn(0.0, 0.26), 0.0, 1.10 + absf(rng.randfn(0.0, 0.15))), Vector3(rng.randf_range(0.05, 0.20), 0.004, rng.randf_range(0.04, 0.13)), dark, 20)
			for n in 5: # down the face of the plinth
				k.box(Vector3(o.x - 0.12 + n * 0.055, 0.12, 1.031), Vector3(0.012 + 0.012 * (n % 3), 0.235, 0.003), dark, false, Basis(), 0.0)
			for n in 26:
				var p := Vector3(o.x + rng.randf_range(-0.4, 0.5), rng.randf_range(0.006, 0.014), 1.06 + absf(rng.randfn(0.0, 0.22)))
				var turn := Basis(Vector3.UP, rng.randf() * TAU)
				var big := rng.randf_range(0.015, 0.06)
				k.shard(p, p + turn * Vector3(big, 0.004, big * 0.3), p + turn * Vector3(big * 0.2, 0.0, big * 0.8), Looks.paint(Color(0.34, 0.42, 0.38, 0.5), 0.06))
			Kit.fit(node, k.mesh(), []).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

const SHELVES: Array[float] = [0.30, 0.78, 1.26, 1.74]

## The early ones: a rack of jars.
static func _jar_rack(k: Kit) -> void:
	var steel := Heavy.steel()
	var iron := Heavy.iron()
	for x: float in [-1.30, 0.0, 1.30]:
		for z: float in [0.05, 0.40]:
			k.box(Vector3(x, 1.08, z), Vector3(0.05, 2.16, 0.04), iron, false, Basis(), 0.005)
	for y: float in SHELVES:
		k.box(Vector3(0, y, 0.225), Vector3(2.64, 0.03, 0.39), steel, false, Basis(), 0.004)
		k.box(Vector3(0, y + 0.075, 0.415), Vector3(2.60, 0.018, 0.012), iron, false, Basis(), 0.0) # so that none slides off
	k.box(Vector3(0, 2.14, 0.225), Vector3(2.70, 0.03, 0.42), steel, false, Basis(), 0.004)
	for i in SHELVES.size() * 10:
		var p := _jar_at(i)
		if p == Vector3.ZERO:
			continue
		k.cyl(p + Vector3.UP * 0.275, 0.074, 0.035, iron, false, Basis(), -1.0, 16)
		k.box(p + Vector3(0, 0.035, 0.079), Vector3(0.05, 0.032, 0.004), Looks.paint(Color(0.40, 0.38, 0.30), 0.92), false, Basis(), 0.0)
	k.solid_box(Vector3(0, 1.08, 0.23), Vector3(2.70, 2.16, 0.46))

## Where a jar stands on the rack; nowhere if it has been taken away.
static func _jar_at(i: int) -> Vector3:
	if i * 7 % 40 in [3, 11, 18, 26, 33, 39]:
		return Vector3.ZERO
	return Vector3(-1.13 + (i % 10) * 0.25 + 0.015 * sin(i * 2.7), SHELVES[i / 10] + 0.015, 0.225 + 0.02 * sin(i * 4.1))

static func _fill_jars(node: Node3D) -> void:
	var jars: Array[Transform3D] = []
	var seeds: Array[Transform3D] = []
	for i in SHELVES.size() * 10:
		var p := _jar_at(i)
		if p == Vector3.ZERO:
			continue
		jars.append(Transform3D(Basis(), p))
		if i % 6 != 4: # some never came to anything at all
			var size := 0.62 + 0.42 * absf(sin(i * 1.9))
			seeds.append(Transform3D(Basis(Vector3.UP, sin(i * 3.3) * 1.3) * Basis.from_scale(Vector3.ONE * size), p + Vector3.UP * (0.02 + 0.03 * absf(sin(i * 5.0)))))
	var glass := _look("vat_glass")
	glass.set_shader_parameter("tall", 0.26)
	glass.set_shader_parameter("grime", 0.45)
	var fluid := _look("vat_fluid")
	fluid.set_shader_parameter("murk", OLD_MURK)
	fluid.set_shader_parameter("thick", 5.0)
	fluid.set_shader_parameter("round", 0.070)
	fluid.set_shader_parameter("tall", 0.26)
	fluid.set_shader_parameter("level", 0.88)
	var flesh := _look("vat_flesh")
	flesh.set_shader_parameter("murk", OLD_MURK)
	flesh.set_shader_parameter("thick", 4.0)
	flesh.set_shader_parameter("skin", Color(0.54, 0.51, 0.42))
	flesh.set_shader_parameter("round", 0.075)
	glass.render_priority = 2
	for set_of: Array in [[_sculpt("seed"), flesh, seeds], [_pane(0.070, 0.0, 0.26, -180.0, 180.0), fluid, jars], [_pane(0.073, 0.0, 0.26, -180.0, 180.0), glass, jars]]:
		var many := MultiMeshInstance3D.new()
		many.multimesh = MultiMesh.new()
		many.multimesh.transform_format = MultiMesh.TRANSFORM_3D
		many.multimesh.mesh = set_of[0]
		many.multimesh.instance_count = set_of[2].size()
		for i: int in set_of[2].size():
			many.multimesh.set_instance_transform(i, set_of[2][i])
		many.material_override = set_of[1]
		many.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.add_child(many)

## How far they have got: a sheet of little figures, crossed out one after the other.
static func _board(k: Kit, rng: RandomNumberGenerator) -> void:
	var paper := Looks.paint(Color(0.47, 0.455, 0.39), 0.92)
	var black := Looks.paint(Color(0.025, 0.025, 0.027), 0.92)
	var grease := Looks.paint(Color(0.34, 0.035, 0.025), 0.92)
	var c := Vector3(0, 1.55, 0.03)
	k.box(c, Vector3(1.62, 1.62, 0.035), paper, false, Basis(), 0.003)
	for s: float in [-1.0, 1.0]:
		k.box(c + Vector3(s * 0.82, 0, 0.008), Vector3(0.05, 1.69, 0.06), Heavy.iron(), false, Basis(), 0.004)
		k.box(c + Vector3(0, s * 0.82, 0.008), Vector3(1.69, 0.05, 0.06), Heavy.iron(), false, Basis(), 0.004)
	for i in 40:
		var o := c + Vector3(-0.665 + (i % 8) * 0.19, 0.60 - (i / 8) * 0.30, 0.0185)
		var bar := func(a: Vector2, b: Vector2, wide: float, mat: Material, lift := 0.0) -> void:
			var way := b - a
			k.screen(o + Vector3((a.x + b.x) / 2, (a.y + b.y) / 2, lift), Vector2(way.length(), wide), mat, Basis(Vector3.BACK, way.angle()))
		k.ball(o + Vector3(0, 0.092, 0), Vector3(0.013, 0.022, 0.001), black, 10)
		bar.call(Vector2(0, 0.068), Vector2(0, 0.0), 0.030, black)
		bar.call(Vector2(-0.034, 0.058), Vector2(0.034, 0.058), 0.014, black)
		for s: float in [-1.0, 1.0]: # arms to the ground
			bar.call(Vector2(s * 0.032, 0.060), Vector2(s * 0.054, -0.012), 0.009, black)
			bar.call(Vector2(s * 0.054, -0.012), Vector2(s * 0.046, -0.092), 0.007, black)
			bar.call(Vector2(s * 0.010, 0.004), Vector2(s * 0.020, -0.050), 0.013, black)
			bar.call(Vector2(s * 0.020, -0.050), Vector2(s * 0.016, -0.106), 0.009, black)
		if i < 37:
			var slip := Vector2(rng.randf_range(-0.01, 0.01), rng.randf_range(-0.012, 0.012))
			var lean := rng.randf_range(0.085, 0.115)
			bar.call(slip + Vector2(-0.070, -lean), slip + Vector2(0.070, lean), 0.010, grease, 0.001)
			if rng.randf() < 0.4:
				bar.call(slip + Vector2(-0.068, lean), slip + Vector2(0.066, -lean), 0.009, grease, 0.0015)

## Where the pieces of it were taken: a steel table longer than any of us, with cuffs to match.
static func _table(k: Kit) -> void:
	var steel := _bare()
	var iron := Heavy.iron()
	k.box(Vector3(0, 0.84, 0.44), Vector3(2.90, 0.035, 0.78), steel, false, Basis(), 0.006)
	for z: float in [0.06, 0.82]:
		k.box(Vector3(0, 0.875, z), Vector3(2.90, 0.07, 0.025), steel, false, Basis(), 0.006)
	for x: float in [-1.44, 1.44]:
		k.box(Vector3(x, 0.875, 0.44), Vector3(0.025, 0.07, 0.78), steel, false, Basis(), 0.006)
	for x: float in [-1.0, 1.0]:
		k.box(Vector3(x, 0.42, 0.44), Vector3(0.24, 0.80, 0.40), _enamel(), false, Basis(), 0.02)
		k.box(Vector3(x, 0.03, 0.44), Vector3(0.40, 0.06, 0.60), iron, false, Basis(), 0.01)
	k.cyl(Vector3(0, 0.862, 0.44), 0.05, 0.008, iron, false, Basis(), -1.0, 18) # the drain, down into a can
	k.pipe(Vector3(0, 0.82, 0.44), Vector3(0, 0.40, 0.44), 0.028, iron)
	k.cyl(Vector3(0, 0.20, 0.44), 0.15, 0.40, Heavy.steel(), false, Basis(), -1.0, 22)
	for i in 5: # grooves towards it
		for s: float in [-1.0, 1.0]:
			k.box(Vector3(s * (0.25 + i * 0.25), 0.859, 0.44), Vector3(0.012, 0.003, 0.60), iron, false, Basis(Vector3.UP, s * 0.5), 0.0)
	for at: Array in [[-1.18, 0.105, 0.44], [-0.55, 0.075, 0.17], [-0.55, 0.075, 0.71], [0.70, 0.085, 0.24], [0.70, 0.085, 0.64]]: # neck, wrists, ankles
		var o := Vector3(at[0], 0.875, at[2])
		var open: bool = at[0] > 0.0
		for i in 7:
			var a := i * PI / 7
			var b := (i + 1) * PI / 7
			if open and i > 3:
				continue
			var r: float = at[1]
			var from := o + Vector3(0, sin(a) * r, cos(a) * r)
			var to := o + Vector3(0, sin(b) * r, cos(b) * r)
			k.box((from + to) / 2, Vector3(0.075, 0.014, from.distance_to(to) + 0.008), iron, false, Basis(Vector3.RIGHT, -atan2(to.y - from.y, to.z - from.z)), 0.003)
		for z: float in [-1.0, 1.0]:
			k.box(o + Vector3(0, -0.005, z * (at[1] + 0.02)), Vector3(0.11, 0.03, 0.05), Heavy.steel(), false, Basis(), 0.005)
	k.box(Vector3(1.16, 0.872, 0.42), Vector3(0.36, 0.018, 0.26), Heavy.steel(), false, Basis(Vector3.UP, 0.2), 0.004) # a tray: a saw, and long needles
	k.box(Vector3(1.12, 0.888, 0.36), Vector3(0.24, 0.004, 0.045), steel, false, Basis(Vector3.UP, 0.3), 0.0)
	k.box(Vector3(1.27, 0.892, 0.31), Vector3(0.10, 0.022, 0.030), _rubber(), false, Basis(Vector3.UP, 0.3), 0.005)
	for i in 4:
		k.pipe(Vector3(1.05, 0.888, 0.42 + i * 0.026), Vector3(1.27, 0.888, 0.45 + i * 0.024), 0.0035, steel)
		k.cyl(Vector3(1.27, 0.888, 0.45 + i * 0.024), 0.010, 0.03, _ochre(), false, Heavy.SIDE, -1.0, 8)
	# A lamp on an arm over it, dead
	k.pipe(Vector3(-0.2, 1.3, 0.04), Vector3(-0.2, 2.45, 0.04), 0.025, iron)
	k.pipe(Vector3(-0.2, 2.42, 0.04), Vector3(-0.05, 2.30, 0.50), 0.020, iron)
	k.cyl(Vector3(-0.05, 2.22, 0.50), 0.26, 0.10, _enamel(), false, Basis(), 0.12, 28)
	k.cyl(Vector3(-0.05, 2.166, 0.50), 0.23, 0.01, Looks.dead_glass(), false, Basis(), -1.0, 28)
	k.solid_box(Vector3(0, 0.46, 0.44), Vector3(2.90, 0.92, 0.80))

## Glass for more tanks, strapped to its skids and never unpacked.
static func _spares(f: Facility, at: Vector3, turn: Basis) -> void:
	var k := Kit.new()
	var wood := Looks.paint(Color(0.21, 0.15, 0.085), 0.85)
	for x: float in [-0.62, 0.0, 0.62]:
		k.box(Vector3(x, 0.06, 0), Vector3(0.13, 0.12, 2.0), wood, false, Basis(), 0.008)
		for z: float in [-0.94, 0.0, 0.94]: # chocks
			k.box(Vector3(x, 0.17, z), Vector3(0.12, 0.13, 0.12), wood, false, Basis(), 0.008)
	for z: float in [-0.48, 0.48]:
		var o := Vector3(0, 0.12 + VAT + 0.02, z)
		for x: float in [-0.75, 0.75]:
			k.ring(o + Vector3(x, 0, 0), VAT + 0.012, 0.024, Heavy.steel(), Heavy.SIDE, 36)
			k.ring(o + Vector3(x * 0.96, 0, 0), VAT + 0.014, 0.012, _rubber(), Heavy.SIDE, 36)
		for x: float in [-0.42, 0.42]:
			k.ring(o + Vector3(x, 0, 0), VAT + 0.020, 0.008, _ochre(), Heavy.SIDE, 36)
	k.solid_box(Vector3(0, 0.52, 0), Vector3(1.58, 1.04, 1.92))
	f._put(k, at, turn)
	var glass := _look("vat_glass")
	glass.set_shader_parameter("grime", 0.7)
	for z: float in [-0.48, 0.48]:
		var tube := _see_through(f.get_child(-1), _pane(VAT + 0.01, 0.0, VAT_TALL, -180.0, 180.0), glass, 2)
		tube.transform = Transform3D(Heavy.SIDE, Vector3(0.76, 0.12 + VAT + 0.02, z))
		tube.name = "Glass"

## Mains from the big tank along the ceiling, with branches to both sides, and dead lamps.
static func _overhead(f: Facility, rect: Rect2i, at: Transform3D) -> void:
	var k := Kit.new()
	var iron := Heavy.iron()
	for i in 3:
		var x := -0.30 + i * 0.30
		k.pipe(Vector3(x, 2.87, 0.30), Vector3(x, 2.87, 7.84), 0.085 if i == 1 else 0.06, [Heavy.steel(), Heavy.lagging(), iron][i])
	for z: float in [1.6, 3.2, 4.8, 6.4]:
		k.box(Vector3(0, 2.77, z), Vector3(0.94, 0.04, 0.06), iron, false, Basis(), 0.005)
		for x: float in [-0.45, 0.45]:
			k.box(Vector3(x, 2.88, z), Vector3(0.03, 0.24, 0.05), iron, false, Basis(), 0.0)
	for s: float in [-1.0, 1.0]:
		k.pipe(Vector3(0, 2.87, 4.0 + s * 0.25), Vector3(s * 3.82, 2.87, 4.0 + s * 0.25), 0.055, Heavy.steel())
		k.cyl(Vector3(s * 0.12, 2.87, 4.0 + s * 0.25), 0.09, 0.08, iron, false, Heavy.SIDE, -1.0, 14)
	f._put(k, at.origin, at.basis)
	for x in rect.size.x:
		for y in rect.size.y:
			var lamp := Furniture.make("ceiling")
			f._shadowless(lamp)
			f.add_child(lamp)
			lamp.position = f.cell_pos(rect.position + Vector2i(x, y))
			lamp.rotation.y = at.basis.get_euler().y + PI / 2

# --- While it runs ---

## Can anybody see it, or its light through a door?
func _in_view() -> bool:
	var sight := (get_parent() as Facility).sight
	if sight.everything or sight.seen.is_empty():
		return true
	for id in _cells:
		if sight.seen.has(id):
			return true
	return false

func _process(dt: float) -> void:
	_show.visible = _in_view()
	if waiting:
		run = move_toward(run, 0.0, dt / 4.0)
		level = move_toward(level, 1.0, dt / FILL)
		grow = 1.0
		glow = move_toward(glow, DIM, dt / 4.0)
	elif number > 0:
		left = maxf(0.0, left - dt)
		var fill := minf(FILL, whole * 0.2)
		var drain := minf(DRAIN, whole * 0.15) if not keeps else 0.0
		door = move_toward(door, 0.0, dt)
		lid = move_toward(lid, 0.0, dt / 0.5)
		if left < drain:
			level = minf(level, left / drain)
		elif door == 0.0:
			level = move_toward(level, 1.0, dt / fill)
		glow = move_toward(glow, 1.0, dt / minf(3.0, fill))
		run = move_toward(run, 1.0 if left > drain else 0.35, dt / 2.0)
		grow = clampf((whole - left - fill * 0.4) / (whole - fill * 0.4 - drain), 0.0, 1.0)
	elif _still:
		return
	else:
		run = move_toward(run, 0.0, dt / 1.5)
		level = move_toward(level, 0.0, dt / 2.0)
		grow = move_toward(grow, 0.0, dt / 2.0)
		lid = move_toward(lid, 1.0, dt / 0.9)
		if door > 0.0:
			door = move_toward(door, 1.0, dt / 1.7)
		glow = move_toward(glow, 0.0, dt / 9.0)
		_still = run == 0.0 and level == 0.0 and glow == 0.0 and _steaming == 0.0 and door in [0.0, 1.0]
	_steaming = move_toward(_steaming, 0.0, dt / 5.0)
	_turn += dt * STROKES * _pitch()
	_apply()

const STROKES := 1.25 ## a second, as in the sound of it

func _pitch() -> float:
	return lerpf(0.45, 1.0, run)

func _apply() -> void:
	_door.rotation.y = SWING * smoothstep(0.0, 1.0, door)
	_lid.rotation.x = -1.95 * smoothstep(0.0, 1.0, lid)
	_needle.rotation.z = -lerpf(-2.2, 2.2, left / whole if whole > 0.0 else 0.0)
	_ready_lamp.albedo_color = Color(0.72, 0.78, 0.40) if number else Color(0.55, 0.27, 0.05)
	# The pump rocks, the rams go up and down, and all of it shudders at each end of the stroke
	var rock := STROKE * sin(_turn * TAU) if run > 0.0 or _turn > 0.0 else 0.0
	var shake := Vector3(sin(_turn * 91.0), sin(_turn * 73.0), sin(_turn * 83.0)) * 0.0035 * run * absf(sin(_turn * TAU))
	_beam.position = PUMP + BEAM + shake
	_beam.rotation.x = rock
	for i in 2:
		var z := -0.55 if i == 0 else 0.55
		var end := _beam.position + Vector3(0, -z * sin(rock), z * cos(rock))
		_rods[i].position = Vector3(PUMP.x, end.y - 0.19, end.z)
		_rams[i].position = Vector3(PUMP.x, end.y - 0.47, PUMP.z + z)
	_wheel.rotation.x = _turn * TAU
	var pin := _wheel.position + Vector3(0.05, -sin(_turn * TAU) * 0.067, cos(_turn * TAU) * 0.067)
	var top := _beam.position + Vector3(-0.19, -0.28 * sin(rock), 0.28 * cos(rock))
	top.x = pin.x
	_crank.position = (pin + top) / 2
	_crank.rotation.x = atan2(top.z - pin.z, top.y - pin.y)
	_hose_mat.set_shader_parameter("throb", run)
	_hose_mat.set_shader_parameter("clock", _turn)
	_fluid.visible = level > 0.0
	_fluid_mat.set_shader_parameter("level", maxf(level, 0.001))
	_fluid_mat.set_shader_parameter("glow", glow * 0.62)
	_bubbles.visible = level > 0.02 and run > 0.0
	_bubble_mat.set_shader_parameter("clock", _turn * 1.5)
	_bubble_mat.set_shader_parameter("level", level)
	_bubble_mat.set_shader_parameter("glow", glow)
	_body.visible = grow > 0.0
	_flesh_mat.set_shader_parameter("grow", grow)
	_flesh_mat.set_shader_parameter("level", TALL * level / 0.97)
	_flesh_mat.set_shader_parameter("glow", glow * 1.15)
	_form.collision_layer = 16 if grow > 0.12 else 0
	if grow > 0.12: # to the lidar it is only small, and then larger
		_form.position = Vector3(0, FLOOR + 1.30 * (1.0 - grow), 0)
		_form.scale = Vector3.ONE * 0.97 * grow
	# It sags a little with every stroke
	_light.visible = glow > 0.0
	_light.light_energy = 0.75 * glow * (0.35 + 0.65 * level) * (1.0 - 0.10 * run * maxf(0.0, sin(_turn * TAU)))
	_steam.visible = _steaming > 0.0
	(_steam.material as FogMaterial).density = 1.4 * _steaming * _steaming
	if run > 0.0 and is_inside_tree():
		if not _loop.playing:
			_loop.play()
		_loop.volume_db = lerpf(-28.0, LOUD, sqrt(run))
		_loop.pitch_scale = _pitch()
	elif _loop.playing and (number <= 0 or waiting):
		_loop.stop()
