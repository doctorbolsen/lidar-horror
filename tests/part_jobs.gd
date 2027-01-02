extends RefCounted
## Contracts and challenges: what is drawn for which building, and every one of them met and
## not met. The levels are in part_jobs_small.gd and part_jobs_big.gd.

const OPEN := Job.State.OPEN
const DONE := Job.State.DONE
const FAILED := Job.State.FAILED

static func run(t: Node) -> void:
	await t.fresh()
	_draw(t)
	_strange(t)
	await _fits(t)
	await _scan(t)
	await _ends(t)
	await _screen(t)
	_plain(t)

## Everything on two of the levels: part_jobs_small.gd and part_jobs_big.gd.
static func levels(t: Node, which: Array) -> void:
	await t.fresh()
	for level: int in which:
		await _contracts(t, level)
		await _challenges(t, level)

## A run with these goals. Nothing moves in it but what we move.
static func go(t: Node, level: int, contract := {}, challenge := {}, ids := [1]) -> void:
	var g: Game = t.g
	g.mode = Game.Mode.CONTRACTED
	g._begin(40 + level, PackedInt32Array(ids), false, level, {mode = Game.Mode.CONTRACTED, goals = {valuables = {}, contract = contract, challenge = challenge}})
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	g.monster.set_physics_process(false)
	g.events.timer = 1e9
	g.player.set_physics_process(false)
	await t.frames(3)

## Other goals in the same building.
static func ask(t: Node, contract := {}, challenge := {}) -> void:
	t.g.record = RunLog.new()
	t.g.player.global_position = t.g.facility.cell_pos(t.g.facility.exit_cell)
	t.g.job.begin({valuables = {}, contract = contract, challenge = challenge})

static func look(t: Node) -> void:
	await t.frames(16) # it looks five times a second

static func stand(t: Node, c: Vector2i, below := false) -> void:
	t.g.player.global_position = t.g.facility.cell_pos(c) + Vector3.UP * (Crawlways.FLOOR if below else 0.0)

static func room(f: Facility, kind: int) -> Rect2i:
	return f.rooms.filter(func(r: Facility.Room) -> bool: return r.kind == kind)[0].rect

# --- Drawing them ---

static func _fine(job: Job, rules: Dictionary, got: Dictionary, people: int) -> String:
	if got.offers.size() != 3:
		return "%d offers" % got.offers.size()
	if got.challenge.is_empty():
		return "no challenge"
	var ids := {}
	var panels: int = rules.panels
	for c: Dictionary in got.offers:
		ids[c.id] = true
		if Job.clash(c, got.challenge):
			return "%s with %s" % [c.id, got.challenge.id]
		if Job.checked("contract", c) != c or job.words("contract", c) == "" or "%" in job.words("contract", c).replace("%d", "").trim_prefix("Scan ").trim_prefix("Map ").substr(3):
			return "nonsense: %s" % [c]
		if c.id == "smash" and (c.count > panels - (panels + 1) / 3 or rules.offices == 0) or c.id == "hack" and c.count != panels \
				or c.id == "crawl" and rules.hatches < 2 or c.id == "offices" and c.count != rules.offices or c.id == "dock" and rules.tests == 0 \
				or c.id == "scan" and (c.room == Facility.Kind.SECURITY and rules.offices == 0 or c.room in [Facility.Kind.ANECHOIC, Facility.Kind.RANGING] and rules.tests == 0):
			return "impossible: %s" % [c]
	if ids.size() != 3:
		return "twice the same"
	var rule: Dictionary = got.challenge
	if Job.checked("challenge", rule) != rule or job.words("challenge", rule) == "" or rule.id == "alive" and rule.alone != (people == 1) \
			or rule.id in ["boards", "speakers"] and rules.offices == 0 or rule.id == "tunnels" and rules.hatches == 0 or rule.id == "batteries" and rules.batteries == 0:
		return "moot: %s" % [rule]
	return ""

