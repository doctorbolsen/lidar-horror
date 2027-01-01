extends Node
## Measures how dangerous the entity is: somebody believable plays whole runs, and every
## catch is counted but not the end, so that the later panels get measured as often as
## the first. Not part of run.sh. One line of JSON per run and number of panels lost:
##   godot --headless --fixed-fps 60 --path . res://tests/danger.tscn -- LEVEL FIRST_SEED SEEDS [rain]
## and tests/danger.py runs all of it, several at a time, and adds it up.
##
## The player does not know where the panels are: they go through the rooms nearest first,
## light up what is ahead, crank, brush against things, creep now and then, fail one hack
## in four, back off when their heart warns them, and run, turn a corner and hide when
## chased. They use neither the lights, the speakers nor the tracker, so a good player
## does better than this. Four times in five that they hear it close by they press
## themselves to the wall, keep still, and hold their breath while it is near.
## A catch is `unheard` if nothing of it could be heard in the 15 s before it found them,
## and `sudden` if the first of it came less than a second before. Their own heartbeat,
## within 8 m, does not count. All blast doors start open and airlocks do not hold them up.

var longest := 1800.0 ## seconds of one run
const DT := 1.0 / 60.0
const FAILS := 0.25

class Trial extends Game:
	var caught := 0
	## It lets go at once, and is put far away.
	func catch_player(_p: Player) -> void:
		caught += 1

var g := Trial.new()
var f: Facility
var p: Player
var m: Monster
var stage := {}
var heard_wait := 0.0
var clock := 0.0
var rain := false
# What the player is up to
var goal := Vector2i.ZERO
var been := {} ## rooms they have looked into
var known := {} ## panels they have found
var idle := 0.0
var creep := 0.0
var dash := 0.0
var scared := 0.0
var hide := 0.0
var back_off := 0.0
var hacking := -1.0
var at_work: Panel3D
var light := 0.0
var wallow := 0.0
var _last := Vector2i(-1, -1)
var breath := false ## there was no such thing in versions before 0.20
var heard_at := -99.0 ## when something of the entity could last be heard
var heard_from := -99.0 ## and since when, with no gap of 8 s
var found_after := -1.0 ## how long they had heard it when it found them; below 0: not at all
var freeze := 0.0
var alert := true
var held := 0.0
var quiet := 0.0 ## seconds since it was last within 12 m, by corridor
var longest_quiet := 0.0
var below := false ## it is in the maintenance tunnels. The player here never is: see tests/tunnels.gd

func _ready() -> void:
	Settings.persist = false
	Reach.online = false
	breath = InputMap.has_action("breath") and OS.get_environment("DANGER_DEAF") == "" # DANGER_DEAF=1: pays its sounds no heed
	var a := OS.get_cmdline_user_args()
	rain = a.size() > 3 and a[3] == "rain"
	if OS.get_environment("DANGER_SECS") != "":
		longest = float(OS.get_environment("DANGER_SECS"))
	g.skip_intro = true
	add_child(g)
	NoiseBus.noise_made.connect(_noise)
	get_tree().node_added.connect(_sound)
	for i in int(a[2]):
		await _run(int(a[0]), int(a[1]) + i)
	get_tree().quit()

func _noise(pos: Vector3, radius: float, _by: bool) -> void:
	if m == null or heard_wait > 0.0 or m.tired > 0.0 or m.docile > 0.0 or m.grace() or f.dead_air(pos) or f.dead_air(m.global_position):
		return
	var far: float = radius * m._now(Tuning.HEARING) * g.rules.hearing
	if g.get("raining"):
		far *= (Tuning as Script).get_script_constant_map().get("RAIN_HEARING", 1.0)
	if m.global_position.distance_to(pos) <= far:
		heard_wait = 5.0 # cranking is one noise, not ten
		stage.heard += 1

## Something of its makes a sound. Loud enough, where the player is?
func _sound(n: Node) -> void:
	if not n is AudioStreamPlayer3D:
		return
	await get_tree().process_frame # where it is and what it plays are set after this
	if not is_instance_valid(n) or m == null or not String(n.bus).begins_with("entity"):
		return
	var a := n as AudioStreamPlayer3D
	var far := maxf(1.0, a.global_position.distance_to(p.global_position))
	if far >= a.max_distance or f.dead_air(p.global_position) or a.volume_db + linear_to_db(a.unit_size / far) + linear_to_db(1.0 - far / a.max_distance) < -25.0:
		return
	if clock - heard_at > 8.0:
		heard_from = clock
		alert = randf() < 0.8
	heard_at = clock

