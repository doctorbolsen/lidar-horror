extends RefCounted
## The menus before a run: the way through the title, the lobby's rows, and the briefing
## alone. Voting needs a network: see vote.gd.
const FakeJob := preload("res://tests/fake_job.gd")
const Mouse := preload("res://tests/part_style.gd")
const Hand := preload("res://tests/part_pad.gd")

## In the place of the real one: only whether it was asked to open.
class Page extends CustomUI:
	var opened := 0
	func open() -> void:
		opened += 1
		visible = true

static func run(t: Node) -> void:
	var g := Game.new()
	t.g = g
	g.skip_intro = true
	var fake: FakeJob = FakeJob.into(g)
	g.custom_ui.free()
	var page := Page.new()
	g.custom_ui = page
	t.add_child(g)
	await t.frames(3)
	await _title(t, g, page)
	await _briefing(t, g, fake)
	await _lobby(t, g, page)
	_counting(t)

static func _pick(t: Node, plate: String) -> void:
	var s: Title = t.g.title
	t.check(plate in s.items(), "there is a plate %s" % plate)
	s.choice = maxi(0, s.items().find(plate))
	t.press(KEY_ENTER)

static func _title(t: Node, g: Game, page: Page) -> void:
	var s := g.title
	_pick(t, "PLAY")
	_pick(t, "PRACTICE")
	Settings.best = {1: 300.0}
	t.check(g.mode == Game.Mode.PRACTICE and Settings.mode == g.mode and not "best" in "".join(s.notes()), "practice has no best times")
	_pick(t, "STATION")
	t.check(g.state == Game.State.PLAY and g.mode == Game.Mode.PRACTICE and not g.fair, "and starts straight away")
	g.to_menu()
	await t.frames(2)
	_pick(t, "PLAY")
	t.check(s.items()[s.choice] == "PRACTICE", "the mode is suggested again")
	_pick(t, "ESCAPE")
	t.check("best 5:00" in s.notes()[1] and not "best" in s.notes()[Levels.CUSTOM], "best times when it counts")
	# A building of one's own
	_pick(t, "CUSTOM")
	t.check(page.opened == 1 and g.level == Levels.CUSTOM and g.state == Game.State.MENU, "CUSTOM opens its choices first")
	t.press(KEY_ENTER)
	t.check(g.state == Game.State.MENU, "and the title waits behind them")
	page.close()
	t.check(s.sheet == Title.Sheet.CUSTOM and s.items()[s.choice] == "START", "then START")
	_pick(t, "CHANGE")
	t.check(page.opened == 2, "or back to them")
	page.close()
	t.press(KEY_ESCAPE)
	t.check(s.sheet == Title.Sheet.LEVEL and s.items()[s.choice] == "CUSTOM", "Esc: one step back")
	_pick(t, "CUSTOM")
	page.close()
	t.press(KEY_ENTER)
	t.check(g.state == Game.State.PLAY and g.level == Levels.CUSTOM, "and off")
	g.to_menu()
	await t.frames(2)
	# The three switches
	_pick(t, "PLAY")
	_pick(t, "CONTRACTED")
	_pick(t, "CUSTOM")
	page.close()
	t.check(s.sheet == Title.Sheet.WANTS and "CHANGE" in s.items(), "contracted and custom share a sheet")
	t.press(KEY_ESCAPE)
	_pick(t, "OUTPOST")
	t.check(s.sheet == Title.Sheet.WANTS and not "CHANGE" in s.items() and s.items()[s.choice] == "START", "contracted asks what to ask for")
	_pick(t, "VALUABLES")
	t.check(g.wants == {valuables = false, contract = true, challenge = true} and Settings.wants == g.wants, "Enter throws a switch")
	t.press(KEY_LEFT)
	t.check(not g.wants.valuables, "left is off")
	t.press(KEY_RIGHT)
	t.check(g.wants.valuables, "right is on")
	await Mouse.plate(t, "CHALLENGES")
	t.check(not g.wants.challenge, "and a click does it too")
	g.choose_wants(Game.WANTS)
	Settings.best = {}

