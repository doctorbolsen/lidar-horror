class_name Intro
extends Node3D
## The opening: you have broken in, and nobody is there. The radar says where the
## lidar is kept. Beside it is the eyepiece that shows what it sees: you put that on,
## then take the lidar, and somebody saw to it that somewhere a panel locks. Then the
## way back out, standing open, and then not. It plays in the building you are about to be locked
## in, and stops exactly where the run starts. Everyone in co-op watches their own.

signal done

# The timeline, in seconds
const RADAR := 1.2 ## the radar comes up
const BLIP := 3.2 ## and finds it
const WALK := 4.4 ## over to the bench
const FETCH := 8.6 ## a hand goes out for the eyepiece
const TAKE := 9.4 ## and has it
const WEAR := 10.4 ## before your eyes
const BOOT := 10.5 ## it wakes
const DOTS := 10.75 ## and draws a few, to show that it can
const REACH := 11.7 ## now the lidar
const LIFT := 12.7 ## the hand closes on it
const SPRING := LIFT + 0.12 ## what it was holding down is let go
const CUT := 13.8 ## a panel, somewhere else
const LOCK := CUT + 1.35 ## when its light turns red
const BACK := 16.0 ## your own eyes again, and every alarm
const GO := 16.7 ## out of the room
const SHUT := 19.1 ## when the hatch starts to move
const SLAM := 21.3
const HIT := SLAM + 0.11 ## when you run into it
const TURN := 23.0
const DARK := 24.0 ## when the first bank of lights goes
const BANK := 0.24 ## seconds between banks
const RAISE := 28.4
const SCAN := 29.0
const SCAN_TIME := 0.4
const END := 30.1

const SWEEP := 2.2 ## seconds for the radar to go round
const KLAXON := 2.1 ## seconds between klaxons
const FLASH := 1.1 ## seconds between swells of red: well under three a second

# The way out, in metres from the middle of the cell by the hatch
const DOOR := 4.0 * Facility.CELL ## up the hall to the device room
const STAND := 8.65 ## from the hall to where you stand at the bench
const BEND := 1.5 ## how wide you take the corner
const START := STAND - BEND + BEND * PI / 2 + DOOR - BEND ## all of it
const RUN := 5.0 ## metres per second, until the hatch moves
const DASH := 6.4 ## and after
const OFF := 0.6 ## seconds to get going
const PICK_UP := 0.35 ## and to go faster still
const EYES := 1.6

var game: Game
var fac: Facility
var clock := 0.0
var banks: Array[Array] = [] ## nearest the hatch first; each a list of nodes
var out := 0 ## banks that have gone dark
var hum: AudioStreamPlayer
var siren: AudioStreamPlayer
var starts := {} ## player -> where they stand once it is over
var waits := {} ## player -> Vector2: metres they are ahead of you in the room, and to the side
var side := 1.0 ## of the hall the device room is on
var scanner := Node3D.new()
var hand := Node3D.new() ## the one that takes the eyepiece, and then the lidar
var visor := Node3D.new() ## the eyepiece, and what you see through it
var contact: Node3D ## the switch under the lidar that is none of the facility's
var telltale: MeshInstance3D ## its lamp
var radar := Node3D.new()
var stage := Node3D.new() ## the panel, set up out of sight below the building
var eye := Camera3D.new() ## and what sees it
var shutter: Node3D
var bolts: Array[Node3D] = []
var red_lamps: Array[OmniLight3D] = []
var white_lamps: Array[OmniLight3D] = []
var walked := 0.0
var stride := 0.0 ## steps taken
var rush := 0.0 ## 0 standing, 1 flat out
var shock := 0.0 ## how hard the camera is shaking
var panting: AudioStreamPlayer
var fired := 0.0

func _ready() -> void:
	fac = game.facility
	fac.set_hatch(true)
	side = fac.devices
	hum = Sfx.loop("fluoro", self, -20.0)
	hum.play()
	panting = Sfx.loop("breath", self, -40.0)
	panting.play()
	siren = Sfx.loop("siren", self, -13.0)
	_lights()
	_scanner()
	_radar()
	_eyepiece()
	_trap()
	_stage()
	var others := 0
	for p: Player in game.players.values():
		starts[p] = p.position
		waits[p] = Vector2.ZERO
		if p != game.player: # along the benches, out of your way
			waits[p] = Vector2(2.25 + 1.3 * others, 0.85 if others % 2 else -0.85)
			others += 1
	_pose(0.0)

