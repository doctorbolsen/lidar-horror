class_name EntityBody
extends Node3D
## The entity's looks: a skinned model posed in code, and the matching shapes the
## lidar hits. The model comes from tools/make_entity.py.
##
## It goes on all fours, over floors, walls and ceilings: `climb` is how far it has
## rolled around the hallway (0 floor, half a turn ceiling, a quarter turn a wall).
## It only stands up to batter something down, or to kill.

const SIZE := 1.15 ## times the size it was sculpted at. Poses below are in sculpted metres
const STEP := 1.15 ## metres per footfall
const SNAP := 0.62 ## seconds between bites at the air
const THIGH := 0.55
const SHIN := 0.58

const HEIGHT := 0.82 ## of its hips while crawling
const SCRAPE_REACH := 0.85 ## metres it keeps from a wall it drags its claws along
const LEAP_HEIGHT := 0.75 ## how far that rises in a leap
## Bones, and when each one comes down: prowling, then at a gallop.
const LIMBS := [["thighR", "shinR", "footR", 0.0, 0.0], ["uparmL", "forearmL", "handL", 0.12, 0.34], ["thighL", "shinL", "footL", 0.5, 0.14], ["uparmR", "forearmR", "handR", 0.62, 0.50]]

var climb := 0.0
var wall_gap := 0.0 ## sideways from the middle of the hall to the wall it is on
var ceiling := 2.97
var up := 0.0 ## 1 when it has reared up onto its legs
var wants_up := false
var phase := 0.0 ## crawling steps taken; one per full cycle of all four limbs
var fury := 0.0 ## 0 shambling, 1 lunging
var creep := 0.0 ## 1 when stalking: low, slow, head cocked
var stunned := false
var daze := 0.0 ## 1 while it is stunned: flat on its belly, head thrashing
var kill := -1.0 ## seconds into killing someone; below 0 if it is not
var gnaws := false
var gnaw := 0.0 ## 1 with its chest up against something, tearing at it with its teeth
var sniffs := false
var sniff := 0.0 ## 1 with its face to the floor, following a smell
var hangs := false
var hang := 0.0 ## 1 when it has gone quite still
var frozen := false
var cold := 0.0 ## 1 while it is chilled: curled up and shivering
var scrape := 0.0 ## claws along the wall to its right (1) or left (-1)
var scrape_gap := 1.5 ## metres to that wall
var leap := -1.0 ## seconds into a leap; below 0 if it is not leaping
var collar: Node3D ## the collar and its chain, until it tears them off
var squeeze := 0.0 ## 1 with its elbows drawn in, to get through somewhere narrow
var bloom := 0.0 ## how far its head has split open: 0 shut, 1 all the way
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
	model.scale = Vector3.ONE * SIZE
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
			list.append(Vector3(p[0], p[1], p[2]) * SIZE)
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
	collar = neck
	var tilt := Basis(Vector3.RIGHT, -0.90)
	var o := Vector3(0, 2.150, -0.090) - _rest("neck")
	_band(neck, o, tilt, 0.082, 0.104, 0.062, steel)
	Props.mesh(neck, o + tilt * Vector3(0, 0, 0.107), Vector3(0.05, 0.045, 0.03), steel).basis = tilt
	_chain(neck, o + tilt * Vector3(0.0, 0, 0.122), Vector3(0.0, -1, 0.42), 9, steel)
	for s: String in ["R", "L"]:
		var hold := _hold("forearm" + s)
		var from := _rest("forearm" + s)
		var way := _rest("hand" + s) - from
		var turn := Basis(Quaternion(Vector3.UP, way.normalized()))
		_band(hold, way * 0.83, turn, 0.038, 0.056, 0.085, steel)
		_chain(hold, way * 0.83 + turn * Vector3(0, 0, 0.059), Vector3(0.1 if s == "R" else -0.1, -1, 0.25), 7 if s == "R" else 3, steel)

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

## Where the body goes for the surface it is on. The origin stays on the floor.
func _cling() -> void:
	transform = Transform3D(Basis(Vector3.BACK, climb), Vector3(wall_gap * sin(climb), ceiling / 2 * (1.0 - cos(climb)), 0))
	position += Vector3(scrape * maxf(0.0, scrape_gap - SCRAPE_REACH), 0, 0)
	var air := (leap - Tuning.LEAP_WIND) / Tuning.LEAP_AIR
	if air > 0.0 and air < 1.0: # up in an arc, nose first
		var middle := Vector3(0, HEIGHT * SIZE, 0)
		var tip := Basis(Vector3.RIGHT, 0.36 * sin(air * TAU) * absf(cos(climb)))
		transform = transform * Transform3D(tip, middle - tip * middle + Vector3(0, LEAP_HEIGHT * 4.0 * air * (1.0 - air) * absf(cos(climb)), 0))

