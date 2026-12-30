class_name Intro
extends Node3D
## The opening: the end of a shift, the way home standing open, and then not.
## It plays in the building you are about to be locked in, and stops exactly
## where the run starts. Everyone in co-op watches their own.

signal done

const SHUT := 2.7 ## when the hatch starts to move
const SLAM := 3.8
const HIT := SLAM + 0.11 ## when you run into it
const TURN := 5.5
const DARK := 6.5 ## when the first bank of lights goes
const BANK := 0.24 ## seconds between banks
const RAISE := 10.9
const SCAN := 11.5
const SCAN_TIME := 0.4
const END := 12.6
const START := 15.0 ## metres of hallway to run
const JOG := 3.4 ## metres per second, until the hatch moves
const DASH := 6.0 ## and after
const PICK_UP := 0.35 ## seconds to get from one to the other
const EYES := 1.6

var game: Game
var fac: Facility
var clock := 0.0
var banks: Array[Array] = [] ## nearest the hatch first; each a list of nodes
var out := 0 ## banks that have gone dark
var hum: AudioStreamPlayer
var starts := {} ## player -> where they stand once it is over
var scanner := Node3D.new()
var walked := 0.0
var room := {} ## player -> metres of straight hallway behind where they end up
var stride := 0.0 ## steps taken
var rush := 0.0 ## 0 standing, 1 flat out
var shock := 0.0 ## how hard the camera is shaking
var panting: AudioStreamPlayer
var fired := 0.0

func _ready() -> void:
	fac = game.facility
	fac.set_hatch(true)
	hum = Sfx.loop("fluoro", self, -20.0)
	hum.play()
	panting = Sfx.loop("breath", self, -24.0)
	panting.play()
	_lights()
	_scanner()
	for p: Player in game.players.values():
		starts[p] = p.position
		var c := fac.cell_of(p.position)
		room[p] = 1.2
		while fac.is_open(c, c + Vector2i.UP):
			c += Vector2i.UP
			room[p] += Facility.CELL
	_pose(0.0)

func _process(dt: float) -> void:
	dt = minf(dt, 0.05) # building the map takes a moment: do not skip the start
	var before := clock
	clock += dt
	var at := func(when: float) -> bool: return before < when and clock >= when
	_pose(dt)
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
		fac.set_red_lights(true)
	for i in 2:
		if at.call(SLAM + 0.75 + i * 0.85):
			Sfx.play("klaxon", -5.0)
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
			panting.stop()
			game.hush(true)
	# Up comes the scanner, for one short look
	var up := smoothstep(RAISE, RAISE + 0.35, clock) - smoothstep(SCAN + SCAN_TIME + 0.15, END - 0.1, clock)
	scanner.visible = up > 0.01
	scanner.position = Vector3(0.24, lerpf(-0.62, -0.23, up), -0.44)
	scanner.rotation = Vector3(lerpf(-0.9, 0.05, up), 0.08, 0.0)
	if at.call(RAISE):
		Sfx.play("swap", -12.0)
	if clock > SCAN and fired < SCAN_TIME:
		var step := minf(dt, SCAN_TIME - fired)
		fired += step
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
	fac.set_hatch(false)
	fac.hatch_wheel.rotation.z = 0.0
	fac.set_red_lights(false)
	_ambient(0.0)
	game.player.lidar.beam.visible = false
	scanner.queue_free()
	queue_free()
	done.emit()

## How far everybody has run: a jog, then a dash once the hatch moves, up against
## it, and a stagger back to where the run starts.
static func distance(t: float) -> float:
	var early := minf(t, SHUT)
	var pick_up := clampf(t - SHUT, 0.0, PICK_UP)
	var late := clampf(t - SHUT - PICK_UP, 0.0, HIT - SHUT - PICK_UP)
	var there := JOG * early + JOG * pick_up + (DASH - JOG) * pick_up * pick_up / (2.0 * PICK_UP) + DASH * late
	if t <= HIT:
		return there
	var back := t - HIT
	return lerpf(lerpf(there, START - 0.45, 1.0 - pow(1.0 - clampf(back / 0.5, 0.0, 1.0), 2.0)), START, smoothstep(0.5, 1.4, back))

