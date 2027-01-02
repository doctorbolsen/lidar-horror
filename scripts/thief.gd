class_name Thief
extends Node3D
## What a player looks like to the others: one of eight young thieves with more on
## their backs than they came with. The models come from tools/make_thieves.py and
## are posed here, out of nothing but where the player is, where they look, whether
## they crouch, and what is in their hands (see Player.hands).

enum Hold { FREE, CAUGHT, FALLING, LYING, OUTSIDE, GONE }

const SCALES: Array[float] = [0.985, 0.955, 1.03, 0.94, 1.01, 0.965, 1.02, 0.95] ## they are not all the same height
const SLOUCH: Array[float] = [0.25, 0.10, 0.15, 0.19, 0.13, 0.22, 0.17, 0.11]
const LEFT_REST: Array[Vector3] = [Vector3(-0.115, 1.03, -0.165), Vector3(-0.125, 1.30, -0.185), Vector3.ZERO, Vector3(-0.13, 1.27, -0.20),
	Vector3(-0.115, 1.03, -0.165), Vector3.ZERO, Vector3(-0.125, 1.30, -0.185), Vector3(-0.13, 1.27, -0.20)] ## a hand in the pouch, or on a strap
const ANKLE := 0.085
const HIP := 0.915
const CRAWL_REACH := 0.42 ## metres a hand or a knee goes, from where it lifts to where it lands

const EMPTY := 7 ## in place of a tool: nothing in their hands
# What Player.hands packs together
const CROUCHING := 1
const CRANKING := 2
const USING := 4
const BUSY := 8 ## at a panel
const TOOL := 16 ## times the tool, which is under 8
const HOLDING := 128 ## their breath
const CLIMBING := 256 ## through a hatch of the maintenance tunnels

var who: Player
var number := 0 ## 0 to 7
var hold := Hold.FREE
var skel: Skeleton3D
var bone := {} ## name -> index
var tool_shown := EMPTY
var clock := 0.0
var phase := 0.0 ## walking cycles, two steps each
var velocity := Vector3.ZERO ## smoothed, in metres per second
var crouch := 0.0
var run := 0.0
var crawl := 0.0 ## 1 on hands and knees, in the maintenance tunnels
var moving := 0.0
var using := 0.0
var cranking := 0.0
var working := 0.0 ## at a panel, with both hands
var turning := 0.0 ## shuffling round on the spot
var held_for := 0.0 ## seconds since they were caught, or fell
var limp := 0.0
var _was := Vector3.INF
var _was_yaw := 0.0
var _swap := 1.0 ## 0 while the hands are down fetching another tool
var _item: Node3D
var _load: Node3D ## the remains of somebody else, slung over their back
var _load_of := 0
var _hulls: Array[Array] = [] ## [bone, collision shape]
var _hull_wait := 0.0
var _parent: Array[int] = []
var _off: Array[Vector3] = [] ## from each bone's parent, at rest
var _b: Array[Basis] = [] ## where each bone is turned, in the model's space
var _p: Array[Vector3] = [] ## and where it is
var _palm := {} ## "R", "L" -> the hand's own axes at rest: out, thumb, wrist

static var _models: Array[PackedScene] = []
static var _shapes: Array = []
static var _cloth: ShaderMaterial
static var _tools := {}

## Loads all of them, so that nothing stutters later.
static func prepare() -> void:
	if not _models.is_empty():
		return
	for i in SCALES.size():
		_models.append(load("res://models/thief%d.glb" % (i + 1)))
	_shapes = load("res://models/thieves.json").data
	_cloth = ShaderMaterial.new()
	_cloth.shader = load("res://shaders/thief.gdshader")
	_cloth.set_shader_parameter("noise_tex", Looks.noise())

func setup(player: Player) -> void:
	prepare()
	who = player
	number = posmod(player.number - 1, SCALES.size())
	clock = number * 7.3
	var model: Node3D = _models[number].instantiate()
	add_child(model)
	model.scale = Vector3.ONE * SCALES[number]
	skel = model.find_children("*", "Skeleton3D", true, false)[0]
	for i in skel.get_bone_count():
		bone[skel.get_bone_name(i)] = i
		_parent.append(skel.get_bone_parent(i))
		_off.append(skel.get_bone_rest(i).origin)
		_b.append(Basis())
		_p.append(skel.get_bone_global_rest(i).origin)
	for s: String in ["R", "L"]: # as in make_thieves.py
		var low: Vector3 = _off[bone["fingers" + s]].normalized()
		var inward := Vector3(-1.0 if s == "R" else 1.0, 0, 0)
		inward = (inward - low * inward.dot(low)).normalized()
		var thumb := inward.cross(low)
		thumb *= -signf(thumb.z)
		_palm[s] = Basis(-inward if s == "R" else inward, thumb, -low)
	var mesh: MeshInstance3D = model.find_children("*", "MeshInstance3D", true, false)[0]
	mesh.material_override = _cloth
	mesh.extra_cull_margin = 0.6
	var points: Dictionary = _shapes[number]
	for id: String in points:
		var hull := ConvexPolygonShape3D.new()
		var list := PackedVector3Array()
		var from := skel.get_bone_global_rest(bone[id]).origin
		for p: Array in points[id]:
			list.append((Vector3(p[0], p[1], p[2]) - from) * SCALES[number])
		hull.points = list
		var c := CollisionShape3D.new()
		c.shape = hull
		who.add_child(c)
		_hulls.append([bone[id], c])
	_pose()
	fit_hulls()