## How far it is into each part of a leap: hunched, stretched out, landing.
func _leap_shape() -> Vector3:
	if leap < 0.0:
		return Vector3.ZERO
	var off := leap - Tuning.LEAP_WIND
	var down := off - Tuning.LEAP_AIR
	return Vector3(
		smoothstep(0.0, Tuning.LEAP_WIND * 0.7, leap) * (1.0 - smoothstep(0.0, 0.08, off)),
		smoothstep(0.0, 0.1, off) * (1.0 - smoothstep(-0.12, 0.03, down)),
		smoothstep(-0.04, 0.05, down) * (1.0 - smoothstep(0.2, Tuning.LEAP_LAND, down)))

## Returns true on each footfall.
func walk(moved: float, dt: float, wants_fury: bool, wants_creep: bool) -> bool:
	moved /= SIZE
	var before := int(gait / STEP) if up > 0.5 else int(phase * 2.0)
	gait += moved
	phase += moved / _cycle()
	up = move_toward(up, 1.0 if wants_up or kill >= 0.0 else 0.0, dt * (6.0 if kill >= 0.0 else 2.2))
	_cling()
	var beat := int(clock / SNAP)
	clock += dt
	snapped = fury > 0.7 and int(clock / SNAP) != beat
	pace = lerpf(pace, moved / maxf(dt, 0.001), minf(1.0, dt * 8.0))
	fury = move_toward(fury, 1.0 if wants_fury else 0.0, dt * (4.0 if wants_fury else 0.8))
	creep = move_toward(creep, 1.0 if wants_creep else 0.0, dt)
	daze = move_toward(daze, 1.0 if stunned else 0.0, dt * 4.0)
	gnaw = move_toward(gnaw, 1.0 if gnaws else 0.0, dt * 1.6)
	sniff = move_toward(sniff, 1.0 if sniffs else 0.0, dt * 2.0)
	hang = move_toward(hang, 1.0 if hangs else 0.0, dt)
	cold = move_toward(cold, 1.0 if frozen else 0.0, dt * 0.7)
	flesh.set_shader_parameter("fury", fury)
	flesh.set_shader_parameter("frost", cold)
	pose(clampf(pace / 1.2, 0.0, 1.0), dt)
	_hull_wait -= dt
	if _hull_wait <= 0.0:
		_hull_wait = 0.05
		fit_hulls()
	return (int(gait / STEP) if up > 0.5 else int(phase * 2.0)) != before

func fit_hulls() -> void:
	for h in hulls:
		var moved: Transform3D = skel.get_bone_global_pose(h[0]) * (h[2] as Transform3D)
		moved.origin *= SIZE # shapes must not be scaled themselves
		h[1].transform = transform * moved

func _turn(id: String, x: float, y := 0.0, z := 0.0) -> void:
	skel.set_bone_pose_rotation(bone[id], Quaternion.from_euler(Vector3(x, y, z)))

func pose(moving: float, dt: float) -> void:
	_split(0.0)
	_shake_head(dt)
	if up >= 1.0:
		_stand_pose(moving)
		return
	_crawl_pose(moving)
	if up <= 0.0:
		return
	# Part way between the two
	var turns: Array[Quaternion] = []
	for i in skel.get_bone_count():
		turns.append(skel.get_bone_pose_rotation(i))
	var at := {}
	for id: String in ["hips", "scapR", "scapL"]:
		at[id] = skel.get_bone_pose_position(bone[id])
	_stand_pose(moving)
	var share := smoothstep(0.0, 1.0, up)
	for i in skel.get_bone_count():
		skel.set_bone_pose_rotation(i, turns[i].slerp(skel.get_bone_pose_rotation(i), share))
	for id: String in at:
		skel.set_bone_pose_position(bone[id], (at[id] as Vector3).lerp(skel.get_bone_pose_position(bone[id]), share))

