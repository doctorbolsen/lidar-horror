class_name EntityBody
extends Node3D
## The entity's looks: a skinned model posed in code, and the matching shapes the
## lidar hits. The model comes from tools/make_entity.py.

const STEP := 1.15 ## metres per footfall
const SNAP := 0.62 ## seconds between bites at the air
const THIGH := 0.55
const SHIN := 0.58

var fury := 0.0 ## 0 shambling, 1 lunging
var creep := 0.0 ## 1 when stalking: low, slow, head cocked
var kill := -1.0 ## seconds into killing someone; below 0 if it is not
var snapped := false ## true on the frame its jaws clack shut in a chase
var gait := 0.0 ## metres walked
var pace := 0.0 ## metres per second, smoothed
var clock := 0.0
var skel: Skeleton3D
var flesh := ShaderMaterial.new()
var bone := {} ## name -> index
var hulls: Array[Array] = [] ## [bone index, shape, inverse rest pose]
var _head_turn := Vector3.ZERO
var _head_goal := Vector3.ZERO
var _twitch := 0.0
var _hull_wait := 0.0

## shapes_on: the physics body that should carry the lidar shapes.
func setup(shapes_on: Node3D) -> void:
	var model: Node3D = load("res://models/entity.glb").instantiate()
	add_child(model)
	skel = model.find_children("*", "Skeleton3D", true, false)[0]
	for i in skel.get_bone_count():
		bone[skel.get_bone_name(i)] = i
	flesh.shader = load("res://shaders/flesh.gdshader")
	flesh.set_shader_parameter("noise_tex", Looks.noise())
	var mesh: MeshInstance3D = model.find_children("*", "MeshInstance3D", true, false)[0]
	mesh.material_override = flesh
	mesh.extra_cull_margin = 1.0
	var points: Dictionary = load("res://models/entity_hulls.json").data
	for id: String in points:
		var hull := ConvexPolygonShape3D.new()
		var list := PackedVector3Array()
		for p: Array in points[id]:
			list.append(Vector3(p[0], p[1], p[2]))
		hull.points = list
		var c := CollisionShape3D.new()
		c.shape = hull
		shapes_on.add_child(c)
		hulls.append([bone[id], c, skel.get_bone_global_rest(bone[id]).affine_inverse()])
	_restraints()
	pose(0.0, 0.0)

## What is left of whatever once held it: a collar, cuffs and snapped chains.
func _restraints() -> void:
	var steel := Looks.metal(Color(0.16, 0.16, 0.17))
	var neck := _hold("neck")
	var tilt := Basis(Vector3.RIGHT, -0.90)
	var o := Vector3(0, 2.150, -0.090) - _rest("neck")
	_band(neck, o, tilt, 0.064, 0.082, 0.055, steel)
	Props.mesh(neck, o + tilt * Vector3(0, 0, 0.085), Vector3(0.05, 0.045, 0.03), steel).basis = tilt
	_chain(neck, o + tilt * Vector3(0.0, 0, 0.10), Vector3(0.0, -1, 0.42), 9, steel)
	for s: String in ["R", "L"]:
		var hold := _hold("forearm" + s)
		var from := _rest("forearm" + s)
		var way := _rest("hand" + s) - from
		var turn := Basis(Quaternion(Vector3.UP, way.normalized()))
		_band(hold, way * 0.83, turn, 0.026, 0.042, 0.075, steel)
		_chain(hold, way * 0.83 + turn * Vector3(0, 0, 0.045), Vector3(0.1 if s == "R" else -0.1, -1, 0.25), 7 if s == "R" else 3, steel)

func _band(to: Node3D, at: Vector3, turn: Basis, inner: float, outer: float, height: float, mat: Material) -> void:
	var ring := TorusMesh.new()
	ring.inner_radius = inner
	ring.outer_radius = outer
	ring.rings = 28
	ring.ring_segments = 8
	var m := MeshInstance3D.new()
	m.mesh = ring
	m.material_override = mat
	to.add_child(m)
	m.transform = Transform3D(turn * Basis.from_scale(Vector3(1, height / (outer - inner), 1)), at)

func _chain(to: Node3D, at: Vector3, way: Vector3, links: int, mat: Material) -> void:
	var link := TorusMesh.new()
	link.inner_radius = 0.008
	link.outer_radius = 0.0145
	link.rings = 12
	link.ring_segments = 6
	way = way.normalized()
	var turn := Basis(Quaternion(Vector3.FORWARD, way))
	for i in links:
		var m := MeshInstance3D.new()
		m.mesh = link
		m.material_override = mat
		to.add_child(m)
		m.transform = Transform3D(turn * Basis(Vector3.BACK, PI / 2 * (i % 2)) * Basis.from_scale(Vector3(1, 1, 1.6)), at + way * 0.032 * i)

