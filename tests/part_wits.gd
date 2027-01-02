extends RefCounted
## What the entity has learned for the harder buildings: each trick, how it gives itself
## away, what to do about it, and where it ends. And that none of them shuts anybody in.
const S := Monster.S

class Ears extends Game:
	var heard: Array[String] = []
	func world_sound(id: String, pos: Vector3, db: float, dist: float, pitch := 1.0) -> void:
		heard.append(id)
		super(id, pos, db, dist, pitch)
	func since(id: String) -> bool:
		return id in heard

static func run(t: Node) -> void:
	if t.g:
		t.g.queue_free()
		await t.frames(2)
	t.g = Ears.new()
	t.g.skip_intro = true
	t.add_child(t.g)
	await t.fresh()
	await _who_knows(t)
	await _listen(t)
	await _corners(t)
	await _lurk(t)
	await _feint(t)
	await _tracks(t)
	await _cut_off(t)
	await _doors(t)
	await _guests(t)
	await _tunnels(t)
	await _body(t)
	t.g.level = Levels.MEDIUM
	await t.fresh()

## A building of that kind, with the entity awake and at its worst, and the first player in
## a corner it has no business in, doing nothing.
static func _start(t: Node, lv: int, number := 1, people := 1) -> void:
	var g: Ears = t.g
	g.level = lv
	g._begin(4200 + number, PackedInt32Array(range(1, people + 1)), false, lv)
	seed(90 + number)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	g.events.timer = 1e9
	g.run_time = Tuning.GRACE_TIME * 2.0
	g.monster.threat_set = 1.0
	g.monster.woken = true
	g.tips.close()
	for a in g.facility.airlocks:
		g.facility.set_blast_door(a[2].index, false)
	for p: Player in g.players.values():
		p.set_physics_process(false)
	g.unseen = true # until a test wants them found
	var m := g.monster
	for wait: String in ["sniff_wait", "drag_wait", "hang_wait", "chew_wait", "frenzy_wait", "stalk_rest", "leap_wait", "surface_time"]:
		m.set(wait, 1e6)
	m.burrow.rest = 1e6
	m.wits.listen_wait = 1e6
	await t.frames(2)
	g.heard.clear()

static func _put(g: Game, c: Vector2i) -> void:
	g.monster.global_position = g.facility.cell_pos(c)
	g.monster._was = g.monster.global_position
	g.monster.trail.clear()

static func _halls(f: Facility) -> Array:
	return f.cells.filter(func(c: Vector2i) -> bool: return f.room_of[c] < 0 and not f.tunnels.has(c) and not f.dead_air(f.cell_pos(c)))

static func _who_knows(t: Node) -> void:
	var g: Ears = t.g
	var all := ["listen", "corners", "lurk", "tracks", "cut_off", "doors", "feint"]
	var known := []
	for lv in Levels.ALL.size():
		await _start(t, lv)
		known.append(all.map(func(k: String) -> float: return g.monster.wits.knows(k)))
		if lv == Levels.EASY:
			var m := g.monster
			var w := m.wits
			w.listen_wait = 0.0
			w.hack_failed(0)
			m.last_seen = g.player.global_position
			m.prey = g.player
			m.unseen = 1.0
			m.chasing = 5.0
			for i in 5:
				w.lost(g.player)
			t.check(w.grudge <= 0.0 and not w.may_listen() and not w.feint() and not w.go_round(g.player.global_position) and not w.cut_off() and g.tracks == null, "on the outpost it does none of this, whatever happens")
	t.check(known[0].max() == 0.0 and known[1].slice(1).max() == 0.0 and known[1][0] <= 0.5, "on the station it stops to listen now and then, and that is all")
	t.check(range(7).all(func(i: int) -> bool: return known[2][i] <= known[3][i] and known[3][i] == 1.0) and known[2].count(0.0) == 2, "most of it in the facility, all of it in the complex")
	var w := g.monster.wits
	g.monster.threat_set = -1.0
	g.monster.woken = false
	g.run_time = 0.0
	t.check(w.knows("feint") == 0.0, "never in the quiet start")
	g.monster.woken = true
	g.escaping = true
	t.check(w.knows("feint") == 0.0, "nor once the way out is open")
	g.escaping = false

