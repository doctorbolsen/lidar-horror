extends RefCounted
## The entity in the maintenance tunnels: it goes through them, loudly, never gets stuck,
## finds who is in its way and not who keeps still in a recess, and leaves the rest alone.

static func run(t: Node) -> void:
	await _travel(t)
	await _followed(t)
	await _when_not(t)
	await _water(t)
	await _struck(t)
	await _hunt(t)
	await _recess(t)
	await _above(t)
	await _kill(t)
	await _watched(t)
	_elsewhere(t)
	t.g.to_menu()

static func _begin(t: Node) -> Monster:
	await t.fresh()
	t.g._begin(503, PackedInt32Array([1]), false, Levels.MEDIUM) # always the same map
	seed(1)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	t.g.events.timer = 1e9
	for a in t.g.facility.airlocks:
		t.g.facility.set_blast_door(a[2].index, false)
	await t.frames(2)
	var m: Monster = t.g.monster
	m.threat_set = 1.0
	m.stalk_rest = 1e9
	m.leap_wait = 1e9
	m.surface_time = 1e9
	m.burrow.rest = 0.0
	m.burrow.hunt_rest = 0.0
	m.burrow.since = 99.0
	t.g.player.set_physics_process(false)
	t.g.unseen = true
	return m

## The two hatches with the most to gain between them.
static func _ends(g: Game) -> Array:
	var w := g.facility.crawl
	var best := [0, 1]
	var most := -INF
	for a in w.hatches:
		for b in w.hatches:
			var won := g.facility.path_distance(a.position, b.position) - w.distance(w.ladders[a.index].position, w.ladders[b.index].position)
			if a != b and won > most:
				most = won
				best = [a.index, b.index]
	return best

static func _put_in(g: Game, at: Vector3) -> void:
	var m := g.monster
	m.global_position = at
	m.leap = -1.0
	m.burrow.stage = Burrow.ABOVE
	m.burrow._nose.clear()
	m.burrow.settle()

static func _travel(t: Node) -> void:
	var m := await _begin(t)
	var g: Game = t.g
	var w := g.facility.crawl
	var ends := _ends(g)
	m.global_position = w.hatches[ends[0]].global_position
	m.state = Monster.S.WANDER
	m.plan = Monster.S.WANDER
	m.target = w.hatches[ends[1]].global_position
	m.trail.clear()
	t.check(await t.until(func() -> bool: return m.burrow.stage == Burrow.TEARING, 2.0), "it takes a hatch when that is much quicker")
	t.check(await t.until(func() -> bool: return m.burrow.stage == Burrow.INSIDE, 6.0) and m.global_position.y == Crawlways.FLOOR, "and goes down it")
	var off := 0.0
	var fast := 0.0
	var clock := 0
	while m.burrow.stage == Burrow.INSIDE and clock < 1800:
		clock += 1
		var c := Vector2i(floori(m.global_position.x / 4), floori(m.global_position.z / 4))
		var from_middle := m.global_position - Crawlways.foot(c)
		off = maxf(off, minf(absf(from_middle.x), absf(from_middle.z)) if w.bore.has(c) else 9.0)
		fast = maxf(fast, m.burrow.speed)
		await t.get_tree().physics_frame
	t.check(off < 0.05 and fast > 8.5, "along the middle of the bore, fast (%.2f m off it, %.1f m/s, %.0f s)" % [off, fast, clock / 60.0])
	var lid := -1.0
	var shows := -1.0
	var free := 0
	var secs := 0.0
	var jumped := false
	while m.burrow.on() and secs < 12.0:
		secs += 1.0 / 60
		if lid < 0.0 and m.burrow.stage == Burrow.POUNDING and m.burrow._blown > 0:
			lid = secs
		if shows < 0.0 and m.burrow.stage == Burrow.UP and m.body.face().y > 0.0:
			shows = secs
		for h: CrawlHatch in w.hatches + w.ladders:
			free += 0 if h.prompt().is_empty() == (m.burrow.stage != Burrow.INSIDE and h.index == ends[1]) else 1
		jumped = jumped or m.global_position.y != 0.0 and m.global_position.y != Crawlways.FLOOR
		await t.get_tree().physics_frame
	t.check(lid > 0.0 and shows - lid >= 1.5 and not jumped, "the lid bangs %.1f s before its face is out" % (shows - lid))
	t.check(free == 0 and w.hatches[ends[1]].prompt() != "", "nobody else gets through that one meanwhile, nor is any other shut (%d)" % free)
	t.check(not m.burrow.on() and m.global_position.y == 0.0 and m.global_position.distance_to(w.hatches[ends[1]].global_position) < 1.2 and g.facility.cells.has(g.facility.cell_of(m.global_position)), "and out of the other one")
	await t.frames(40)
	t.check(m.body.bore == 0.0 and m.body.transform.origin.length() < 0.2, "on all fours again")
	t.check(m.burrow.rest > 50.0, "which will do for a while")

