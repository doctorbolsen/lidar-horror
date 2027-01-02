extends Node
## Measures how hard each difficulty is for a group: one or four people play whole runs up
## to the last panel, and fetch whoever is caught. Not part of run.sh. One line per run:
##   godot --headless --fixed-fps 20 --path . res://tests/crew.tscn -- LEVEL PEOPLE FIRST_SEED SEEDS [loud]
## and tests/crew.py runs all of it, several at a time, and adds it up.
##
## They go in pairs through the rooms nearest to them, and tell each other about the panels they
## find. Walking is silent; now and then they crank, brush against things or sprint. One
## hack in four fails. Every other time that they hear it close by they press themselves
## to the wall, and hold their breath while it is near. Chased, they run as long as their
## legs carry them, turn corners and hide. Everybody goes to fetch whoever
## was caught, to take them to the cloning chamber, and go on. They use neither the radar, the lights, the
## speakers, the tracker nor the tunnels: good players do better than this.
## "loud" are beginners: twice as much noise, and only one time in five do they hide.
## Alone, a catch costs them nothing but is counted, so that late panels are measured too.
const Help := preload("res://tests/clone_help.gd")
const DT := 1.0 / 60.0
const LONGEST := 1500.0
const FAILS := 0.25
const GROPE := 1.9 ## metres a second in the dark, scanning as they go
const MET := 12.0 ## metres of corridor

class Trial extends Game:
	var caught := 0
	var bots := 1
	var last: Player
	func catch_player(p: Player) -> void:
		caught += 1
		last = p
		if bots > 1:
			super(p)
	func _check_over() -> void:
		pass

class Bot:
	var p: Player
	var goal := Vector2i.ZERO
	var legs := 1.0
	var lungs := 1.0
	var idle := 0.0
	var hacking := -1.0
	var work: Panel3D
	var scared := 0.0
	var hide := 0.0
	var alert := true
	var told := false
	var crank := 0.0 ## seconds of it left
	var crank_wait := 0.0
	var click := 0.0
	var dash := 0.0
	var aside := 0.0
	var duty := 0 ## whose body they are after

var g := Trial.new()
var f: Facility
var m: Monster
var crew: Array[Bot] = []
var loud := false ## people who have never played it before
var been := {}
var known := {}
var bodies := {} ## id -> what has become of fetching them
var out := {}

func _ready() -> void:
	Settings.persist = false
	Reach.online = false
	var a := OS.get_cmdline_user_args()
	loud = a.size() > 4
	g.skip_intro = true
	add_child(g)
	for i in int(a[3]):
		await _run(int(a[0]), int(a[1]), int(a[2]) + i)
	get_tree().quit()

