extends RefCounted
## The custom difficulty: what can be chosen, that whatever is chosen gets built and can be
## won, that it does not count, and the page where it is put together.
const Stat := preload("res://tests/mapstat.gd")
const Style_ := preload("res://tests/part_style.gd")
const K := Facility.Kind

static func run(t: Node) -> void:
	_choices(t)
	_plans(t)
	await t.fresh()
	await _alike(t)
	await _built(t)
	await _played(t)
	await _page(t)
	await _played_from(t)
	_kept(t)
	await _presets(t)
	t.g.choose_custom(CustomRules.DEFAULTS)
	t.g.level = Levels.MEDIUM
	t.g.mode = Game.Mode.ESCAPE

static func _choices(t: Node) -> void:
	t.check(CustomRules.checked({}) == CustomRules.DEFAULTS and CustomRules.like(Levels.MEDIUM) == CustomRules.DEFAULTS, "with nothing chosen it is the STATION")
	var junk := CustomRules.checked({size = "big", panels = 9999, offices = -4, bays = 2.5, crawl = null, temper = [], wits = 1 << 62, doors = -(1 << 62), more = 3}.merged({7: 7}))
	t.check(junk.size() == CustomRules.DEFAULTS.size() and junk.has_all(CustomRules.DEFAULTS.keys()) and junk.values().all(func(v: Variant) -> bool: return v is int) and junk.panels == 9 and junk.offices == 0 and junk.size == 2, "nonsense comes out as something that can be built")
	var same := true
	for l in Levels.ALL.size():
		var c := CustomRules.like(l)
		var r := CustomRules.rules(c)
		same = same and CustomRules.checked(c) == c
		for id: String in Levels.ALL[l]:
			if r.get(id) != Levels.ALL[l][id]:
				same = false
				print("  %s: %s is %s, not %s" % [Levels.NAMES[l], id, r.get(id), Levels.ALL[l][id]])
	t.check(same, "each of the four buildings can be put together from the choices, to the last number")
	var ok := true
	for s in 2000:
		var c := Stat._choices(["any", "most", "least"][mini(s, 2)] if s < 3 else "any", s)
		var r := CustomRules.rules(c)
		ok = ok and CustomRules.checked(c) == c and r.steps.size() == maxi(2, c.panels) and r.steps[-1] == 1.0 and (r.sprinklers == 0) == (c.rain == 0) and r.sprinklers < maxi(1, c.panels)
		for i in range(1, r.steps.size()):
			ok = ok and r.steps[i] >= r.steps[i - 1]
		if c.offices > 0:
			ok = ok and ceili(float(CustomRules.beside(c.panels) + c.speakers) / c.offices) + ceili(float(c.doors) / c.offices) <= CustomRules.KEYS
	t.check(ok, "2000 others: nothing to correct, it only gets worse with every panel, and every board gets by with its nine keys")
	for id: String in CustomRules.DEFAULTS:
		for v in CustomRules.most(id) + 1:
			ok = ok and CustomRules.words(id, v) != ""
	t.check(ok and CustomRules.DROWSY.keys() == CustomRules.FRENZIED.keys(), "and there is a word for all of it")

## Only where the rooms go: that is where it could fail.
static func _plans(t: Node) -> void:
	var gave := 0
	var short := 0
	var wrong := 0
	var slowest := 0
	var many := 0
	var of: Array[String] = ["any", "any", "any", "any", "any", "most", "least"]
	for s in range(1, 176):
		var what := of[s % of.size()] + (",size=%d" % (s % 6) if s % 7 > 4 else "")
		var c := Stat._choices(what, s)
		var f := Facility.new()
		f.rules = CustomRules.rules(c)
		seed(s)
		var from := Time.get_ticks_msec()
		f._make_room()
		slowest = maxi(slowest, Time.get_ticks_msec() - from)
		many += 1
		gave += 1 if f.gave else 0
		short += 1 if f._short else 0
		if not _asked_for(f, c):
			wrong += 1
		_drop(f)
	print("  %d plans, the slowest %d ms; %d had to give way, %d of them by a room" % [many, slowest, gave, short])
	t.check(wrong == short and short == 0 and slowest < 4000, "175 buildings, the fullest and the emptiest of every size among them: each has the rooms that were asked for")
	# Far too much for the plot, past what can be chosen: it must come to an end all the same
	var f := Facility.new()
	f.rules = CustomRules.rules(CustomRules.like(0))
	f.rules.merge({offices = 9, bays = 14, silent = 14, measured = 14, rooms = 60}, true)
	seed(1)
	var from := Time.get_ticks_msec()
	f._make_room()
	print("  the impossible: gave way %d times, without %d rooms, %d ms" % [f.gave, f._short, Time.get_ticks_msec() - from])
	t.check(f._short > 0, "asked for the impossible it leaves rooms out until the rest fits")
	_drop(f)