## Ground covered in one full cycle of all four limbs, and the share of it that each
## one spends planted. Short enough at speed that no hand or foot has to slide.
func _cycle() -> float:
	return lerpf(1.0, 1.7, clampf(pace / 5.0, 0.0, 1.0))

func _planted() -> float:
	return lerpf(0.62, 0.44, clampf(pace / 5.0, 0.0, 1.0))

## Where a limb is in its step: how far along it (0.5 just planted in front, -0.5 about
## to leave the ground), how high, and how much weight is on it.
func _step(limb: Array) -> Vector3:
	var p := fposmod(phase + lerpf(limb[3], limb[4], fury), 1.0)
	var down := _planted()
	if p < down: # slides back exactly as fast as the body moves on
		return Vector3(0.5 - p / down, 0.0, sin(p / down * PI))
	var q := (p - down) / (1.0 - down)
	return Vector3(lerpf(-0.5, 0.5, smoothstep(0.0, 1.0, q)), sin(q * PI), 0.0)

## Like a great ape or a bear: back level, elbows behind it and knees in front, all of
## them well below its spine, and its weight rolling from one side to the other.
func _crawl_pose(moving: float) -> void:
	var breath := sin(clock * (1.6 + 5.0 * fury))
	var wave := phase * TAU
	var jump := _leap_shape()
	moving *= 1.0 - maxf(jump.x, maxf(jump.y, jump.z))
	var curl := cold * (1.0 - smoothstep(0.0, 0.25, moving)) # it only uncurls to drag itself along
	var shiver := cold * (0.6 * sin(clock * 47.0) + 0.4 * sin(clock * 71.0)) * (0.55 + 0.45 * sin(clock * 1.9))
	# It worries at the metal, then wrenches its whole neck back
	var wrench := gnaw * pow(maxf(0.0, sin(clock * 2.3)), 6.0)
	var grind := gnaw * sin(clock * 15.0) * (1.0 - wrench)
	var roll := sin(wave - 0.5) * moving * (1.0 - fury)
	var bound := sin(wave - 0.6) * moving * fury # the whole back works at a gallop
	var low := HEIGHT - 0.17 * creep - 0.05 * fury - 0.08 * squeeze + 0.018 * sin(wave * 2.0) * moving * (1.0 - fury) + 0.045 * bound - 0.26 * jump.x - 0.28 * jump.z - 0.08 * sniff + 0.02 * wrench
	low = lerpf(low, 0.37 + 0.03 * sin(clock * 19.0), daze)
	low = lerpf(low - 0.12 * cold, 0.47, curl)
	skel.set_bone_pose_position(bone.hips, Vector3(0.045 * roll, low, 0.48 + 0.12 * jump.x + 0.07 * wrench))
	_bend("hips", -1.28 - 0.16 * jump.x + 0.10 * jump.y - 0.12 * daze + 0.42 * gnaw + 0.08 * creep * (1.0 - moving) + 0.16 * bound + shiver * 0.012, 0.10 * roll, 0.10 * roll)
	_bend("spine", -0.22 + breath * 0.02 - 0.02 * curl + 0.20 * wrench - 0.22 * bound + 0.12 * jump.y + shiver * 0.02, -0.05 * roll, -0.10 * roll + 0.28 * sin(clock * 6.3) * daze)
	_bend("chest", 0.08 + breath * 0.03 - 0.06 * curl - 0.12 * bound + 0.10 * jump.y + shiver * 0.03, -0.14 * roll, -0.13 * roll)
	# The neck folds right back so the face points where it is going. On the
	# ceiling it cranes further, to hang its face down at whoever is below.
	var crane := 0.35 * smoothstep(2.2, 3.0, absf(climb)) * maxf(creep, hang)
	var sway := sniff * 0.55 * sin(clock * 1.9)
	var bob := sniff * 0.05 * sin(clock * 17.0)
	_turn("neck", 0.78 + crane - 0.50 * sniff - 0.20 * gnaw - 1.21 * curl + 0.22 * daze + 0.40 * wrench + 0.12 * bound - 0.26 * creep + _head_turn.x * 0.4 + shiver * 0.05, _head_turn.z * 0.4 + sway * 0.5, _head_turn.y * 0.5 - 0.06 * roll)
	_turn("head", 0.52 + crane - 0.10 * sniff + bob - 0.15 * gnaw + 0.56 * curl + 0.15 * wrench + 0.06 * bound + 0.22 * creep + _head_turn.x + shiver * 0.06, _head_turn.z * 0.5 + sway * 0.5 + 0.10 * grind, _head_turn.y * 0.7 + 0.35 * gnaw * sin(clock * 4.1) + shiver * 0.05)
	for limb: Array in LIMBS:
		var arm: bool = limb[0].begins_with("uparm")
		var s := 1.0 if limb[0].ends_with("R") else -1.0
		var step := _step(limb)
		var lift := step.y * minf(1.0, moving * 3.0) # nothing hangs in the air once it stops
		var raking := maxf(0.0, scrape * s) if arm else 0.0
		var tip := 0.0 if arm else lerpf(0.30, 0.75, maxf(lift, smoothstep(0.1, -0.5, step.x))) # heel up, more so as it pushes off
		tip = lerpf(tip, 0.45, jump.y) * (1.0 - jump.z * 0.6)
		var droop := lerpf(1.08, 0.78, lift) # how far the hand is tipped up from hanging straight down
		var claw := 0.42 - 0.45 * lift
		var rest := _wrist(droop, claw) if arm else _ankle(tip) # high enough not to go through the floor
		var goal := Vector3(s * lerpf(0.40 if arm else 0.26, 0.34 if arm else 0.22, squeeze), rest, (-0.56 if arm else 0.66) - step.x * _cycle() * _planted())
		goal.x -= s * 0.05 * lift
		goal.y += lift * lerpf(0.03 if arm else 0.09, 0.12 if arm else 0.20, fury)
		if jump != Vector3.ZERO: # gather, fly with claws out in front, then hit the ground splayed
			goal = goal.lerp(Vector3(s * (0.40 if arm else 0.36), goal.y, -0.42 if arm else 0.42), jump.x)
			goal = goal.lerp(Vector3(s * 0.30, 0.82, -1.40) if arm else Vector3(s * 0.20, 0.52, 1.45), jump.y)
			goal = goal.lerp(Vector3(s * 0.52, goal.y, -0.82) if arm else Vector3(s * 0.42, goal.y, 0.46), jump.z)
		if curl > 0.0: # everything drawn in under it
			goal = goal.lerp(Vector3(s * 0.27, rest, -0.40) if arm else Vector3(s * 0.20, rest, 0.62), curl) + Vector3(0.012 * shiver * s, 0, 0.012 * shiver)
		if daze > 0.0: # flat out, arms and legs anyhow
			goal = goal.lerp(Vector3(s * 0.56, rest, -1.08 + 0.10 * s) if arm else Vector3(s * 0.42, rest, 1.28 + 0.12 * s), daze)
		if gnaw > 0.0 and arm: # it holds on to what it is eating
			goal = goal.lerp(Vector3(s * 0.40, 1.02 + 0.05 * s * sin(clock * 1.3), -0.80), gnaw)
		if raking > 0.0: # trailing beside its shoulder, along the wall
			goal = goal.lerp(Vector3(s * SCRAPE_REACH / SIZE, 0.95 + 0.05 * sin(clock * 2.2), -0.30), raking)
		var pole := Vector3(s * 0.48, 0.0, 1.0) if arm else Vector3(s * 0.14, 0.30, -1.0)
		pole = pole.lerp(Vector3(s * 0.40, 0.0, 1.0) if arm else Vector3(0, 0.3, -1.0), squeeze)
		pole = pole.lerp(Vector3(s, 0.15, 0.3) if arm else Vector3(s, -0.1, -0.5), daze)
		if arm:
			pole = pole.lerp(Vector3(s * 0.7, -0.8, 0.5), maxf(gnaw, raking))
			# The shoulder blade rides up over the spine as the weight comes onto that arm
			var load := step.z * moving
			skel.set_bone_pose_position(bone[limb[0].replace("uparm", "scap")], _rest("scap" + limb[0].right(1)) - _rest("chest") + Vector3(0, 0.045 * step.x * moving + 0.05 * jump.y, 0.012 + 0.032 * load - 0.020 * lift * moving + 0.03 * creep + 0.03 * jump.x))
		_limb(limb, goal, pole, arm)
		if arm:
			_aim(limb[2], Basis(Vector3.UP, -s * 0.18 * (1.0 - squeeze)) * Basis(Vector3.RIGHT, droop))
			if raking > 0.0 or gnaw > 0.0: # palms flat against it, fingers up
				var flat := Basis(Vector3.UP, -s * PI / 2) if raking > 0.0 else Basis()
				_aim(limb[2], Basis(skel.get_bone_global_pose(bone[limb[2]]).basis.get_rotation_quaternion().slerp((flat * Basis(Vector3.RIGHT, 2.6)).get_rotation_quaternion(), maxf(raking, gnaw))))
			for i in 4: # weight on the knuckles, long fingers spread
				_turn("finger%d%s" % [i, limb[0].right(1)], claw + (i - 1.4) * 0.13 + 0.04 * sin(clock * 3.0 + i * 1.7), 0, s * (i - 1.5) * 0.14)
		else:
			_aim(limb[2], Basis(Vector3.UP, -s * 0.22 * (1.0 - squeeze)) * Basis(Vector3.RIGHT, -tip))
	_jaw(lerpf(lerpf(0.10 + breath * 0.03, -0.12 + 0.10 * sin(clock * 10.0), fury), -0.18 + 0.06 * sin(clock * 31.0), daze), maxf(0.04 * fury, 0.07 * daze))
	if gnaw > 0.0:
		_jaw(lerpf(0.10, -0.28 + 0.26 * grind + 0.25 * wrench, gnaw), 0.035 * gnaw)
	elif cold > 0.0: # its teeth chatter
		_jaw(0.10 + 0.05 * cold * sin(clock * 61.0), 0.0)