## What another computer makes of 20 messages a second of a trip through there.
static func _followed(t: Node) -> void:
	var m := await _begin(t)
	var g: Game = t.g
	var w := g.facility.crawl
	var ends := _ends(g)
	m.global_position = w.hatches[ends[0]].global_position
	m.state = Monster.S.WANDER
	m.plan = Monster.S.WANDER
	m.target = w.hatches[ends[1]].global_position
	m.trail.clear()
	var told: Array[Array] = []
	var faces: Array[Vector3] = []
	var begun := false
	for i in 60 * 40:
		await t.get_tree().physics_frame
		told.append([m.global_position, m.rotation.y, m.burrow.stage, m.burrow.t])
		faces.append(m.body.face())
		begun = begun or m.burrow.on()
		if begun and not m.burrow.on():
			break
	m.set_physics_process(false)
	m.burrow.stage = Burrow.ABOVE
	m.burrow._nose.clear()
	m.body.bore = 0.0
	m.global_position = told[0][0]
	var off := 0.0
	var between := 0
	var stages := {}
	for i in told.size():
		if i % 3 == 0 or i == told.size() - 1:
			m.net_pos = told[i][0]
			m.net_yaw = told[i][1]
			m.burrow.sync(told[i][2], told[i][3])
		m._follow_network(1.0 / 60)
		stages[m.burrow.stage] = true
		between += 0 if m.global_position.y in [0.0, Crawlways.FLOOR] else 1
		if i > 20 and absf(faces[i].y - m.body.face().y) < 3.0: # not in the one frame between top and bottom
			off = maxf(off, faces[i].distance_to(m.body.face()))
	t.check(between == 0 and stages.size() == 6 and off < 1.6, "another computer sees the same trip (%.1f m apart at the most)" % off)

static func _when_not(t: Node) -> void:
	var m := await _begin(t)
	var g: Game = t.g
	var ends := _ends(g)
	var w := g.facility.crawl
	m.set_physics_process(false)
	m.global_position = w.hatches[ends[0]].global_position
	var to := w.hatches[ends[1]].global_position
	var b := m.burrow
	var ask := func() -> bool: return b._choose(to, 2.0)
	t.check(ask.call(), "it would go")
	var no: Array[String] = []
	m.state = Monster.S.STALK
	if ask.call(): no.append("stalking")
	m.state = Monster.S.CHASE
	if ask.call(): no.append("chasing")
	m.state = Monster.S.WANDER
	m.passive = true
	if ask.call(): no.append("passive")
	m.passive = false
	m.docile = 5.0
	if ask.call(): no.append("docile")
	m.docile = 0.0
	m.hushed = true
	if ask.call(): no.append("in the hush")
	m.hushed = false
	m.threat_set = -1.0
	g.run_time = 1.0
	if ask.call() or not m.grace(): no.append("in the grace period")
	m.threat_set = 1.0
	b.rest = 50.0
	if ask.call(): no.append("so soon again")
	b.rest = 0.0
	g.raining = true
	w.fill(Tuning.CRAWL_FILL - 20.0)
	if ask.call(): no.append("with the water nearly up")
	w.fill(Tuning.CRAWL_FILL * 0.2)
	if not ask.call(): no.append("NOT with a little water")
	w.fill(Tuning.CRAWL_FILL)
	g.raining = false
	if ask.call(): no.append("flooded")
	w.fill(0.0)
	t.check(no.is_empty(), "but not stalking, chasing, docile, in the grace period or the hush, too soon, or into deep water %s" % [no])

