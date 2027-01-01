extends Node
## Measures the run for the exit. Not part of run.sh. One line of JSON per run:
##   godot --headless --fixed-fps 60 --path . res://tests/escape.tscn -- LEVEL FIRST_SEED SEEDS WHO
## and tests/escape.py runs many, several at a time, and adds them up.
##
## It begins at the alarm: the player by one of the panels, the entity anywhere at least
## 16 m of corridor from them. WHO is
##   watch    nobody there to find; for 75 s it only counts what the entity does
##   sprint   straight for the exit, come what may
##   walk     the same, but walking until it is after them
##   careful  knows where it is when it is within 30 m (it is loud, and there is the radar),
##            sprints while that is well off, walks when it is not, goes round a corner and
##            keeps still while it is in the way, and makes a dash for it when they would win
## Real players know less than the careful one, and have more ideas.

const DT := 1.0 / 60.0
const LONGEST := 120.0

class Trial extends Game:
	var caught := false
	func catch_player(_p: Player) -> void:
		caught = true

var g := Trial.new()
var f: Facility
var p: Player
var m: Monster
var exit := Vector3.ZERO
var goal := Vector3.ZERO
var gait := "sprint"
var think := 0.0
var fright := 0.0
var clock := 0.0

func _ready() -> void:
	Settings.persist = false
	Reach.online = false
	var a := OS.get_cmdline_user_args()
	g.skip_intro = true
	add_child(g)
	for i in int(a[2]):
		await _run(int(a[0]), int(a[1]) + i, a[3])
	get_tree().quit()

func _run(lv: int, number: int, who: String) -> void:
	g._begin(4000 + number, PackedInt32Array([1]), false, lv)
	seed(177 + number)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	f = g.facility
	p = g.player
	m = g.monster
	g.caught = false
	exit = f.cell_pos(f.exit_cell)
	for panel in f.panels.slice(1):
		g._panel_down(panel.index, false)
	g.rain_age = 150.0 # some puddles by now
	for i in 20:
		await get_tree().physics_frame
	var at: Panel3D = f.panels.pick_random()
	p.global_position = f.cell_pos(f.cell_of(at.global_position))
	var spot := exit
	for i in 200:
		spot = f.cell_pos(f.random_cell())
		if f.path_distance(spot, p.global_position) >= 16.0 and not f.dead_air(spot):
			break
	m.global_position = spot
	g._panel_down(0, false)
	g.end_hush()
	g.unseen = who == "watch"
	p.set_physics_process(who != "watch")
	var out := {level = lv, seed = number, who = who, start = f.path_distance(p.global_position, exit), its = f.path_distance(spot, exit), chases = 0, hunts = 0, held = 0.0,
		near = 0.0, tail = 0.0, mouth = 0.0, dist = [], rooms = 0, secs = 0.0, caught = false, out = false, caught_at = 0.0}
	goal = exit
	gait = "sprint"
	think = 0.0
	fright = 0.0
	clock = 0.0
	var was := m.state
	var room: Facility.Room = null
	while clock < (75.0 if who == "watch" else LONGEST):
		await get_tree().physics_frame
		clock += DT
		var far := f.path_distance(m.global_position, exit)
		if m.state != was:
			out.chases += 1 if m.state == Monster.S.CHASE else 0
			out.hunts += 1 if m.state == Monster.S.INVESTIGATE else 0
			was = m.state
		if clock > 30.0 or who != "watch": # it has had time to get wherever it wants to be
			out.secs += DT
			out.near += DT if m.global_position.distance_to(exit) < 10.0 else 0.0
			out.mouth += DT if far < 16.0 else 0.0
			if Engine.get_physics_frames() % 30 == 0:
				out.dist.append(far)
		if m.state == Monster.S.FRENZY or m.state == Monster.S.HAVOC:
			if m.arena and m.arena != room and m.arena.rect.has_point(f.cell_of(m.global_position)):
				room = m.arena
				out.rooms += 1 if clock > 30.0 else 0
		if who == "watch":
			continue
		if g.caught:
			out.caught = true
			out.caught_at = f.path_distance(p.global_position, exit)
			break
		if p.global_position.z > exit.z + 1.5:
			out.out = true
			break
		if who == "careful":
			_think()
		else:
			gait = "sprint" if m.state == Monster.S.CHASE else who
		_go()
	for k: String in ["forward", "sprint", "crouch"]:
		_hold(k, false)
	out.clock = clock
	print("RUN ", JSON.stringify(out))