## Bend a limb so that its end lands on `goal`, with the joint towards `pole`.
func _limb(limb: Array, goal: Vector3, pole: Vector3, arm: bool) -> void:
	var from := skel.get_bone_global_pose(bone[limb[0]]).origin
	var a := _rest(limb[1]) - _rest(limb[0])
	var b := _rest(limb[2]) - _rest(limb[1])
	var to := goal - from
	var d := clampf(to.length(), absf(a.length() - b.length()) + 0.02, a.length() + b.length() - 0.005)
	var way := to.normalized()
	var hinge := way.cross(pole).normalized()
	var bend := acos(clampf((a.length_squared() + d * d - b.length_squared()) / (2.0 * a.length() * d), -1.0, 1.0))
	var first := way.rotated(hinge, bend)
	if first.dot(pole) < way.dot(pole):
		first = way.rotated(hinge, -bend)
	var second := (way * d - first * a.length()).normalized()
	var rest_hinge := Vector3.LEFT if arm else Vector3.RIGHT
	_aim(limb[0], _frame(first, hinge) * _frame(a.normalized(), rest_hinge).transposed())
	_aim(limb[1], _frame(second, hinge) * _frame(b.normalized(), rest_hinge).transposed())

## How high the ankle has to be for the foot to rest on the floor, tipped this far onto its toes.
func _ankle(tip: float) -> float:
	return maxf(0.084 * cos(tip), 0.082 * cos(tip) + 0.257 * sin(tip)) + 0.006