static func _listen(t: Node) -> void:
	await _start(t, Levels.COMPLEX)
	var g: Ears = t.g
	var m := g.monster
	var f := g.facility
	_put(g, _halls(f)[10])
	m._new_wander()
	m.wits.listen_wait = 0.0
	var stopped: bool = await t.until(func() -> bool: return m.state == S.LISTEN, 20.0)
	t.check(stopped and g.since("poise"), "it stops dead in a hall, with a sound")
	g.heard.clear()
	var at := m.global_position
	var near: float = m._now(Tuning.HEARING) * g.rules.hearing
	var before := m.hearing()
	var still := m.echo_reach(g.player)
	m._stood[g.player] = g.player.global_position
	still = m.echo_reach(g.player)
	await t.frames(60)
	t.check(is_equal_approx(before, near) and is_equal_approx(m.hearing(), near * Tuning.LISTEN_KEEN), "a moment to stop what you are doing, and then it hears twice as far")
	t.check(m.echo_reach(g.player) <= still and m.body.hark > 0.9 and m.global_position == at and not g.since("clicks"), "but finds you no further off: silent, its head up")
	await t.until(func() -> bool: return m.state != S.LISTEN, Tuning.LISTEN_TIME + 1.0)
	t.check(m.state == S.WANDER and m.wits.listen_wait > 30.0, "keep still, and it goes on its way")
	# A noise it hears only like this. Overhead distance counts, so any place will do
	m.set_physics_process(false)
	for listening: bool in [false, true]:
		m.state = S.LISTEN if listening else S.WANDER
		m.timer = 1.0
		m.hear(m.global_position + Vector3(Tuning.NOISE_CRANK * m.hearing() * (0.75 if listening else 1.5), 0, 0), Tuning.NOISE_CRANK, true)
		t.check((m.state == S.INVESTIGATE) == listening, "a crank %s" % ("brings it, though" if listening else "that far off it does not hear otherwise"))

static func _corners(t: Node) -> void:
	await _start(t, Levels.HARD)
	var g: Ears = t.g
	var m := g.monster
	var f := g.facility
	var w := m.wits
	var room := -1
	for i in f.rooms.size():
		var r := f.rooms[i]
		if r.rect.get_area() >= 9 and not f.is_catwalk(r.kind) and not f.dead_air(f.cell_pos(m._middle(i))) and r.walk.is_empty():
			room = i
			break
	var mine: Array = f.cells.filter(func(c: Vector2i) -> bool: return f.room_of[c] == room)
	var doorway: Vector2i = mine.filter(func(c: Vector2i) -> bool: return f.ways(c).any(func(n: Vector2i) -> bool: return f.room_of[n] != room))[0]
	_put(g, doorway)
	g.player.global_position = f.cell_pos(mine[-1])
	w.lost(g.player)
	t.check(w.hidden == 0, "only hiding teaches it, not running")
	g.player.crouching = true
	w.lost(g.player)
	t.check(not w.go_round(g.player.global_position), "once is not enough")
	w.lost(g.player)
	g.player.crouching = false
	t.check(w.go_round(g.player.global_position) and f.room_of[f.cell_of(m.target)] == room and f.cell_of(m.target) != doorway, "the second time it goes round the room, and not to its door")
	var seen := {}
	var sniffed := {}
	var fast := 0.0
	g.player.global_position = f.cell_pos(f.exit_cell) # slipped out
	for i in 60 * 60:
		var was := m.global_position
		await t.get_tree().physics_frame
		if not w.nosing:
			break
		fast = maxf(fast, was.distance_to(m.global_position) * 60.0)
		seen[f.cell_of(m.global_position)] = true
		if m.state == S.SNIFF:
			sniffed[f.cell_of(m.global_position)] = true
	t.check(sniffed.size() >= 2 and not w.nosing, "sniffing in %d places there, and then it is done" % sniffed.size())
	t.check(fast < Tuning.WALK_SPEED, "slower than you walk (%.1f m/s)" % fast)
	# What it is worth, and what not
	m.set_physics_process(false)
	_put(g, mine[0])
	m.state = S.WANDER
	m.aggression = 0.5
	var plain := m.echo_reach(g.player)
	w.nosing = true
	t.check(m.echo_reach(g.player) < plain, "with its nose down it finds you from less far")
	m.state = S.SNIFF
	g.player.holding = true
	g.player.global_position = m.global_position + Vector3(1.5, 0, 0)
	var close := w.noses(g.player) and m.echo_reach(g.player) > 1.5
	g.player.global_position = m.global_position + Vector3(3.0, 0, 0)
	t.check(close and not w.noses(g.player), "holding your breath does not help right under it, and does three metres away")
	m._told.clear()
	g.unseen = false
	t.check(not m._fair(g.player), "and even then it has to be heard first")
	g.player.holding = false

