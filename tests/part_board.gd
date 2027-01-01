## The office screen: what its log says, when, and that it then keeps quiet.
static func run(t: Node) -> void:
	await t.fresh()
	var g: Game = t.g
	var had := g.level
	g.level = Levels.HARD # two offices
	await t.fresh()
	var b := g.board
	g.monster.set_physics_process(false)
	g.god = true
	g.run_time = 6.0
	await t.frames(2)
	# From the start
	var first := words(b)
	var before := b.entries().filter(func(e: Array) -> bool: return e[0] < 0.0)
	t.check(before.size() == 2 and before.all(func(e: Array) -> bool: return BoardUI.NAME in e[1] and "OVERRIDE" in e[1]), "two lines from before the run, by somebody whose name is blacked out")
	t.check("LOCK" in first[0] and "LINK" in first[1] and first[2].begins_with("LOCKDOWN"), "the lock, the link to the surface, and then the lockdown")
	t.check(BoardUI.stamp(before[0][0]).begins_with("T-") and BoardUI.stamp(75.0) == "T+01:15", "all of it stamped")
	# Opening one restarts nothing, and both offices agree
	g.run_time = 100.0
	var said: Array = []
	for i in 2:
		g.open_board(g.facility.boards[i])
		await t.frames(3)
		said.append(words(b))
		b.close()
	t.check(g.facility.boards.size() == 2 and said[0] == said[1] and said[0].slice(0, first.size()) == first, "every desk says the same, and only ever adds to it")
	# A few calls that nobody answers, then nothing
	g.run_time = 1200.0
	var late := words(b)
	var calls := late.filter(func(s: String) -> bool: return s.begins_with("DISTRESS")).size()
	t.check(calls == 3 and late.filter(func(s: String) -> bool: return "NOT ACKNOWLEDGED" in s).size() == calls, "three calls for help, none answered")
	g.run_time = 7200.0
	t.check(words(b) == late, "and silence ever after")
	g.open_board(g.facility.boards[0])
	await t.frames(120)
	t.check(words(b) == late, "with somebody watching, too")
	b.close()
	# Only what has really happened is added
	g.break_system("ventilation")
	g.break_system("doors")
	g.break_system("doors")
	await t.frames(3)
	var more := words(b).slice(late.size())
	t.check(more.size() == 2 and BoardUI.FAULTS.ventilation in more and BoardUI.FAULTS.doors in more, "a fault is noted once, with nobody at the desk")
	t.check(b.systems()[1][1] == "FAULT LVL 2" and b.systems()[2][2] == 2, "and the column shows it")
	g.entity_broke_panel(0)
	await t.frames(3)
	t.check(words(b).any(func(s: String) -> bool: return s == "LOCKDOWN PANEL LOST. %d LEFT" % g.panels_left), "so is a panel")
	var a: Array = g.facility.airlocks[0]
	t.check(b.systems()[5][1] == "SEALED", "airlocks at rest")
	var open_one: BlastDoor = a[1] if not a[1].closed else a[2]
	var others: Array = g.facility.airlocks.map(func(x: Array) -> bool: return x[1].closed and x[2].closed)
	g.facility.set_blast_door(a[1].index, true)
	g.facility.set_blast_door(a[2].index, true)
	t.check(not others.has(true) and b.systems()[5][1] == "CYCLING", "both sides shut: one is cycling")
	g.facility.set_blast_door(open_one.index, false)
	# The floor plan shows roughly where the entity was a moment ago
	var f := g.facility
	var m := g.monster
	var free := f.cells.filter(func(c: Vector2i) -> bool: return not f.dead_air(f.cell_pos(c)))
	b.felt.clear()
	m.global_position = f.cell_pos(free[0])
	await t.frames(int(Tuning.FEED_EVERY * 60) + 5)
	b.felt.clear()
	m.global_position = f.cell_pos(free[-1]) + Vector3(0.7, 0, 0.4)
	while b.felt.is_empty():
		await t.frames(1)
	t.check(b.reports().is_empty(), "the screen is a little behind")
	await t.frames(int(Tuning.FEED_LAG * 60) + 3)
	var seen := b.reports()
	t.check(seen.size() == 1 and seen[0][1] == f.cell_pos(free[-1]), "then it shows which cell, and no more than that")
	m.global_position = f.cell_pos(free[0])
	t.check(b.reports()[0][1] == seen[0][1], "it does not follow it about")
	await t.frames(int(Tuning.FEED_EVERY * 60) + 2)
	await t.frames(int((Tuning.FEED_LAG + Tuning.FEED_LIFE) * 60) + 5)
	t.check(b.reports().is_empty(), "what keeps still fades from it")
	m.global_position = f.cell_pos(f.cells.filter(func(c: Vector2i) -> bool: return f.dead_air(f.cell_pos(c)))[0])
	await t.frames(int((Tuning.FEED_EVERY + Tuning.FEED_LAG) * 60) + 5)
	t.check(b.reports().is_empty(), "nor is there a sensor in the echo test chamber")
	# Nobody works here tonight
	var all := " ".join(words(b)) + " " + " ".join(b.systems().map(func(s: Array) -> String: return s[0] + " " + s[1]))
	t.check(not ["STAFF", "PERSONNEL", "OCCUPANT", "EVACUAT", "VOICE", "CAMERA"].any(func(s: String) -> bool: return s in all), "not a word about staff")
	# A new run has a new log; and once the way out is open nobody is called
	await t.fresh()
	g.monster.set_physics_process(false)
	g.run_time = 6.0
	await t.frames(3)
	t.check(words(b) == first, "a new run starts it again")
	g.run_time = 60.0
	for p in g.facility.panels.size():
		g.entity_broke_panel(p)
	await t.frames(3)
	g.run_time = 1200.0
	t.check(words(b).filter(func(s: String) -> bool: return s.begins_with("DISTRESS")).size() == 1 and "LOCKDOWN LIFTED" in words(b), "no more calls once it is lifted")
	g.god = false
	g.level = had

static func words(b: BoardUI) -> Array:
	return b.entries().map(func(e: Array) -> String: return e[1])