func _run(lv: int, people: int, number: int) -> void:
	g.bots = people
	g.caught = 0
	g._begin(9000 + number, PackedInt32Array(range(1, people + 1)), false, lv)
	seed(77 + number)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	g.set_physics_process(false)
	g.tips.close()
	f = g.facility
	m = g.monster
	for a in f.airlocks:
		f.set_blast_door(a[2].index, false)
	crew.clear()
	been = {}
	known = {}
	bodies = {}
	for p: Player in g.players.values():
		p.set_physics_process(false)
		var b := Bot.new()
		b.p = p
		b.goal = f.cell_of(p.global_position)
		b.crank_wait = randf_range(10.0, 30.0)
		crew.append(b)
	out = {level = lv, people = people, seed = number, first = -1.0, met = 0, chases = 0, caught = 0, fetched = 0, fetch_cost = 0, fetches = 0, back = 0, at20 = [], at40 = [], under = 0.0, trips = 0, won = false, lost = false, first_caught = -1.0, panels = 0, states = {}}
	var clock := 0.0
	var apart := 99.0
	var by := INF
	var was := Monster.S.WANDER
	var below := false
	var kills: Array[Array] = []
	while clock < LONGEST:
		await get_tree().physics_frame
		clock += DT
		if g.caught > out.caught:
			out.caught = g.caught
			if out.first_caught < 0.0:
				out.first_caught = clock
				out.panels = f.panels.size() - g.panels_left
			if people == 1:
				g.last.global_position = _far_from(m.global_position)
				crew[0].goal = f.cell_of(g.last.global_position)
				crew[0].hacking = -1.0
				m.tired = 8.0
			else:
				kills.append([g.last.global_position, clock, 0])
				for id: int in bodies: # a fetch that cost another
					if bodies[id].open and bodies[id].by.has(g.last.peer_id):
						bodies[id].cost = true
				bodies[g.last.peer_id] = {open = true, cost = false, by = []}
		for k in kills:
			for step in 2:
				if k[2] == step and clock - k[1] > 20.0 * (step + 1):
					k[2] = step + 1
					out["at%d" % (20 * (step + 1))].append(roundi(m.burrow.between(m.global_position, k[0])))
		if Engine.get_physics_frames() % 10 == 0:
			by = INF
			for p in g.living():
				by = minf(by, m.burrow.between(m.global_position, p.global_position))
		if by <= MET:
			if apart > 10.0:
				out.met += 1
			apart = 0.0
			if out.first < 0.0:
				out.first = clock
		else:
			apart += DT
		if m.state == Monster.S.CHASE and was != Monster.S.CHASE:
			out.chases += 1
		if m.state != was:
			out.states[m.state] = out.states.get(m.state, 0) + 1
		was = m.state
		if Crawlways.inside(m.global_position):
			out.under += DT
			out.trips += 0 if below else 1
		below = Crawlways.inside(m.global_position)
		_duties()
		for b in crew:
			if b.p.alive:
				_play(b)
			if b.p.thief: # nobody is looking
				b.p.thief.set_process(not b.p.alive)
		if g.panels_left <= 0:
			out.won = true
			break
		if g.living().is_empty():
			out.lost = true
			break
	for id: int in bodies:
		if bodies[id].open and bodies[id].cost: # never got there
			_close(id, false)
	out.clock = clock
	out.left = g.panels_left
	print("RUN ", JSON.stringify(out))
	g.to_menu()
	await get_tree().process_frame

func _close(id: int, back: bool) -> void:
	bodies[id].open = false
	out.fetches += 1
	out.back += int(back)
	out.fetch_cost += int(bodies[id].cost)

func _far_from(at: Vector3) -> Vector3:
	var best := at
	for i in 30:
		var c := f.cell_pos(f.random_cell())
		if f.path_distance(at, c) > f.path_distance(at, best):
			best = c
	return best

## Everybody who has nothing of the kind to do goes for the body, as friends do.
func _duties() -> void:
	if Engine.get_physics_frames() % 30:
		return
	for id: int in bodies:
		if bodies[id].open and g.players[id].alive:
			_close(id, true)
	for b in crew:
		if b.duty and (not b.p.alive or g.in_tank == b.duty or g.players[b.duty].alive or g.carried.values().has(b.duty) and g.carried.get(b.p.peer_id) != b.duty):
			b.duty = 0
	for id: int in g.remains:
		var on := crew.filter(func(b: Bot) -> bool: return b.duty == id)
		if on.size() >= 3 or not g.remains[id].can_go():
			continue
		var best: Bot = null
		var far := INF
		for b in crew:
			var d := f.path_distance(b.p.global_position, g.remains[id].global_position)
			if b.p.alive and b.duty == 0 and not g.carried.has(b.p.peer_id) and d < far:
				far = d
				best = b
		if best:
			best.duty = id
			if bodies.has(id) and best.p.peer_id not in bodies[id].by:
				bodies[id].by.append(best.p.peer_id)