func _process(dt: float) -> void:
	dt = minf(dt, 0.05) # building the map takes a moment: do not skip the start
	var before := clock
	clock += dt
	var at := func(when: float) -> bool: return before < when and clock >= when
	_pose(dt)
	_hold(at)
	_wear(at)
	_spring(at)
	_panel(at)
	if at.call(BACK):
		shock = 0.55
		fac.set_red_lights(true)
		siren.play()
	for i in int((DARK - BACK) / KLAXON):
		if at.call(BACK + 0.05 + i * KLAXON):
			Sfx.play("klaxon", -5.0)
	_alarm()
	if at.call(SHUT):
		Sfx.play_at("hatch_groan", self, fac.door.global_position, 4.0, 60.0)
	if clock > SHUT and clock < SLAM + 0.1:
		fac.door.rotation.y = Facility.HATCH_OPEN * (1.0 - pow(clampf((clock - SHUT) / (SLAM - SHUT), 0.0, 1.0), 2.4))
	if at.call(SLAM):
		fac.set_hatch(false)
		Sfx.play_at("hatch_slam", self, fac.door.global_position, 8.0, 90.0)
		shock = maxf(shock, 0.75)
		var t := create_tween()
		t.tween_property(fac.hatch_wheel, "rotation:z", -TAU * 1.5, 0.8).set_trans(Tween.TRANS_QUAD)
		fac.hatch_bolts.scale = Vector3(0.86, 0.86, 1.0)
		t.parallel().tween_property(fac.hatch_bolts, "scale", Vector3.ONE, 0.18).set_delay(0.62)
	if at.call(HIT): # too late, and too fast to stop
		shock = 1.0
		Sfx.play("bump", 0.0, 0.8)
	if at.call(SLAM + 0.72):
		Sfx.play_at("door_hit", self, fac.door.global_position, 0.0, 60.0, 1.3)
	# The lights go bank by bank, from the far end of the hall to you
	while out < banks.size() and clock >= DARK + out * BANK:
		if out == 0:
			fac.set_red_lights(false)
		var bank := banks[banks.size() - 1 - out]
		for n: Node3D in bank:
			n.visible = false
		out += 1
		var left := 1.0 - float(out) / banks.size()
		_ambient(left)
		hum.volume_db = lerpf(-44.0, -20.0, left)
		Sfx.play("breaker", lerpf(-2.0, -14.0, left), randf_range(0.9, 1.05))
		if out == banks.size(): # and then nothing at all
			hum.stop()
			siren.stop()
			panting.stop()
			game.drone(true)
	# One short look with the lidar
	if clock > SCAN and fired < SCAN_TIME:
		var step := minf(dt, SCAN_TIME - fired)
		fired += step
		game.player.lidar.lens = scanner.transform * Vector3(0, 0, -0.195)
		game.player.lidar.show_off(int(2200.0 * step / SCAN_TIME) + 1)
		if int(fired / 0.05) != int((fired - step) / 0.05):
			Sfx.play("tick", -18.0)
	elif clock > SCAN:
		game.player.lidar.beam.visible = false
	if clock >= END:
		finish()

## Leave everything as a run expects to find it, whether it played out or not.
func finish() -> void:
	if is_queued_for_deletion():
		return
	set_process(false)
	for p: Player in starts:
		if is_instance_valid(p):
			p.position = starts[p]
			p.rotation = Vector3.ZERO
			p.net_pos = p.global_position
			p.net_yaw = 0.0
			p.cam.position = Vector3(0, 1.6, 0)
			p.cam.rotation = Vector3.ZERO
			p.cam.fov = 75.0
	game.player.cam.make_current()
	fac.set_hatch(false)
	fac.hatch_wheel.rotation.z = 0.0
	fac.hatch_bolts.scale = Vector3.ONE
	fac.set_red_lights(false)
	fac.powered = false
	fac.sight.forget(Array(white_lamps, TYPE_NIL, &"", null))
	_ambient(0.0)
	game.player.lidar.beam.visible = false
	game.player.lidar.lens = Lidar.LENS
	for n: Node3D in [scanner, hand, radar, visor]:
		n.queue_free()
	queue_free()
	done.emit()

# --- Where everybody is ---

## How far you have run: out of the room, a dash once the hatch moves, up against
## it, and a stagger back to where the run starts.
static func distance(t: float) -> float:
	var off := clampf(t - GO, 0.0, OFF)
	var run := clampf(t - GO - OFF, 0.0, SHUT - GO - OFF)
	var pick_up := clampf(t - SHUT, 0.0, PICK_UP)
	var late := clampf(t - SHUT - PICK_UP, 0.0, HIT - SHUT - PICK_UP)
	var there := RUN * off * off / (2.0 * OFF) + RUN * (run + pick_up) + (DASH - RUN) * pick_up * pick_up / (2.0 * PICK_UP) + DASH * late
	if t <= HIT:
		return there
	var back := t - HIT
	return lerpf(lerpf(there, START - 0.45, 1.0 - pow(1.0 - clampf(back / 0.5, 0.0, 1.0), 2.0)), START, smoothstep(0.5, 1.4, back))