func _pose(dt: float) -> void:
	var before := walked
	walked = distance(clock)
	var turn := smoothstep(TURN, TURN + 0.75, clock)
	for p: Player in starts:
		if is_instance_valid(p):
			# Those at the back may have less hallway to come from
			var to_go := START - walked
			if to_go > 0.0:
				to_go *= minf(1.0, room[p] / START)
			p.position = starts[p] - Vector3(0, 0, to_go)
			p.rotation.y = PI * (1.0 - turn)
	var speed := (walked - before) / maxf(dt, 0.001) if clock < HIT else 0.0
	rush = clampf(speed / DASH, 0.0, 1.0) if clock < HIT else move_toward(rush, 0.0, dt * 3.0)
	var steps := int(stride)
	if clock < HIT:
		stride += (walked - before) / lerpf(1.0, 1.75, smoothstep(0.5, 1.0, rush))
	if int(stride) != steps:
		Sfx.play("step", lerpf(-14.0, -5.0, rush), randf_range(0.9, 1.1))
	panting.volume_db = lerpf(-19.0, -8.0, smoothstep(SHUT - 0.5, SHUT + 0.8, clock)) - 26.0 * smoothstep(TURN, DARK + 6 * BANK, clock)
	panting.pitch_scale = lerpf(1.5, 1.9, rush) if clock < HIT else lerpf(1.7, 1.0, smoothstep(HIT, DARK, clock))
	_look(dt, turn)

## The camera: a head on running shoulders, and then one that has hit a door.
## Kept apart from Game.jolt, which belongs to the run itself.
func _look(dt: float, turn: float) -> void:
	shock = move_toward(shock, 0.0, dt * 0.75)
	var hard := shock * shock
	var side := cos(stride * PI) * rush
	var land := absf(sin(stride * PI)) * rush # highest between footfalls
	var since := clock - HIT
	var flung := smoothstep(0.0, 0.07, since) * (1.0 - smoothstep(0.10, 0.75, since)) # head thrown back
	var buckle := smoothstep(0.12, 0.45, since) * (1.0 - smoothstep(0.6, 1.5, since)) # knees go
	var idle := 1.0 - smoothstep(SCAN, END - 0.1, clock) # still again for the hand-over
	var rattled := func(a: float, b: float) -> float: return sin(clock * a) * 0.6 + sin(clock * b + 1.3) * 0.4
	var cam := game.player.cam
	cam.position = Vector3(side * 0.075, EYES + land * 0.13 - rush * 0.10 - buckle * 0.34, 0)
	cam.position += Vector3(rattled.call(71.0, 113.0), rattled.call(83.0, 127.0), 0) * (0.10 * hard + 0.012 * rush)
	cam.rotation.x = (0.035 * sin(clock * 0.8) - 0.03) * idle - 0.035 * rush + land * 0.045 + flung * 0.30 - buckle * 0.20
	cam.rotation.y = 0.05 * sin(clock * 0.55) * (1.0 - turn) + side * 0.03
	cam.rotation.z = -side * 0.045 + buckle * 0.11 - flung * 0.06
	cam.rotation += Vector3(rattled.call(67.0, 109.0), rattled.call(59.0, 97.0), rattled.call(53.0, 89.0)) * (0.075 * hard + 0.009 * rush)
	cam.fov = 75.0 + 9.0 * smoothstep(0.55, 1.0, rush)

# --- Things that only exist while the power is on ---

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
		l.shadow_enabled = c.x == fac.exit_cell.x and far < 7
		l.light_volumetric_fog_energy = 0.25
		lit.add_child(l)
		l.position.y = 2.7
		banks[mini(far, 7)].append(lit)
	_ambient(1.0)

func _ambient(share: float) -> void:
	var env := game.look_env
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR if share > 0.0 else Environment.AMBIENT_SOURCE_DISABLED
	env.ambient_light_color = Color(0.80, 0.90, 1.0)
	env.ambient_light_energy = 0.30 * share