func _play(b: Bot) -> void:
	var p := b.p
	var here := f.cell_of(p.global_position)
	var d := p.global_position.distance_to(m.global_position)
	var chased := m.state == Monster.S.CHASE and m.prey == p
	if f.room_of.get(here, -1) >= 0:
		been[f.room_of[here]] = true
	if Engine.get_physics_frames() % 20 == 0:
		for panel in f.panels:
			if not known.has(panel) and f.path_distance(p.global_position, panel.global_position) <= 8.0:
				known[panel] = true
	b.idle -= DT
	b.hide -= DT
	b.crank_wait -= DT
	b.crank -= DT
	b.dash -= DT
	b.legs = minf(1.0, b.legs + DT / 10.0)
	var near: bool = m._told.has(p) and not Crawlways.inside(m.global_position)
	if near and not b.told:
		b.alert = randf() < (0.2 if loud else 0.5)
	b.told = near
	p.crouching = false
	# Chased: a moment of fright, then off, round corners, and down on the floor
	if chased:
		b.hacking = -1.0
		b.aside = 0.0
		b.scared += DT
		if b.scared < 0.5:
			return
		if b.hide <= 0.0 or here == b.goal:
			b.goal = _way_out_of_it(p, here)
			b.hide = 12.0
		_step(b, here, _run_speed(b))
		p.holding = false
		return
	b.scared = 0.0
	if m.warning > 0.0 and d < 14.0 or near and b.alert and d < 15.0 and b.hide <= 0.0: # against the wall, and not a sound
		b.hacking = -1.0
		var side := _wall_side(here)
		p.global_position = p.global_position.move_toward(f.cell_pos(here) + side * 1.4, 1.4 * DT)
		p.crouching = true
		_breathe(b, d < 8.0)
		return
	if b.hide > 0.0:
		if here == b.goal and b.hide < 10.0:
			p.crouching = true
			var side := _wall_side(here)
			p.global_position = p.global_position.move_toward(f.cell_pos(here) + side * 1.4, 1.4 * DT)
			_breathe(b, d < 9.0)
			return
		_step(b, here, _run_speed(b) if b.hide > 7.0 else Tuning.WALK_SPEED)
		p.holding = false
		return
	_breathe(b, false)
	if g.carried.has(p.peer_id) or b.duty:
		b.hacking = -1.0
		var to := Help.at_control(g) if g.carried.has(p.peer_id) else Vector3.INF
		if to == Vector3.INF:
			if not g.remains.has(b.duty):
				return
			to = g.remains[b.duty].global_position * Vector3(1, 0, 1)
		if f.path_distance(p.global_position, to) <= Facility.CELL and p.global_position.distance_to(to) < 3.8:
			if g.carried.has(p.peer_id):
				g.feed_tank(p)
			else:
				g.take_remains(p, b.duty)
			return
		b.goal = f.cell_of(to)
		_step(b, here, Tuning.WALK_SPEED)
		return
	if b.hacking >= 0.0:
		b.hacking -= DT
		if b.hacking < 0.0 and not b.work.dead:
			var ok := randf() >= FAILS
			g.report_hack(b.work.index, ok)
			if not ok:
				b.hide = 11.0
				b.goal = _way_out_of_it(p, here)
		return
	# Lidar: some cranking, every so often
	if b.crank_wait <= 0.0:
		b.crank = 4.0
		b.crank_wait = randf_range(18.0, 34.0) * (0.5 if loud else 1.0)
	if b.crank > 0.0:
		b.click -= DT
		if b.click <= 0.0:
			b.click = 0.4
			NoiseBus.emit_noise(p.global_position, Tuning.NOISE_CRANK, true)
	if randf() < DT / (20.0 if loud else 45.0):
		NoiseBus.emit_noise(p.global_position, randf_range(Tuning.NOISE_SCRAPE, Tuning.NOISE_BUMP), true)
	if randf() < DT / (20.0 if loud else 50.0):
		b.dash = 2.0
	if b.idle > 0.0:
		return
	_errand(b, here)
	if here != b.goal:
		_step(b, here, _run_speed(b) if b.dash > 0.0 else GROPE)

func _wall_side(c: Vector2i) -> Vector3:
	for d: Vector2i in [Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT, Vector2i.UP]:
		if not f.is_open(c, c + d):
			return Vector3(d.x, 0, d.y)
	return Vector3.RIGHT

func _breathe(b: Bot, want: bool) -> void:
	if b.p.holding and want:
		b.lungs -= DT / Tuning.BREATH_TIME
		if b.lungs <= 0.0:
			b.p.holding = false
			NoiseBus.emit_noise(b.p.global_position, Tuning.NOISE_GASP, true)
	else:
		b.p.holding = want and b.lungs > 0.5
		if not b.p.holding:
			b.lungs = minf(1.0, b.lungs + DT / 6.0)

func _run_speed(b: Bot) -> float:
	if b.legs <= 0.05:
		return Tuning.WALK_SPEED
	b.legs -= DT / Tuning.STAMINA_TIME + DT / 10.0
	b.click -= DT
	if b.click <= 0.0:
		b.click = 0.4
		NoiseBus.emit_noise(b.p.global_position, Tuning.NOISE_SPRINT, true)
	return Tuning.SPRINT_SPEED