static func _water(t: Node) -> void:
	var m := await _begin(t)
	var g: Game = t.g
	var w := g.facility.crawl
	# Full while it is in the very middle
	var worst := 0.0
	for c: Vector2i in w.bore:
		if hash(c) % 7 == 0 or w.niches.has(c) and hash(c) % 3 == 0:
			g.raining = false
			w.fill(Tuning.CRAWL_FILL)
			_put_in(g, Crawlways.foot(c) + Vector3(0.3, 0, 0))
			m.state = Monster.S.INVESTIGATE
			m.target = Crawlways.foot(w.bore.keys()[0])
			var secs := 0.0
			while m.burrow.on() and secs < 60.0:
				secs += 1.0 / 60
				await t.get_tree().physics_frame
			worst = maxf(worst, secs)
	w.fill(0.0)
	t.check(worst < 30.0 and m.global_position.y == 0.0, "full of water, it gets out from anywhere (%.0f s at the most)" % worst)

static func _struck(t: Node) -> void:
	var m := await _begin(t)
	var g: Game = t.g
	var w := g.facility.crawl
	var spot := Crawlways.foot(w.niches.keys()[0])
	var gets_out := func(secs: float) -> bool: return await t.until(func() -> bool: return not m.burrow.on(), secs)
	_put_in(g, spot)
	await t.frames(3)
	m.stun(2.0)
	var at := m.global_position
	await t.frames(60)
	t.check(m.state == Monster.S.STUN and m.global_position == at, "stunned in there it lies where it is")
	t.check(await gets_out.call(40.0), "and then comes out")
	_put_in(g, spot)
	m.chill(12.0)
	t.check(await gets_out.call(90.0) and m.state == Monster.S.DOCILE, "chilled in there it drags itself out")
	m.docile = 0.0
	m.state = Monster.S.WANDER
	# Every state it could be in, and every part of a hatch, with the overload on top
	var stuck: Array[String] = []
	for s: int in Monster.S.values():
		if s in [Monster.S.KILL, Monster.S.STUN, Monster.S.DOCILE]:
			continue
		_put_in(g, spot)
		m.tired = 5.0
		m.timer = 3.0
		m.prey = null
		m.speaker = g.facility.speakers[0]
		m.target = w.hatches[0].global_position
		m.state = s as Monster.S
		if not await gets_out.call(40.0):
			stuck.append(Monster.S.find_key(s))
	for s in [Burrow.TEARING, Burrow.DOWN, Burrow.POUNDING, Burrow.UP]:
		var up: bool = s in [Burrow.TEARING, Burrow.UP]
		for half: float in [0.1, 1.3]:
			m.global_position = w.hatches[1].global_position + Vector3.UP * (0.0 if up or s == Burrow.DOWN and half < 1.0 else Crawlways.FLOOR)
			m.state = Monster.S.INVESTIGATE
			m.target = w.hatches[0].global_position
			m.leap = -1.0
			m.burrow.stage = Burrow.ABOVE
			m.burrow.at = 1
			m.burrow.begin(s)
			m.burrow.t = half
			m.stun(1.0)
			if not await gets_out.call(40.0) or m.global_position.y != 0.0:
				stuck.append("hatch %d" % s)
	t.check(stuck.is_empty(), "nothing leaves it stuck down there %s" % [stuck])
	# The last panel falls with it in there
	_put_in(g, spot)
	m.start_hush()
	await t.frames(30)
	t.check(m.state == Monster.S.STUN and m.global_position.y == Crawlways.FLOOR, "the hush takes it in there as well")
	g.escaping = true
	m.start_escape()
	t.check(await gets_out.call(60.0) and m.state != Monster.S.STUN, "and the alarm brings it out")
	g.escaping = false
	# Speakers
	m.state = Monster.S.WANDER
	_put_in(g, spot)
	var loud := g.facility.speakers[0]
	loud.set_on(true)
	t.check(await gets_out.call(40.0) and m.state in [Monster.S.LURED, Monster.S.RAMPAGE], "a speaker brings it out as well")
	loud.set_on(false)
	# Put somewhere else in the middle of it, as after a kill
	_put_in(g, spot)
	await t.frames(5)
	g._let_go() if g.kill_clock >= 0.0 else m.set("global_position", g.facility.cell_pos(g.facility.lair))
	await t.frames(3)
	t.check(not m.burrow.on() and m.global_position.y == 0.0, "moved out of there by something else, it takes that as it is")