static func _briefing(t: Node, g: Game, fake: FakeJob) -> void:
	var b := g.brief
	_pick(t, "START")
	await t.frames(2)
	t.check(g.state == Game.State.BRIEF and b.visible and g.title.backdrop != null and Pad.mode() == Pad.Mode.MENU, "the briefing")
	t.press(KEY_LEFT)
	t.check(b.choice == 2, "round to the last card")
	t.press(KEY_ESCAPE)
	t.check(g.state == Game.State.MENU and not b.visible and g.title.sheet == Title.Sheet.WANTS, "Esc: back where you came from")
	t.press(KEY_ENTER)
	g._opening = true # as it would be, but for the tests
	t.press(KEY_RIGHT)
	t.press(KEY_ENTER)
	t.check(g.state == Game.State.INTRO and not b.visible and fake.got == {valuables = {id = "fake_loot"}, contract = FakeJob.OFFERS[1], challenge = {id = "fake_rule"}}, "one card, and the run begins with it, by way of the opening")
	g._skip_opening()
	g.monster.set_physics_process(false)
	g._finish(false)
	await t.frames(5)
	t.press(KEY_ENTER)
	await t.frames(5)
	t.check(g.state == Game.State.BRIEF and g.world == null and g.player == null and not g._opening and g.recap.clock < 0.0, "Again: a briefing, the old world is gone, and no opening")
	await Mouse.point(t, b.card_at(2).get_center())
	t.check(b.choice == 2, "pointing at a card")
	Mouse.click(t)
	t.check(g.state == Game.State.PLAY and fake.got.contract == FakeJob.OFFERS[2], "a click takes it")
	g._finish(true)
	await t.frames(3)
	t.press(KEY_ENTER)
	Hand.tap(t, JOY_BUTTON_DPAD_RIGHT)
	t.check(b.choice == 1, "the D-pad chooses")
	Hand.tap(t, JOY_BUTTON_A)
	t.check(g.state == Game.State.PLAY and fake.got.contract == FakeJob.OFFERS[1], "and A takes it")
	g._finish(true)
	await t.frames(3)
	Hand.tap(t, JOY_BUTTON_A)
	Hand.tap(t, JOY_BUTTON_B)
	t.check(g.state == Game.State.MENU and g.title.visible, "B leaves")
	t.press(KEY_F5)
	g.choose_wants({valuables = true, contract = false, challenge = false})
	g.start()
	await t.frames(2)
	await Mouse.point(t, b.start_plate().get_center())
	Mouse.click(t)
	t.check(g.state == Game.State.PLAY and fake.got.contract.is_empty() and fake.got.valuables.id == "fake_loot", "without contracts there is only START")
	g.choose_wants({valuables = false, contract = false, challenge = false})
	g.start()
	t.check(g.state == Game.State.PLAY, "with nothing asked for there is no briefing")
	g.choose_wants({valuables = false, contract = true, challenge = false})
	fake.offers = []
	g.start()
	t.check(g.state == Game.State.PLAY, "nor if nothing came of it")
	fake.offers = FakeJob.OFFERS
	g.to_menu()
	# Everything on it stays on it
	b.drawn = Brief.checked({valuables = {id = "a"}, challenge = {id = "b"}, offers = FakeJob.OFFERS})
	var kept := b.size
	b.size = Vector2(1280, 720)
	var box := b._box().grow(-Style.PAD + 1.0)
	t.check(Rect2(Vector2.ZERO, b.size).encloses(b._box().grow_individual(0, 0, 0, Brief.NAMES / 2)) and [b._asked_at(0), b._asked_at(1), b.card_at(0), b.card_at(2)].all(func(r: Rect2) -> bool: return box.encloses(r)), "it fits at 1280 x 720, names and all")
	b.size = kept
	b.close()