static func _draw(t: Node) -> void:
	var job: Job = t.g.job
	var wrong := {}
	var seen := {}
	var odd: Array[Dictionary] = []
	for change: Dictionary in [{panels = 1}, {panels = 1, offices = 0, hatches = 0, tests = 0, batteries = 0}, {panels = 2, offices = 0}, {panels = 12, offices = 5, tests = 4, hatches = 1},
			{hatches = 0}, {tests = 0}, {batteries = 0, speakers = 0}]:
		var r: Dictionary = Levels.ALL[1].duplicate()
		r.merge(change, true)
		odd.append(r)
	for i in 6000:
		var rules: Dictionary = (Levels.ALL + odd)[i % (Levels.ALL.size() + odd.size())]
		var people := 1 + i / 11 % 3
		var got := job.draw(rules, Game.WANTS, people)
		var bad := _fine(job, rules, got, people)
		if bad:
			wrong[bad] = true
		seen[got.challenge.id] = true
		for c: Dictionary in got.offers:
			seen[c.id] = true
	t.check(wrong.is_empty(), "6000 draws: three different contracts each time, possible there, and none against the challenge %s" % [wrong.keys()])
	t.check((Job.CONTRACTS + Job.CHALLENGES).all(func(id: String) -> bool: return seen.has(id)), "and each of the %d comes up" % seen.size())
	var some := job.draw(Levels.ALL[0], {valuables = false, contract = false, challenge = true}, 1)
	t.check(some.offers.is_empty() and not some.challenge.is_empty(), "only what is switched on is drawn")
	some = job.draw(Levels.ALL[0], {contract = true}, 1)
	t.check(some.offers.size() == 3 and some.challenge.is_empty(), "a contract without a challenge")

## Whatever comes over the network.
static func _strange(t: Node) -> void:
	var ok := true
	for bad: Variant in [null, 3, "scan", {}, {id = 4}, {id = "fly"}, {id = "scan"}, {id = "scan", room = 999, share = 50}, {id = "scan", room = "x", share = 50}, {id = "smash"}, {id = "smash", count = "a"}, {id = "alive"}]:
		ok = ok and Job.checked("contract", bad).is_empty()
	t.check(ok and Job.checked("contract", {id = "map", share = 5000, more = 1}) == {id = "map", share = 99}, "nonsense is no contract")

# --- Contracts ---

static func _is(t: Node, state: int, far := -1) -> bool:
	await look(t)
	var ok: bool = t.g.job.contract == state and (far < 0 or t.g.job.now == far)
	if not ok:
		print("  contract is ", Job.State.keys()[t.g.job.contract], " at ", t.g.job.now, " of ", t.g.job.how_many())
	return ok

