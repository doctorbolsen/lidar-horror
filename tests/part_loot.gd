extends RefCounted
## Valuables: where they lie in many buildings, whether you can get at them, both kinds of
## goal, what becomes of them when their carrier does not make it, and the amber dots.

static func run(t) -> void:
	await t.fresh()
	_drawing(t)
	await _maps(t)
	await _barred(t)
	await _nothing(t)
	await _taking(t)
	await _one(t)
	await _caught(t)
	await _drowned(t)
	await _second_life(t)
	await _dots(t)
	t.g.mode = Game.Mode.ESCAPE
	t.g.to_menu()

static func begin(t, valuables: Dictionary, ids := [1], map_seed := 9, how_hard := Levels.MEDIUM, challenge := {}) -> Game:
	var g: Game = t.g
	g._begin(map_seed, PackedInt32Array(ids), false, how_hard, {mode = Game.Mode.CONTRACTED, goals = {valuables = valuables, contract = {}, challenge = challenge}})
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	g.tips.close()
	g.events.timer = 1e9
	g.monster.set_physics_process(false)
	g.monster.global_position = g.facility.cell_pos(g.facility.lair)
	for p: Player in g.players.values():
		if not p.local:
			p.set_physics_process(false)
	return g

static func _drawing(t) -> void:
	var ones := {}
	var most := 0
	var ok := true
	for level in Levels.ALL.size():
		for people in range(1, 9):
			for i in 60:
				var d := Loot.draw(Levels.rules_for(level, {}), people)
				ok = ok and Loot.checked(d) == d and d.size() == 1 and Loot.words(d) != ""
				if d.has("one"):
					ones[d.one] = true
				else:
					most = maxi(most, d.any)
					ok = ok and d.any >= 2
	t.check(ok and ones.size() == 8 and most == 5, "draws sensible goals: %d things by name, up to %d of any" % [ones.size(), most])
	var bare: Dictionary = Levels.rules_for(Levels.EASY, {}).duplicate()
	for key in ["offices", "tests", "hatches"]:
		bare[key] = 0
	ok = true
	for i in 300:
		var d := Loot.draw(bare, 8)
		ok = ok and d.get("one", "blood") not in ["usb", "tapes", "blueprints", "pda"] and d.get("any", 1) <= 3
	t.check(ok, "asks for nothing that a building without offices, test rooms and tunnels cannot have")
	t.check(Loot.checked({any = -3}).is_empty() and Loot.checked({one = "moon"}).is_empty() and Loot.checked("x").is_empty() and Loot.checked({any = 999}).any < Loot.ITEMS.size() and Loot.words({}) == "", "nonsense is no goal")

static func _print_of(f: Facility) -> int:
	var all := []
	for n: Node in f.find_children("*", "Node3D", true, false):
		all.append([n.get_class(), (n as Node3D).global_transform])
	return hash([f.cells, f.edges, all])

## Somewhere to stand from which it can be taken, and walked to from the middle of its cell.
static func _reachable(g: Game, v: Valuable) -> bool:
	var f := g.facility
	var space := g.get_world_3d().direct_space_state
	var p := v.global_position
	var low := Crawlways.inside(p)
	var cap := CapsuleShape3D.new()
	cap.radius = 0.31 if low else 0.36
	cap.height = 0.76 if low else 1.7
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = cap
	q.collision_mask = 1
	var level := Crawlways.FLOOR if low else 0.0
	for far: float in [0.0, 0.5, 0.9, 1.3, 1.7, 2.1]:
		for i in 16:
			var at := Vector3(p.x, level, p.z) + Vector3(far, 0, 0).rotated(Vector3.UP, i * TAU / 16)
			var c := f.cell_of(at)
			var middle := Crawlways.foot(c) if low else f.cell_pos(c)
			if low and not f.crawl.bore.has(c) or not low and (not f.room_of.has(c) or f.path_cells(f.cell_pos(f.exit_cell), middle).is_empty()):
				continue
			var up := Vector3.UP * (0.46 if low else 0.90)
			q.transform = Transform3D(Basis(), at + up)
			q.motion = Vector3.ZERO
			if not space.intersect_shape(q, 1).is_empty():
				continue
			var eye := at + Vector3.UP * (0.55 if low else 1.6)
			if not space.intersect_ray(PhysicsRayQueryParameters3D.create(eye, p, 1)).is_empty():
				continue
			# Furniture stands in the middle of some cells: then from the edge towards any neighbour
			var froms := [middle]
			for d: Vector2i in Facility.DIRS:
				froms.append(middle + Vector3(d.x, 0, d.y) * 1.45)
				froms.append(middle + Vector3(d.x + d.y, 0, d.y - d.x) * 1.4)
			for from: Vector3 in froms:
				q.transform = Transform3D(Basis(), from + up)
				q.motion = at - from
				var go := space.cast_motion(q)
				if not go.is_empty() and go[0] >= 0.99:
					return true
	return false

