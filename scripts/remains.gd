class_name Remains
extends StaticBody3D
## What is left of a caught teammate, for another to pick up. At first that is the body
## where it fell, which Thief draws. Once somebody has had hold of it, it is a sack.
## Who has it and what becomes of it is up to Game.

static var _sack: ArrayMesh
static var _shape: Shape3D
static var _stain: ShaderMaterial

var game: Game
var id := 0 ## whose, by peer id
var bagged := false
const UP := 0.25 ## what players reach for is this far off the floor, or the floor would be in the way

func _ready() -> void:
	add_to_group("interactable")
	collision_layer = 16 if bagged else 0 # the lidar sees it, but nobody trips over it
	collision_mask = 0
	if not bagged:
		return
	var m := MeshInstance3D.new()
	m.mesh = sack()
	add_child(m)
	m.position.y = -UP
	var c := CollisionShape3D.new()
	c.shape = _shape
	c.position.y = -UP
	add_child(c)
	Kit.fit(self, tag(game.players[id].number), []).position.y = -UP

## Not while the entity still has them, or they are falling.
func can_go() -> bool:
	var p: Player = game.players.get(id)
	return bagged or p != null and p.thief != null and p.thief.hold == Thief.Hold.LYING

func prompt() -> String:
	var p := game.player
	if p == null or not p.alive or p.escaped or game.carried.has(p.peer_id) or not can_go():
		return ""
	return "[%s] TAKE REMAINS, %s" % [Settings.key("interact"), game.profiles.name_of(id)]

func interact(g: Game) -> void:
	g.request_remains(id)

## The floor where they lay.
static func stain() -> Material:
	if _stain == null:
		_stain = Looks._shader("stain")
		_stain.set_shader_parameter("noise_tex", Looks.noise())
	return _stain

# --- The sack ---

const LONG := 0.66

## How thick the sack is, `t` of the way from its bottom to its neck.
static func _girth(t: float) -> float:
	var r := 0.155 * pow(sin(PI * clampf(t * 0.93 + 0.035, 0.0, 1.0)), 0.42)
	return lerpf(r, 0.034, smoothstep(0.80, 0.93, t)) + 0.022 * smoothstep(0.94, 1.0, t)

## Where its skin is: heavy things have settled in it, and it lies flat on the floor.
static func _skin(t: float, a: float) -> Vector3:
	var r := _girth(t)
	var full := smoothstep(0.0, 0.2, t) * smoothstep(0.95, 0.7, t)
	r *= 1.0 + full * (0.11 * sin(a * 2.0 + t * 9.0) + 0.07 * sin(a * 3.0 - t * 15.0 + 1.0) + 0.030 * sin(a * 7.0 + t * 31.0))
	r *= smoothstep(0.0, 0.03, t) * smoothstep(1.0, 0.985, t) # closed at both ends
	r *= 1.0 + 0.16 * smoothstep(0.70, 0.88, t) * sin(a * 11.0) # gathered at the neck
	for strap: float in [0.24, 0.58]: # and the straps bite into it
		r *= 1.0 - 0.10 * exp(-pow((t - strap) / 0.035, 2.0))
	var y := cos(a) * r
	return Vector3((t - 0.5) * LONG, maxf(y * 0.92, -0.088 + 0.010 * sin(t * 17.0 + a * 3.0)) + 0.10, sin(a) * r * 1.12)

## Lying along X, on the floor.
static func sack() -> ArrayMesh:
	if _sack:
		return _sack
	var k := Kit.new()
	var cloth := Looks.paint(Color(0.150, 0.138, 0.100), 0.85, 0.0, true)
	var web := Looks.paint(Color(0.040, 0.040, 0.038), 0.82, 0.0, true)
	var steel := Looks.paint(Color(0.40, 0.41, 0.42), 0.4, 0.85, true)
	const ROWS := 44
	const SIDES := 48
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var uv := PackedVector2Array()
	var index := PackedInt32Array()
	for i in ROWS + 1:
		for j in SIDES + 1:
			var t := i / float(ROWS)
			var a := TAU * j / SIDES
			v.append(_skin(t, a))
			var along := _skin(minf(t + 0.004, 1.0), a) - _skin(maxf(t - 0.004, 0.0), a)
			n.append((_skin(t, a + 0.02) - _skin(t, a - 0.02)).cross(along).normalized())
			uv.append(Vector2(t, a))
			if i < ROWS and j < SIDES:
				var at := i * (SIDES + 1) + j
				index.append_array([at, at + SIDES + 1, at + 1, at + 1, at + SIDES + 1, at + SIDES + 2])
	k._add(cloth, v, n, uv, index)
	for strap: float in [0.24, 0.58]:
		_belt(k, strap, 0.019, web)
		var top := _skin(strap, 0.35)
		k.box(top + Vector3(0, 0.006, 0), Vector3(0.050, 0.008, 0.036), steel, false, Basis(Vector3.RIGHT, 0.35), 0.003)
		k.box(top + Vector3(0, 0.010, 0), Vector3(0.034, 0.008, 0.020), web, false, Basis(Vector3.RIGHT, 0.35), 0.002)
	for turn in 3: # cord, wound round the neck
		_belt(k, 0.905 + turn * 0.010, 0.0035, steel if turn == 1 else web)
	# The sling, slack over the top
	var from := _skin(0.24, -0.15)
	var to := _skin(0.90, 0.0)
	var was := from
	for i in range(1, 13):
		var t := i / 12.0
		var p := from.lerp(to, t) + Vector3(0, 0.045 * sin(PI * t), -0.05 * sin(PI * t))
		p.y = maxf(p.y, _skin(lerpf(0.24, 0.90, t), 0.0).y + 0.008)
		k.box((was + p) / 2.0, Vector3(was.distance_to(p) + 0.006, 0.005, 0.030), web, false, Basis(Quaternion(Vector3.RIGHT, (p - was).normalized())), 0.002)
		was = p
	_sack = k.mesh()
	_shape = Kit.outline(_sack)
	return _sack

## A strap all the way round, lying on the skin.
static func _belt(k: Kit, t: float, half: float, mat: Material) -> void:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var uv := PackedVector2Array()
	var index := PackedInt32Array()
	for j in 49:
		var a := TAU * j / 48.0
		var middle := Vector3((t - 0.5) * LONG, 0.10, 0)
		var out := (_skin(t, a) - middle).normalized()
		for s: float in [-1.0, 1.0]:
			var p := _skin(t + s * half / LONG, a)
			p += (p - Vector3(p.x, 0.10, 0)).normalized() * 0.004
			v.append(p)
			n.append(out)
			uv.append(Vector2(s, a))
		if j < 48:
			var at := j * 2
			index.append_array([at, at + 1, at + 2, at + 2, at + 1, at + 3])
	k._add(mat, v, n, uv, index)

## Whose it is, on a strip of tape.
static func tag(number: int) -> ArrayMesh:
	var k := Kit.new()
	var at := _skin(0.41, 0.42)
	var tilt := Basis(Vector3.RIGHT, 0.55 - PI / 2) # facing up, and a little to the side
	var out := tilt * Vector3.BACK
	k.box(at + out * 0.004, Vector3(0.080, 0.056, 0.003), Looks.paint(Color(0.40, 0.375, 0.29), 0.85, 0.0, true), false, tilt * Basis(Vector3.BACK, 0.06), 0.001)
	k.text(at + out * 0.0065, str(number), 0.042, Looks.paint(Color(0.03, 0.03, 0.03), 0.85, 0.0, true), tilt * Basis(Vector3.BACK, 0.06))
	return k.mesh()