static func _contracts(t: Node, level: int) -> void:
	var g: Game = t.g
	var name: String = Levels.NAMES[level]
	var all := Levels.ALL[level]
	var soft: int = Job.smashable(all)
	await go(t, level, {id = "entity"})
	var f := g.facility
	# The entity
	g.report_scan(g.player.global_position, 20)
	var ok := await _is(t, OPEN, 13)
	g.report_scan(g.player.global_position, 999999)
	ok = ok and await _is(t, OPEN)
	for i in 5:
		g.report_scan(g.player.global_position, 22)
	t.check(ok and await _is(t, DONE), "%s: scan the entity" % name)
	ask(t, {id = "collar"})
	g.request_tracker()
	ok = g.tracker_holder == 1 and await _is(t, OPEN)
	g.press_tracker()
	t.check(ok and await _is(t, DONE), "%s: set off its collar" % name)
	ask(t, {id = "flash"})
	g.monster.global_position = g.player.global_position + Vector3(0, 0, -Job.NEAR_IT - 1.0)
	g.use_flash()
	ok = await _is(t, OPEN)
	g.overload_left = 0.0
	g.monster.global_position = g.player.global_position + Vector3(0, Crawlways.FLOOR, -1.0)
	g.use_flash()
	ok = ok and await _is(t, OPEN)
	g.overload_left = 0.0
	g.monster.global_position = g.player.global_position + Vector3(0, 0, -Job.NEAR_IT + 1.0)
	g.use_flash()
	t.check(ok and await _is(t, DONE), "%s: the bypass, close to it and on the same floor" % name)
	# Places
	ask(t, {id = "crawl"})
	var hatch := func(i: int) -> Vector2i: return f.cell_of(f.crawl.hatches[i].global_position)
	stand(t, hatch.call(0), true)
	await look(t)
	stand(t, hatch.call(0))
	ok = await _is(t, OPEN)
	stand(t, hatch.call(0), true)
	await look(t)
	stand(t, hatch.call(1), true)
	ok = ok and await _is(t, OPEN)
	stand(t, hatch.call(1))
	t.check(ok and await _is(t, DONE), "%s: crawl, but to another hatch" % name)
	ask(t, {id = "crawl"})
	stand(t, hatch.call(0), true)
	await look(t)
	f.crawl.level = 1.0
	ok = await _is(t, OPEN)
	stand(t, hatch.call(0))
	t.check(ok and await _is(t, FAILED), "impossible in full tunnels, but not for somebody who is in them")
	f.crawl.level = 0.0
	if all.offices > 1:
		ask(t, {id = "offices", count = all.offices})
		var offices := f.rooms.filter(func(r: Facility.Room) -> bool: return r.kind == Facility.Kind.SECURITY)
		for i in offices.size():
			ok = await _is(t, OPEN, i)
			stand(t, offices[i].rect.position)
		t.check(ok and await _is(t, DONE), "%s: %d offices" % [name, offices.size()])
	ask(t, {id = "dock"})
	var r := f.rangings[-1]
	for i in 60:
		g.player.lidar._fire()
	g.player.global_position = r.to_global(Vector3(0, 0, 2.2)) * Vector3(1, 0, 1)
	ok = await _is(t, OPEN, 0)
	g.request_dock(true)
	t.check(ok and g.docked(r.index) == 1 and await t.until(func() -> bool: return g.job.contract == DONE, Job.WATCH + 8.0), "%s: watch the picture" % name)
	# Mapping, as the map at the end has it
	ask(t, {id = "map", share = 20})
	for i in f.cells.size() / 4:
		for k in Recap.ENOUGH:
			g.log_dot(f.cell_pos(f.cells[i]) + Vector3(k * 0.3 - 0.8, 1.0, 0.1), RunLog.WALL)
	ok = await _is(t, DONE)
	g.recap.log = g.record
	g.recap._survey(f)
	t.check(ok and g.job.now == roundi(g.recap.share * 100.0), "%s: map a part of it, counted as at the end (%d%%)" % [name, g.job.now])
	g.recap.log = null
	# Panels
	t.check(f.panels.filter(func(p: Panel3D) -> bool: return not p.lone).size() == soft, "%s: %d panels can be smashed, as the rules say" % [name, soft])
	ask(t, {id = "hack", count = all.panels})
	g.report_hack(0, true)
	ok = await _is(t, OPEN, 1)
	for i in f.panels.size():
		g.report_hack(i, true)
	t.check(ok and await _is(t, DONE), "%s: hack them all" % name)
	ok = true
	for id: String in ["collar", "flash", "smash"]:
		ask(t, {id = id, count = 1})
		ok = ok and await _is(t, FAILED)
	t.check(ok, "the collar, the bypass and smashing are impossible once the lockdown is off")
	await go(t, level, {id = "hack", count = all.panels})
	g.entity_broke_panel(0)
	t.check(await _is(t, FAILED), "hacking them all is, once it has smashed one")
	ask(t, {id = "smash", count = soft})
	for i in range(1, soft):
		ok = ok and await _is(t, OPEN, i)
		g.entity_broke_panel(i)
	t.check(ok and await _is(t, DONE), "%s: have it smash %d" % [name, soft])
	await go(t, level, {id = "smash", count = soft})
	g.report_hack(soft, true) # one of the lone ones
	ok = await _is(t, OPEN)
	g.report_hack(0, true)
	t.check(ok and await _is(t, FAILED), "impossible once too few are left")