# --- What happens to them ---

## The entity has them. They hang from its claws for as long as it takes.
func caught() -> void:
	hold = Hold.CAUGHT
	held_for = 0.0
	visible = not who.local # you see your own end from the inside
	_carry(EMPTY)

## The water has brought them up by a hatch, where they lie as if they had for a while.
func washed_up() -> void:
	caught()
	_let_fall(-who.global_basis.z, 0.55)
	held_for = 1.0

## Somebody has picked them up: there is a stain, and nothing else.
func taken() -> void:
	hold = Hold.GONE
	visible = false
	who.collision_layer = 0

## Take the shapes the lidar hits off the player again.
func strip() -> void:
	for h in _hulls:
		who.remove_child(h[1])
		h[1].queue_free()
	_hulls.clear()

## Out in the snow, waiting for the others.
func out() -> void:
	hold = Hold.OUTSIDE
	_carry(EMPTY)
	run = 0.0
	crouch = 0.0
	velocity = Vector3.ZERO
	var x: float = [-1.7, 1.55, -1.25, 2.2, -2.9, 3.3, -2.3, 0.5][number]
	var z: float = Outside.TUNNEL + [8.6, 7.4, 11.5, 12.4, 10.1, 9.7, 13.6, 14.3][number]
	var home := who.game.facility.outside.global_transform
	global_transform = home * Transform3D(Basis(Vector3.UP, [0.5, -0.75, 2.6, -2.9, 1.1, -1.3, 2.9, 3.1][number]), Vector3(x, Outside.height(x, z) - 0.05, z))
	for m: MeshInstance3D in find_children("*", "MeshInstance3D", true, false):
		m.layers |= Outside.LAYER # so the moon finds them

func _process(dt: float) -> void:
	dt = minf(dt, 0.1)
	clock += dt
	match hold:
		Hold.CAUGHT: _hang(dt)
		Hold.FALLING: _fall(dt)
		Hold.FREE: _follow(dt)
	if hold == Hold.LYING or hold == Hold.GONE:
		return
	_pose()
	_shoulder(who.game.carried.get(who.peer_id, 0))
	if not is_visible_in_tree() or who.collision_layer == 0:
		return
	_hull_wait -= dt
	if _hull_wait <= 0.0:
		_hull_wait = 0.05
		fit_hulls()

## How they move, from how far the player has got since the last frame.
func _follow(dt: float) -> void:
	var at := who.global_position
	var yaw := who.global_rotation.y
	if _was == Vector3.INF or _was.distance_to(at) > 1.0: # put somewhere else
		_was = at
		_was_yaw = yaw
	var step := who.global_basis.inverse() * (at - _was)
	step.y = 0.0
	velocity = velocity.lerp(step / maxf(dt, 0.001), 1.0 - exp(-11.0 * dt))
	turning = lerpf(turning, absf(angle_difference(_was_yaw, yaw)) / maxf(dt, 0.001), 1.0 - exp(-8.0 * dt))
	_was = at
	_was_yaw = yaw
	var speed := velocity.length()
	crawl = 1.0 if who.crawling() else 0.0 # a hatch lies in between: nobody sees them go down on their knees
	who.body_mesh.position.y = -who.sunk()
	crouch = move_toward(crouch, 1.0 if who.crouching and crawl == 0.0 else 0.0, dt * 4.5) * (1.0 - crawl)
	run = lerpf(run, smoothstep(Tuning.WALK_SPEED + 0.4, Tuning.SPRINT_SPEED - 0.4, speed), 1.0 - exp(-8.0 * dt)) * (1.0 - crawl)
	var shuffle := smoothstep(0.8, 2.5, turning) * (1.0 - smoothstep(0.1, 0.6, speed))
	moving = lerpf(moving, maxf(smoothstep(0.12, 0.9, speed), shuffle * 0.45), 1.0 - exp(-10.0 * dt))
	phase = fposmod(phase + (speed / _cycle() + shuffle * 1.1) * dt, 1000.0)
	using = move_toward(using, 1.0 if who.firing else 0.0, dt * 6.0)
	cranking = move_toward(cranking, 1.0 if who.cranking else 0.0, dt * 4.0)
	working = move_toward(working, 1.0 if who.busy else 0.0, dt * 4.0)
	var want: int = _tool_wanted()
	if want != tool_shown:
		_swap = move_toward(_swap, 0.0, dt * 5.0)
		if _swap <= 0.0:
			_carry(want)
	else:
		_swap = move_toward(_swap, 1.0, dt * 4.0)

func _tool_wanted() -> int:
	var intro := who.game.intro
	if intro and intro.clock < Intro.LIFT + number * 0.35: # they have not picked theirs up yet
		return EMPTY
	if who.crawling() or who.climbing > 0.0: # both hands on the floor, or on the ladder
		return EMPTY
	if who.busy or who.tool == Player.Tool.LIDAR and who.has_method("has_lidar") and not who.call("has_lidar"): # it may be in its cradle
		return EMPTY
	return who.tool

## Metres covered in one cycle of both feet.
func _cycle() -> float:
	if crawl > 0.0:
		return who.stride() * 2.0
	return lerpf(lerpf(1.42, 2.45, run), 0.98, crouch)