func _rest(id: String) -> Vector3:
	return skel.get_bone_global_rest(bone[id]).origin

func _hold(id: String) -> BoneAttachment3D:
	var a := BoneAttachment3D.new()
	a.bone_name = id
	skel.add_child(a)
	return a

# --- Animation ---

## Returns true on each footfall.
func walk(moved: float, dt: float, wants_fury: bool, wants_creep: bool) -> bool:
	var before := int(gait / STEP)
	gait += moved
	var beat := int(clock / SNAP)
	clock += dt
	snapped = fury > 0.7 and int(clock / SNAP) != beat
	pace = lerpf(pace, moved / maxf(dt, 0.001), minf(1.0, dt * 8.0))
	fury = move_toward(fury, 1.0 if wants_fury else 0.0, dt * (4.0 if wants_fury else 0.8))
	creep = move_toward(creep, 1.0 if wants_creep else 0.0, dt)
	flesh.set_shader_parameter("fury", fury)
	pose(clampf(pace / 1.2, 0.0, 1.0), dt)
	_hull_wait -= dt
	if _hull_wait <= 0.0:
		_hull_wait = 0.05
		fit_hulls()
	return int(gait / STEP) != before

func fit_hulls() -> void:
	for h in hulls:
		h[1].transform = skel.get_bone_global_pose(h[0]) * (h[2] as Transform3D)

func _turn(id: String, x: float, y := 0.0, z := 0.0) -> void:
	skel.set_bone_pose_rotation(bone[id], Quaternion.from_euler(Vector3(x, y, z)))

## Bones rest along the world axes, so turning about +X swings a limb forwards.
func pose(moving: float, dt: float) -> void:
	var ph := gait / STEP * PI
	var breath := sin(clock * (1.6 + 5.0 * fury))
	var reach := lerpf(0.30, 0.62, fury) * moving
	var low := 0.30 * creep + 0.20 * fury # bent knees
	var drop := INF
	for side in 2:
		var s := 1.0 if side == 0 else -1.0
		var n := "R" if side == 0 else "L"
		var p := ph + (0.0 if side == 0 else PI)
		var thigh := sin(p) * reach + low * 0.9
		var knee := -(low * 1.8 + 0.06 + maxf(0.0, cos(p)) * moving * lerpf(0.55, 1.0, fury))
		_turn("thigh" + n, thigh, 0, s * 0.03)
		_turn("shin" + n, knee)
		_turn("foot" + n, -(thigh + knee) * 0.8)
		drop = minf(drop, THIGH + SHIN - THIGH * cos(thigh) - SHIN * cos(thigh + knee))
		# Arms hang almost to the floor; in a chase they come up, clawing
		var claw := sin(clock * 11.0 + side * 2.6) * 0.48 * fury
		var hang := lerpf(0.12 + 0.20 * creep, 0.0, fury)
		_turn("uparm" + n, hang - sin(p) * reach * 0.55 * (1.0 - fury) + (1.35 + claw) * fury, 0, -s * lerpf(0.36, 0.22, fury))
		_turn("forearm" + n, 0.10 + 0.45 * creep + 0.55 * fury - claw, 0, -s * lerpf(0.10, 0.42, fury))
		_turn("hand" + n, lerpf(-0.10, 0.35 + claw, fury), 0, s * 0.10)
		for i in 4:
			var curl := 0.10 + 0.06 * sin(clock * 0.9 + i * 1.3 + side) + 0.12 * sin(clock * 14.0 + i * 1.9) * fury
			_turn("finger%d%s" % [i, n], curl - 0.35 * fury, 0, s * (i - 1.5) * 0.10 * fury)
	skel.set_bone_pose_position(bone.hips, _rest("hips") - Vector3(0, drop, 0))
	var sway := sin(ph) * lerpf(0.05, 0.16, fury) * moving
	var lean := 0.20 + 0.22 * creep + (0.50 + 0.10 * sin(ph * 2.0) * moving) * fury
	_turn("hips", -lean * 0.2, sway, sway * 0.6)
	_turn("spine", -lean * 0.5 + breath * 0.012, 0, -sway)
	_turn("chest", -lean * 0.4 + breath * 0.02, -sway * 1.6, -sway * 0.5)
	# The head never quite keeps still, and snaps from one tilt to the next
	_twitch -= dt
	if _twitch <= 0.0:
		_twitch = randf_range(0.03, 0.11) if fury > 0.5 else randf_range(0.7, 4.0)
		var wild := lerpf(1.0, 0.75, fury)
		_head_goal = Vector3(randf_range(-0.12, 0.14), randf_range(-0.45, 0.45), randf_range(-0.42, 0.42)) * wild
		if creep > 0.5:
			_head_goal.z = 0.5 * signf(_head_goal.z)
	_head_turn = _head_turn.lerp(_head_goal, minf(1.0, dt * lerpf(22.0, 38.0, fury)))
	_turn("neck", lean * 0.55 + _head_turn.x * 0.4, _head_turn.y * 0.4, _head_turn.z * 0.3)
	_turn("head", lean * 0.55 + _head_turn.x, _head_turn.y * 0.6, _head_turn.z)
	# In a chase the jaw hangs wide, then snaps shut on nothing
	var since := fmod(clock, SNAP) / SNAP
	var wide := smoothstep(0.08, 0.45, since)
	_jaw(lerpf(0.13 + breath * 0.03, lerpf(0.30, -0.16, wide) + 0.05 * sin(clock * 37.0), fury), 0.055 * wide * fury)
	if kill >= 0.0:
		_kill_pose()