static func _maps(t) -> void:
	var g: Game = t.g
	var same := true
	var again := true
	var home := {}
	var away := {}
	var lost := []
	var bad := []
	var count := 0
	for i in 20:
		var level := i % Levels.ALL.size()
		g._begin(100 + i, PackedInt32Array([1]), false, level, {mode = Game.Mode.ESCAPE})
		var before := _print_of(g.facility)
		begin(t, {any = 9}, [1], 100 + i, level)
		same = same and _print_of(g.facility) == before
		var spots := g.loot.spots.duplicate()
		await t.frames(3)
		var f := g.facility
		var space := g.get_world_3d().direct_space_state
		for id: String in g.loot.lying:
			count += 1
			var v: Valuable = g.loot.lying[id]
			var at := v.global_position
			var c := f.cell_of(at)
			var what := "%s, level %d seed %d at %s" % [id, level, 100 + i, at]
			var is_home: bool = Crawlways.inside(at) if id == "pda" else f.kind_at(c) == Loot.ITEMS[id].home
			var tally := home if is_home else away
			tally[id] = tally.get(id, 0) + 1
			if not _reachable(g, v):
				lost.append(what)
			# Something under it, and nothing in it
			var drop := 0.02 + Valuable.UP
			var under := space.intersect_ray(PhysicsRayQueryParameters3D.create(at, at + Vector3.DOWN * 0.6, 1))
			if id != "coolant" and (under.is_empty() or absf(under.position.y - (at.y - Valuable.UP)) > 0.07): # that one is strapped up, or stands on a tank's feet, which are not solid
				bad.append("floats or sinks (%s): %s" % [under.get("position"), what])
			var q := PhysicsShapeQueryParameters3D.new()
			var ball := SphereShape3D.new()
			ball.radius = 0.09
			q.shape = ball
			q.transform = Transform3D(Basis(), at + Vector3.UP * 0.06)
			q.collision_mask = 1
			if not space.intersect_shape(q, 1).is_empty():
				bad.append("in something: " + what)
			for n: Node3D in f.panels + f.boards + f.batteries:
				if n.global_position.distance_to(at) < 0.5:
					bad.append("in the way of something: " + what)
		if i < 4:
			begin(t, {any = 9}, [1, 2, 3], 100 + i, level)
			again = again and g.loot.spots == spots
	t.check(same, "the building is the same with and without them")
	t.check(again, "and they lie in the same places every time, however many play")
	for s: String in lost + bad:
		print("  ", s)
	t.check(lost.is_empty(), "%d of them, every one within reach" % count)
	t.check(bad.is_empty(), "on something, and not in anything")
	print("  at home %s, elsewhere %s" % [home, away])
	t.check(Loot.ITEMS.keys().all(func(id: String) -> bool: return Loot.ITEMS[id].has("maybe") or not away.has(id)), "each in its own kind of room")

static func _barred(t) -> void:
	var g: Game = t.g
	var ok := true
	for i in 10:
		begin(t, {any = 9}, [1], 40 + i, i % Levels.ALL.size(), {id = "no_tunnels"})
		ok = ok and g.loot.spots.size() == 10 and g.loot.spots.values().all(func(at: Transform3D) -> bool: return not Crawlways.inside(at.origin))
		begin(t, {one = "pda"}, [1], 40 + i, i % Levels.ALL.size(), {id = "no_tunnels"})
		ok = ok and not Crawlways.inside(g.loot.spots.pda.origin)
	t.check(ok, "nothing in the tunnels if nobody may go there, not even what belongs there")
	ok = true
	for i in 6:
		begin(t, {any = 9}, [1], 40 + i, i % Levels.ALL.size(), {id = "no_frozen_tools"})
		var cold := Frost.reach(g.facility)
		ok = ok and not cold.has(g.facility.cell_of(g.loot.spots.coolant.origin))
	t.check(ok, "and the coolant out of the cold if tools may not freeze")