# --- The pose ---

func _aim(id: String, turn: Basis) -> void:
	var i: int = bone[id]
	var up := _parent[i]
	if up >= 0:
		_p[i] = _p[up] + _b[up] * _off[i]
		skel.set_bone_pose_rotation(i, (_b[up].transposed() * turn).get_rotation_quaternion())
	else:
		skel.set_bone_pose_rotation(i, turn.get_rotation_quaternion())
	_b[i] = turn

func _pose() -> void:
	var walk := moving * (1.0 - run)
	var wave := phase * TAU
	var breath := 1.6 if who.holding else sin(clock * lerpf(1.5, 3.4, run)) # a chestful, and not a stir
	var lying := limp if hold != Hold.CAUGHT else 0.0
	var idle := (1.0 - moving) * (1.0 - limp)
	var shift := sin(clock * 0.43) * idle * (1.0 - crouch) # weight from foot to foot
	var look := who.cam.rotation.x if hold == Hold.FREE else 0.0
	var gaze := 0.0
	if hold == Hold.OUTSIDE:
		look = 0.16 + 0.06 * sin(clock * 0.31)
		gaze = 0.35 * sin(clock * 0.23)
	elif hold == Hold.FREE:
		# Never quite at ease: a glance to one side now and then
		gaze = 0.45 * idle * (1.0 - using) * smoothstep(0.55, 0.8, sin(clock * 0.37)) * signf(sin(clock * 0.185)) + 0.05 * sin(clock * 0.9) * idle
	# Hips and back
	var bob := cos(wave * 2.0)
	var drop := 0.018 + 0.020 * walk * (1.0 + bob * 0.8) + run * (0.055 - 0.035 * bob) + 0.50 * crouch + 0.012 * crouch * bob * moving
	var ahead := Vector3(velocity.x, 0, velocity.z).normalized() if velocity.length() > 0.3 else Vector3.FORWARD
	var hips := Vector3(0.022 * sin(wave) * moving + 0.028 * shift, 0.96 - drop, 0.005 + 0.15 * crouch)
	var lean := SLOUCH[number] * (1.0 - 0.5 * run) + 0.55 * crouch + ahead.z * -0.26 * run + 0.03 * walk
	var side := -ahead.x * 0.10 * run
	var hip_turn := Basis(Vector3.UP, 0.13 * sin(wave) * moving) * Basis(Vector3.BACK, -0.045 * sin(wave) * moving + 0.04 * shift) * Basis(Vector3.RIGHT, -lean * 0.35)
	if hold == Hold.CAUGHT:
		hips = Vector3(0, 0.96, 0.0)
		hip_turn = Basis(Vector3.RIGHT, 0.25 - 0.2 * limp + 0.12 * sin(clock * 9.0) * (1.0 - limp))
	elif lying > 0.0: # face down
		hips = hips.lerp(Vector3(0, 0.165, 0), lying)
		hip_turn = Basis(hip_turn.get_rotation_quaternion().slerp(Quaternion.from_euler(Vector3(-1.50, 0.0, 0.10)), lying))
	elif crawl > 0.0: # level, and swinging from knee to knee
		hips = Vector3(0.030 * sin(wave) * moving, 0.475 + 0.015 * bob * moving, 0.27)
		hip_turn = Basis(Vector3.UP, 0.12 * sin(wave) * moving) * Basis(Vector3.BACK, -0.07 * sin(wave) * moving) * Basis(Vector3.RIGHT, -1.30)
	skel.set_bone_pose_position(bone.hips, hips)
	_p[bone.hips] = hips
	_aim("hips", hip_turn)
	var twist := -0.20 * sin(wave) * moving * lerpf(1.0, 1.5, run)
	var up := 1.0 - lying
	if hold == Hold.CAUGHT:
		_aim("spine", Basis(Vector3.RIGHT, 0.10 * (1.0 - limp) - 0.10 * limp))
		_aim("chest", Basis(Vector3.UP, 0.10 * sin(clock * 7.0) * (1.0 - limp)) * Basis(Vector3.RIGHT, 0.10 - 0.25 * limp))
	elif lying > 0.0:
		_aim("spine", Basis(Vector3.RIGHT, lerpf(-lean, -1.55, lying)) * Basis(Vector3.BACK, 0.06 * lying))
		_aim("chest", Basis(Vector3.RIGHT, lerpf(-lean, -1.62, lying)) * Basis(Vector3.BACK, 0.14 * lying))
	elif crawl > 0.0:
		_aim("spine", Basis(Vector3.UP, -0.05 * sin(wave) * moving) * Basis(Vector3.RIGHT, -1.52))
		_aim("chest", Basis(Vector3.UP, -0.10 * sin(wave) * moving) * Basis(Vector3.BACK, 0.06 * sin(wave) * moving) * Basis(Vector3.RIGHT, -1.42 + 0.015 * breath))
	else:
		_aim("spine", Basis(Vector3.UP, twist * 0.4) * Basis(Vector3.BACK, side * 0.6 - 0.03 * shift) * Basis(Vector3.RIGHT, -lean * 0.75 + look * 0.10))
		_aim("chest", Basis(Vector3.UP, twist + gaze * 0.12) * Basis(Vector3.BACK, side - 0.05 * shift) * Basis(Vector3.RIGHT, -lean * 1.15 + look * 0.20 + breath * 0.012))
	var jiggle := 0.030 * run * sin(wave * 2.0 + 0.8) + 0.012 * walk * sin(wave * 2.0 + 0.6)
	_aim("pack", _b[bone.chest] * Basis(Vector3.RIGHT, jiggle) * Basis(Vector3.BACK, 0.02 * sin(wave) * moving))
	# The head keeps level, whatever the back does
	if hold == Hold.CAUGHT:
		var thrown := lerpf(0.35, -0.35, limp)
		_aim("neck", Basis(Vector3.RIGHT, thrown * 0.5))
		_aim("head", Basis(Vector3.UP, 0.35 * sin(clock * 11.0) * (1.0 - limp)) * Basis(Vector3.RIGHT, thrown))
	elif lying > 0.0:
		_aim("neck", Basis(Vector3.RIGHT, lerpf(-0.2, -1.50, lying)))
		_aim("head", Basis(Quaternion.IDENTITY.slerp(Quaternion(Vector3.UP, 1.0) * Quaternion(Vector3.RIGHT, -1.50), lying)))
	elif crawl > 0.0: # up as far as it goes, to see where they are going
		_aim("neck", Basis(Vector3.UP, gaze * 0.3) * Basis(Vector3.RIGHT, -0.95 + look * 0.2))
		_aim("head", Basis(Vector3.UP, gaze * 0.7) * Basis(Vector3.BACK, 0.05 * sin(wave) * moving) * Basis(Vector3.RIGHT, -0.30 + look * 0.6 + 0.02 * breath))
	else:
		var poke := -(lean * 0.55 + 0.10)
		_aim("neck", Basis(Vector3.UP, gaze * 0.45) * Basis(Vector3.RIGHT, poke + look * 0.45))
		_aim("head", Basis(Vector3.UP, gaze) * Basis(Vector3.BACK, 0.04 * sin(clock * 0.61 + number) * idle) * Basis(Vector3.RIGHT, -0.05 + look * 0.92 + 0.02 * breath))
	_legs(ahead, wave, shift, lying)
	_arms(wave, look, breath, lying)