## The way from the bench to the hatch, for a room on the east side: where you are
## after so many metres (from the middle of the last cell), and which way you face.
static func route(s: float) -> Vector2:
	var straight := STAND - BEND
	if s < straight:
		return Vector2(STAND - s, -DOOR)
	var a := (s - straight) / BEND
	if a < PI / 2:
		return Vector2(BEND - BEND * sin(a), BEND - DOOR - BEND * cos(a))
	return Vector2(0.0, s - START)

static func heading(s: float) -> float:
	return PI / 2 * (1.0 + clampf((s - STAND + BEND) / (BEND * PI / 2), 0.0, 1.0))

func _pose(dt: float) -> void:
	var before := walked
	var run := distance(clock)
	var stroll := smoothstep(WALK, FETCH - 0.2, clock)
	walked = run + stroll * 5.1
	var about := smoothstep(GO - 0.4, GO + 0.45, clock) # round from the bench to the door
	var turn := smoothstep(TURN, TURN + 0.75, clock)
	var middle := fac.cell_pos(fac.exit_cell)
	var yours: Vector3 = starts[game.player] - middle
	for p: Player in starts:
		if not is_instance_valid(p):
			continue
		var you: bool = p == game.player
		var ahead: Vector2 = waits[p]
		var off: Vector3 = starts[p] - middle
		var over := maxf(run - START, 0.0)
		var s := lerpf(ahead.x, START + off.z, minf(run / START, 1.0)) + (over if you else over * 0.5)
		var behind := yours.z - off.z
		if behind > 0.5: # they let you past, and follow, one after the other
			behind += 1.3 * (1.0 if off.x > 0.0 else 0.0) * (1.0 - smoothstep(START - 8.0, START, run))
			s = maxf(ahead.x, minf(run, START) + yours.z - behind)
		var spot := route(s)
		var way := heading(s)
		# To the side: along the benches, single file at the door, then your own half of the hall
		var aside := ahead.y * (1.0 - smoothstep(ahead.x, ahead.x + 2.0, s)) + off.x * side * smoothstep(STAND + 1.5, START - 6.0, s)
		spot += Vector2(-cos(way), sin(way)) * aside
		var yaw := lerpf(-PI / 2 + 0.12 * sin(clock * 0.7 + ahead.x), heading(s + 0.7), about)
		if you:
			spot += Vector2(-5.1, 0.25) * (1.0 - stroll)
			yaw = lerpf(yaw, -0.45, 1.0 - smoothstep(BLIP + 0.35, WALK + 0.6, clock))
		p.position = middle + Vector3(spot.x * side, 0, spot.y)
		p.rotation.y = side * yaw * (1.0 - turn)
	var speed := (walked - before) / maxf(dt, 0.001) if clock < HIT else 0.0
	rush = clampf(speed / DASH, 0.0, 1.0) if clock < HIT else move_toward(rush, 0.0, dt * 3.0)
	var steps := int(stride)
	if clock < HIT:
		stride += (walked - before) / lerpf(0.72, 1.75, smoothstep(0.2, 1.0, rush))
	if int(stride) != steps:
		Sfx.play("step", lerpf(-19.0, -5.0, rush), randf_range(0.9, 1.1))
	panting.volume_db = lerpf(-40.0, -8.0, smoothstep(BACK, SHUT, clock)) - 26.0 * smoothstep(TURN, DARK + 6 * BANK, clock)
	panting.pitch_scale = lerpf(1.2, 1.9, rush) if clock < HIT else lerpf(1.7, 1.0, smoothstep(HIT, DARK, clock))
	_look(dt, turn)