static func _nothing(t) -> void:
	var g: Game = t.g
	for mode: int in [Game.Mode.ESCAPE, Game.Mode.PRACTICE]:
		g._begin(9, PackedInt32Array([1]), false, Levels.MEDIUM, {mode = mode, goals = {valuables = {any = 2}, contract = {}, challenge = {}}})
		await t.frames(2)
		t.check(g.loot.lying.is_empty() and g.loot.progress() == "" and g.loot.state() == Job.State.OPEN and not g.hud.gauges.pocket.visible and g.facility.goods.is_empty(), "nothing of it in mode %d" % mode)

static func stand_by(t, p: Player, v: Valuable) -> void:
	p.velocity = Vector3.ZERO
	p.global_position = Vector3(v.global_position.x, 0, v.global_position.z) + Vector3(0.01, 0, 0.4)
	p.net_pos = p.global_position
	if p.local:
		p.look_at(Vector3(v.global_position.x, 0, v.global_position.z))
	await t.frames(1)

## Everything on the floor near the exit, so that one can walk up to it.
static func gather(g: Game) -> Array:
	var i := 0
	for id: String in g.loot.lying:
		g.loot.lying[id].global_position = g.facility.cell_pos(g.facility.exit_cell) + Vector3(-0.9 + 1.8 * (i % 2), Valuable.UP, -3.0 - 1.5 * (i / 2))
		i += 1
	return g.loot.lying.keys()

static func walk_out(t, p: Player) -> void:
	t.g.escaping = true
	p.global_position = t.g.facility.cell_pos(t.g.facility.exit_cell) + Vector3(0, 0, 2.5 + Tuning.WAY_OUT)
	await t.until(func() -> bool: return p.escaped, 2.0)

static func _taking(t) -> void:
	var g := begin(t, {any = 2})
	t.check(g.loot.lying.size() == 3 and g.loot.progress() == "0 / 2", "any two: three of them lie about")
	var ids := gather(g)
	g.player.global_position = g.facility.cell_pos(g.facility.lair)
	g.loot.request(ids[1])
	g.loot.request("moon")
	t.check(g.loot.held.is_empty(), "not from far away, and nothing that is not there")
	await stand_by(t, g.player, g.loot.lying[ids[0]])
	t.check(g.player.find_interactable() == g.loot.lying[ids[0]], "within reach")
	t.press(KEY_E)
	await t.frames(3)
	t.check(g.loot.carried_by(1) == [ids[0]] and g.loot.lying.size() == 2 and g.loot.progress() == "1 / 2" and g.hud.gauges.pocket.visible, "E takes it, and there is a picture of it on the steel")
	await stand_by(t, g.player, g.loot.lying[ids[1]])
	t.press(KEY_E)
	await t.frames(2)
	t.check(g.loot.progress() == "2 / 2" and g.loot.state() == Job.State.OPEN, "two in hand are not out yet")
	await walk_out(t, g.player)
	t.check(g.loot.state() == Job.State.DONE and g.loot.brought().size() == 2 and g.state == Game.State.WON, "through the hatch: done")
	g = begin(t, {any = 2})
	ids = gather(g)
	await stand_by(t, g.player, g.loot.lying[ids[0]])
	g.loot.request(ids[0])
	await walk_out(t, g.player)
	t.check(g.loot.state() == Job.State.FAILED and g.loot.progress() == "1 / 2", "one is not enough")