## What it would have put into the world itself does not go with it.
static func _drop(f: Facility) -> void:
	for n: Node in [f.mirror, f.beacons, f.strips, f.sight, f]:
		n.free()

static func _asked_for(f: Facility, c: Dictionary) -> bool:
	for a: Array in [[K.SECURITY, "offices"], [K.COOLANT, "bays"], [K.RANGING, "measured"], [K.ANECHOIC, "silent"]]:
		if f.rooms.filter(func(r: Facility.Room) -> bool: return r.kind == a[0]).size() != c[a[1]]:
			return false
	return true

static func _print_of(f: Facility) -> int:
	return hash([f.cells, f.edges, f.panels.map(func(p: Panel3D) -> Vector3: return p.position), f.batteries.map(func(p: Battery) -> Vector3: return p.position), f.blast_doors.map(func(d: BlastDoor) -> Array: return d.cells), f.crawl.bore.keys() if f.crawl else [], f.lair, f.get_child_count()])

static func _begin(t: Node, c: Dictionary, s: int, ids := [1]) -> Facility:
	t.g._begin(s, PackedInt32Array(ids), false, Levels.CUSTOM, {mode = Game.Mode.ESCAPE, custom = c})
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	t.g.events.timer = 1e9
	return t.g.facility

static func _alike(t: Node) -> void:
	var g: Game = t.g
	for l: int in [Levels.EASY, Levels.HARD]:
		g._begin(77, PackedInt32Array([1]), false, l)
		var was := _print_of(g.facility)
		t.check(_print_of(_begin(t, CustomRules.like(l), 77)) == was, "built from the choices, the %s has the same maps" % Levels.NAMES[l])
	# Somebody else, with other choices of their own, builds what the host says
	var c: Dictionary = Stat._choices("any", 5)
	var one := _print_of(_begin(t, c, 78))
	g.custom = CustomRules.like(Levels.EASY)
	t.check(_print_of(_begin(t, c, 78)) == one and g.custom == c, "the host's choices travel with the seed, and make the same map again")