## The camera: somebody at work, then a head on running shoulders, and then one
## that has hit a door. Kept apart from Game.jolt, which belongs to the run itself.
func _look(dt: float, turn: float) -> void:
	shock = move_toward(shock, 0.0, dt * 0.75)
	var hard := shock * shock
	var pace := rush if clock > BACK else rush * 1.25
	var sway := cos(stride * PI) * pace
	var land := absf(sin(stride * PI)) * pace # highest between footfalls
	var since := clock - HIT
	var flung := smoothstep(0.0, 0.07, since) * (1.0 - smoothstep(0.10, 0.75, since)) # head thrown back
	var buckle := smoothstep(0.12, 0.45, since) * (1.0 - smoothstep(0.6, 1.5, since)) # knees go
	var idle := 1.0 - smoothstep(SCAN, END - 0.1, clock) # still again for the hand-over
	var reading := smoothstep(RADAR, RADAR + 0.8, clock) * (1.0 - smoothstep(BLIP + 0.4, WALK + 0.7, clock))
	var bent := smoothstep(FETCH - 1.3, FETCH, clock) * (1.0 - smoothstep(LIFT + 0.1, LIFT + 0.9, clock))
	bent *= 1.0 - 0.4 * smoothstep(TAKE + 0.1, WEAR, clock) * (1.0 - smoothstep(REACH - 0.2, REACH + 0.7, clock)) # head up, to put it on
	var aside := smoothstep(FETCH - 0.9, FETCH, clock) * (1.0 - smoothstep(TAKE, WEAR, clock)) # looking at what lies on the right
	var start := smoothstep(BACK, BACK + 0.18, clock) * (1.0 - smoothstep(GO - 0.1, GO + 0.4, clock)) # up at the alarm
	var rattled := func(a: float, b: float) -> float: return sin(clock * a) * 0.6 + sin(clock * b + 1.3) * 0.4
	var cam := game.player.cam
	cam.position = Vector3(sway * 0.075, EYES + land * 0.13 - rush * 0.10 - buckle * 0.34 - bent * 0.10, 0)
	cam.position += Vector3(sin(clock * 0.9) * 0.012, sin(clock * 1.7) * 0.007, 0) * idle * (1.0 - rush) # weight from foot to foot
	cam.position += Vector3(rattled.call(71.0, 113.0), rattled.call(83.0, 127.0), 0) * (0.10 * hard + 0.012 * rush)
	cam.rotation.x = (0.035 * sin(clock * 0.8) - 0.03) * idle - 0.035 * rush + land * 0.045 + flung * 0.30 - buckle * 0.20
	cam.rotation.x += start * 0.20 - reading * 0.20 - bent * 0.36
	cam.rotation.y = 0.05 * sin(clock * 0.55) * (1.0 - turn) * (1.0 - bent) + sway * 0.03 + start * 0.30 * side - aside * 0.13
	cam.rotation.z = -sway * 0.045 + buckle * 0.11 - flung * 0.06
	cam.rotation += Vector3(rattled.call(67.0, 109.0), rattled.call(59.0, 97.0), rattled.call(53.0, 89.0)) * (0.075 * hard + 0.009 * rush)
	cam.fov = 75.0 + 9.0 * smoothstep(0.55, 1.0, rush)

# --- What is in your hands ---

## The radar in the left, until it has done its job; then the lidar in the right.
func _hold(at: Callable) -> void:
	var cam := game.player.cam
	var bob := Vector3(cos(stride * PI) * 0.03, -absf(sin(stride * PI)) * 0.035, 0) * rush
	# The radar
	var up := smoothstep(RADAR, RADAR + 0.7, clock) - smoothstep(FETCH - 1.1, FETCH - 0.5, clock)
	radar.visible = up > 0.01
	radar.position = Vector3(-0.10, lerpf(-0.60, -0.125, up), -0.40) + bob + Vector3(sin(clock * 1.3), sin(clock * 1.9), 0) * 0.003
	radar.rotation = Vector3(lerpf(-1.1, -0.34, up), 0.20, 0.05)
	var to := cam.global_transform.affine_inverse() * (fac.global_transform * fac.cradle).origin
	var bearing := atan2(to.x, -to.z)
	var turns := (clock - BLIP) / SWEEP
	var angle := bearing + TAU * turns
	radar.get_node("aerial").rotation.y = -angle
	radar.get_node("face/sweep").rotation.z = -angle
	var blip: Node3D = radar.get_node("face/blip")
	var age := fposmod(turns, 1.0)
	blip.visible = turns >= 0.0 and age < 0.85
	blip.position = Vector3(sin(bearing), cos(bearing), 0) * Research.DIAL * clampf(Vector2(to.x, to.z).length() / 9.0, 0.0, 0.9)
	blip.scale = Vector3.ONE * lerpf(1.5, 0.4, age)
	if at.call(RADAR):
		Sfx.play("swap", -14.0)
	for i in 3:
		if at.call(BLIP + i * SWEEP):
			Sfx.play("ping", -10.0)
	# The lidar: in its cradle, then with you
	var raised := smoothstep(RAISE, RAISE + 0.35, clock) - smoothstep(SCAN + SCAN_TIME + 0.15, END - 0.1, clock)
	var low := smoothstep(BACK, GO, clock)
	var gone := smoothstep(HIT, HIT + 0.4, clock)
	var where := Vector3(0.13, -0.17, -0.40).lerp(Vector3(0.27, -0.36, -0.42), low) + bob * 1.6
	var tilt := Vector3(0.05, 0.38, -0.08).lerp(Vector3(-0.25, 0.10, 0.10), low)
	where = where.lerp(Vector3(0.24, -0.72, -0.44), gone)
	if clock >= RAISE - 0.1:
		where = Vector3(0.24, lerpf(-0.62, -0.23, raised), -0.44)
		tilt = Vector3(lerpf(-0.9, 0.05, raised), 0.08, 0.0)
	var held := Transform3D(Basis.from_euler(tilt), where)
	var taken := smoothstep(LIFT, LIFT + 0.75, clock)
	if taken < 1.0:
		held = (cam.global_transform.affine_inverse() * fac.global_transform * fac.cradle).interpolate_with(held, taken)
		held.origin.y += 0.07 * sin(taken * PI)
	scanner.transform = held
	(scanner.get_child(1) as OmniLight3D).light_energy = 0.55 if clock > DARK else 0.05
	scanner.visible = clock < HIT + 0.4 or raised > 0.01
	# The hand that takes it
	var reach := smoothstep(REACH, LIFT - 0.05, clock)
	hand.visible = scanner.visible and reach > 0.0
	_grip(false)
	hand.transform = _over(held * GRIP, reach) if taken <= 0.0 else held * GRIP
	_bend(Research.WRISTS[0], Research.ELBOWS[0], 0)
	if at.call(LIFT):
		Sfx.play("pickup", -6.0, 0.85)
	if at.call(RAISE):
		Sfx.play("swap", -12.0)