func _legs(ahead: Vector3, wave: float, shift: float, lying: float) -> void:
	var stride := _cycle()
	var duty := lerpf(lerpf(0.60, 0.36, run), 0.64, crouch)
	for s: float in [1.0, -1.0]:
		var n := "R" if s > 0.0 else "L"
		var p := fposmod(phase + (0.0 if s > 0.0 else 0.5), 1.0)
		var along := 0.0 # ahead of the hips, as a share of the ground covered while planted
		var lift := 0.0
		var pitch := 0.0
		if p < duty:
			var t := p / duty
			along = 0.5 - t
			pitch = 0.30 * (1.0 - smoothstep(0.0, 0.18, t)) - 0.75 * smoothstep(0.62, 1.0, t)
		else:
			var t := (p - duty) / (1.0 - duty)
			along = lerpf(-0.5, 0.5, smoothstep(0.0, 1.0, t))
			lift = sin(PI * pow(t, 0.8))
			pitch = lerpf(-0.75, 0.30, smoothstep(0.15, 0.95, t))
		pitch *= moving * lerpf(1.0, 0.45, crouch) * (1.0 if ahead.z < 0.3 else -0.3)
		var planted := duty * stride * along * moving
		var wide := lerpf(lerpf(0.115, 0.075, moving * (1.0 - crouch)), 0.165, crouch)
		var foot := Vector3(s * wide, ANKLE, 0.02) + ahead * planted
		foot.y += lift * moving * lerpf(lerpf(0.10, 0.27, run), 0.09, crouch)
		foot.y += maxf(0.0, -pitch) * 0.11 # up on the toes
		var still := 1.0 - moving
		foot.z += still * (-s * 0.055 - s * 0.13 * crouch) + 0.02 * run
		foot.x += still * 0.012 * shift
		var toes := Basis(Vector3.UP, -s * lerpf(0.20, 0.05, moving)) * Basis(Vector3.RIGHT, pitch)
		var knee := Vector3(s * lerpf(0.10, 0.42, crouch), 0.0, -1.0)
		if hold == Hold.CAUGHT: # kicking, and then not
			var kick := sin(clock * 13.0 + s * 1.4) * (1.0 - limp)
			foot = _p[bone.hips] + Vector3(s * 0.11, -0.80 + 0.06 * (1.0 - limp), 0.06 - 0.30 * kick + 0.03 * limp)
			toes = Basis(Vector3.RIGHT, -0.75)
		elif lying > 0.0:
			var flat := Vector3(s * 0.13, 0.11, 0.80) if s > 0.0 else Vector3(-0.30, 0.10, 0.52)
			foot = foot.lerp(flat, lying)
			toes = Basis(toes.get_rotation_quaternion().slerp(Quaternion(Vector3.UP, -s * 0.5) * Quaternion(Vector3.RIGHT, -1.45), lying))
			knee = knee.lerp(Vector3(s * 0.9, -0.35, -0.2), lying)
		elif crawl > 0.0: # on their knees, the feet dragging after
			var along_it := CRAWL_REACH * (0.5 - p / 0.6 if p < 0.6 else lerpf(-0.5, 0.5, smoothstep(0.0, 1.0, (p - 0.6) / 0.4))) * moving
			var up := 0.035 * (sin(PI * (p - 0.6) / 0.4) if p >= 0.6 else 0.0) * moving
			foot = Vector3(s * 0.13, 0.095 + up, _p[bone.hips].z + 0.37) + ahead * along_it
			toes = Basis(Vector3.UP, -s * 0.12) * Basis(Vector3.RIGHT, -2.75)
			knee = Vector3(s * 0.12, -0.75, -0.75)
		_limb("thigh" + n, "shin" + n, "foot" + n, foot, knee, Vector3.FORWARD)
		_aim("foot" + n, toes)
		# Coat tails go back with the leg, but hang when it comes forward
		var thigh: Vector3 = _b[bone["thigh" + n]] * Vector3.DOWN
		var back := atan2(thigh.z, -thigh.y)
		var hung := Basis(Vector3.RIGHT, -maxf(back, back * 0.2))
		_aim("tail" + n, Basis(hung.get_rotation_quaternion().slerp(_b[bone.hips].get_rotation_quaternion(), maxf(lying, 0.15))))