static func _lurk(t: Node) -> void:
	await _start(t, Levels.COMPLEX, 2)
	var g: Ears = t.g
	var m := g.monster
	var f := g.facility
	var w := m.wits
	var panel: Panel3D = f.panels.filter(func(p: Panel3D) -> bool: return f.has_ceiling(f.cell_of(p.global_position)) and not f.dead_air(p.global_position))[0]
	var spot := f.cell_of(panel.global_position)
	_put(g, spot)
	g.report_hack(panel.index, false)
	await t.frames(2)
	t.check(w.grudge > 0.0, "a failed hack gives it an idea")
	m.state = S.SEARCH
	m.timer = 0.0
	g.heard.clear()
	await t.frames(3)
	t.check(w.plan == Wits.Plan.LURK_OFF and g.since("growl"), "it finds nobody, and leaves with a growl")
	var away := 0.0
	for i in 60 * 30:
		await t.get_tree().physics_frame
		if w.plan != Wits.Plan.LURK_OFF:
			break
		away = maxf(away, f.path_distance(m.global_position, f.cell_pos(spot)))
	t.check(w.plan == Wits.Plan.LURK_BACK and m.state == S.STALK and away > 8.0, "%.0f m on it turns round, without a sound" % away)
	var there: bool = await t.until(func() -> bool: return w.plan == Wits.Plan.LURK, 40.0)
	await t.frames(90)
	t.check(there and w.lurking() and f.cell_of(m.global_position) == spot and absf(absf(wrapf(m.body.climb, -PI, PI)) - PI) < 0.3, "and hangs over the panel")
	t.check(m.is_in_group("radar_contact"), "where the radar finds it, as ever")
	t.check(m.echo_reach(g.player) <= Tuning.CLOSE_STALK, "its echo no better than a stalker's")
	m._told.clear()
	g.unseen = false
	g.player.global_position = f.cell_pos(spot)
	g.heard.clear()
	t.check(not m._fair(g.player) and g.since("poise"), "walk in under it, and you hear it first")
	g.unseen = true
	var secs := 0.0
	while w.lurking() and secs < 60.0:
		await t.get_tree().physics_frame
		secs += 1.0 / 60.0
	t.check(secs <= Tuning.LURK_TIME and m.state != S.HANG, "after %.0f s it has had enough" % secs)
	# Lured off
	m.state = S.HANG
	m.surface = 1
	m.timer = 30.0
	w.plan = Wits.Plan.LURK
	w.panel = panel.index
	m.hear(m.global_position + Vector3(3, 0, 0), Tuning.NOISE_BUMP, true)
	await t.frames(2)
	t.check(m.state in [S.INVESTIGATE, S.SEARCH] and w.plan == Wits.Plan.NONE, "a noise draws it off at once")
	w.grudge = 0.0
	w.lurks = Tuning.LURKS
	w.hack_failed(panel.index)
	var often := w.grudge > 0.0
	w.lurks = 0
	g.panels_left = 1
	w.hack_failed(panel.index)
	t.check(not often and w.grudge <= 0.0, "%d times in a run at most, and never at the last panel" % Tuning.LURKS)
	g.panels_left = f.panels.size()

static func _feint(t: Node) -> void:
	await _start(t, Levels.COMPLEX, 3)
	var g: Ears = t.g
	var m := g.monster
	var f := g.facility
	var w := m.wits
	_put(g, _halls(f)[20])
	var got := false
	for i in 40:
		m.last_seen = m.global_position
		m.state = S.CHASE
		w.feint_wait = 0.0
		w.drop()
		g.heard.clear()
		got = w.feint()
		if got:
			break
	var spot := w._spot
	t.check(got and g.since("growl") and m.state == S.WANDER, "it gives up with a growl, like always")
	var clicked: bool = await t.until(func() -> bool: return g.since("click"), 2.0)
	t.check(clicked, "but clicks once more as it goes, which it does not do otherwise")
	t.check(not w.feint(), "never twice running")
	var back: bool = await t.until(func() -> bool: return m.state == S.STALK, 30.0)
	t.check(back and m.target.is_equal_approx(spot) and m._told.is_empty(), "then it comes back in silence, and has to give itself away again")
	var at := f.cell_pos(f.exit_cell)
	t.check(m.target.distance_to(at) > 1.0 and w.feint_wait > 30.0, "to where you were, not to where you are")
	m.state = S.CHASE
	g.heard.clear()
	w.drop()
	m._give_up()
	await t.frames(90)
	t.check(m.tired > 0.0 and g.since("growl") and not g.since("click"), "when it means it, there is no click")