const GRIP := Transform3D(Basis(Vector3(1, 0, 0), Vector3(0, 0.969, 0.247), Vector3(0, -0.247, 0.969)), Vector3(0, -0.115, 0.05)) ## the lidar's handle

const LOW := Transform3D(Basis(Vector3(0.921, 0, -0.389), Vector3(0, 1, 0), Vector3(0.389, 0, 0.921)), Vector3(0.34, -0.62, -0.18)) ## a hand out of sight
const PINCH := Transform3D(Basis(), Vector3(0.086, -0.004, 0.0)) ## the eyepiece's right edge
const LOOK := Transform3D(Basis(Vector3(0.980, 0, 0.199), Vector3(0.028, 0.990, -0.139), Vector3(-0.197, 0.142, 0.970)), Vector3(0.015, -0.055, -0.27)) ## held up for a glance
const WORN := Transform3D(Basis(), Vector3(0, 0, -0.056))

## The bench, seen from the camera: its top is at y = BENCH_TOP and its edge at z = BENCH_EDGE.
func _bench() -> Transform3D:
	return game.player.cam.global_transform.affine_inverse() * fac.global_transform * fac.cradle * Transform3D(Basis(), -Research.CRADLE)

const BENCH_TOP := 0.925
const BENCH_EDGE := 0.62
const SHOULDER := Vector3(0.26, -0.34, 0.16) ## seen from the camera
const SLEEVE := 0.062 ## how thick an arm is

## From out of sight to something on the bench: up in front of it, and then in over the edge.
func _over(to: Transform3D, share: float) -> Transform3D:
	var bench := _bench()
	var goal := bench.affine_inverse() * to.origin
	var edge := bench * Vector3(goal.x + 0.07, maxf(goal.y, BENCH_TOP) + 0.13, BENCH_EDGE + 0.10)
	var x := LOW.interpolate_with(to, smoothstep(0.25, 1.0, share))
	var a := LOW.origin.lerp(edge, share)
	x.origin = a.lerp(edge.lerp(to.origin, share), share)
	return x

## An elbow held high enough for the arm to rest on the edge, and not to go through it.
func _bend(wrist: Vector3, elbow: Vector3, which: int) -> void:
	var arm: Node3D = hand.get_child(which).get_node("arm")
	var into := _bench().affine_inverse() * hand.transform
	var w := into * wrist
	var e := into * elbow
	if w.z < BENCH_EDGE and e.z > w.z:
		var share := clampf((BENCH_EDGE + 0.02 - w.z) / (e.z - w.z), 0.05, 1.0)
		e.y = maxf(e.y, w.y + (BENCH_TOP + SLEEVE - w.y) / share)
	var back := into.affine_inverse() * e
	var turn := Quaternion((elbow - wrist).normalized(), (back - wrist).normalized())
	arm.transform = Transform3D(Basis(turn), wrist) * Transform3D(Basis(), -wrist)
	# And on to the shoulder, or there would be an end to it
	var upper: Node3D = hand.get_child(which).get_node("upper")
	var joint := hand.transform * (arm.transform * elbow)
	var along := SHOULDER - joint
	var up := Vector3.UP if absf(along.normalized().y) < 0.95 else Vector3.RIGHT
	upper.transform = hand.transform.affine_inverse() * Transform3D(Basis.looking_at(along, up) * Basis.from_scale(Vector3(1, 1, along.length())), joint)

## Which way the hand is closed: round a grip, or finger and thumb.
func _grip(pinch: bool) -> void:
	(hand.get_child(0) as Node3D).visible = not pinch
	(hand.get_child(1) as Node3D).visible = pinch