## Where each hand goes, and which way it holds things.
func _arms(wave: float, look: float, breath: float, lying: float) -> void:
	var chest: int = bone.chest
	var middle := _p[chest] + _b[chest] * Vector3(0, 0.185, 0) # between the shoulders
	var facing := Basis(Vector3.RIGHT, clampf(look, -1.0, 0.75))
	var ready := _swap * (1.0 - 0.75 * run * (1.0 - using))
	var hand := {}
	var turn := {}
	var firm := {} ## how much of that turn is meant, and not just how the arm hangs
	for s: float in [1.0, -1.0]:
		var n := "R" if s > 0.0 else "L"
		_p[bone["uparm" + n]] = _p[chest] + _b[chest] * _off[bone["uparm" + n]]
		var from: Vector3 = _p[bone["uparm" + n]]
		var swing := -sin(wave) * s # the arm goes with the other leg
		var hang := from + Vector3(s * 0.075, -0.505, -0.045) + Vector3(0, 0.05 * absf(swing), -0.20 * swing) * moving
		var pump := from + Vector3(s * (0.055 - 0.06 * maxf(0.0, swing)), -0.27 + 0.11 * swing, -0.17 - 0.20 * swing)
		var low := from + Vector3(s * 0.02, -0.36, -0.24 - 0.05 * swing * moving)
		hand[n] = hang.lerp(pump, run * moving).lerp(low, crouch) + Vector3(0, 0.004 * breath, 0)
		turn[n] = facing
		firm[n] = 0.0
	var rest := LEFT_REST[number]
	if rest != Vector3.ZERO and hold != Hold.CAUGHT:
		var share := (1.0 - moving) * (1.0 - crouch) * (1.0 - limp)
		hand.L = (hand.L as Vector3).lerp(_p[chest] + _b[chest] * (rest - skel.get_bone_global_rest(chest).origin), share)
	if tool_shown != EMPTY and hold == Hold.FREE:
		_tool_hands(middle, facing, ready, wave, hand, turn, firm)
	elif crawl > 0.0 and hold == Hold.FREE: # flat on the floor, one after the other, each with the other knee
		var front := Vector3(velocity.x, 0, velocity.z).normalized() if velocity.length() > 0.3 else Vector3.FORWARD
		for n: String in ["R", "L"]:
			var s := 1.0 if n == "R" else -1.0
			var p := fposmod(phase + (0.5 if s > 0.0 else 0.0), 1.0)
			var along := CRAWL_REACH * (0.5 - p / 0.6 if p < 0.6 else lerpf(-0.5, 0.5, smoothstep(0.0, 1.0, (p - 0.6) / 0.4))) * moving
			var up := 0.07 * (sin(PI * (p - 0.6) / 0.4) if p >= 0.6 else 0.0) * moving
			var from: Vector3 = _p[bone["uparm" + n]]
			hand[n] = Vector3(s * 0.19, 0.045 + up, from.z - 0.06 - s * 0.03 * (1.0 - moving)) + front * along
			turn[n] = Basis(Vector3.UP, Vector3.LEFT, Vector3.BACK) if s > 0.0 else Basis(Vector3.DOWN, Vector3.RIGHT, Vector3.BACK)
			firm[n] = 1.0
	elif working > 0.0 and hold == Hold.FREE:
		for n: String in ["R", "L"]:
			var s := 1.0 if n == "R" else -1.0
			var tap := maxf(0.0, sin(clock * 9.0 + s * 1.3) * sin(clock * 2.1 + s))
			hand[n] = (hand[n] as Vector3).lerp(middle + Vector3(s * 0.10 + 0.03 * sin(clock * 1.7 + s), -0.20 + 0.03 * sin(clock * 1.3), -0.39 - 0.03 * tap), working)
	elif hold == Hold.CAUGHT:
		for n: String in ["R", "L"]: # clawing at what has hold of them
			var s := 1.0 if n == "R" else -1.0
			var fight := middle + Vector3(s * 0.16, 0.22 + 0.06 * sin(clock * 15.0 + s), -0.30 + 0.07 * sin(clock * 12.0 + s * 2.0))
			hand[n] = fight.lerp(middle + Vector3(s * 0.23, -0.50, 0.05), limp)
	elif lying > 0.0:
		hand.R = (hand.R as Vector3).lerp(Vector3(0.42, 0.055, -0.92), lying)
		hand.L = (hand.L as Vector3).lerp(Vector3(-0.46, 0.055, -0.28), lying)
	for n: String in ["R", "L"]:
		var s := 1.0 if n == "R" else -1.0
		var elbow := Vector3(s * 0.55, -0.35, 1.0)
		if hold == Hold.CAUGHT:
			elbow = Vector3(s * 0.8, -1.0, 0.2)
		elif lying > 0.0:
			elbow = elbow.lerp(Vector3(s, 0.10, -0.1), lying)
		_limb("uparm" + n, "forearm" + n, "hand" + n, hand[n], elbow, Vector3.BACK)
		var loose: Basis = _b[bone["forearm" + n]]
		var palm: Basis = _palm[n]
		if firm[n] > 0.0:
			loose = Basis(loose.get_rotation_quaternion().slerp((turn[n] * palm.transposed()).get_rotation_quaternion(), firm[n]))
		_aim("hand" + n, loose)
		var curl := lerpf(0.55, 0.0, firm[n]) * (1.0 - run * 0.8) * (1.0 - 0.6 * limp)
		_aim("fingers" + n, loose * Basis(palm.y, curl * s))
	if _item:
		var grip := _grip(tool_shown)
		var held: Basis = _b[bone.handR] * _palm.R
		var at: Vector3 = _p[bone.handR] + held * PALM
		_item.transform = Transform3D(held, at) * grip.affine_inverse()