static func _built(t: Node) -> void:
	var g: Game = t.g
	var slowest := 0
	var bad := []
	var near := 0
	for s in 14:
		var c: Dictionary = Stat._choices("most" if s == 0 else "least" if s == 1 else "most,size=0" if s == 2 else "least,size=5" if s == 3 else "most,offices=1" if s == 4 else "any", 300 + s)
		var from := Time.get_ticks_msec()
		var f := _begin(t, c, 300 + s)
		slowest = maxi(slowest, Time.get_ticks_msec() - from)
		var say := func(ok: bool, what: String) -> void:
			if not ok:
				bad.append("%d %s: %s" % [s, what, c])
		say.call(_asked_for(f, c), "rooms")
		say.call(f.panels.size() == c.panels and f.batteries.size() == c.batteries and f.boards.size() == c.offices, "things")
		say.call(f.speakers.size() == CustomRules.beside(c.panels) + c.speakers and f.blast_doors.size() == c.doors + f.airlocks.size() * 2, "speakers and doors")
		say.call((f.crawl != null) == (c.crawl > 0) and (f.crawl == null or f.crawl.hatches.size() >= 2), "tunnels")
		var spots := {}
		for p in f.panels:
			var at := f.cell_of(p.global_position)
			spots[at] = true
			say.call(f.path_distance(f.cell_pos(f.exit_cell), f.cell_pos(at)) > 0.0 and at != f.cells[1], "a panel out of reach")
			if p.lone:
				for sp in f.speakers:
					if f.path_distance(f.cell_pos(at), f.cell_pos(f.cell_of(sp.global_position))) < f.rules.lone_path:
						near += 1
		say.call(spots.size() == f.panels.size(), "two panels in one place")
		say.call(f._reach(f.exit_cell, func(_c: Vector2i) -> bool: return true).size() == f.cells.size(), "cut off")
		for b in f.boards:
			say.call(b.speakers.size() + b.doors.size() <= CustomRules.KEYS, "a board with too much on it")
			g.open_board(b)
			g.board.close()
		await t.frames(40)
		# Everything that can happen in there, whether it has what it takes or not
		g.break_system("sprinklers")
		g.break_system("doors")
		g.monster.global_position = f.cell_pos(f.cells[-1])
		g.burst_coolant()
		say.call(g.frozen == (c.bays > 0), "a burst")
		if g.frozen:
			say.call(g.cold.zone.values().count(0) <= 12, "one bay bursts, not all of them")
		await t.frames(60)
	for b in bad.slice(0, 8):
		print("  ", b)
	print("  the slowest took %d ms; %d speakers nearer to a lone panel than they should be" % [slowest, near])
	t.check(bad.is_empty(), "14 whole buildings: everything asked for is there, apart and within reach, and a storm, a burst and a door fault pass off")

## From the first step to the way out, in the emptiest and the fullest, and where the worst
## entity there can be has no tunnels, no office, no bay and no water to make use of.
static func _played(t: Node) -> void:
	var g: Game = t.g
	for what: String in ["least", "most", "most,size=1,offices=0,bays=0,crawl=0,rain=0"]:
		var had := Settings.best.duplicate()
		Feats.done = {}
		var f := _begin(t, Stat._choices(what, 9), 9)
		var m := g.monster
		g.player.set_physics_process(false)
		g.run_time = 500.0
		m.threat_set = 1.0
		var from := m.global_position
		var far := [0.0]
		g.player.alive = false # it would find them, standing there
		for i in (12 if what != "most,size=1,offices=0,bays=0,crawl=0,rain=0" else 90):
			await t.frames(60)
			far[0] = maxf(far[0], m.global_position.distance_to(from))
		g.player.alive = true
		t.check(g.state == Game.State.PLAY and far[0] > 3.0, "%s: the entity gets about (%d m)" % [what, far[0]])
		m.set_physics_process(false)
		for p in f.panels:
			g.report_hack(p.index, true)
		t.check(g.lifted(), "every panel hacked, the lockdown is lifted")
		g._player_out.rpc()
		await t.frames(5)
		g._check_over()
		t.check(g.state == Game.State.WON and not g.fair and not g.new_best and Settings.best == had and Feats.done.is_empty(), "out: no best time and no achievement")
		t.check(g.recap.stats.size() > 0 and g.recap.log != null, "but the map of it is there")
		for i in 4:
			await t.frames(60)
		g.recap.flip()
		await t.frames(20)
		t.check(g.recap.visible, "and can be looked at")
	g.to_menu()