## The eyepiece: off the bench, on, and awake. What is left of it by the time the
## lidar is in your hand is nothing you would notice.
func _wear(at: Callable) -> void:
	var frame: Node3D = visor.get_node("frame")
	var view: MeshInstance3D = visor.get_node("view")
	var lying := game.player.cam.global_transform.affine_inverse() * fac.global_transform * fac.cradle * Transform3D(Basis(), -Research.CRADLE) * Research.EYEPIECE
	var up := smoothstep(TAKE, TAKE + 0.6, clock)
	var on := smoothstep(TAKE + 0.45, WEAR, clock)
	frame.transform = lying.interpolate_with(LOOK, up).interpolate_with(WORN, on)
	frame.visible = clock < WEAR + 0.05 # by now it is all behind the rim
	if clock < REACH:
		var out_to := smoothstep(FETCH, TAKE - 0.05, clock)
		var off := smoothstep(WEAR, WEAR + 0.4, clock)
		hand.visible = out_to > 0.0 and off < 1.0
		_grip(true)
		var from_above := Transform3D(Basis(Vector3.RIGHT, -0.45 * (1.0 - up)), Vector3.ZERO) # clear of what it lies on
		hand.transform = _over(frame.transform * PINCH * from_above, out_to).interpolate_with(LOW, off)
		_bend(Research.WRISTS[1], Research.ELBOWS[1], 1)
	var rim := smoothstep(WEAR - 0.25, WEAR, clock) * (1.0 - smoothstep(REACH - 0.4, REACH + 0.6, clock))
	view.visible = rim > 0.0
	var glass: ShaderMaterial = view.material_override
	glass.set_shader_parameter("rim", rim)
	var woke := clock - BOOT
	# One dip as it comes on, and then it settles: a flicker, not a flash
	var veil := smoothstep(0.0, 0.10, woke) * (1.0 - 0.75 * smoothstep(0.10, 0.18, woke) + 0.45 * smoothstep(0.24, 0.34, woke)) * (1.0 - smoothstep(0.4, 1.0, woke))
	glass.set_shader_parameter("veil", veil * 0.16)
	glass.set_shader_parameter("tint", 0.07 * smoothstep(WEAR - 0.02, WEAR + 0.05, clock) * (1.0 - smoothstep(BOOT + 0.1, BOOT + 0.8, clock)))
	glass.set_shader_parameter("line", woke / 0.45)
	glass.set_shader_parameter("dots", clampf((clock - DOTS) / 0.5, 0.0, 1.0))
	glass.set_shader_parameter("fade", 1.0 - smoothstep(REACH - 0.15, REACH + 0.1, clock))
	if at.call(TAKE):
		Sfx.play("pickup", -13.0, 1.35)
	if at.call(WEAR - 0.05):
		Sfx.play("dock", -20.0, 1.5)
	if at.call(BOOT):
		Sfx.play("flicker", -20.0, 1.3)
	for i in 5:
		if at.call(DOTS + i * 0.09):
			Sfx.play("tick", -22.0, 1.0 + i * 0.05)

func _eyepiece() -> void:
	var frame := Node3D.new()
	frame.name = "frame"
	visor.add_child(frame)
	_part(frame, Research.eyepiece())
	var pane := QuadMesh.new()
	pane.size = Vector2(2, 2) # the shader lays it over the whole view
	var view := _part(visor, pane)
	view.name = "view"
	view.extra_cull_margin = 100.0
	view.visible = false
	var glass := ShaderMaterial.new()
	glass.shader = load("res://shaders/eyepiece.gdshader")
	glass.render_priority = 100
	view.material_override = glass
	game.player.cam.add_child(visor)

# --- What somebody did to the cradle ---

func _trap() -> void:
	contact = Node3D.new()
	add_child(contact)
	contact.global_transform = fac.global_transform * fac.cradle * Transform3D(Basis(), Research.CONTACT - Research.CRADLE)
	_part(contact, Research.strip()).name = "strip"
	var bead := SphereMesh.new()
	bead.radius = 0.006
	bead.height = 0.012
	telltale = _part(self, bead)
	telltale.global_transform = fac.global_transform * fac.cradle * Transform3D(Basis(), Research.TELLTALE - Research.CRADLE)
	telltale.material_override = Looks.glow(Color(0.10, 0.42, 0.16))

## Nothing holds the switch any more: it falls to where the bench has it from now on.
func _spring(at: Callable) -> void:
	var t := clock - SPRING
	(contact.get_node("strip") as Node3D).rotation.z = Research.SPRUNG * (1.0 - exp(-t * 16.0) * cos(t * 38.0)) if t > 0.0 else 0.0
	if at.call(SPRING + 0.04):
		telltale.material_override = Looks.glow(Color(1.0, 0.58, 0.14))
		Sfx.play_at("relay", self, contact.global_position, -9.0, 12.0, 1.4)