const SLUNG := Transform3D(Basis(Vector3(0.96, 0.28, 0), Vector3(0, 0, 1), Vector3(0.28, -0.96, 0)), Vector3(0.0, -0.13, 0.10)) ## a sack, from the hips
const PALM := Vector3(-0.026, 0, -0.096) ## the middle of a grip, from the wrist, by the right hand's axes

## Both hands, for whatever they are carrying.
func _tool_hands(middle: Vector3, facing: Basis, ready: float, wave: float, hand: Dictionary, turn: Dictionary, firm: Dictionary) -> void:
	var at := Vector3(0.15, -0.21, -0.35)
	var tilt := Basis()
	match tool_shown:
		Player.Tool.LIDAR:
			at = Vector3(0.15, -0.20, -0.33).lerp(Vector3(0.11, -0.085, -0.40), using)
			tilt = Basis(Vector3.RIGHT, -0.22 * (1.0 - using) * (1.0 - cranking))
		Player.Tool.RADAR:
			at = Vector3(0.09, -0.155, -0.33)
			tilt = Basis(Vector3.RIGHT, -0.55)
		Player.Tool.FLASH:
			at = Vector3(0.0, -0.33, -0.33)
			tilt = Basis(Vector3.RIGHT, -0.75)
		Player.Tool.TRACKER:
			at = Vector3(0.12, -0.24, -0.35)
			tilt = Basis(Vector3.RIGHT, 0.35)
		Player.Tool.PINGER:
			at = Vector3(0.12, -0.17, -0.32)
			tilt = Basis(Vector3.RIGHT, -0.25)
	at += Vector3(cos(wave) * 0.012, absf(sin(wave)) * -0.012, 0) * moving
	var crank := cranking * _swap
	var held := Transform3D(facing * tilt, middle + Basis(Vector3.RIGHT, look_share(facing)) * at)
	if tool_shown == Player.Tool.LIDAR and crank > 0.0: # on its side, handle up, close to the belly
		var over := Transform3D(Basis(Vector3.UP, 0.35) * Basis(Vector3.BACK, 1.35), middle + Vector3(0.10, -0.29, -0.33))
		held = held.interpolate_with(over, crank)
	var grip := held * _grip(tool_shown)
	hand.R = (hand.R as Vector3).lerp(grip.origin - grip.basis * PALM, ready)
	turn.R = grip.basis
	firm.R = maxf(ready, 0.35)
	var other := Transform3D()
	var share := 0.0
	var round_it := clock * TAU * 1.7
	match tool_shown:
		Player.Tool.LIDAR:
			if crank > 0.0:
				other = held * Transform3D(Basis(Vector3.BACK, -PI / 2), Vector3(0.115, 0, 0.03) + Vector3(0, cos(round_it), sin(round_it)) * 0.05)
				share = crank
			else: # the other hand steadies it from below
				other = held * Transform3D(Basis(Vector3.BACK, -1.2), Vector3(-0.02, -0.065, -0.10))
				share = using * _swap
		Player.Tool.FLASH:
			other = held * Transform3D(Basis(), Vector3(-0.165, 0, 0))
			share = ready
			if crank > 0.0:
				var turned := held * Transform3D(Basis(), Vector3(0.20, 0, 0) + Vector3(0, cos(round_it), sin(round_it)) * 0.05)
				hand.R = (hand.R as Vector3).lerp(turned.origin - turned.basis * PALM, crank)
	if share > 0.0:
		var mirrored := other.basis * (PALM * Vector3(-1, 1, 1))
		hand.L = (hand.L as Vector3).lerp(other.origin - mirrored, share)
		turn.L = other.basis
		firm.L = share