## The same for the wrist: the hand tipped up this far from hanging, the fingers that much further.
func _wrist(turn: float, more: float) -> float:
	return 0.135 * cos(turn) + maxf(0.0, 0.265 * cos(turn + more)) + 0.030

## Bend the back: forwards, rolled about its own length, and sideways.
func _bend(id: String, forwards: float, roll: float, side: float) -> void:
	skel.set_bone_pose_rotation(bone[id], Quaternion(Vector3.RIGHT, forwards) * Quaternion(Vector3.BACK, side) * Quaternion(Vector3.UP, roll))

func _frame(way: Vector3, hinge: Vector3) -> Basis:
	var side := (hinge - way * hinge.dot(way)).normalized()
	return Basis(side, way, side.cross(way))

## Turn a bone to face a given way in the body's own space.
func _aim(id: String, turn: Basis) -> void:
	var parent := skel.get_bone_global_pose(skel.get_bone_parent(bone[id])).basis.orthonormalized()
	skel.set_bone_pose_rotation(bone[id], (parent.transposed() * turn).get_rotation_quaternion())

## The head never quite keeps still, and snaps from one tilt to the next.
func _shake_head(dt: float) -> void:
	_twitch -= dt
	if _twitch <= 0.0:
		_twitch = randf_range(0.03, 0.11) if fury > 0.5 else randf_range(0.7, 4.0)
		var wild := lerpf(1.0, 0.75, fury)
		_head_goal = Vector3(randf_range(-0.12, 0.14), randf_range(-0.45, 0.45), randf_range(-0.42, 0.42)) * wild
		if daze > 0.3:
			_twitch = randf_range(0.06, 0.16)
			_head_goal = Vector3(randf_range(-0.3, 0.3), randf_range(-0.8, 0.8), randf_range(-0.8, 0.8))
		elif creep > 0.5:
			_head_goal.z = 0.5 * signf(_head_goal.z)
	_head_turn = _head_turn.lerp(_head_goal, minf(1.0, dt * lerpf(22.0, 38.0, fury)) * (1.0 - 0.96 * maxf(hang, cold)))