func _new_stage() -> Dictionary:
	return {secs = 0.0, near10 = 0.0, near20 = 0.0, path10 = 0.0, path20 = 0.0, chases = 0, caught = 0, heard = 0, threat = 0.0, angry = 0.0, chased = 0.0, unheard = 0, sudden = 0, held = 0.0, trips = 0, under = 0.0}

func _run(lv: int, number: int) -> void:
	g._begin(9000 + number, PackedInt32Array([1]), false, lv)
	seed(77 + number)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	f = g.facility
	p = g.player
	m = g.monster
	m.sniff_wait = randf_range(Tuning.SNIFF_REST.x, Tuning.SNIFF_REST.y)
	m.drag_wait = randf_range(Tuning.DRAG_REST.x, Tuning.DRAG_REST.y)
	m.hang_wait = randf_range(Tuning.HANG_REST.x, Tuning.HANG_REST.y)
	m.chew_wait = randf_range(Tuning.CHEW_REST.x, Tuning.CHEW_REST.y)
	m.frenzy_wait = randf_range(Tuning.FRENZY_REST.x, Tuning.FRENZY_REST.y)
	for a in f.airlocks:
		f.set_blast_door(a[2].index, false)
	been = {}
	known = {}
	idle = 0.0; creep = 0.0; dash = 0.0; scared = 0.0; hide = 0.0; back_off = 0.0; hacking = -1.0
	goal = f.cell_of(p.global_position)
	clock = 0.0
	heard_at = -99.0; heard_from = -99.0; found_after = -1.0; freeze = 0.0; quiet = 0.0; longest_quiet = 0.0
	g.caught = 0
	stage = _new_stage()
	var all := f.panels.size()
	var left := all
	var first := -1.0
	var first_chase := -1.0
	var was := Monster.S.WANDER
	while clock < longest:
		await get_tree().physics_frame
		clock += DT
		heard_wait -= DT
		if g.raining and not rain: # to compare with: it never came on, and no puddle grows
			g.raining = false
		if g.caught > stage.caught: # somewhere else entirely, and it starts again
			stage.caught = g.caught
			stage.unheard += 1 if found_after < 0.0 else 0
			stage.sudden += 1 if found_after >= 0.0 and found_after < 1.0 else 0
			freeze = 0.0
			m.global_position = _far_from(p.global_position)
			m.timer = 0.0
			m.tired = 8.0
			scared = 0.0
			hide = 0.0
			p.stamina = 1.0
			was = Monster.S.KILL
		# What there is to know
		var d := p.global_position.distance_to(m.global_position)
		var by := m.burrow.between(p.global_position, m.global_position)
		if Crawlways.inside(m.global_position):
			stage.under += DT
			stage.trips += 0 if below else 1
		below = Crawlways.inside(m.global_position)
		stage.secs += DT
		stage.near10 += DT if d < 10.0 else 0.0
		stage.near20 += DT if d < 20.0 else 0.0
		stage.path10 += DT if by <= 10.0 else 0.0
		stage.path20 += DT if by <= 20.0 else 0.0
		stage.threat += DT * m.threat()
		stage.angry += DT * m.aggression
		stage.held += DT if p.get("holding") == true else 0.0
		quiet = 0.0 if by <= 12.0 else quiet + DT
		longest_quiet = maxf(longest_quiet, quiet)
		if first < 0.0 and by <= 10.0:
			first = clock
		if m.state == Monster.S.CHASE:
			stage.chased += DT
			if was != Monster.S.CHASE:
				stage.chases += 1
				found_after = clock - heard_from if clock - heard_at < 15.0 else -1.0
				if first_chase < 0.0:
					first_chase = clock
		was = m.state
		_play(d, by)
		if g.panels_left != left or clock >= longest:
			_report(lv, number, all - left, first, first_chase, g.panels_left == left)
			left = g.panels_left
			g.caught = 0
			stage = _new_stage()
			if left <= 0:
				break
	_let_go()
	m = null