## Held things rise and fall less than the eyes do.
func look_share(facing: Basis) -> float:
	return facing.get_euler().x * 0.85

## Bend a limb so that its end lands on `goal`, with the joint towards `pole`.
## `rest_pole` is where the joint points at rest.
func _limb(a: String, b: String, c: String, goal: Vector3, pole: Vector3, rest_pole: Vector3) -> void:
	var i: int = bone[a]
	var from := _p[_parent[i]] + _b[_parent[i]] * _off[i]
	var one: Vector3 = _off[bone[b]]
	var two: Vector3 = _off[bone[c]]
	var long := one.length()
	var short := two.length()
	var to := goal - from
	var d := clampf(to.length(), absf(long - short) + 0.03, long + short - 0.004)
	var way := to.normalized()
	var hinge := way.cross(pole).normalized()
	var bend := acos(clampf((long * long + d * d - short * short) / (2.0 * long * d), -1.0, 1.0))
	var first := way.rotated(hinge, bend)
	var second := (way * d - first * long).normalized()
	var rest_hinge := (one + two).normalized().cross(rest_pole).normalized()
	_aim(a, _frame(first, hinge) * _frame(one.normalized(), rest_hinge).transposed())
	_aim(b, _frame(second, hinge) * _frame(two.normalized(), rest_hinge).transposed())

func _frame(way: Vector3, hinge: Vector3) -> Basis:
	var side := (hinge - way * hinge.dot(way)).normalized()
	return Basis(side, way, side.cross(way))

# --- The end of them ---

## Seized for a moment, and then thrown onto the floor, as they see it themselves in
## Game._play_kill. It comes down on top of them.
func _hang(dt: float) -> void:
	held_for += dt
	var m := who.game.monster
	if who.local: # you see your own end from the inside, and this is what you leave behind
		if held_for > 0.35 and m.body.kill < 0.0 or held_for > Tuning.KILL_TIME + 0.3 or who.game.kill_clock > Tuning.KILL_TIME:
			_let_fall(-global_basis.z, 0.55)
		return
	if held_for < 0.05:
		return
	var away := (who.global_position - m.global_position) * Vector3(1, 0, 1)
	m.body.kill_lie = KillScene.LIE
	if Crawlways.inside(who.global_position): # no room but along the tunnel
		away = KillScene.along(who.game.facility.crawl, who.global_position, m.global_position)
		m.body.kill_lie = KillScene.lying(who.game.facility.crawl)
	_let_fall(away, Tuning.KILL_SLAM - 0.05)
	m.body.seize(_fall_to * Vector3(0, 0, -0.55), who.game.hunted < Tuning.KILL_HUNTED, m.body.kill_side)
	Sfx.play_at("kill_slam", who.game.world, _fall_to.origin + Vector3.UP * 0.3, 2.0, 45.0)
	var t := create_tween()
	t.tween_interval(KillScene.strike(m.body.kill_slow))
	t.tween_callback(func() -> void: Sfx.play_at("kill_strike", who.game.world, _fall_to.origin + Vector3.UP * 0.3, 2.0, 45.0))

## Down where there is room for them, this way if possible.
func _let_fall(away: Vector3, over: float) -> void:
	_fall_time = over
	hold = Hold.FALLING
	held_for = 0.0
	limp = 0.0
	visible = true
	var space := get_world_3d().direct_space_state
	var at := who.game.floor_under(who.global_position)
	var left: Remains = who.game.remains.get(who.peer_id)
	if left and not left.bagged: # the host's word on where that was
		at = who.game.floor_under(left.global_position)
	var first := atan2(-away.x, -away.z) # the head end goes first
	var facing := first
	var best := -1.0
	for i in 8:
		var yaw := first + i * TAU / 8.0
		var way := Basis(Vector3.UP, yaw) * Vector3.FORWARD
		var room := 9.0
		for end: float in [1.15, -1.0]:
			var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(at + Vector3.UP * 0.3, at + Vector3.UP * 0.3 + way * end, 1))
			room = minf(room, ((hit.position - at) * Vector3(1, 0, 1)).length() - absf(end) if hit else 0.0)
		if room > best + 0.05 or best < 0.0 and i == 0:
			best = room
			facing = yaw
		if best > -0.02: # nothing in the way
			break
	_fall_from = global_transform
	_fall_to = Transform3D(Basis(Vector3.UP, facing), at)

var _fall_from := Transform3D()
var _fall_to := Transform3D()
var _fall_time := 0.55 ## seconds it takes them

func _fall(dt: float) -> void:
	held_for += dt
	var t := clampf(held_for / _fall_time, 0.0, 1.0)
	limp = smoothstep(0.0, 0.9, t)
	var way := _fall_from.interpolate_with(_fall_to, smoothstep(0.0, 1.0, t))
	way.origin.y = lerpf(_fall_from.origin.y, _fall_to.origin.y, t * t)
	global_transform = way
	if t >= 1.0:
		limp = 1.0
		_pose()
		hold = Hold.LYING
		who.collision_layer = 2 # the lidar still finds them
		fit_hulls()

# --- For the lidar ---

func fit_hulls() -> void:
	var size := SCALES[number]
	var here := who.global_transform.affine_inverse() * global_transform
	for h in _hulls:
		var at := _p[h[0]] * size
		(h[1] as CollisionShape3D).transform = here * Transform3D(_b[h[0]], at)