func _hold(action: String, on: bool) -> void:
	if on != Input.is_action_pressed(action):
		if on:
			Input.action_press(action)
		else:
			Input.action_release(action)

func _go() -> void:
	var here := f.cell_of(p.global_position)
	var there := f.cell_of(goal)
	var to := goal - p.global_position
	if here == there and goal == exit:
		to = Vector3.BACK
	elif here != there:
		var path := f.route(p.global_position, goal)
		if path.size() < 2:
			goal = p.global_position
			return
		var next := Vector2i(path[1])
		var barrier := f.blast_door_at(here, next)
		if barrier:
			g.request_door(barrier.index, false)
		var way := (f.cell_pos(next) - f.cell_pos(here)).normalized()
		var off := (p.global_position - f.cell_pos(here)).slide(way).slide(Vector3.UP)
		to = (f.cell_pos(next) if off.length() < 0.35 else f.cell_pos(here) + way * 0.3) - p.global_position
	var go := gait != "still" and to.length() > 0.3
	if go:
		p.rotation.y = lerp_angle(p.rotation.y, atan2(-to.x, -to.z), 0.25)
	_hold("forward", go)
	_hold("sprint", go and gait == "sprint")
	_hold("crouch", gait in ["creep", "still"])

func _think() -> void:
	think -= DT
	fright -= DT
	if think > 0.0:
		return
	think = 0.3
	var by := f.path_distance(m.global_position, p.global_position)
	var mine := f.path_distance(p.global_position, exit)
	var its := f.path_distance(m.global_position, exit)
	var after := (m.state == Monster.S.CHASE or m.state == Monster.S.INVESTIGATE) and by < 30.0
	var ahead := f.route(p.global_position, exit).has(Vector2(f.cell_of(m.global_position)))
	var coming := f.route(m.global_position, exit).has(Vector2(f.cell_of(goal))) # where it may well come past
	var quick := "sprint" if p.global_position.distance_to(m.global_position) > 18.0 else "walk"
	if m.state == Monster.S.STUN or by > 30.0 or (not ahead and (mine <= 12.0 or mine + (3.0 if after else 6.0) < its)): # they would win
		goal = exit
		gait = "sprint"
	elif after:
		fright = 4.0
		if goal == exit or p.global_position.distance_to(goal) < 2.0 and by < 16.0:
			goal = _away()
		gait = "sprint" if by < 20.0 and p.global_position.distance_to(goal) > 2.0 else ("creep" if p.global_position.distance_to(goal) > 2.0 else "still")
	elif fright > 0.0:
		gait = quick if p.global_position.distance_to(goal) > 2.0 else "still"
	elif by <= 18.0 and (clock < 75.0 or by <= 12.0): # too close to go on: out of its sight, and wait
		if goal == exit or p.global_position.distance_to(goal) < 2.0 and (coming or not _hidden(p.global_position)):
			goal = _away()
		gait = quick if p.global_position.distance_to(goal) > 2.0 else "still"
	else:
		goal = exit
		gait = "walk"

func _hidden(at: Vector3) -> bool:
	var q := PhysicsRayQueryParameters3D.create(m.global_position + Vector3.UP * 1.3, at + Vector3.UP * 1.3, 1)
	return not p.get_world_3d().direct_space_state.intersect_ray(q).is_empty()

## Further from it than they are now, without going past it, and out of its sight.
func _away() -> Vector3:
	var best := p.global_position
	var worth := -INF
	var its := Vector2(f.cell_of(m.global_position))
	var its_way := f.route(m.global_position, exit)
	for i in 24:
		var at := f.cell_pos(f.random_cell_near(f.cell_of(p.global_position), 5))
		var far := f.path_distance(p.global_position, at)
		var w := minf(30.0, f.path_distance(m.global_position, at)) - far * 0.6 + (12.0 if _hidden(at) else 0.0) - (100.0 if f.route(p.global_position, at).has(its) else 0.0) - (15.0 if its_way.has(Vector2(f.cell_of(at))) else 0.0)
		if w > worth:
			worth = w
			best = at
	return best