func _report(lv: int, number: int, lost: int, first: float, first_chase: float, unfinished: bool) -> void:
	stage.merge({level = lv, seed = number, lost = lost, first = first, first_chase = first_chase, quiet = longest_quiet, clock = clock, unfinished = unfinished, rain = g.get("raining") == true})
	print("RUN ", JSON.stringify(stage))

func _far_from(at: Vector3) -> Vector3:
	var best := at
	for i in 30:
		var c := f.cell_pos(f.random_cell())
		if f.path_distance(at, c) > f.path_distance(at, best):
			best = c
	return best

# --- The player ---

func _let_go() -> void:
	for k: String in ["forward", "sprint", "crouch", "use_tool", "crank"] + (["breath"] if breath else []):
		_hold(k, false)

func _hold(action: String, on: bool) -> void:
	if on != Input.is_action_pressed(action):
		if on:
			Input.action_press(action)
		else:
			Input.action_release(action)

func _play(d: float, by: float) -> void:
	var here := f.cell_of(p.global_position)
	var chased := m.state == Monster.S.CHASE and m.prey == p and d < 30.0
	if here != _last:
		_last = here
		if f.room_of.get(here, -1) >= 0:
			been[f.room_of[here]] = true
		for panel in f.panels:
			if f.path_distance(p.global_position, panel.global_position) <= 12.0:
				known[panel] = true
	if Engine.get_physics_frames() % 1200 == 0: # a look at the radar
		for panel in f.panels:
			if panel.global_position.distance_to(p.global_position) < Tuning.RADAR_RANGE and randf() < Tuning.RADAR_INSTALLATION_CHANCE:
				known[panel] = true
	idle -= DT
	creep -= DT
	dash -= DT
	hide -= DT
	back_off -= DT
	scared = scared + DT if chased else 0.0
	# It is close by. Against the wall, and not a sound
	if breath:
		if chased or clock - heard_at > 7.0:
			freeze = 0.0
		elif alert and clock - heard_from > 0.6 and d < 14.0:
			freeze = minf(30.0, freeze + DT)
		if freeze > 0.0 and freeze < 30.0:
			_keep_still(here, d)
			return
		_hold("breath", false)
	# Chased: a moment of fright, then off to somewhere further from it, and hide there
	if chased:
		if hacking >= 0.0:
			_stop_hack()
		if scared > 0.6 and (hide <= 0.0 or here == goal):
			goal = _way_out_of_it(here)
			hide = 14.0
			idle = 0.0
	elif hide > 0.0:
		if here == goal: # round the corner and down on the floor
			idle = maxf(idle, 0.1)
	elif hacking >= 0.0:
		hacking -= DT
		if hacking < 0.0:
			_finish_hack()
	elif back_off <= 0.0 and (d < Tuning.HEART_RANGE or by <= 8.0) and randf() < DT * 2.0: # their heart warns them
		back_off = 9.0
		goal = _way_out_of_it(here)
		idle = 0.0
	elif back_off > 0.0:
		if here == goal:
			idle = maxf(idle, 0.1)
	else:
		_errand(here)
	if not chased and hacking < 0.0 and randf() < DT / 45.0: # careless now and then
		p.make_noise(randf_range(Tuning.NOISE_SCRAPE, Tuning.NOISE_BUMP))
	if creep <= 0.0 and randf() < DT / 40.0:
		creep = randf_range(4.0, 10.0)
	if dash <= 0.0 and randf() < DT / 50.0:
		dash = 2.0
	var calm := not chased and hide <= 0.0 and back_off <= 0.0
	var go := idle <= 0.0 and hacking < 0.0 and here != goal and not (chased and scared < 0.6)
	if go:
		_step(here)
	_hold("forward", go)
	_hold("sprint", go and (chased or hide > 8.0 or (calm and dash > 0.0)))
	_hold("crouch", not chased and (back_off > 0.0 or (hide > 0.0 and hide <= 8.0) or (calm and creep > 0.0)))
	light = fmod(light + DT, 4.0)
	var low: bool = p.lidar.charge < 0.15 or (Input.is_action_pressed("crank") and p.lidar.charge < 0.95)
	_hold("crank", calm and low and hacking < 0.0)
	_hold("use_tool", calm and not low and light < 1.6 and hacking < 0.0)