## All the rooms it can ask for are there, whatever level.
static func _scan(t: Node) -> void:
	var g: Game = t.g
	for level in Levels.ALL.size():
		await go(t, level)
		var there := true
		var sure := Job.sure_rooms(Levels.ALL[level])
		for kind: int in sure:
			var count := g.facility.rooms.filter(func(r: Facility.Room) -> bool: return r.kind == kind).size()
			there = there and count >= sure[kind] and (sure[kind] > 1) == (count > 1)
		t.check(there, "%s has every room it can ask for, as many as the words say" % Levels.NAMES[level])
	# Somebody walks round a room, looking about, with an honest lidar
	for kind: int in Job.ROOMS:
		var span: Vector2i = Job.ROOMS[kind][1]
		await go(t, Levels.EASY, {id = "scan", room = kind, share = span.y})
		var found: bool = await t.until(func() -> bool: return g.job._rays < 0, 20.0)
		var rect := room(g.facility, kind)
		g.player.lidar.spread = 0.6
		var secs := 0
		while found and secs < 150 and g.job.contract == OPEN:
			stand(t, rect.position + Vector2i(secs / 8 % rect.size.x, secs / 8 / rect.size.x % rect.size.y))
			for k in 10:
				g.player.rotation.y = (secs + k / 10.0) * 0.75
				g.player.cam.rotation.x = 0.75 * sin((secs + k / 10.0) * 2.1)
				await t.frames(1)
				for b in 11:
					g.player.lidar._fire()
			secs += 1
		await look(t)
		t.check(g.job.contract == DONE and secs > 10 and secs < 100, "%s, %d%% of it: %d seconds of scanning" % [Job.ROOMS[kind][0], span.y, secs])
	# What is scanned elsewhere does not count
	await go(t, Levels.EASY, {id = "scan", room = Facility.Kind.CLONING, share = 50})
	await t.until(func() -> bool: return g.job._rays < 0, 20.0)
	for i in 500:
		g.player.lidar._fire()
	t.check(await _is(t, OPEN, 0), "a scan of the hall is none of the room")

# --- Challenges ---

static func _rule(t: Node, state: int) -> bool:
	await look(t)
	return t.g.job.challenge == state

static func _challenges(t: Node, level: int) -> void:
	var g: Game = t.g
	var name: String = Levels.NAMES[level]
	await go(t, level, {}, {}, [1, 7])
	var spent := [0]
	var broken := {
		"tunnels": func() -> void: stand(t, g.facility.cell_of(g.facility.crawl.hatches[0].global_position), true),
		"bypass": func() -> void:
			g.overload_left = 0.0
			g.use_flash(),
		"boards": func() -> void: g.open_board(g.facility.boards[0]),
		"radar": func() -> void: g.player.radar.tick(0.1, true),
		"hacks": func() -> void: g.report_hack(0, false),
		"speakers": func() -> void: g.request_speaker(0, true),
		"batteries": func() -> void:
			spent[0] += 1
			g.request_battery(spent[0] % g.facility.batteries.size()),
		"chamber": func() -> void: stand(t, g.facility.lair),
		"frozen": _freeze.bind(t),
		"alive": func() -> void: g.catch_player(g.players[7]),
	}
	var open := true
	var all := true
	for id: String in broken:
		ask(t, {}, {id = id})
		for other: String in broken:
			if other != id and other not in ["alive", "frozen"] and (other != "batteries" or spent[0] < 7):
				broken[other].call()
				await t.frames(14)
				g.player.global_position = g.facility.cell_pos(g.facility.exit_cell)
				g.board.close()
		if not await _rule(t, OPEN):
			print("  broken by something else: ", id)
			open = false
		broken[id].call()
		if not await _rule(t, FAILED):
			print("  not broken: ", id)
			all = false
		g.board.close()
	t.check(broken.size() == Job.CHALLENGES.size() and open, "%s: no challenge is broken by what it does not forbid" % name)
	t.check(all, "%s: and each by what it does" % name)

static func _freeze(t: Node) -> void:
	var g: Game = t.g
	g._coolant_burst(Frost.vats(g.facility)[0].position)
	g.cold.clock = 60.0
	stand(t, room(g.facility, Facility.Kind.COOLANT).position)
	for i in 30:
		g.player._tend_ice(0.1, false)

# --- A building that is not as expected ---

static func _fits(t: Node) -> void:
	await go(t, Levels.EASY)
	var f: Facility = t.g.facility
	t.check(Job.fit({id = "smash", count = 9}, f).count == 2 and Job.fit({id = "offices", count = 3}, f).count == 1, "counts go by the building")
	var rooms := f.rooms
	var crawl := f.crawl
	var rangings := f.rangings
	var boards := f.boards
	f.rooms = []
	f.crawl = null
	f.rangings = []
	f.boards = []
	var ok := true
	for job: Dictionary in [{id = "scan", room = Facility.Kind.COOLANT, share = 50}, {id = "crawl"}, {id = "dock"}, {id = "offices", count = 2}, {id = "smash", count = 1}]:
		ok = ok and Job.fit(job, f) == {id = "hack", count = 3}
	t.check(ok, "and what it cannot do becomes something that it can")
	f.rooms = rooms
	f.crawl = crawl
	f.rangings = rangings
	f.boards = boards

# --- The end ---

static func _states(g: Game) -> Array:
	return g.job.results().map(func(r: Dictionary) -> int: return r.state)