static func _one(t) -> void:
	var g := begin(t, {one = "tapes"}, [1, 2])
	t.check(g.loot.lying.has("tapes") and g.loot.lying.size() >= 3, "one by name, among %d" % g.loot.lying.size())
	var ids := gather(g)
	var other: String = ids.filter(func(id: String) -> bool: return id != "tapes")[0]
	await stand_by(t, g.player, g.loot.lying[other])
	g.loot.request(other)
	t.check(g.loot.held.has(other) and g.loot.progress() == "0 / 1", "the others do not count")
	await stand_by(t, g.player, g.loot.lying.tapes)
	g.loot.request("tapes")
	await walk_out(t, g.player)
	t.check(g.state == Game.State.PLAY and g.loot.state() == Job.State.DONE and g.loot.progress() == "1 / 1", "done as soon as it is out, whoever is still inside")

static func _caught(t) -> void:
	var g := begin(t, {any = 2}, [1, 2, 3])
	var ids := gather(g)
	var a: Player = g.players[2]
	var b: Player = g.players[3]
	g.loot._taken(ids[0], 2)
	g.loot._taken(ids[1], 2)
	g.loot._taken(ids[2], 3)
	await t.frames(2)
	t.check(g.loot.progress() == "3 / 2" and g.loot.carried_by(2).size() == 2 and not g.hud.gauges.pocket.visible, "teammates have them")
	a.global_position = g.facility.cell_pos(g.facility.exit_cell) + Vector3(0.3, 0, -8)
	g.catch_player(a)
	await t.frames(2)
	var near: bool = g.loot.lying.size() == 2 and g.loot.lying.values().all(func(v: Valuable) -> bool: return v.global_position.distance_to(a.global_position) < 1.8 and _reachable(g, v))
	t.check(near and g.loot.carried_by(2).is_empty(), "whoever is caught leaves theirs there, side by side")
	b.global_position = g.facility.cell_pos(g.facility.exit_cell) + Vector3(0, 0, -11)
	g._on_peer_left(3)
	await t.frames(2)
	t.check(g.loot.lying.size() == 3 and g.loot.held.is_empty(), "and so does whoever leaves")
	await stand_by(t, g.player, g.loot.lying[ids[0]])
	g.loot.request(ids[0])
	t.check(g.loot.carried_by(1) == [ids[0]], "they can be taken again")

static func _drowned(t) -> void:
	var g := begin(t, {any = 2}, [1, 2])
	var w := g.facility.crawl
	t.check(w != null, "there are tunnels")
	if w == null:
		return
	var a: Player = g.players[2]
	var ids := g.loot.lying.keys()
	g.loot._taken(ids[0], 2)
	a.global_position = Crawlways.foot(w.bore.keys()[w.bore.size() / 2])
	g.loot._put("pda", Transform3D(Basis(), a.global_position + Vector3(0.2, 0, 0)))
	g.drown_player(a)
	g.loot._dropped(2, PackedStringArray([ids[0]]), PackedVector3Array([Vector3.ZERO])) # nobody has it any more
	w.level = 1.0
	t.check(w.flooded(), "full of water")
	g._float_up()
	await t.frames(2)
	t.check(g.loot.lying.has(ids[0]) and g.loot.lying.values().all(func(v: Valuable) -> bool: return not Crawlways.inside(v.global_position)), "what was down there comes up")
	t.check(_reachable(g, g.loot.lying[ids[0]]) and _reachable(g, g.loot.lying.pda), "by a hatch, within reach")

static func _second_life(t) -> void:
	var g := begin(t, {any = 2})
	var id: String = gather(g)[0]
	g.loot._taken(id, 1)
	g.player.global_position = g.facility.cell_pos(g.facility.exit_cell) + Vector3(0, 0, -6)
	g.sample = Game.Sample.WAITING
	preload("res://tests/clone_help.gd").machine(g)
	var at := g.player.global_position
	t.check(g.second_life(), "one more life")
	g.catch_player(g.player)
	t.check(g.state == Game.State.PLAY and g.loot.lying.has(id) and g.loot.lying[id].global_position.distance_to(at) < 1.8 and g.loot.state() == Job.State.OPEN, "a second life starts without them: they are where you fell")
	g = begin(t, {any = 2})
	g.loot._taken(gather(g)[0], 1)
	g.catch_player(g.player)
	t.check(g.state == Game.State.DEAD and g.loot.state() == Job.State.FAILED, "without one it is over")

