extends RefCounted
## The escape: it wrecks the rooms around the way out, never waits at the exit itself, and
## goes after whatever it hears of the players.
const LOUD := 40.0 ## a noise it cannot miss from where these tests make it

static func run(t: Node) -> void:
	await t.fresh()
	for lv: int in [Levels.EASY, Levels.MEDIUM, Levels.HARD]:
		await _rooms(t, lv)
	await _noises(t)
	await _senses(t)
	t.g.level = Levels.MEDIUM
	await t.fresh()

## The alarm, with nobody for it to find.
static func _alarm(t: Node, lv: int, number: int) -> void:
	var g: Game = t.g
	g.level = lv
	g._begin(700 + number, PackedInt32Array([1]), false, lv)
	seed(80 + number)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	g.events.timer = 1e9
	for panel in g.facility.panels:
		g._panel_down(panel.index, false)
	g.end_hush()
	g.unseen = true
	g.player.set_physics_process(false)
	await t.frames(1)

static func _rooms(t: Node, lv: int) -> void:
	var g: Game = t.g
	var id: String = Levels.NAMES[lv]
	for go in 2:
		await _alarm(t, lv, go)
		var f := g.facility
		var m := g.monster
		var exit := f.cell_pos(f.exit_cell)
		var far := func(r: Facility.Room) -> float: return f.path_distance(exit, f.cell_pos(m._middle(f.rooms.find(r))))
		var haunts := m.haunts()
		var furthest: float = haunts.map(far).max()
		var nearer := f.rooms.filter(func(r: Facility.Room) -> bool: return r not in haunts and far.call(r) < furthest and not f.dead_air(f.cell_pos(m._middle(f.rooms.find(r)))))
		t.check(haunts.size() == Tuning.HAUNT_ROOMS and nearer.size() <= 1, "%s: the %d rooms nearest to the way out, up to %.0f m (%d of %d nearer ones left out)" % [id, haunts.size(), furthest, nearer.size(), f.rooms.size()])
		m.global_position = f.cell_pos(f.lair)
		m.timer = 0.0
		var been := {}
		var astray := 0
		var on_step := 0
		var longest := 0
		var there := 0
		for i in 60 * 50:
			await t.frames(1)
			var c := f.cell_of(m.global_position)
			if m.state in [Monster.S.HAVOC, Monster.S.FRENZY]:
				astray += 0 if m.arena in haunts else 1
				if m.arena and m.arena.rect.has_point(c):
					been[m.arena] = true
			if i >= 60 * 25:
				there += 1 if f.path_distance(m.global_position, exit) <= furthest + Facility.CELL * 3 else 0
			on_step = on_step + 1 if m._doorstep(c) else 0 # at most on its way from one room to another
			longest = maxi(longest, on_step)
		t.check(astray == 0 and been.size() >= 3, "%s: in 50 s it has been in %d of them, and nowhere else" % [id, been.size()])
		t.check(there > 60 * 20, "%s: it stays in that part of the building (%.0f%% of the time)" % [id, there / 15.0])
		t.check(longest < 60 * 3, "%s: and does not stay on the doorstep (%.1f s)" % [id, longest / 60.0])

static func _screeches(g: Game) -> int:
	return g.world.find_children("*", "AudioStreamPlayer3D", true, false).filter(func(n: AudioStreamPlayer3D) -> bool: return n.stream == Sfx.stream("screech")).size()