static func _page(t: Node) -> void:
	var g: Game = t.g
	var u := g.custom_ui
	var at := func(id: String) -> int: return u.ROWS.find_custom(func(r: Array) -> bool: return r[0] == id) + 1
	g.choose_custom(CustomRules.DEFAULTS)
	g.title.open(Title.Sheet.LEVEL)
	await t.frames(3)
	var was: int = g.title.choice
	u.open()
	t.check(u.visible and g.title.covered() and Pad.mode() == Pad.Mode.MENU and u.same() == Levels.MEDIUM, "the page opens over the title")
	t.check(u.lines()[u.choice] == "play", "on PLAY, so that Enter is enough")
	for px: Vector2 in [Vector2(1280, 720), Vector2(1706, 720), Vector2(1280, 1600), Vector2(1280, 721)]:
		g.choose_mode(Game.Mode.CONTRACTED if px.y != 721 else Game.Mode.ESCAPE)
		u.size = px
		var on := u._sheet()
		var ok := Rect2(Vector2.ZERO, px).grow(-Style.MARGIN).encloses(on)
		for i in u.rows():
			ok = ok and on.encloses(u._row(i))
			for j in i:
				ok = ok and not u._row(i).intersects(u._row(j))
		t.check(ok, "it fits %d x %d (%d)" % [px.x, px.y, on.size.y])
	u.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	await t.frames(2)
	# By keyboard
	t.press(KEY_DOWN)
	t.check(u.choice == 0, "down from the bottom is the top")
	t.press(KEY_DOWN)
	t.press(KEY_RIGHT)
	t.check(u.choice == 1 and g.custom.size == 3 and Settings.custom.size == 3 and u.same() == -1, "the arrows choose and change, and it is kept")
	t.press(KEY_ENTER)
	t.press(KEY_ENTER)
	t.press(KEY_ENTER)
	t.check(g.custom.size == 0 and g.custom.panels == 4, "Enter goes on by one, and round")
	u.choice = at.call("panels")
	for i in 9:
		t.press(KEY_RIGHT)
	t.check(g.custom.panels == 5 and u._note() != "", "a tiny building takes five panels, and says why")
	u.set_value("size", 5)
	t.press(KEY_RIGHT)
	t.check(g.custom.panels == 6, "a vast one more")
	u.set_value("batteries", 20)
	u.set_value("size", 0)
	var least: int = g.custom.batteries
	u.set_value("size", 5)
	t.check(least == 8 and g.custom.batteries == 20, "what does not fit comes back when there is room again")
	u.set_value("offices", 0)
	u.choice = at.call("speakers")
	t.check(g.custom.speakers == 0 and "office" in u._note(), "without an office there are no extra speakers")
	t.press(KEY_H)
	t.press(KEY_J)
	t.check(g.state == Game.State.MENU and not g.address.visible and g.title.choice == was, "nothing behind it hears a key")
	# By mouse
	u.choice = 0
	await Style_.point(t, u._plate(3).get_center())
	Style_.click(t)
	t.check(g.custom == CustomRules.like(Levels.COMPLEX) and u.same() == Levels.COMPLEX, "a click on COMPLEX takes that one over")
	var n := u._notches(at.call("panels"))
	await Style_.point(t, n.position + Vector2(n.size.x * 2.5 / 12, 8))
	Style_.button(t, true)
	t.check(g.custom.panels == 3, "a click on the third notch makes it three")
	await Style_.point(t, n.position + Vector2(n.size.x * 9.5 / 12, 8))
	t.check(g.custom.panels == 10, "and it can be dragged")
	Style_.button(t, false)
	await Style_.point(t, n.position + Vector2(n.size.x * 1.5 / 12, 8))
	t.check(g.custom.panels == 10, "until you let go")
	n = u._notches(at.call("bays"))
	await Style_.point(t, n.position + Vector2(-8, 8))
	Style_.click(t)
	t.check(g.custom.bays == 0, "left of the first is none at all")
	t.press(KEY_ESCAPE)
	t.check(not u.visible and g.title.sheet == Title.Sheet.LEVEL, "Esc closes the page, and only that")
	u.open()
	await Style_.point(t, u._row(u.rows() - 1).get_center())
	Style_.click(t)
	t.check(not u.visible, "so does BACK")
	# With a controller
	u.open()
	u.choice = 0
	var pad := preload("res://tests/part_pad.gd")
	pad.tap(t, JOY_BUTTON_DPAD_DOWN)
	pad.tap(t, JOY_BUTTON_DPAD_LEFT)
	t.check(Pad.active and u.choice == 1 and g.custom.size == 3, "the D-pad chooses and changes too")
	pad.tap(t, JOY_BUTTON_B)
	t.check(not u.visible and g.state == Game.State.MENU, "and B leaves")
	t.press(KEY_F5)
	# In the lobby
	g.title.back()
	g.state = Game.State.LOBBY
	g.reach.way = Reach.Way.NONE
	u.open()
	t.check(not u.visible, "a guest cannot open it")
	g.reach.way = Reach.Way.HOME
	u.open()
	var level := g.level
	t.press(KEY_RIGHT)
	t.press(KEY_C)
	t.check(u.visible and g.level == level and g.state == Game.State.LOBBY, "the host can, and the lobby behind it keeps still")
	t.press(KEY_ESCAPE)
	t.check(g.state == Game.State.LOBBY and not u.visible, "Esc leads back to the lobby")
	u.open()
	g.to_menu()
	t.check(not u.visible, "and it goes when the lobby does")
	g._setup_told(0, Levels.CUSTOM, {}, {size = 99, panels = 3, x = 1})
	t.check(g.custom.size == 5 and g.custom.panels == 3 and not g.custom.has("x"), "a guest takes over what the host chose, as far as it makes sense")
	g.to_menu()