# --- What they carry ---

## A sack with a teammate in it (by peer id, 0 for none), across the small of the back.
func _shoulder(whose: int) -> void:
	if whose != _load_of:
		_load_of = whose
		if _load:
			_load.queue_free()
			_load = null
		if whose != 0:
			_load = Node3D.new()
			skel.add_child(_load)
			for part: Mesh in [Remains.sack(), Remains.tag(who.game.players[whose].number)]:
				var m := MeshInstance3D.new()
				m.mesh = part
				_load.add_child(m)
	if _load:
		_load.transform = Transform3D(_b[bone.hips], _p[bone.hips]) * SLUNG

func _carry(tool: int) -> void:
	tool_shown = tool
	if _item:
		_item.queue_free()
		_item = null
	if tool == EMPTY:
		return
	_item = MeshInstance3D.new()
	(_item as MeshInstance3D).mesh = model_of(tool)
	(_item as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	skel.add_child(_item)

## Where the right hand takes hold of each of them.
static func _grip(tool: int) -> Transform3D:
	match tool:
		Player.Tool.LIDAR: return Intro.GRIP
		Player.Tool.RADAR: return Transform3D(Basis(Vector3.RIGHT, 0.12), Vector3(0, -0.13, -0.03))
		Player.Tool.FLASH: return Transform3D(Basis(), Vector3(0.165, 0, 0))
		Player.Tool.TRACKER: return Transform3D(Basis(Vector3.BACK, -PI / 2), Vector3(0, -0.012, 0.05)) # lying in the palm
	return Transform3D(Basis(), Vector3(0, -0.02, 0))

static func model_of(tool: int) -> Mesh:
	if not _tools.has(tool):
		var k := Kit.new()
		match tool:
			Player.Tool.LIDAR: _tools[tool] = Research.lidar()
			Player.Tool.RADAR: _tools[tool] = Research.radar()
			Player.Tool.TRACKER:
				var t := Tracker.new()
				t._model(k)
				t.free()
				_tools[tool] = k.mesh()
			Player.Tool.FLASH:
				_board(k)
				_tools[tool] = k.mesh()
			_:
				_pinger(k)
				_tools[tool] = k.mesh()
	return _tools[tool]

## The emergency bypass: switches and a crank, on something torn off a wall.
static func _board(k: Kit) -> void:
	var case := Looks.paint(Color(0.16, 0.155, 0.13), 0.6, 0.0, true)
	var dark := Looks.paint(Color(0.055, 0.06, 0.065), 0.55, 0.0, true)
	var steel := Looks.paint(Color(0.40, 0.41, 0.42), 0.4, 0.85, true)
	var red := Looks.paint(Color(0.48, 0.04, 0.03), 0.35, 0.0, true)
	k.box(Vector3.ZERO, Vector3(0.27, 0.18, 0.07), case, false, Basis(), 0.010)
	k.box(Vector3(0, 0, 0.036), Vector3(0.235, 0.145, 0.006), dark, false, Basis(), 0.002)
	var face := Basis(Vector3.RIGHT, PI / 2)
	k.cyl(Vector3(0.055, 0.012, 0.050), 0.030, 0.030, red, false, face, -1.0, 18)
	k.ring(Vector3(0.055, 0.012, 0.042), 0.036, 0.004, steel, face, 18)
	for i in 3: # fuses
		k.cyl(Vector3(-0.085 + i * 0.030, 0.022, 0.044), 0.009, 0.060, steel, false, Basis(), -1.0, 10)
		k.box(Vector3(-0.085 + i * 0.030, -0.042, 0.044), Vector3(0.014, 0.028, 0.012), red if i == 1 else steel, false, Basis(), 0.002)
	for s: float in [-1.0, 1.0]: # bars to hold it by
		k.pipe(Vector3(s * 0.165, -0.065, 0), Vector3(s * 0.165, 0.065, 0), 0.011, dark)
		for y: float in [-0.065, 0.065]:
			k.pipe(Vector3(s * 0.130, y, 0), Vector3(s * 0.168, y, 0), 0.010, steel)
	k.pipe(Vector3(-0.10, 0.09, 0.0), Vector3(-0.02, 0.105, 0.03), 0.006, dark)
	k.pipe(Vector3(-0.02, 0.105, 0.03), Vector3(0.06, 0.09, 0.0), 0.006, red)

static func _pinger(k: Kit) -> void:
	var dark := Looks.paint(Color(0.055, 0.06, 0.065), 0.55, 0.0, true)
	var blue := Looks.paint(Color(0.06, 0.14, 0.26), 0.5, 0.0, true)
	k.box(Vector3.ZERO, Vector3(0.056, 0.125, 0.036), dark, false, Basis(), 0.008)
	k.box(Vector3(0, 0.052, 0.0), Vector3(0.060, 0.030, 0.040), blue, false, Basis(), 0.008)
	k.pipe(Vector3(0.018, 0.06, 0), Vector3(0.018, 0.15, 0), 0.0045, dark)
	k.ball(Vector3(0.018, 0.152, 0), Vector3.ONE * 0.008, blue, 8)
	k.box(Vector3(0, 0.012, 0.0185), Vector3(0.012, 0.012, 0.004), Looks.glow(Color(0.10, 0.22, 0.42)), false, Basis(), 0.0)