## The lidar itself: a grip, a lens, and a little screen to see it by.
func _scanner() -> void:
	var k := Kit.new()
	var dark := Looks.paint(Color(0.055, 0.06, 0.065), 0.55, 0.0, true)
	var case := Looks.paint(Color(0.15, 0.16, 0.14), 0.6, 0.0, true)
	var yellow := Looks.paint(Color(0.42, 0.31, 0.05), 0.55, 0.0, true)
	var steel := Looks.paint(Color(0.40, 0.41, 0.42), 0.4, 0.85, true)
	var face := Basis(Vector3.RIGHT, PI / 2)
	k.box(Vector3.ZERO, Vector3(0.11, 0.10, 0.24), case, false, Basis(), 0.010)
	k.box(Vector3(0, 0.0, -0.085), Vector3(0.118, 0.106, 0.018), yellow, false, Basis(), 0.004)
	for z in 6: # cooling fins: it runs hot
		k.box(Vector3(0, 0.058, -0.055 + z * 0.021), Vector3(0.086, 0.022, 0.007), steel, false, Basis(), 0.002)
	for x: float in [-0.046, 0.046]:
		k.box(Vector3(x, 0.0, 0.118), Vector3(0.012, 0.096, 0.016), dark, false, Basis(), 0.004) # guards beside the screen
		for y: float in [-0.041, 0.041]:
			k.cyl(Vector3(x, y, 0.127), 0.0042, 0.004, steel, false, face, -1.0, 6)
		k.pipe(Vector3(x, 0.036, -0.10), Vector3(x, 0.036, -0.215), 0.005, steel) # a cage round the lens
		k.pipe(Vector3(x, -0.036, -0.10), Vector3(x, -0.036, -0.215), 0.005, steel)
		k.pipe(Vector3(x, -0.036, -0.213), Vector3(x, 0.036, -0.213), 0.005, steel)
	for y: float in [-0.036, 0.036]:
		k.pipe(Vector3(-0.046, y, -0.213), Vector3(0.046, y, -0.213), 0.005, steel)
	k.cyl(Vector3(0, 0, -0.15), 0.036, 0.08, steel, false, face, -1.0, 24)
	k.ring(Vector3(0, 0, -0.19), 0.036, 0.007, dark, face)
	k.cyl(Vector3(0, 0, -0.188), 0.028, 0.006, Looks.glow(Color(0.75, 0.85, 1.0)), false, face, -1.0, 20)
	k.box(Vector3(0, -0.12, 0.05), Vector3(0.042, 0.17, 0.06), dark, false, Basis(Vector3.RIGHT, 0.25), 0.010)
	k.box(Vector3(0, -0.11, 0.05), Vector3(0.047, 0.05, 0.066), Looks.paint(Color(0.24, 0.23, 0.20), 0.85, 0.0, true), false, Basis(Vector3.RIGHT, 0.25), 0.012) # tape
	k.pipe(Vector3(-0.05, 0.02, -0.09), Vector3(-0.066, -0.03, 0.0), 0.005, dark) # a cable that has been mended
	k.pipe(Vector3(-0.066, -0.03, 0.0), Vector3(-0.05, -0.04, 0.09), 0.005, dark)
	k.cyl(Vector3(0.066, 0.0, 0.03), 0.020, 0.025, steel, false, Basis(Vector3.BACK, PI / 2), -1.0, 12)
	k.box(Vector3(0.083, -0.018, 0.03), Vector3(0.008, 0.055, 0.014), steel, false, Basis(), 0.003) # the crank
	k.cyl(Vector3(0.100, -0.04, 0.03), 0.009, 0.03, dark, false, Basis(Vector3.BACK, PI / 2))
	k.screen(Vector3(0, 0.012, 0.1215), Vector2(0.074, 0.050), Looks.crt(Color(0.25, 0.6, 0.45), 3.0))
	k.box(Vector3(0.030, -0.034, 0.121), Vector3(0.008, 0.008, 0.004), Looks.glow(Color(1.0, 0.25, 0.1)), false, Basis(), 0.0)
	var m := MeshInstance3D.new()
	m.mesh = k.mesh()
	scanner.add_child(m)
	var shine := OmniLight3D.new() # off the screen, onto its own back
	shine.light_color = Color(0.4, 1.0, 0.75)
	shine.light_energy = 0.55
	shine.omni_range = 0.6
	shine.position = Vector3(0, 0.10, 0.20)
	scanner.add_child(shine)
	scanner.visible = false
	game.player.cam.add_child(scanner)