static func _ends(t: Node) -> void:
	var g: Game = t.g
	await go(t, Levels.EASY, {id = "hack", count = 3}, {id = "radar"})
	t.check(_states(g) == [OPEN, OPEN], "nothing is decided while somebody is in there")
	for i in 3:
		g.report_hack(i, true)
	g.end_hush()
	g._player_out.rpc()
	t.check(g.state == Game.State.WON and _states(g) == [DONE, DONE], "both met, with the last of it on the way out")
	t.check(g.fair and g.new_best, "and the best time counts")
	await go(t, Levels.EASY, {id = "entity"}, {id = "hacks"})
	g.report_hack(0, false)
	g._player_out.rpc()
	t.check(_states(g) == [FAILED, FAILED], "one not done, one broken")
	# With a friend
	await go(t, Levels.EASY, {}, {id = "alive"}, [1, 7])
	g._on_peer_left(7)
	await look(t)
	t.check(g.players.size() == 1 and g.job.challenge == OPEN, "leaving the game is not dying")
	await go(t, Levels.EASY, {}, {id = "alive"}, [1, 7])
	g._player_out.rpc()
	t.check(g.state == Game.State.PLAY and g.job.challenge == OPEN, "one is out, one still in")
	g.catch_player(g.players[7])
	t.check(g.state == Game.State.WON and _states(g) == [FAILED], "and who dies after that still counts")
	# A second life, alone
	await go(t, Levels.EASY, {}, {id = "alive", alone = true})
	g.sample = Game.Sample.WAITING
	g.catch_player(g.player)
	t.check(g.state == Game.State.PLAY and g.job.challenge == FAILED, "a second life is one too many")
	await go(t, Levels.EASY, {id = "entity"}, {})
	await look(t)
	g.catch_player(g.player)
	await t.frames(3)
	t.check(g.state == Game.State.DEAD and not g.job_ui.visible, "nobody got out: no stars")

# --- On the screen ---

static func _tab(t: Node, shifted := false) -> void:
	for down: bool in [true, false]:
		var e := InputEventKey.new()
		e.physical_keycode = KEY_TAB
		e.keycode = KEY_BACKTAB if shifted else KEY_TAB
		e.shift_pressed = shifted
		e.pressed = down
		t.get_viewport().push_input(e)
		if down: # held for a while, and repeating: that is still one press
			await t.frames(20)
			e = e.duplicate()
			e.echo = true
			t.get_viewport().push_input(e)

static func _view(down: bool) -> void:
	var e := InputEventJoypadButton.new()
	e.button_index = JOY_BUTTON_BACK
	e.pressed = down
	Input.parse_input_event(e)
	Input.flush_buffered_events()