## Starting from the page, with and without the objectives on it.
static func _played_from(t: Node) -> void:
	var g: Game = t.g
	var u := g.custom_ui
	var on := func() -> String: return u.lines()[u.choice]
	g.choose_wants(Game.WANTS)
	g.choose_custom(CustomRules.like(Levels.EASY))
	g.choose_mode(Game.Mode.CONTRACTED)
	g.title.open(Title.Sheet.LEVEL)
	g.title.choice = Levels.CUSTOM
	t.press(KEY_ENTER)
	t.check(u.visible and on.call() == "play" and g.level == Levels.CUSTOM, "CUSTOM opens the page")
	t.press(KEY_RIGHT)
	t.press(KEY_RIGHT)
	t.press(KEY_RIGHT)
	t.check(on.call() == "back", "along the plates at the bottom")
	t.press(KEY_RIGHT)
	t.press(KEY_UP)
	t.check(on.call() == "valuables", "above them are the objectives")
	t.press(KEY_RIGHT)
	t.press(KEY_ENTER)
	t.check(on.call() == "contract" and g.wants == {valuables = true, contract = false, challenge = true} and Settings.wants == g.wants, "Enter throws the switch")
	t.press(KEY_UP)
	t.check(on.call() == "doors", "up again is the building")
	t.press(KEY_DOWN)
	t.press(KEY_DOWN)
	t.check(on.call() == "play", "and back down")
	await Style_.point(t, u._row(u.lines().find("contract")).get_center())
	Style_.click(t)
	t.check(g.wants.contract, "a click throws it too")
	await Style_.point(t, u._row(u.lines().find("play")).get_center())
	Style_.click(t)
	await t.frames(2)
	t.check(not u.visible and g.state == Game.State.BRIEF, "PLAY goes on to the contracts")
	t.press(KEY_ESCAPE)
	await t.frames(2)
	t.check(g.state == Game.State.MENU and u.visible and g.title.sheet == Title.Sheet.LEVEL, "and Esc from there leads back to the page")
	g.choose_mode(Game.Mode.ESCAPE)
	u.open()
	t.check(not u.lines().has("contract"), "without contracts there are no switches")
	t.press(KEY_ENTER)
	await t.frames(2)
	t.check(g.state == Game.State.PLAY and g.level == Levels.CUSTOM and not u.visible and g.rules.has("custom"), "Enter, and you are in it")
	g.to_menu()
	await t.frames(2)
	t.check(g.state == Game.State.MENU and not u.visible and g.title.sheet == Title.Sheet.MAIN, "leaving that is the title again")
	g.state = Game.State.LOBBY
	g.reach.way = Reach.Way.HOME
	u.open()
	t.check(on.call() == "", "in the lobby it opens at the top")
	t.press(KEY_UP)
	t.press(KEY_ENTER)
	await t.frames(2)
	t.check(g.state == Game.State.PLAY, "and PLAY there starts for everybody")
	g.to_menu()