func _step(b: Bot, here: Vector2i, speed: float) -> void:
	var p := b.p
	if here == b.goal:
		p.global_position = p.global_position.move_toward(f.cell_pos(here), speed * DT)
		return
	var path := f.route(p.global_position, f.cell_pos(b.goal))
	if path.size() < 2:
		b.goal = here
		return
	var next := Vector2i(path[1])
	var door := f.blast_door_at(here, next)
	if door: # by hand
		door.lift += DT * (1.0 / Tuning.DOOR_LIFT_TIME + 0.1)
		b.click -= DT
		if b.click <= 0.0:
			b.click = 0.45
			NoiseBus.emit_noise(p.global_position, Tuning.NOISE_DOOR_CRANK, true)
		if door.lift >= 1.0:
			door.lift = 0.0
			g.request_door(door.index, false)
		return
	if f.door_rising(here, next):
		return
	var way := (f.cell_pos(next) - f.cell_pos(here)).normalized()
	var off := (p.global_position - f.cell_pos(here)).slide(way).slide(Vector3.UP)
	var to := f.cell_pos(next) if off.length() < 0.2 else f.cell_pos(here) + way * maxf(0.0, (p.global_position - f.cell_pos(here)).dot(way))
	p.global_position = p.global_position.move_toward(to, speed * DT)
	var look := to - p.global_position
	if look.length() > 0.01:
		p.rotation.y = lerp_angle(p.rotation.y, atan2(-look.x, -look.z), 0.25)

func _errand(b: Bot, here: Vector2i) -> void:
	var best := INF
	var want := here
	var busy := crew.filter(func(o: Bot) -> bool: return o != b and o.p.alive and o.hacking >= 0.0).map(func(o: Bot) -> Panel3D: return o.work)
	for panel: Panel3D in known:
		if panel.dead or panel in busy:
			continue
		var c := f.cell_of(panel.global_position)
		if c == here and p_close(b, c):
			if panel.cooldown > 0.0:
				continue
			b.work = panel
			b.hacking = randf_range(10.0, 24.0)
			return
		var far := f.path_distance(b.p.global_position, f.cell_pos(c))
		if panel.cooldown <= 0.0 and far < best:
			best = far
			want = c
	if want == here:
		if here != b.goal:
			return
		var mate := crew[crew.find(b) - 1] if crew.find(b) % 2 else null
		if mate and mate.p.alive: # nobody likes to walk alone
			if f.path_distance(b.p.global_position, mate.p.global_position) > 8.0:
				b.goal = f.cell_of(mate.p.global_position)
			b.idle = randf_range(1.0, 3.0)
			return
		for i in f.rooms.size():
			if been.has(i):
				continue
			var c := m._middle(i)
			var far := f.path_distance(b.p.global_position, f.cell_pos(c)) * randf_range(0.7, 1.5)
			if crew.any(func(o: Bot) -> bool: return o != b and o.goal == c):
				far += 30.0
			if far < best and c != here:
				best = far
				want = c
		if want == here:
			been = {}
			want = f.random_cell()
		b.idle = randf_range(4.0, 14.0) # light the room up, and look at it
	b.goal = want

func p_close(b: Bot, c: Vector2i) -> bool:
	return b.p.global_position.distance_to(f.cell_pos(c)) < 1.4

func _way_out_of_it(p: Player, here: Vector2i) -> Vector2i:
	var best := here
	var best_worth := -INF
	var its := f.cell_of(m.global_position)
	for i in 14:
		var c := f.random_cell_near(here, 7)
		var path := f.route(p.global_position, f.cell_pos(c))
		if path.size() < 5:
			continue
		var worth := f.path_distance(m.global_position, f.cell_pos(c)) - f.path_distance(p.global_position, f.cell_pos(c))
		var first := (f.cell_pos(Vector2i(path[1])) - p.global_position).normalized()
		if path.slice(1).has(Vector2(its)) or first.dot(p.global_position.direction_to(m.global_position)) > 0.4:
			worth -= 100.0
		for k in range(2, path.size()):
			worth += 3.0 if path[k] - path[k - 1] != path[k - 1] - path[k - 2] else 0.0
		if worth > best_worth:
			best_worth = worth
			best = c
	return best