static func _screen(t: Node) -> void:
	var g: Game = t.g
	await go(t, Levels.EASY, {id = "smash", count = 2}, {id = "hacks"})
	var ui := g.job_ui
	var there := func() -> bool: return ui.visible and ui._in == 1.0
	var none := func() -> bool: return not ui.visible
	t.check(not ui.visible, "a moment to look round first")
	await t.until(func() -> bool: return ui.visible, 2.0)
	await t.frames(5)
	t.check(ui.plate().position.x < 0.0 and ui.plate().end.x > 0.0, "the list slides in from the left")
	t.check(await t.until(there, 2.0) and ui.lines().size() == 2, "all of it")
	await t.frames(60 * 20)
	t.check(there.call(), "and stays")
	var at := ui.plate()
	var strip := Rect2(g.hud.gauges.strip.position, g.hud.gauges.strip.size)
	t.check(not strip.intersects(at) and Rect2(Vector2.ZERO, ui.size).encloses(at) and at.end.y + 20.0 < 720 * 0.2 - 20.0, "clear of the lamps above it and the messages below")
	var heard := []
	var ear := func(_p: Vector3, _r: float, _b: bool) -> void: heard.append(1)
	NoiseBus.noise_made.connect(ear)
	g.entity_broke_panel(0)
	heard.clear()
	await look(t)
	t.check(there.call() and ui._listed()[0].progress == "1 / 2", "it keeps count")
	await _tab(t)
	t.check(ui.away and await t.until(none, 1.0), "Tab puts it away")
	await t.frames(60)
	t.check(none.call(), "for good, not for as long as it is held")
	g.job.now = 0
	await t.frames(20)
	t.check(none.call() and ui.news.is_empty(), "how far the contract is, is no news")
	g.job.note("slip")
	t.check(await t.until(there, 1.0) and ui._listed().size() == 1 and ui._listed()[0].state == FAILED and heard.is_empty(), "but a lost star slides in, and the entity hears nothing")
	t.check(await t.until(none, JobUI.NEWS + 1.0), "for a moment")
	g.job.contract = DONE
	t.check(await t.until(there, 1.0) and ui._listed().size() == 1 and ui._listed()[0].kind == "contract", "an earned one too")
	await _tab(t, true)
	t.check(not ui.away and await t.until(there, 1.0) and ui._listed().size() == 2, "Tab brings back all of it, sprinting or not")
	await t.frames(int(JobUI.NEWS * 60) + 60)
	t.check(there.call() and ui._listed().size() == 2, "for good again")
	NoiseBus.noise_made.disconnect(ear)
	# Put away with a star in the same moment: all of it goes before the one line comes
	await _tab(t)
	g.job.contract = OPEN
	await t.frames(2)
	await t.until(there, 2.0)
	t.check(ui._listed().size() == 1, "one line, and not the rest again")
	await t.until(none, 6.0)
	# Out of the way of other things
	g.set_paused(true)
	await t.frames(3)
	t.check(ui.visible and ui.lines().size() == 2 and ui.plate().position.x > ui.size.x / 2, "the pause menu has it, wherever it is")
	await _tab(t)
	g.set_paused(false)
	await t.frames(20)
	t.check(ui.away and none.call(), "and Tab does nothing there")
	await _tab(t)
	await t.until(there, 1.0)
	g.open_hack(g.facility.panels[1])
	t.check(await t.until(none, 1.0), "it makes way for a panel")
	await _tab(t)
	g.hack.close()
	t.check(not ui.away and await t.until(there, 1.0), "and comes back by itself")
	g.open_board(g.facility.boards[0])
	t.check(await t.until(none, 1.0), "and for the office board")
	g.board.close()
	t.check(await t.until(there, 1.0), "the same")
	g.tips.at = 0
	t.check(await t.until(none, 1.0), "and for the cards about the tools")
	g.tips.close()
	t.check(await t.until(there, 1.0), "once they are read, it is there")
	# A controller: the same button is the pinger's
	await go(t, Levels.EASY, {id = "smash", count = 2}, {}, [1, 7])
	t.check(await t.until(there, 2.0), "a new run has it again")
	_view(true)
	_view(false)
	t.check(Pad.active and g.player.tool == Player.Tool.PINGER and not ui.away, "View, tapped, is the pinger")
	g.player.swap_left = 0.0
	g.player.tool = Player.Tool.LIDAR
	_view(true)
	await t.frames(15)
	t.check(not ui.away, "held, it waits a little")
	await t.frames(20)
	t.check(ui.away, "and puts the list away")
	await t.frames(90)
	_view(false)
	t.check(ui.away and g.player.tool == Player.Tool.LIDAR, "once, and does nothing else")
	_view(true)
	await t.frames(30)
	_view(false)
	t.check(not ui.away, "and back")
	_view(true)
	g.open_hack(g.facility.panels[0])
	await t.frames(40)
	_view(false)
	g.hack.close()
	await t.frames(40)
	t.check(not ui.away and g.player.tool == Player.Tool.LIDAR, "a panel in between takes it out of your hands")
	await _tab(t)
	t.check(ui.away and not Pad.active, "the keyboard goes on from there")
	await go(t, Levels.EASY, {id = "smash", count = 2})
	t.check(await t.until(there, 2.0) and not ui.away, "and each run begins with it")
	Pad._use(false)

## Not in the other modes, nor in the tutorials.
static func _plain(t: Node) -> void:
	var g: Game = t.g
	var goals := {contract = {id = "entity"}, challenge = {id = "radar"}}
	g._begin(5, PackedInt32Array([1]), false, 0, {mode = Game.Mode.ESCAPE, goals = goals})
	var none := g.job.results().is_empty() and not g.job.any()
	g.tutorial = true
	g._begin(4, PackedInt32Array([1]), false, 0, {mode = Game.Mode.CONTRACTED, goals = goals})
	t.check(none and g.job.results().is_empty(), "nothing of it in the other modes or the tutorials")
	g.tutorial = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
