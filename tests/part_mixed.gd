## Contracted runs in buildings that somebody put together: whatever is asked for can be had
## there, and the cheats, the names and the map at the end get along with it.
static func run(t: Node) -> void:
	await t.fresh()
	var g: Game = t.g
	var rng := RandomNumberGenerator.new()
	rng.seed = 27
	var changed := []
	var astray := []
	var empty := 0
	var seen := {}
	for go in 22:
		var own := {}
		for id: String in CustomRules.DEFAULTS:
			own[id] = 0 if go % 4 == 0 and id not in ["size", "panels"] else rng.randi_range(0, CustomRules.most(id))
		own.size = mini(go % 6, 4) # the biggest are slow to build, and part_custom has them
		own = CustomRules.checked(own)
		var rules := Levels.rules_for(Levels.CUSTOM, own)
		var ids := PackedInt32Array([1, 2] if go % 2 else [1])
		var what: Dictionary = g.job.draw(rules, Game.WANTS, ids.size())
		if what.offers.is_empty() or what.valuables.is_empty() or what.challenge.is_empty():
			empty += 1
			continue
		for offer: Dictionary in what.offers:
			var goals := {valuables = what.valuables, challenge = what.challenge, contract = offer.duplicate()}
			if offer == what.offers[0]: # one building for all three
				g._begin(3000 + go, ids, false, Levels.CUSTOM, {mode = Game.Mode.CONTRACTED, custom = own, goals = goals})
				g.events.timer = 1e9
				g.monster.set_physics_process(false)
			var fitted := Job.fit(offer.duplicate(), g.facility)
			seen[offer.id] = true
			if fitted.id != offer.id:
				changed.append([go, offer, own])
		if g.job.results().size() != 3 or g.loot.lying.size() <= g.loot.goal.get("any", 0):
			astray.append([go, "too little there", own])
		if g.loot.goal.has("one"):
			var id: String = g.loot.goal.one
			var at: Vector3 = g.loot.lying[id].global_position
			var home: int = Loot.ITEMS[id].home
			var there: bool = Crawlways.inside(at) if home < 0 else g.facility.kind_at(g.facility.cell_of(at)) == home
			if not there and Loot._barred(what.challenge.id).is_empty():
				astray.append([go, id, own])
		await t.frames(3)
	t.check(empty == 0, "something of each can be asked for in any building (%d times not)" % empty)
	t.check(changed.is_empty(), "every contract on offer can be fulfilled there %s" % [changed])
	t.check(astray.is_empty(), "what you are sent for lies where it belongs %s" % [astray])
	t.check(seen.size() >= 7, "%d kinds of contracts came up" % seen.size())
	t.check(not g.fair, "and none of it counts")
	# All the way out, with something in the bag
	g._begin(77, PackedInt32Array([1]), false, Levels.CUSTOM, {mode = Game.Mode.CONTRACTED, custom = CustomRules.DEFAULTS, goals = {valuables = {any = 1}, contract = {id = "map", share = 1}, challenge = {id = "bypass"}}})
	g.monster.set_physics_process(false)
	var id: String = g.loot.lying.keys()[0]
	g.player.global_position = g.loot.lying[id].global_position
	g.loot.request(id)
	g.player.lidar.spread = 0.75
	for i in 6:
		g.player.global_position = g.facility.cell_pos(g.facility.exit_cell + Vector2i.UP * i)
		g.player.rotation.y = i
		await t.frames(1)
		for n in 300:
			g.player.lidar._fire()
	await t.frames(40)
	g._player_out.rpc()
	await t.frames(5)
	t.check(g.state == Game.State.WON and g.job.results().all(func(r: Dictionary) -> bool: return r.state == Job.State.DONE), "three stars: %s" % [g.job.results().map(func(r: Dictionary) -> int: return r.state)])
	t.check(Settings.best_time(Levels.CUSTOM, false) == 0.0 and g.loot.brought() == [id], "no best time, and the thing is out")
	# Practice, in the same building
	g._begin(77, PackedInt32Array([1]), false, Levels.CUSTOM, {mode = Game.Mode.PRACTICE, custom = own_empty(), goals = {valuables = {any = 1}}})
	t.check(g.loot.lying.is_empty() and g.job.results().is_empty(), "nothing is asked for in practice")
	for k: Key in [KEY_F1, KEY_F2, KEY_F3, KEY_F4, KEY_F5, KEY_F6, KEY_F7, KEY_F8, KEY_F9]:
		t.press(k)
	await t.frames(10)
	t.check(g.god and g.bright and g.unseen, "the function keys work in a building with next to nothing in it")
	g.to_menu()
	t.check(not g.god and not g.bright and not g.unseen, "and are off in the menu")

static func own_empty() -> Dictionary:
	var own := {}
	for id: String in CustomRules.DEFAULTS:
		own[id] = 0
	return CustomRules.checked(own)