static func _tracks(t: Node) -> void:
	await _start(t, Levels.HARD, 4)
	var g: Ears = t.g
	var m := g.monster
	var f := g.facility
	var w := m.wits
	# A straight piece of hall, with a puddle at one end
	f.puddles.clear()
	var halls := _halls(f)
	var line: Array[Vector2i] = []
	for c: Vector2i in halls:
		for d: Vector2i in [Vector2i.RIGHT, Vector2i.DOWN]:
			var n: Array[Vector2i] = [c]
			while n.size() < 5 and n[-1] + d in halls and f.is_open(n[-1], n[-1] + d) and f.blast_door_at(n[-1], n[-1] + d) == null:
				n.append(n[-1] + d)
			if n.size() > line.size():
				line = n
	var from := f.cell_pos(line[0])
	var to := f.cell_pos(line[-1])
	f.puddles.append(Vector3(from.x, from.z, 1.2))
	var tracks := g.tracks
	_put(g, f.exit_cell)
	m.set_physics_process(false)
	g.player.global_position = to
	tracks.step(g.player, 0.1)
	t.check(tracks.prints.is_empty(), "dry feet leave nothing")
	var walk := func(a: Vector3, b: Vector3) -> void:
		for i in int(a.distance_to(b) / 0.2) + 1:
			g.player.global_position = a.move_toward(b, i * 0.2)
			tracks.step(g.player, 0.2 / Tuning.WALK_SPEED)
	walk.call(from, to)
	var n := tracks.prints.size()
	t.check(n >= 10 and tracks.prints[-1].at.distance_to(to) < 1.5 and tracks._slot == n, "out of a puddle they leave %d prints, for everybody to see" % n)
	_put(g, line[0])
	m.state = S.WANDER
	m.target = m.global_position
	m.set_physics_process(true)
	g.player.global_position = m._far_off()
	for c in f.cells: # somewhere quite different by now
		if f.path_distance(f.cell_pos(c), to) > f.path_distance(g.player.global_position, to):
			g.player.global_position = f.cell_pos(c)
	g.unseen = false
	var on: bool = await t.until(func() -> bool: return m.state == S.TRACK, 3.0)
	var fast := 0.0
	for i in 60 * 20:
		var was := m.global_position
		await t.get_tree().physics_frame
		if m.state != S.TRACK:
			break
		fast = maxf(fast, was.distance_to(m.global_position) * 60.0)
	t.check(on and m.global_position.distance_to(to) < 2.5 and m.state == S.SEARCH, "it finds them and goes along them to the end, and looks about")
	t.check(fast < Tuning.WALK_SPEED, "at %.1f m/s, slower than you walk" % fast)
	t.check(w.track_wait > 20.0, "and not again for a while")
	g.unseen = true
	# What ends a trail
	m.set_physics_process(false)
	tracks._wet[g.player] = 0.5
	tracks.prints.clear()
	walk.call(from + Vector3(1.5, 0, 0).rotated(Vector3.UP, 0.0) if line[1].x > line[0].x else from + Vector3(0, 0, 1.5), to)
	t.check(tracks.prints.size() <= 4, "feet get dry (%d prints)" % tracks.prints.size())
	tracks.prints.append({who = g.player, at = to, time = tracks.clock, n = 999})
	tracks.clock += Tuning.TRACK_LIFE + 1.0
	await t.frames(10)
	t.check(tracks.prints.is_empty(), "and so do the prints")
	g.player.global_position = Vector3(from.x, Crawlways.FLOOR, from.z)
	tracks.step(g.player, 0.1)
	t.check(not tracks._wet.has(g.player) or not f.in_puddle(g.player.global_position), "the tunnels are another matter")