func _keep_still(here: Vector2i, d: float) -> void:
	if hacking >= 0.0:
		_stop_hack()
	goal = here
	idle = 2.0
	for k: String in ["sprint", "use_tool", "crank"]:
		_hold(k, false)
	var side := Vector3.RIGHT if f.is_open(here, here + Vector2i.DOWN) or f.is_open(here, here + Vector2i.UP) else Vector3.BACK
	var off := (p.global_position - f.cell_pos(here)).dot(side)
	var tuck := absf(off) < 1.15 and freeze < 2.5
	if tuck:
		var to := side * (1.0 if off >= 0.0 else -1.0)
		p.rotation.y = lerp_angle(p.rotation.y, atan2(-to.x, -to.z), 0.25)
	_hold("crouch", true)
	_hold("forward", tuck)
	_hold("breath", not tuck and d < 7.0)

func _step(here: Vector2i) -> void:
	var path := f.route(p.global_position, f.cell_pos(goal))
	if path.size() < 2:
		goal = here
		return
	var next := Vector2i(path[1])
	var barrier := f.blast_door_at(here, next)
	if barrier:
		g.request_door(barrier.index, false)
	var way := (f.cell_pos(next) - f.cell_pos(here)).normalized()
	var off := (p.global_position - f.cell_pos(here)).slide(way).slide(Vector3.UP)
	var to := (f.cell_pos(next) if off.length() < 0.35 else f.cell_pos(here) + way * 0.3) - p.global_position
	p.rotation.y = lerp_angle(p.rotation.y, atan2(-to.x, -to.z), 0.25)

## The next thing to do when nothing is the matter.
func _errand(here: Vector2i) -> void:
	if idle > 0.0:
		return
	var best := INF
	var want := here
	for panel: Panel3D in known:
		if panel.dead:
			continue
		var c := f.cell_of(panel.global_position)
		if c == here and p.global_position.distance_to(f.cell_pos(c)) < 1.4:
			if panel.cooldown > 0.0:
				break
			at_work = panel
			hacking = randf_range(7.0, 18.0)
			p.busy = true
			return
		var far := f.path_distance(p.global_position, f.cell_pos(c))
		if panel.cooldown <= 0.0 and far < best:
			best = far
			want = c
	if want == here:
		if here != goal: # on the way to some room already
			return
		for i in f.rooms.size():
			if been.has(i):
				continue
			var far := f.path_distance(p.global_position, f.cell_pos(m._middle(i))) * randf_range(0.7, 1.5)
			if far < best and m._middle(i) != here:
				best = far
				want = m._middle(i)
		if want == here: # all of them: look again
			been = {}
			want = f.random_cell()
		elif randf() < 0.5:
			idle = randf_range(1.0, 5.0)
	goal = want

func _stop_hack() -> void:
	hacking = -1.0
	p.busy = false

func _finish_hack() -> void:
	p.busy = false
	if at_work.dead:
		return
	var ok := randf() >= FAILS
	g.report_hack(at_work.index, ok)
	if not ok: # not a good place to be just now
		hide = 13.9
		goal = _way_out_of_it(f.cell_of(p.global_position), 3)

## Somewhere they can get to well before it, and not past it.
func _way_out_of_it(here: Vector2i, steps := 5) -> Vector2i:
	var best := here
	var best_worth := -INF
	var its := f.cell_of(m.global_position)
	for i in 14:
		var c := f.random_cell_near(here, steps + 2)
		var path := f.route(p.global_position, f.cell_pos(c))
		if path.size() < steps:
			continue
		var worth := f.path_distance(m.global_position, f.cell_pos(c)) - f.path_distance(p.global_position, f.cell_pos(c))
		var first := (f.cell_pos(Vector2i(path[1])) - p.global_position).normalized()
		if path.slice(1).has(Vector2(its)) or first.dot(p.global_position.direction_to(m.global_position)) > 0.4:
			worth -= 100.0
		for k in range(2, path.size()): # corners are good
			worth += 3.0 if path[k] - path[k - 1] != path[k - 1] - path[k - 2] else 0.0
		if worth > best_worth:
			best_worth = worth
			best = c
	return best