## Seize, draw close, rear back, bite. Timed with Game._play_kill.
func _kill_pose() -> void:
	var scream := Tuning.KILL_BITE - 0.32
	var grab := smoothstep(0.0, 0.18, kill)
	var drawn := smoothstep(0.3, scream, kill)
	var rear := smoothstep(scream - 0.12, scream + 0.06, kill)
	var strike := smoothstep(Tuning.KILL_BITE - 0.12, Tuning.KILL_BITE, kill)
	var shut := smoothstep(Tuning.KILL_BITE - 0.02, Tuning.KILL_BITE + 0.07, kill)
	var shiver := sin(clock * 53.0) * lerpf(0.012, 0.05, rear)
	for side in 2:
		var s := 1.0 if side == 0 else -1.0
		var n := "R" if side == 0 else "L"
		_turn("thigh" + n, 0.30 if side == 0 else -0.18, 0, s * 0.05)
		_turn("shin" + n, -0.34)
		_turn("foot" + n, 0.06)
		_turn("uparm" + n, lerpf(0.4, 1.42, grab) + shiver * s, 0, -s * 0.34)
		_turn("forearm" + n, 0.30 + 0.25 * drawn + shiver, 0, -s * (0.26 + 0.2 * drawn))
		_turn("hand" + n, 0.25, 0, s * 0.25)
		for i in 4:
			_turn("finger%d%s" % [i, n], 0.25 + 0.5 * grab + 0.05 * sin(clock * 20.0 + i), 0, -s * 0.25 * grab)
	skel.set_bone_pose_position(bone.hips, _rest("hips") - Vector3(0, 0.05, 0))
	var lean := 0.10 + 0.22 * drawn - 0.42 * rear + 0.85 * strike
	_turn("hips", 0, 0, 0)
	_turn("spine", -lean * 0.5, 0, shiver * 0.5)
	_turn("chest", -lean * 0.5 + shiver * 0.4, 0, 0)
	var curious := sin(kill * 2.6) * 0.55 * drawn * (1.0 - rear) # it tilts its head at you
	_turn("neck", lean * 0.4 - 0.12 * drawn + 0.30 * rear - 0.45 * strike, 0, curious * 0.35)
	_turn("head", lean * 0.4 - 0.16 - 0.10 * drawn + 0.34 * rear - 0.30 * strike + shiver, 0, curious + shiver * 1.5)
	var agape := rear * (1.0 - shut)
	_jaw(lerpf(0.30, 0.04, drawn) - 0.30 * agape + 0.25 * shut + shiver, 0.03 * drawn + 0.125 * agape)

## It opens past what a jaw should do: the whole bone drops away from the skull.
func _jaw(turn: float, drop: float) -> void:
	_turn("jaw", turn)
	skel.set_bone_pose_position(bone.jaw, _rest("jaw") - _rest("head") + Vector3(0, -drop, -drop * 0.15))

func mouth() -> Vector3:
	return skel.global_transform * skel.get_bone_global_pose(bone.head) * Vector3(0, -0.10, -0.14)

func face() -> Vector3:
	return skel.global_transform * skel.get_bone_global_pose(bone.head) * Vector3(0, 0.05, -0.12)