## What is in a file may be anything.
static func _kept(t: Node) -> void:
	var junk: Array = [7, null, [], ["x"], ["x", 3], [4, {}], ["", {}], ["   ", {}], ["A\nB", {size = 99, panels = "no", bays = -5, evil = [1]}], ["AB", {}], ["W".repeat(9000), {wits = 1 << 62}], ["a", {}, 3]]
	for i in 40:
		junk.append(["n%d" % i, {}])
	var got := CustomRules.checked_presets(junk)
	t.check(got.size() == CustomRules.PRESETS and got[0][0] == "AB" and got[1][0].length() == CustomRules.PRESET_NAME and got.all(func(p: Array) -> bool: return CustomRules.checked(p[1]) == p[1] and p[1].size() == CustomRules.DEFAULTS.size()), "nonsense among the presets is dropped or put right")
	var file := "user://test_presets.cfg"
	Settings.presets = junk
	Settings.save(file)
	Settings.presets = []
	Settings.load_file(file)
	t.check(Settings.presets == got, "also on the way in from a file")
	Settings.presets = got.slice(0, 2)
	Settings.save(file)
	Settings.presets = []
	Settings.load_file(file)
	t.check(Settings.presets == got.slice(0, 2), "and good ones come back as they were")
	var f := ConfigFile.new()
	f.load(file)
	f.set_value("settings", "presets", "none")
	f.save(file)
	Settings.presets = []
	Settings.load_file(file)
	t.check(Settings.presets == [], "something that is no list is none")
	DirAccess.remove_absolute(file)