## A recess with a straight stretch on one side of it, and the way that goes.
static func _stretch(w: Crawlways) -> Array:
	for c: Vector2i in w.niches:
		for d: Vector2i in w.bore[c]:
			if range(1, 4).all(func(i: int) -> bool: return w.bore.has(c + d * i) and w.bore[c + d * i].has(-d)) and w.bore[c].has(-d):
				return [c, Vector3(d.x, 0, d.y)]
	return []

static func _hunt(t: Node) -> void:
	var m := await _begin(t)
	var g: Game = t.g
	var w := g.facility.crawl
	var p := g.player
	g.unseen = false
	var lid := w.hatches[0].global_position
	m.set_physics_process(false)
	m.global_position = lid
	# What it hears
	var away: Vector3 = w.ladders[0].global_position
	for c: Vector2i in w.bore:
		if absf(w.distance(away, Crawlways.foot(c)) - 8.0) < 0.1:
			away = Crawlways.foot(c)
			break
	var b := m.burrow
	t.check(b.hears_at(away) < Tuning.NOISE_CRAWL and b.hears_at(away) > Tuning.NOISE_CRAWL_QUIET, "at a hatch it hears crawling 8 m in, but not if they ease themselves along")
	var far := Vector3.INF
	for c in g.facility.cells:
		if w.hatches.all(func(h: CrawlHatch) -> bool: return h.global_position.distance_to(g.facility.cell_pos(c)) > 14.0):
			far = g.facility.cell_pos(c)
			break
	if far != Vector3.INF:
		m.global_position = far
		t.check(b.hears_at(away) > Tuning.NOISE_CRAWL, "and nothing of it from %.0f m off" % far.distance_to(lid))
	m.global_position = Crawlways.foot(w.bore.keys()[0])
	t.check(b.hears_at(g.facility.cell_pos(g.facility.lair)) > Tuning.NOISE_SPRINT, "down there it does not hear anybody in the building")
	m.global_position = lid
	# It saw them climb in
	m.set_physics_process(true)
	p.safe = 0.0
	p.global_position = away
	m.state = Monster.S.CHASE
	m.prey = p
	m.unseen = 0.0
	m.warning = 0.0
	m.last_seen = away
	m._told.clear()
	await t.until(func() -> bool: return b.on(), 3.0)
	t.check(b.on(), "it comes in after somebody it saw go down")
	var secs := 0.0
	while g.kill_clock < 0.0 and secs < 15.0:
		secs += 1.0 / 60
		await t.get_tree().physics_frame
	t.check(g.kill_clock >= 0.0 and secs > Tuning.ENTITY_KNOCK + Tuning.ENTITY_CRAWL_TIME, "and has them if they stay in its way, %.1f s after the first blow" % secs)
	t.check(g.kill_bore and g.player.cam.global_position.y < 0.0, "down there")

static func _recess(t: Node) -> void:
	var got := [0, 0, 0]
	var near := INF
	for i in 6: # in a recess, in one holding their breath, and lying in its way; from either side
		var m := await _begin(t)
		var g: Game = t.g
		g.god = true
		g.unseen = false
		var w := g.facility.crawl
		var p := g.player
		var s := _stretch(w)
		var c: Vector2i = s[0]
		var way: Vector3 = s[1]
		p.global_position = Crawlways.foot(c) + Vector3(w.niches[c].x, 0, w.niches[c].y) * (1.1 if i < 4 else 0.0)
		p._fold(true)
		p.holding = i in [2, 3]
		p.safe = 0.0
		_put_in(g, Crawlways.foot(c) + way * (11.9 if i % 2 else -3.9))
		m.state = Monster.S.INVESTIGATE
		m.target = Crawlways.foot(c) - way * (3.0 if i % 2 else -11.0)
		for k in 300:
			if g.kill_clock >= 0.0:
				got[i / 2] += 1
				break
			if i < 4:
				near = minf(near, m.global_position.distance_to(p.global_position))
			await t.get_tree().physics_frame
		await t.until(func() -> bool: return g.kill_clock < 0.0, 5.0)
		p.holding = false
		g.god = false
	t.check(got[0] == 0 and got[1] == 0 and near < 1.4, "it goes right past somebody still in a recess, breathing or not (%.1f m, %s)" % [near, got])
	t.check(got[2] > 0, "but not past somebody in the bore")