## Bones rest along the world axes, so turning about +X swings a limb forwards.
func _stand_pose(moving: float) -> void:
	var ph := gait / STEP * PI
	for id: String in ["scapR", "scapL"]:
		skel.set_bone_pose_position(bone[id], _rest(id) - _rest("chest"))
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
		_turn("thigh" + n, thigh, 0, s * 0.09)
		_turn("shin" + n, knee)
		_turn("foot" + n, -(thigh + knee) * 0.8, 0, -s * 0.09)
		drop = minf(drop, THIGH + SHIN - THIGH * cos(thigh) - SHIN * cos(thigh + knee))
		# Arms hang almost to the floor; in a chase they come up, clawing
		var claw := sin(clock * 11.0 + side * 2.6) * 0.48 * fury
		var loose := lerpf(0.12 + 0.20 * creep, 0.0, fury)
		_turn("uparm" + n, loose - sin(p) * reach * 0.55 * (1.0 - fury) + (1.35 + claw) * fury, 0, -s * lerpf(0.25, 0.20, fury))
		_turn("forearm" + n, 0.24 + 0.45 * creep + 0.55 * fury - claw, 0, -s * lerpf(0.10, 0.42, fury))
		_turn("hand" + n, lerpf(-0.10, 0.35 + claw, fury), 0, s * 0.10)
		for i in 4:
			var curl := 0.10 + 0.06 * sin(clock * 0.9 + i * 1.3 + side) + 0.12 * sin(clock * 14.0 + i * 1.9) * fury
			_turn("finger%d%s" % [i, n], curl - 0.35 * fury, 0, s * (i - 1.5) * 0.10 * fury)
	skel.set_bone_pose_position(bone.hips, _rest("hips") - Vector3(0, drop, 0))
	var sway := sin(ph) * lerpf(0.05, 0.16, fury) * moving
	var lean := 0.30 + 0.22 * creep + (0.50 + 0.10 * sin(ph * 2.0) * moving) * fury
	_turn("hips", -lean * 0.2, sway, sway * 0.6)
	_turn("spine", -lean * 0.5 + breath * 0.012, 0, -sway)
	_turn("chest", -lean * 0.4 + breath * 0.02, -sway * 1.6, -sway * 0.5)
	_turn("neck", lean * 0.55 + _head_turn.x * 0.4, _head_turn.y * 0.4, _head_turn.z * 0.3)
	_turn("head", lean * 0.55 + _head_turn.x, _head_turn.y * 0.6, _head_turn.z)
	# In a chase the jaw hangs wide, then snaps shut on nothing
	var since := fmod(clock, SNAP) / SNAP
	var wide := smoothstep(0.08, 0.45, since)
	_jaw(lerpf(0.13 + breath * 0.03, lerpf(0.30, -0.16, wide) + 0.05 * sin(clock * 37.0), fury), 0.055 * wide * fury)
	if kill >= 0.0:
		_kill_pose()

## How far it is into one of its two jabs at your face while it screams, 0 to 1.
func lunge(k: float) -> float:
	var share := (k - Tuning.KILL_SCREAM) / (Tuning.KILL_BITE - 0.09 - Tuning.KILL_SCREAM)
	return absf(sin(share * TAU)) ** 3 if share > 0.0 and share < 1.0 else 0.0