static func _lobby(t: Node, g: Game, page: Page) -> void:
	var l := g.lobby
	g.choose_mode(Game.Mode.ESCAPE)
	g.choose_level(Levels.EASY)
	g.choose_wants(Game.WANTS)
	g.state = Game.State.LOBBY
	g.reach.way = Reach.Way.HOME
	page.opened = 0
	await t.frames(3)
	t.check(l.here == [1], "the host's name is in the lobby")
	t.press(KEY_RIGHT)
	t.check(g.level == Levels.MEDIUM, "left and right are for how hard it is")
	t.press(KEY_UP)
	t.press(KEY_UP)
	t.press(KEY_RIGHT)
	t.check(g.mode == Game.Mode.CONTRACTED and g.level == Levels.MEDIUM and Settings.mode == g.mode, "above it is the mode")
	for i in 3:
		t.press(KEY_DOWN)
	t.check(l.row() == "contract", "below it the switches")
	t.press(KEY_LEFT)
	t.check(g.wants == {valuables = true, contract = false, challenge = true}, "which left turns off")
	await Mouse.point(t, l.level_plate(Levels.CUSTOM).get_center())
	Mouse.click(t)
	t.check(g.level == Levels.CUSTOM and l.row() == "level" and page.opened == 0, "a click on CUSTOM")
	await Mouse.point(t, l.change_plate().get_center())
	Mouse.click(t)
	t.check(page.opened == 1, "and one on CHANGE opens the choices")
	t.press(KEY_RIGHT)
	t.press(KEY_ENTER)
	await t.frames(2)
	t.check(g.state == Game.State.LOBBY and not l.visible, "the lobby waits behind them")
	page.close()
	for i in 9:
		t.press(KEY_DOWN)
	t.check(l.row() == "custom", "down to CHANGE by keyboard")
	t.press(KEY_ENTER)
	t.check(page.opened == 2 and g.state == Game.State.LOBBY, "where Enter opens them")
	page.close()
	await Mouse.point(t, l.want_plate(1).get_center())
	Mouse.click(t)
	t.check(g.wants.contract, "a click on a switch")
	await Mouse.point(t, l.mode_plate(0).get_center())
	Mouse.click(t)
	t.check(g.mode == Game.Mode.ESCAPE and not "contract" in l.rows(), "without contracts there are no switches")
	l.on = "level"
	g.choose_level(Levels.EASY)
	g.reach.way = Reach.Way.NONE
	await Mouse.point(t, l.mode_plate(2).get_center())
	Mouse.click(t)
	t.press(KEY_UP)
	t.press(KEY_ENTER)
	t.check(g.mode == Game.Mode.ESCAPE and g.state == Game.State.LOBBY and l.on == "level", "a guest has no say")
	g.reach.way = Reach.Way.HOME
	var kept := l.size
	l.size = Vector2(1280, 720)
	g.reach.way = Reach.Way.SHUT # with the most to read
	g.address.visible = true
	t.check(Rect2(Vector2.ZERO, l.size).grow(-Style.MARGIN).encloses(l._box()), "the fullest lobby fits at 1280 x 720 (%d)" % l._box().size.y)
	g.address.visible = false
	l.size = kept
	t.press(KEY_ENTER)
	t.check(g.state == Game.State.PLAY, "Enter starts")
	g.to_menu()

static func _counting(t: Node) -> void:
	var got := {}
	for i in 200:
		got[Brief.count({1: 0, 2: 2, 3: 2, 4: 0, 5: 1}, 3)] = true
	t.check(got.size() == 2 and got.has(0) and got.has(2), "a tie is settled by chance, between those that are tied")
	got = {}
	for i in 200:
		got[Brief.count({}, 3)] = true
	t.check(got.size() == 3, "without votes it is any of them")
	t.check(Brief.count({1: 1, 2: 1, 3: 0}, 3) == 1, "and otherwise the most votes")
	var odd := Brief.checked({valuables = 4, offers = [1, {}, {id = "x"}, {id = "y"}, {id = "z"}]})
	t.check(odd.valuables.is_empty() and odd.challenge.is_empty() and odd.offers == [{id = "x"}], "nonsense over the network is dropped")