static func _above(t: Node) -> void:
	var m := await _begin(t)
	var g: Game = t.g
	var w := g.facility.crawl
	var p := g.player
	g.unseen = false
	p.safe = 0.0
	# Over the bore, in a hallway, with it passing below
	for c: Vector2i in w.bore:
		if g.facility.room_of.has(c) and w.bore[c].size() == 2 and not w.hatches.any(func(h: CrawlHatch) -> bool: return h.global_position.distance_to(g.facility.cell_pos(c)) < 10.0):
			p.global_position = g.facility.cell_pos(c)
			_put_in(g, Crawlways.foot(c))
			m.state = Monster.S.INVESTIGATE
			m.target = m.global_position
			break
	p.make_noise(Tuning.NOISE_SPRINT)
	m._told[p] = [9.0, 0.0]
	t.check(m.look() == null and m.burrow.sense(1.0) == null and m.state == Monster.S.INVESTIGATE, "somebody right above it is out of its reach")
	# The plan in the offices, and the radar
	g.board.felt.clear()
	g.board._reading = -1
	g.run_time = 100.0
	g.board._feel()
	m.global_position += Vector3(0.5, 0, 0)
	g.run_time = 104.0
	g.board._feel()
	t.check(g.board.felt.is_empty(), "the floors' sensors do not feel it")
	var r := p.radar
	p.rotation.y = 0.0
	r._look(7, p.global_position + Vector3(0, Crawlways.FLOOR, -3.0), Radar.PULSE, -1.0, 1.0, true)
	t.check(r.echoes.size() == 1 and r.echoes[0].strength < Tuning.RADAR_STILL, "the radar gets a faint echo from right below")
	r.echoes.clear()
	r._done.clear()
	r._look(7, p.global_position + Vector3(0, Crawlways.FLOOR, -12.0), Radar.PULSE, -1.0, 1.0, true)
	t.check(r.echoes.is_empty(), "and none from further along")
	# By a hatch it comes out of: told in good time
	m._told.clear()
	p.global_position = w.hatches[0].global_position + Vector3(0.5, 0, 0)
	g.god = true
	_put_in(g, w.ladders[0].global_position)
	m.target = w.hatches[0].global_position
	m.state = Monster.S.INVESTIGATE
	m.burrow.at = 0
	m.burrow.begin(Burrow.POUNDING)
	var secs := 0.0
	var lid := INF
	while g.kill_clock < 0.0 and secs < 12.0:
		secs += 1.0 / 60
		if m.burrow._blown > 0:
			lid = minf(lid, secs)
		await t.get_tree().physics_frame
	t.check(secs - lid > 3.0, "whoever stays on the lid has %.1f s to think about it" % (secs - lid))
	await t.until(func() -> bool: return g.kill_clock < 0.0, 5.0)
	# Somebody else's computer: on one side of the floor and then on the other
	m.set_physics_process(false)
	m.global_position = w.hatches[0].global_position
	m.net_pos = w.ladders[0].global_position
	m._follow_network(1.0 / 60)
	t.check(m.global_position == m.net_pos, "nobody sees it slide through the concrete")