## Seize, draw close, scream, bite. Timed with Game._play_kill.
func _kill_pose() -> void:
	var scream := Tuning.KILL_SCREAM
	var grab := smoothstep(0.0, 0.09, kill)
	var drawn := smoothstep(0.08, scream, kill)
	var rear := smoothstep(scream - 0.10, scream + 0.03, kill)
	var jab := lunge(kill)
	var strike := smoothstep(Tuning.KILL_BITE - 0.09, Tuning.KILL_BITE, kill)
	var shut := smoothstep(Tuning.KILL_BITE - 0.11, Tuning.KILL_BITE + 0.03, kill)
	var shiver := sin(clock * 53.0) * lerpf(0.02, 0.075, rear)
	for side in 2:
		var s := 1.0 if side == 0 else -1.0
		var n := "R" if side == 0 else "L"
		_turn("thigh" + n, 0.75 if side == 0 else 0.25, 0, s * 0.08) # stooping to your height
		_turn("shin" + n, -1.30 if side == 0 else -1.15)
		_turn("foot" + n, 0.55 if side == 0 else 0.90)
		_turn("uparm" + n, lerpf(0.4, 1.42, grab) + shiver * s, 0, -s * 0.34)
		_turn("forearm" + n, 0.30 + 0.25 * drawn + shiver, 0, -s * (0.26 + 0.2 * drawn))
		_turn("hand" + n, 0.25, 0, s * 0.25)
		for i in 4:
			_turn("finger%d%s" % [i, n], 0.25 + 0.5 * grab + 0.05 * sin(clock * 20.0 + i), 0, -s * 0.25 * grab)
	skel.set_bone_pose_position(bone.hips, _rest("hips") - Vector3(0, 0.235, 0))
	var lean := 0.10 + 0.22 * drawn - 0.42 * rear + 0.35 * jab + 0.55 * strike
	_turn("hips", 0, 0, 0)
	_turn("spine", -lean * 0.5, 0, shiver * 0.5)
	_turn("chest", -lean * 0.5 + shiver * 0.4, 0, 0)
	var curious := sin(kill * 8.0) * 0.55 * drawn * (1.0 - rear) # it tilts its head at you
	_turn("neck", lean * 0.4 - 0.12 * drawn + 0.30 * rear - 0.45 * strike, 0, curious * 0.35)
	# Whatever the rest of it does, it keeps its face to yours
	_aim("head", Basis(Vector3.UP, shiver * 0.6) * Basis(Vector3.RIGHT, -0.06 + 0.10 * jab + shiver) * Basis(Vector3.BACK, curious + shiver * 1.5 + sin(clock * 31.0) * 0.16 * rear * (1.0 - strike)))
	# Open from the first moment, and then much too far
	var agape := maxf(rear, 0.45 * grab) * (1.0 - shut)
	_jaw(lerpf(0.30, 0.04, drawn) - 0.30 * agape + 0.25 * shut + shiver, 0.03 * drawn + 0.045 * agape)
	# The seam gapes and shuts as it looks you over. Then the whole head comes apart,
	# too far at first, and closes again round yours.
	var peek := 0.13 * drawn * maxf(0.0, sin(kill * 26.0)) * (1.0 - rear)
	var burst := smoothstep(scream - 0.05, scream + 0.09, kill)
	var ripple := 0.10 * exp(-maxf(0.0, kill - scream) * 7.0) * sin((kill - scream) * 40.0) + 0.045 * sin(clock * 43.0)
	_split((maxf(peek, burst) + ripple * burst + 0.12 * jab) * (1.0 - 0.80 * shut))

## The face opens like a flower with four petals: two halves of skull, two of jaw.
func _split(share: float) -> void:
	bloom = share
	for n: String in ["R", "L"]:
		var s := 1.0 if n == "R" else -1.0
		var part := share * (1.0 + 0.09 * s * sin(clock * 27.0)) # they do not move together
		_turn("face" + n, (0.10 + 0.07 * s) * part, -s * 1.02 * part, -s * 0.10 * part)
		_turn("jaw" + n, -0.45 * part, -s * 0.45 * part, s * 1.0 * part) # out to the sides, teeth inwards

## It opens past what a jaw should do: the whole bone drops away from the skull.
func _jaw(turn: float, drop: float) -> void:
	_turn("jaw", turn)
	skel.set_bone_pose_position(bone.jaw, _rest("jaw") - _rest("head") + Vector3(0, -drop, -drop * 0.15))

func mouth() -> Vector3:
	return skel.global_transform * skel.get_bone_global_pose(bone.head) * Vector3(0, -0.10, -0.14)

## The hollow its head opens on, and the way that faces.
func maw() -> Transform3D:
	var h := skel.global_transform * skel.get_bone_global_pose(bone.head)
	return Transform3D(h.basis.orthonormalized(), h * Vector3(0, 0.10, -0.05))

func face() -> Vector3:
	return skel.global_transform * skel.get_bone_global_pose(bone.head) * Vector3(0, 0.05, -0.12)