static func _noises(t: Node) -> void:
	var g: Game = t.g
	await _alarm(t, Levels.HARD, 5)
	var f := g.facility
	var m := g.monster
	m.set_physics_process(false)
	# Somewhere with a clear way of some length to a noise it can hear
	var from := f.exit_cell + Vector2i.UP * 4
	var spot := f.cell_pos(from + Vector2i.DOWN * 2)
	m.global_position = f.cell_pos(from)
	var calm := func(s: Monster.S) -> void:
		m.state = s
		m.warning = 0.0
		m.leap = -1.0
		m.timer = 5.0
		m.voice_rest = 0.0
	calm.call(Monster.S.HAVOC)
	for s in f.speakers:
		s.turned_on.emit(s)
	NoiseBus.emit_noise(spot, Tuning.NOISE_DOOR)
	NoiseBus.emit_noise(spot, Tuning.NOISE_BURST)
	t.check(m.state == Monster.S.HAVOC, "sirens, doors and bursting pipes do not interest it")
	var reach := m.hearing() * Tuning.NOISE_SPRINT
	var flat := Vector3(0, 0, 1)
	g._noise(m.global_position + flat * (reach + 0.5), Tuning.NOISE_SPRINT)
	t.check(m.state == Monster.S.HAVOC, "nor does somebody running further off than %.1f m" % reach)
	calm.call(Monster.S.FRENZY)
	t.check(m.hearing() * Tuning.NOISE_SPRINT < reach * 0.8, "it hears less while it throws itself about")
	g._noise(m.global_position + flat * (reach - 0.5), Tuning.NOISE_SPRINT)
	t.check(m.state == Monster.S.FRENZY, "so that the same steps may go unnoticed")
	for s: Monster.S in [Monster.S.HAVOC, Monster.S.FRENZY, Monster.S.SEARCH]:
		calm.call(s)
		var before := _screeches(g)
		g._noise(spot, LOUD)
		t.check(m.state == Monster.S.INVESTIGATE and m.target == spot and m.warning >= Tuning.ESCAPE_WARNING and _screeches(g) == before + 1, "%s: running close by gets its attention, and it lets you know" % Monster.S.keys()[s])
	# It sets off late, runs, finds nothing, and leaves
	m.set_physics_process(true)
	var at := m.global_position
	await t.frames(int(Tuning.ESCAPE_WARNING * 30))
	var up := m.body.wants_up
	await t.frames(int(Tuning.ESCAPE_WARNING * 30) - 3)
	t.check(m.global_position.distance_to(at) < 0.01 and up, "first it rears up, for %.1f s" % Tuning.ESCAPE_WARNING)
	await t.frames(6)
	at = m.global_position
	await t.frames(30)
	t.check(absf(m.global_position.distance_to(at) * 2.0 - Tuning.ENTITY_ESCAPE) < 0.3, "then it comes at %.1f m/s" % (m.global_position.distance_to(at) * 2.0))
	t.check(await t.until(func() -> bool: return m.state == Monster.S.HAVOC, 8.0) and m.arena in m.haunts(), "nobody there: back to its rooms")
	# The worst place for it to be: in front of the exit
	m.global_position = f.cell_pos(from)
	calm.call(Monster.S.HAVOC)
	g._noise(f.cell_pos(f.exit_cell + Vector2i.UP * 2), LOUD)
	t.check(m.state == Monster.S.INVESTIGATE, "it comes for a noise by the exit too")
	t.check(await t.until(func() -> bool: return m._doorstep(f.cell_of(m.global_position)), 4.0), "right up to it")
	var spent := 0
	for i in 60 * 10:
		await t.frames(1)
		spent += 1 if m._doorstep(f.cell_of(m.global_position)) else 0
	t.check(spent < 60 * 4 and not m._doorstep(f.cell_of(m.global_position)), "but it does not stay (%.1f s)" % (spent / 60.0))
	# Leading it on: every step is another place to go to, without another warning
	m.set_physics_process(false)
	m.global_position = f.cell_pos(from)
	calm.call(Monster.S.HAVOC)
	g._noise(spot, LOUD)
	m.warning = 0.0
	g._noise(f.cell_pos(from + Vector2i.DOWN), LOUD)
	t.check(m.target == f.cell_pos(from + Vector2i.DOWN) and m.warning <= 0.0, "whoever goes on running leads it on")
	t.check(m.hearing() * Tuning.NOISE_SPRINT < reach * 0.8, "but on its way it hears less, so a head start counts")
	m.tired = 5.0
	calm.call(Monster.S.HAVOC)
	g._noise(spot, LOUD)
	t.check(m.state == Monster.S.HAVOC, "after you have come to in the tank it leaves you be for a moment")
	m.tired = 0.0
	g.tutorial = true
	g._noise(spot, LOUD)
	g.tutorial = false
	t.check(m.state == Monster.S.HAVOC, "the tutorial has a hunt of its own")

static func _senses(t: Node) -> void:
	var g: Game = t.g
	await _alarm(t, Levels.HARD, 6)
	var f := g.facility
	var m := g.monster
	var p := g.player
	m.set_physics_process(false)
	var exit := f.cell_pos(f.exit_cell)
	m.state = Monster.S.HAVOC
	m.global_position = f.cell_pos(f.exit_cell + Vector2i.UP * 3)
	p.global_position = exit
	p.crouching = false
	t.check(m.echo_reach(p) == Tuning.ECHO_ESCAPE, "upright it finds you from %.0f m" % m.echo_reach(p))
	p.crouching = true
	t.check(m.echo_reach(p) < Tuning.ECHO_ESCAPE * 0.7, "crouched from %.0f m" % m.echo_reach(p))
	p.crouching = false
	m.state = Monster.S.FRENZY
	t.check(m.echo_reach(p) < Tuning.ECHO_ESCAPE * 0.7, "and from %.0f m while it throws itself about" % m.echo_reach(p))
	# Close by all at once: a moment to do something about it, and then no more
	m.state = Monster.S.HAVOC
	m.arena = m.haunts()[0]
	p.global_position = f.cell_pos(f.exit_cell + Vector2i.UP)
	p.velocity = Vector3.ZERO
	m._told.clear()
	m.warning = 0.0
	g.unseen = false
	m.set_physics_process(true)
	var took := 0
	while m.state != Monster.S.CHASE and took < 60 * 5:
		m.global_position = f.cell_pos(f.exit_cell + Vector2i.UP * 2)
		await t.frames(1)
		took += 1
	t.check(took >= int(Tuning.ESCAPE_REACT * 60) and took < 60 * 3, "near all at once, it takes %.1f s to find you" % (took / 60.0))
	g.unseen = true
	m.set_physics_process(false)
	# The real thing: somebody sprints up the hall, and it is round the corner
	m.state = Monster.S.HAVOC
	m.warning = 0.0
	m.global_position = f.cell_pos(f.exit_cell + Vector2i(f.devices, -4)) # the room where the lidar was
	p.global_position = exit
	p.rotation.y = 0.0
	g.unseen = false
	p.set_physics_process(true)
	Input.action_press("forward")
	Input.action_press("sprint")
	t.check(await t.until(func() -> bool: return m.state == Monster.S.INVESTIGATE, 2.5), "it hears real footsteps too")
	Input.action_release("forward")
	Input.action_release("sprint")
	p.set_physics_process(true)
	g.unseen = false