static func _presets(t: Node) -> void:
	var g: Game = t.g
	var u := g.custom_ui
	var p := u.presets
	var pad := preload("res://tests/part_pad.gd")
	var pick := func(id: String) -> void:
		u.choice = u.lines().find(id)
		t.press(KEY_ENTER)
	Settings.presets = []
	g.choose_mode(Game.Mode.ESCAPE)
	g.choose_custom(CustomRules.DEFAULTS)
	u.open()
	pick.call("load")
	t.check(p.visible and p.choice == 0, "with nothing saved the list has only Back")
	t.press(KEY_ENTER)
	t.check(not p.visible and u.visible, "which leads to the page")
	pick.call("save")
	t.check(p.typing() and Pad.mode() == Pad.Mode.TYPING and p.line.text == "Medium hungry", "saving proposes a name")
	p.line.text = ""
	for l in "Den h":
		_write(t, l)
	t.check(p.line.text == "Den h" and g.state == Game.State.MENU and not g.address.visible, "which can be written over, and nothing else hears the letters")
	t.press(KEY_ENTER)
	t.check(not p.visible and u.visible and Settings.presets == [["Den h", CustomRules.DEFAULTS]] and u.kept() == 0, "Enter saves it")
	u.set_value("size", 4)
	t.check(Settings.presets[0][1].size == 2 and u.kept() == -1, "a change is not in it")
	pick.call("save")
	t.check(p.line.text == "Den h", "the one you are changing is proposed")
	t.press(KEY_ENTER)
	t.check(p.question != "" and not p.typing() and Settings.presets[0][1].size == 2, "it asks before it replaces one")
	t.press(KEY_ENTER)
	t.check(p.question == "" and p.typing() and Settings.presets[0][1].size == 2, "Enter alone keeps the old one")
	t.press(KEY_ENTER)
	t.press(KEY_LEFT)
	t.press(KEY_ENTER)
	t.check(not p.visible and Settings.presets.size() == 1 and Settings.presets[0][1].size == 4 and u.kept() == 0, "and the other answer replaces it")
	pick.call("save")
	t.press(KEY_ENTER)
	t.check(not p.visible and Settings.presets.size() == 1, "the same once more needs no question")
	# With a controller
	u.load_level(Levels.EASY)
	pick.call("save")
	p.line.text = ""
	pad.tap(t, JOY_BUTTON_DPAD_DOWN)
	pad.tap(t, JOY_BUTTON_DPAD_RIGHT)
	pad.tap(t, JOY_BUTTON_DPAD_DOWN)
	pad.tap(t, JOY_BUTTON_Y)
	pad.tap(t, JOY_BUTTON_DPAD_RIGHT)
	pad.tap(t, JOY_BUTTON_X)
	t.check(p.line.text == "Ab a", "a controller spells (%s)" % p.line.text)
	pad.tap(t, JOY_BUTTON_A)
	t.check(not p.visible and Settings.presets.size() == 2 and Settings.presets[1][0] == "Ab a", "and saves")
	pick.call("load")
	pad.tap(t, JOY_BUTTON_DPAD_UP)
	pad.tap(t, JOY_BUTTON_A)
	t.check(not p.visible and g.custom.size == 4 and u.kept() == 0 and u.lines()[u.choice] == "play", "loading one leads to PLAY")
	pick.call("save")
	pad.tap(t, JOY_BUTTON_B)
	t.check(not p.visible and u.visible and g.state == Game.State.MENU, "B only leaves the name")
	t.press(KEY_F5)
	# Full
	for i in CustomRules.PRESETS - 2:
		Settings.presets.append(["N%d" % i, CustomRules.DEFAULTS.duplicate()])
	pick.call("save")
	p.line.text = "One more"
	t.press(KEY_ENTER)
	t.check(p.typing() and Settings.presets.size() == CustomRules.PRESETS and p.note()[1], "no more than there is room for, and it says so")
	p.line.text = " "
	t.press(KEY_ENTER)
	t.check(p.typing() and p.note()[1], "nor one without a name")
	t.press(KEY_ESCAPE)
	t.check(not p.visible and u.visible, "Esc saves nothing")
	pick.call("load")
	for px: Vector2 in [Vector2(1280, 720), Vector2(1706, 720)]:
		u.size = px
		t.check(Rect2(Vector2.ZERO, px).grow(-Style.MARGIN).encloses(p._sheet()) and p._sheet().encloses(p.back_plate()) and p._sheet().encloses(p.bin_at(11)) and not p.line_at(11).intersects(p.back_plate()), "a full list fits %d x %d (%d)" % [px.x, px.y, p._sheet().size.y])
	u.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	await t.frames(2)
	await Style_.point(t, p.bin_at(0).get_center())
	Style_.click(t)
	t.check("Den h" in p.question, "deleting asks too")
	await Style_.point(t, p.answer_plate(false).get_center())
	Style_.click(t)
	t.check(Settings.presets.size() == CustomRules.PRESETS and p.visible and p.question == "", "Keep keeps it")
	await Style_.point(t, p.bin_at(0).get_center())
	Style_.click(t)
	await Style_.point(t, p.answer_plate(true).get_center())
	Style_.click(t)
	t.check(Settings.presets.size() == CustomRules.PRESETS - 1 and Settings.presets[0][0] == "Ab a", "Delete deletes that one")
	await Style_.point(t, p.line_at(0).get_center())
	Style_.click(t)
	t.check(not p.visible and g.custom == CustomRules.like(Levels.EASY) and u.kept() == 0, "a click loads one")
	u.close()
	# In the lobby
	g.state = Game.State.LOBBY
	g.reach.way = Reach.Way.HOME
	u.open()
	pick.call("load")
	t.press(KEY_DOWN)
	t.press(KEY_ENTER)
	t.check(g.custom == CustomRules.DEFAULTS and g.state == Game.State.LOBBY and u.visible, "the host loads one in the lobby")
	pick.call("save")
	g.to_menu()
	t.check(not u.visible and not p.typing(), "and it all goes when the lobby does")
	var c := CustomRules.DEFAULTS.duplicate()
	c.temper = 4
	var names := [CustomRules.propose(c, []), CustomRules.propose(c, [["Relentless", {}]]), CustomRules.propose(CustomRules.DEFAULTS, [["Medium hungry", {}]])]
	t.check(names == ["Relentless", "Relentless 2", "Medium hungry 2"], "every name it proposes is a new one that fits (%s)" % [names])
	Settings.presets = []

static func _write(t: Node, l: String) -> void:
	var e := InputEventKey.new()
	e.unicode = l.unicode_at(0)
	e.keycode = OS.find_keycode_from_string(l.to_upper()) if l != " " else KEY_SPACE
	e.pressed = true
	t.get_viewport().push_input(e)
