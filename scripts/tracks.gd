class_name Tracks
extends MultiMeshInstance3D
## Wet footprints. Whoever has stood in a puddle leaves them for a while, and the entity can
## follow them (see Wits). Every computer makes its own from where everybody walks: the
## puddles are the same for all, so the prints are too, near enough. Only the host's count.

const MOST := 240
const STRIDE := 0.75

static var _sole: Material

var game: Game
var prints: Array[Dictionary] = [] ## {who, at, time, n}, oldest first
var clock := 0.0
var made := 0 ## how many there have been
var _wet := {} ## player -> seconds until their feet are dry
var _last := {} ## player -> where their last print is
var _left := {} ## player -> whether the next one is of the left foot
var _slot := 0
var _made := PackedFloat32Array()
var _wait := 0.0

func _ready() -> void:
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_colors = true
	var plane := PlaneMesh.new()
	plane.size = Vector2(0.11, 0.29)
	multimesh.mesh = plane
	multimesh.instance_count = MOST
	_made.resize(MOST)
	_made.fill(-1e6)
	for i in MOST:
		multimesh.set_instance_transform(i, Transform3D(Basis().scaled(Vector3.ONE * 0.001), Vector3.DOWN * 50.0))
		multimesh.set_instance_color(i, Color(1, 1, 1, 0))
	material_override = sole()
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	layers = Looks.FLOOR_LAYER
	custom_aabb = AABB(Vector3.ZERO, Vector3(Facility.GW, 1, Facility.GH) * Facility.CELL).grow(8.0)

## Water on tiles: it catches what light there is, and has next to none of its own.
static func sole() -> Material:
	if _sole == null:
		var mat := ShaderMaterial.new()
		mat.shader = load("res://shaders/footprint.gdshader")
		_sole = mat
	return _sole

func _physics_process(dt: float) -> void:
	if game.state != Game.State.PLAY:
		return
	clock += dt
	_wait -= dt
	if _wait > 0.0:
		return
	_wait = 0.1
	for p: Player in game.players.values():
		if not p.alive or p.escaped or p.crawling() or p.climbing > 0.0:
			_wet.erase(p)
			continue
		step(p, 0.1)
	while not prints.is_empty() and clock - prints[0].time > Tuning.TRACK_LIFE:
		prints.pop_front()
	for i in MOST:
		var age := clock - _made[i]
		if age < Tuning.TRACK_LIFE + 0.3:
			multimesh.set_instance_color(i, Color(1, 1, 1, clampf(1.0 - age / Tuning.TRACK_LIFE, 0.0, 1.0)))

func step(p: Player, dt: float) -> void:
	var at := p.global_position * Vector3(1, 0, 1)
	if game.facility.in_puddle(at):
		_wet[p] = Tuning.TRACK_WET
		_last[p] = at
		return
	if not _wet.has(p):
		return
	_wet[p] -= dt
	if _wet[p] <= 0.0:
		_wet.erase(p)
		return
	var was: Vector3 = _last.get(p, at)
	if at.distance_to(was) < STRIDE:
		return
	_last[p] = at
	if at.distance_to(was) > STRIDE * 4.0: # not on foot
		return
	_left[p] = not _left.get(p, false)
	made += 1
	prints.append({who = p, at = at, time = clock, n = made})
	var way := (at - was).normalized()
	var side := way.cross(Vector3.UP) * (0.09 if _left[p] else -0.09)
	multimesh.set_instance_transform(_slot, Transform3D(Basis(Vector3.UP, atan2(-way.x, -way.z)), at + side + Vector3.UP * 0.012))
	_made[_slot] = clock
	_slot = (_slot + 1) % MOST

## The freshest print this close by of somebody it may know about, or nothing.
func near(from: Vector3, reach: float) -> Dictionary:
	for i in range(prints.size() - 1, -1, -1):
		var it := prints[i]
		if is_instance_valid(it.who) and it.who.alive and it.who.safe <= 0.0 and not (it.who == game.player and game.unseen) and from.distance_to(it.at) < reach:
			return it
	return {}

## The next one that they made after this.
func after(who: Player, n: int) -> Dictionary:
	for it in prints:
		if it.who == who and it.n > n:
			return it
	return {}