## Also used by the tests, to have a look at it.
func _scanner() -> void:
	var m := MeshInstance3D.new()
	m.mesh = Research.lidar()
	scanner.add_child(m)
	var shine := OmniLight3D.new() # off the screen, onto its own back
	shine.light_color = Color(0.4, 1.0, 0.75)
	shine.light_energy = 0.55
	shine.omni_range = 0.6
	shine.position = Vector3(0, 0.10, 0.20)
	scanner.add_child(shine)
	scanner.visible = false
	game.player.cam.add_child(scanner)

func _radar() -> void:
	var glove := Research.glove(game.player.number)
	for pinch: bool in [false, true]:
		var closed := _part(hand, Research.glove(game.player.number, pinch, Research.HAND))
		_part(closed, Research.glove(game.player.number, pinch, Research.ARM)).name = "arm"
		_part(closed, Research.upper_arm(game.player.number)).name = "upper"
	hand.visible = false
	game.player.cam.add_child(hand)
	_part(radar, Research.radar())
	_part(radar, Research.aerial(), Vector3(0, 0.10, -0.035)).name = "aerial"
	var face := Node3D.new()
	face.name = "face"
	face.position = Vector3(0, 0.008, 0.0045)
	radar.add_child(face)
	_part(face, Research.dial())
	_part(face, Research.sweep(), Vector3(0, 0, 0.0008)).name = "sweep"
	var dot := SphereMesh.new()
	dot.radius = 0.0042
	dot.height = 0.0084
	dot.material = Looks.glow(Color(1.0, 0.45, 0.30))
	_part(face, dot, Vector3.ZERO).name = "blip"
	var other := _part(radar, glove, Vector3(0, -0.14, -0.03))
	other.scale.x = -1.0 # the left one
	var shine := OmniLight3D.new()
	shine.light_color = Color(1.0, 0.25, 0.15)
	shine.light_energy = 0.025
	shine.omni_range = 0.4
	shine.position = Vector3(0, 0.02, 0.10)
	radar.add_child(shine)
	radar.visible = false
	game.player.cam.add_child(radar)

func _part(on: Node3D, mesh: Mesh, at := Vector3.ZERO) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.mesh = mesh
	m.position = at
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	on.add_child(m)
	return m

# --- The panel ---

## A panel and the exit's release beside it, on a wall of their own.
func _stage() -> void:
	add_child(stage)
	stage.position = Vector3(0, -80, 0)
	var k := Kit.new()
	Research.release(k)
	_part(stage, k.mesh())
	var panel := Node3D.new()
	panel.name = "panel"
	panel.position = Vector3(-0.46, 0, 0.1)
	stage.add_child(panel)
	Furniture.dress(panel, "panel")
	k = Kit.new()
	Research.shutter(k)
	shutter = _part(stage, k.mesh(), Vector3(0.46, 0.40, 0.17))
	for i in 4:
		k = Kit.new()
		Research.bolt(k)
		var b := _part(stage, k.mesh(), Vector3(0.46 + (0.40 if i % 2 else -0.40), 0.20 - (i / 2) * 0.42, 0.20))
		b.rotation.y = 0.0 if i % 2 else PI
		bolts.append(b)
	var sign_mesh := _part(stage, Research.sign_words(), Vector3(0.46, 0.665, 0.222))
	sign_mesh.name = "sign"
	var lamp := SpotLight3D.new()
	lamp.name = "lamp"
	lamp.position = Vector3(-0.5, 1.5, 1.5)
	lamp.spot_range = 5.0
	lamp.spot_angle = 48.0
	lamp.shadow_enabled = true
	stage.add_child(lamp)
	lamp.look_at_from_position(stage.to_global(lamp.position), stage.to_global(Vector3(0.05, 0, 0)))
	var glow := OmniLight3D.new()
	glow.name = "glow"
	glow.position = Vector3(0.46, 0.72, 0.55)
	glow.omni_range = 2.2
	stage.add_child(glow)
	stage.add_child(eye)
	eye.fov = 48.0
	_locked(false)
	stage.visible = false

## Calm and green, or not.
func _locked(yes: bool) -> void:
	var red := Color(1.0, 0.10, 0.05)
	var lamp: SpotLight3D = stage.get_node("lamp")
	lamp.light_color = red if yes else Color(0.88, 0.97, 1.0)
	lamp.light_energy = 1.6 if yes else 5.0
	var glow: OmniLight3D = stage.get_node("glow")
	glow.light_color = red if yes else Color(0.35, 1.0, 0.72)
	glow.light_energy = 1.4 if yes else 0.12
	(stage.get_node("sign") as MeshInstance3D).material_override = Looks.glow(red) if yes else Looks.paint(Color(0.06, 0.03, 0.03), 0.6)
	var picture := Looks.crt(Color(0.85, 0.10, 0.05), 5.0, 1.0) if yes else Looks.crt(Color(0.12, 0.55, 0.38), 5.0)
	for m: MeshInstance3D in stage.get_node("panel").find_children("*", "MeshInstance3D", true, false):
		for i in m.mesh.get_surface_count():
			var was := m.mesh.surface_get_material(i) as ShaderMaterial
			if was and was.shader == load("res://shaders/crt.gdshader"):
				m.set_surface_override_material(i, picture)