## Simulated chases, all over several buildings.
static func _cut_off(t: Node) -> void:
	var g: Ears = t.g
	var did := 0
	var trapped := 0
	var through := 0
	var far := 0
	for number in 3:
		await _start(t, Levels.COMPLEX, 10 + number)
		var m := g.monster
		var f := g.facility
		var w := m.wits
		m.set_physics_process(false)
		g.unseen = false
		for i in 400:
			var c := f.random_cell()
			var was: Vector2i = f.ways(c).pick_random()
			var from := f.random_cell_near(c, 4)
			if from == c:
				continue
			g.player.global_position = f.cell_pos(c)
			_put(g, from)
			m.state = S.CHASE
			m.prey = g.player
			m.unseen = 1.0
			m.chasing = 5.0
			w.cut_wait = 0.0
			w._prey_cell = c
			w._prey_was = was
			if not w.cut_off():
				continue
			did += 1
			var spot: Vector2i = w._round[-1]
			if w._avoiding(c, from, spot).is_empty():
				trapped += 1
			if c in w._round:
				through += 1
			if w._round.size() * Facility.CELL > Tuning.CUT_LONGEST:
				far += 1
	t.check(did >= 20 and through == 0 and far == 0, "it cut somebody off %d times in 1200, never past them" % did)
	t.check(trapped == 0, "and each time the way back was open")
	# One of them for real: it has to be heard ahead before it finds anybody
	var m := g.monster
	var f := g.facility
	var told := false
	var ran := 0
	for i in 2000:
		var c := f.random_cell()
		g.player.global_position = f.cell_pos(c)
		_put(g, f.random_cell_near(c, 4))
		m.state = S.CHASE
		m.prey = g.player
		m.unseen = 1.0
		m.chasing = 5.0
		m.wits.cut_wait = 0.0
		m.wits._prey_cell = c
		m.wits._prey_was = f.ways(c).pick_random()
		if m.wits.cut_off():
			break
	t.check(m.state == S.FLANK and not m._told.has(g.player), "its steps fade")
	g.heard.clear()
	m.set_physics_process(true)
	for i in 60 * 15:
		await t.get_tree().physics_frame
		ran += 1
		if g.since("click") or m.state == S.CHASE:
			told = g.since("click")
			break
	t.check(told and m.state != S.KILL, "and %.1f s later it clicks, before it has found them" % (ran / 60.0))
	g.state = Game.State.PLAY

## Every door it may bring down, one after another, however many: nobody is ever shut in.
static func _doors(t: Node) -> void:
	var g: Ears = t.g
	var cut := 0
	var longest := 0
	var fell := 0
	var refused := 0
	for lv: int in [Levels.HARD, Levels.COMPLEX]:
		for number in 5:
			await _start(t, lv, 20 + number)
			var f := g.facility
			var w := g.monster.wits
			g.monster.set_physics_process(false)
			for go in 3: # in another order each time
				var all := f.blast_doors.duplicate()
				all.shuffle()
				for d: BlastDoor in all:
					d.settle = 0.0
					w.shut.clear() # as if it had no limit
					if not w.safe_to_shut(d):
						refused += 1
						continue
					f.set_blast_door(d.index, true)
					fell += 1
					var round := f.astar_open.get_point_path(f.cid(d.cells[0]), f.cid(d.cells[1])).size()
					longest = maxi(longest, round)
				var home := f.cid(f.exit_cell)
				for c in f.cells:
					var joined := f.astar_open.get_point_path(home, f.cid(c)).size() > 0
					if not joined and not f.airlocks.any(func(a: Array) -> bool: return f.blast_doors[a[2].index].closed):
						cut += 1
				for d in f.blast_doors:
					if d.closed and d.airlock < 0:
						f.set_blast_door(d.index, false)
	t.check(fell > 20 and refused > 0 and cut == 0, "of all the doors it may bring down (%d) none ever cuts off a single cell, and it leaves %d alone" % [fell, refused])
	t.check(longest <= Tuning.SLAM_ROUND, "the way round is %d cells at most" % longest)
	# For real
	await _start(t, Levels.COMPLEX, 20)
	var f := g.facility
	var m := g.monster
	var w := m.wits
	var door: BlastDoor = f.blast_doors.filter(func(d: BlastDoor) -> bool: return w.safe_to_shut(d))[0]
	_put(g, door.cells[0])
	await t.frames(2)
	m.state = S.FLANK
	w._round.assign([door.cells[1]])
	for n in f.ways(door.cells[1]):
		if n != door.cells[0]:
			w._round.append(n)
			break
	m.timer = 9.0
	w.door_wait = 0.0
	g.heard.clear()
	var blow: bool = await t.until(func() -> bool: return g.since("door_hit"), 5.0)
	var before := door.closed
	await t.until(func() -> bool: return door.closed, 2.0)
	t.check(blow and not before and door.closed, "a blow at the frame, and a moment later it falls behind it")
	t.check(w.door_wait > 30.0, "not again for a while")
	t.check(door.airlock < 0 and not door.broken, "and it can be cranked open, like any other")
	w.shut.assign([door])
	var other: Array = f.blast_doors.filter(func(d: BlastDoor) -> bool: return d != door and w.safe_to_shut(d))
	if not other.is_empty():
		w.shut.append(other[0])
		f.set_blast_door(other[0].index, true)
		t.check(not f.blast_doors.any(func(d: BlastDoor) -> bool: return w.safe_to_shut(d)), "never more than %d down at a time" % Tuning.SLAMS)