## Everything about the dots that are not on one.
static func _white(l: Lidar) -> Array:
	var all := []
	for i in l.count:
		if not l.mm.is_amber(i):
			all.append([i, l.pos[i], l.mm._lots[i / DotCloud.EACH].multimesh.get_instance_transform(i % DotCloud.EACH)])
	return all

static func _dots(t) -> void:
	var g := begin(t, {any = 2}, [1, 2])
	var ids := gather(g)
	var v: Valuable = g.loot.lying[ids[0]]
	await t.frames(2)
	var l := g.player.lidar
	l.set_physics_process(false)
	await stand_by(t, g.player, v)
	g.player.global_position.z += 1.0
	g.player.set_physics_process(false)
	g.player.cam.look_at(v.global_position)
	g.player.cam.force_update_transform()
	l.spread = 0.2
	await t.frames(2)
	for i in 400:
		l._fire()
	var amber := range(l.count).filter(func(i: int) -> bool: return l.mm.is_amber(i))
	var b := v.box()
	t.check(amber.size() > 20 and amber.size() < l.count and amber.all(func(i: int) -> bool: return b.has_point(l.pos[i])), "%d of %d dots are amber, all of them on it" % [amber.size(), l.count])
	var seen := DisplayServer.get_name() != "headless" # or the computer keeps no record of what is drawn
	var place: int = l.mm._amber[amber[0]]
	t.check(not seen or l.mm._amber_lots[place / DotCloud.EACH].get_instance_transform(place % DotCloud.EACH).origin.is_equal_approx(l.pos[amber[0]]), "where the beam hit")
	t.check(_white(l).all(func(d: Array) -> bool: return not b.grow(-0.06).has_point(d[1]) and (not seen or d[2].origin.is_equal_approx(d[1]))), "and the others are white, in their places")
	t.check(g.record.points.size() > 0 and Array(g.record.kinds).count(RunLog.VALUABLE) > 10, "on the map at the end as well")
	# Over the network, as a teammate would send them
	var data := PackedByteArray()
	var sent := RunLog.new()
	for i: int in amber.slice(0, 20):
		sent.queue(l.pos[i], RunLog.VALUABLE)
	sent.queue(Vector3(1, 0, 1), RunLog.WALL)
	data = sent.packet()
	var got := RunLog.new()
	var dots := got.take(2, data, 1.0)
	var places := {} # two of them may be rounded to the same one
	for p in dots.slice(0, 20):
		places[p] = true
	t.check(dots.size() == 21 and got.amber.size() == places.size() and places.size() > 15 and got.amber.has_all(places.keys()) and not got.amber.has(dots[20]), "a teammate's are amber for whoever watches them")
	# A screen full of them
	var white := _white(l)
	l.load_dots(l.kept())
	t.check(range(l.count).filter(func(i: int) -> bool: return l.mm.is_amber(i)).size() == amber.size(), "still amber after going back to one's own eyes")
	white = _white(l)
	g.player.global_position.z -= 1.0
	g.loot.request(ids[0])
	t.check(not range(l.count).any(func(i: int) -> bool: return l.mm.is_amber(i)) and _white(l).slice(0, white.size()).size() > 0, "gone with the thing")
	var after := {}
	for d: Array in _white(l):
		after[d[0]] = d
	t.check(white.all(func(d: Array) -> bool: return after[d[0]] == d), "and not one white dot has moved")
	var n := l.kept().size()
	l.load_dots(l.kept())
	l.add_dot(g.record.amber.keys()[0])
	t.check(l.count == n and l.mm._amber.is_empty(), "for good, even if a teammate's come in late")
	for i in Tuning.LIDAR_MAX_DOTS + 50: # round and round, over old amber ones
		if i % 9 == 0:
			g.record.amber[Vector3(i * 0.01, 1, 0)] = true
		l.add_dot(Vector3(i * 0.01, 1, 0))
	var fits := true
	for i in l.count:
		fits = fits and l.mm.is_amber(i) == g.record.amber.has(l.pos[i])
	t.check(fits and l.mm._amber.size() + l.mm._amber_free.size() == l.mm._amber_lots.size() * DotCloud.EACH, "right ones amber once the oldest are written over")
	g.player.set_physics_process(true)