static func _kill(t: Node) -> void:
	var outside := 0
	var into := 0
	var shots := 0
	var deep := INF
	for i in 10:
		var m := await _begin(t)
		var g: Game = t.g
		var w := g.facility.crawl
		var p := g.player
		g.god = true
		g.unseen = false
		var cells: Array = w.niches.keys() if i % 3 == 0 else w.bore.keys()
		var c: Vector2i = cells[(i * 7) % cells.size()]
		var d: Vector2i = w.bore[c][i % w.bore[c].size()]
		var way := Vector3(d.x, 0, d.y)
		p.global_position = Crawlways.foot(c) + (Vector3(w.niches[c].x, 0, w.niches[c].y) * 1.1 if i % 3 == 0 else way * 0.4)
		p._fold(true)
		p.rotation.y = i * 1.3
		p.cam.position = Vector3(0, 0.55, 0)
		if i == 7:
			w.fill(Tuning.CRAWL_FILL * 0.5)
		_put_in(g, Crawlways.foot(c) + way * 1.0)
		await t.frames(2)
		g.hunted = 9.0 if i % 2 else 0.0
		g.catch_player(p)
		var space := p.get_world_3d().direct_space_state
		while g.kill_clock >= 0.0 and not KillScene.black(g.kill_clock, g.kill_slow):
			var eye := p.cam.global_position
			var q := PhysicsPointQueryParameters3D.new()
			q.position = eye
			q.collision_mask = 1
			var off := eye - Crawlways.foot(Vector2i(floori(eye.x / 4), floori(eye.z / 4)))
			if not space.intersect_point(q).is_empty() or off.y < 0.05 or off.y > Crawlways.HEIGHT - 0.05:
				outside += 1
			if g.kill_clock > KillScene.there(g.kill_slow) and g.kill_clock < KillScene.strike(g.kill_slow):
				shots += 1
				var face := m.body.face()
				deep = minf(deep, Crawlways.FLOOR + Crawlways.HEIGHT - face.y)
				into += 1 if eye.distance_to(face) < 0.75 and (-p.cam.global_basis.z).dot(eye.direction_to(face)) > 0.85 else 0
			await t.get_tree().process_frame
		await t.until(func() -> bool: return g.kill_clock < 0.0, 5.0)
		await t.frames(2)
		outside += 0 if p.crawling() and not m.burrow.on() else 100
		g.god = false
	t.check(outside == 0, "killed in the bore, your eyes stay inside it (%d frames out)" % outside)
	t.check(shots > 0 and into > shots * 0.95 and deep > 0.15, "with its face in yours (%d of %d), and room for its head" % [into, shots])

## A teammate dies down there, and you see it from the outside.
static func _watched(t: Node) -> void:
	var low := INF
	var near := INF
	var wide := 0.0
	for i in 4:
		var m := await _begin(t)
		var g: Game = t.g
		var w := g.facility.crawl
		var c: Vector2i = w.bore.keys()[i * 11 % w.bore.size()]
		var d: Vector2i = w.bore[c][0]
		var way := Vector3(d.x, 0, d.y)
		if i == 3:
			w.fill(Tuning.CRAWL_FILL * 0.5)
		var mate := Player.new()
		mate.game = g
		mate.peer_id = 2
		mate.number = 2
		mate.local = false
		g.players[2] = mate
		g.world.add_child(mate)
		mate.set_physics_process(false)
		mate.global_position = Crawlways.foot(c) + way * 0.3
		mate.rotation.y = i * 1.1
		g.player.global_position = Crawlways.foot(c) + way * 1.9
		g.player._fold(true)
		_put_in(g, Crawlways.foot(c) - way * 0.9)
		await t.frames(2)
		g.catch_player(mate)
		for k in int(60 * (KillScene.strike(false) + 0.2)):
			await t.get_tree().process_frame
			if mate.thief.hold != Thief.Hold.LYING:
				continue
			var head := mate.thief.global_transform * Vector3(0, 0, -0.55)
			low = minf(low, mate.thief.global_position.y)
			wide = maxf(wide, absf((head - Crawlways.foot(c)).dot(Vector3(way.z, 0, -way.x))))
			near = minf(near, m.body.face().distance_to(head))
	t.check(low >= Crawlways.FLOOR - 0.01 and low < Crawlways.FLOOR + 0.1 and wide < Crawlways.WIDTH / 2 and near < 0.8, "a teammate killed in there lies along it, with its face in theirs (%.1f, %.2f, %.2f m)" % [low, wide, near])

## No tunnels, no difference.
static func _elsewhere(t: Node) -> void:
	t.g.start_tutorial()
	var m: Monster = t.g.monster
	t.check(t.g.facility.crawl != null or not m.burrow.detour(Vector3.ZERO, 1.0, 1.0) and not m.burrow.tour() and m.burrow.noted(Vector3.ONE) == Vector3.ONE, "nothing to do with any of it where there are no tunnels")