static func _guests(t: Node) -> void:
	await _start(t, Levels.COMPLEX, 5)
	var g: Ears = t.g
	var m := g.monster
	t.check([S.LISTEN, S.TRACK, S.FLANK] == [S.DOCILE + 1, S.DOCILE + 2, S.DOCILE + 3] and S.DOCILE == 16, "the new states come after all the old ones")
	m.set_physics_process(false)
	for s: int in [S.LISTEN, S.TRACK, S.FLANK]:
		g._monster_moved(m.global_position, 0.0, s, 0, false, -1.0, 0, 0.0)
		for i in 60:
			m._follow_network(1.0 / 60.0)
		if s == S.LISTEN:
			t.check(m.body.hark > 0.9, "a guest sees it listen")
		elif s == S.TRACK:
			t.check(m.body.sniff > 0.9 and m._noise_wait > 0.0, "and sees and hears it sniff along a trail")
		else:
			t.check(m.body.fury < 0.1, "and it is no longer charging when it goes round")

## Co-op: somebody is dead, and the others want to fetch them.
static func _body(t: Node) -> void:
	var g: Ears = t.g
	var gone := []
	for lv in Levels.ALL.size():
		await _start(t, lv, 6, 4)
		var m := g.monster
		var f := g.facility
		m.burrow.rest = 1e6
		g.unseen = false
		for p: Player in g.players.values():
			p.global_position = f.cell_pos(f.exit_cell)
		var at := f.cell_pos(_halls(f)[_halls(f).size() / 2])
		var victim: Player = g.players[2]
		victim.global_position = at
		m.global_position = at + Vector3(0.5, 0, 0)
		m.fed_at = at
		m.state = S.KILL
		m.timer = 0.1
		g.catch_player(victim)
		g.heard.clear()
		await t.until(func() -> bool: return m.state != S.KILL, 2.0)
		var growl := g.since("growl")
		var for_secs := m.fed
		t.check(growl and m.state == S.WANDER and m.burrow.between(m.target, at) >= Tuning.AWAY_FROM * 0.5, "%s: it leaves a body with a growl" % Levels.NAMES[lv])
		var near := 99.0
		for i in int(minf(for_secs, 40.0) * 60):
			await t.get_tree().physics_frame
			if i > 60 * 14:
				near = minf(near, m.burrow.between(m.global_position, at))
		t.check(near > 12.0 and (m.fed <= 0.0 or not m.drifting()), "and stays away for %.0f s (never under %.0f m)" % [for_secs, near])
		gone.append(for_secs)
	t.check(gone[0] > gone[1] and gone[1] > gone[2] and gone[2] > gone[3] and gone[3] >= 12.0, "longest on the outpost, and still a while in the complex")

## In the two big buildings it races through the tunnels, and takes them often.
static func _tunnels(t: Node) -> void:
	var g: Ears = t.g
	var speed := []
	var often := []
	for lv in Levels.ALL.size():
		await _start(t, lv, 7)
		var b := g.monster.burrow
		speed.append(b.top_speed())
		often.append(b.often())
		if lv == Levels.COMPLEX:
			var off := 0.0
			for i in b.ways.ladders.size():
				for j in b.ways.ladders.size():
					off = maxf(off, absf(b._between_ladders(i, j) - b.ways.distance(b.ways.ladders[i].global_position, b.ways.ladders[j].global_position)))
			t.check(off < 0.01, "it knows by heart how far the ladders are apart")
			t.check(b.top_speed(true) == Tuning.ENTITY_CRAWL, "after somebody down there it is no faster than anywhere else")
			g.unseen = false
			g.player.global_position = b.ways.ladders[0].global_position
			t.check(b._anybody_below(), "and it slows down while there is anybody in them")
	t.check(speed[0] == speed[1] and speed[1] < speed[2] and speed[2] < speed[3], "through the tunnels at %.0f, %.0f, %.0f and %.0f m/s" % speed)
	t.check(often[1] < often[2] and often[2] < often[3], "and the more often the bigger the building")