## Two seconds of it: the shutter, four bolts, and red.
func _panel(at: Callable) -> void:
	if at.call(CUT):
		stage.visible = true
		eye.make_current()
	if at.call(BACK):
		stage.visible = false
		game.player.cam.make_current()
	if clock < CUT or clock >= BACK:
		return
	var t := clock - CUT
	var down := clampf((t - 0.45) / 0.16, 0.0, 1.0)
	shutter.scale.y = lerpf(0.06, 1.0, down * down)
	if at.call(CUT + 0.61):
		shock = 0.5
		Sfx.play("door_hit", -4.0, 1.25)
	for i in 4:
		var when := 0.72 + i * 0.13
		var home := clampf((t - when) / 0.05, 0.0, 1.0)
		bolts[i].position.x = 0.46 + (0.40 + 0.10 * (1.0 - home)) * (1.0 if i % 2 else -1.0)
		if at.call(CUT + when + 0.05):
			shock = 0.42
			Sfx.play("bolt", -3.0, 0.94 + i * 0.05)
	if at.call(LOCK):
		_locked(true)
		shock = 0.5
		Sfx.play("breaker", -4.0, 1.1)
		Sfx.play("buzzer", -9.0)
	var push := smoothstep(0.0, BACK - CUT, t)
	var hard := shock * shock * 0.05
	eye.position = Vector3(-0.22 + 0.16 * push, 0.10 + 0.08 * push, 2.25 - 0.27 * push) + Vector3(sin(clock * 71.0), sin(clock * 83.0), 0) * hard
	eye.rotation = Vector3(0.035, -0.13 + 0.05 * push, 0.02 + sin(clock * 59.0) * hard)

# --- Things that only exist while the power is on ---

## White light with a slow swell of red in it, until the power goes.
func _alarm() -> void:
	var on := clock >= BACK and clock < DARK
	var swell := 0.5 - 0.5 * cos(TAU * (clock - BACK) / FLASH) if on else 0.0
	for l in red_lamps:
		l.visible = on
		l.light_energy = 1.5 * swell
	for l in white_lamps:
		l.light_energy = 1.0 - 0.7 * swell if on else 1.0
	if clock > DARK and siren.playing: # it runs down with the power
		siren.pitch_scale = lerpf(1.0, 0.45, clampf((clock - DARK) / 1.6, 0.0, 1.0))
		siren.volume_db = lerpf(-13.0, -34.0, clampf((clock - DARK) / 1.6, 0.0, 1.0))

func _lights() -> void:
	var tube := Looks.glow(Color(0.93, 0.98, 1.0))
	for c in fac.cells:
		var far := roundi(fac.path_distance(fac.cell_pos(fac.exit_cell), fac.cell_pos(c)) / Facility.CELL)
		if far > 11 or fac.tunnels.has(c) or fac.is_catwalk(fac.kind_at(c)):
			continue
		while banks.size() <= mini(far, 7):
			banks.append([])
		var lit := Node3D.new()
		add_child(lit)
		lit.position = fac.cell_pos(c)
		var quarter := PI / 2 if (c.x + c.y) % 2 else 0.0
		var glass := Props.mesh(lit, Vector3(0, 2.945, 0), Vector3(1.2, 0.02, 0.32), tube)
		glass.rotation.y = quarter
		glass.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var l := OmniLight3D.new()
		l.light_color = Color(0.90, 0.96, 1.0)
		l.light_energy = 1.0
		l.omni_range = 5.5
		l.omni_attenuation = 1.1
		var yours := fac.kind_at(c) == Facility.Kind.DEVICES
		l.shadow_enabled = c.x == fac.exit_cell.x and far < 7 or yours
		l.light_volumetric_fog_energy = 0.25
		lit.add_child(l)
		l.position.y = 2.7
		white_lamps.append(l)
		fac.sight.watch(l)
		if yours or c.x == fac.exit_cell.x and far < 7:
			var r := OmniLight3D.new()
			r.light_color = Color(1.0, 0.07, 0.04)
			r.omni_range = 5.5
			r.visible = false
			r.light_volumetric_fog_energy = 0.4
			l.add_child(r)
			r.position.y = -0.1
			red_lamps.append(r)
		banks[mini(far, 7)].append(lit)
	fac.powered = true
	_ambient(1.0)

func _ambient(share: float) -> void:
	var env := game.look_env
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR if share > 0.0 else Environment.AMBIENT_SOURCE_DISABLED
	env.ambient_light_color = Color(0.80, 0.90, 1.0)
	env.ambient_light_energy = 0.30 * share

