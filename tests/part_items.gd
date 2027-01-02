extends RefCounted
## The items that were ever found: when they count, their page beside the achievements, and
## the texts about them, whatever editor those were written in.

const Hand := preload("res://tests/part_pad.gd")
const Looking := preload("res://tests/part_feats.gd")
const Lying := preload("res://tests/part_loot.gd")

static func run(t) -> void:
	await t.fresh()
	Feats.found = {}
	_texts(t)
	_folding(t)
	_finding(t)
	t.g.mode = Game.Mode.ESCAPE
	t.g.to_menu()
	await t.frames(2)
	await _page(t)
	await _reading(t)
	await _by_hand(t)
	_opening(t)
	Feats.found = {}
	Feats.done = {}
	Feats.waiting.clear()

static func _texts(t) -> void:
	var ids := ItemsUI.ids()
	t.check(ids.size() == 10 and ids.all(func(id: String) -> bool: return FileAccess.file_exists("res://lore/%s.txt" % id) and ItemsUI.text_of(id) != ""), "a text for each of the ten")
	t.check(ids.all(func(id: String) -> bool: return not Loot.ITEMS[id].has("lore") and Loot.ITEMS[id].hint != ""), "a hint for each, and no story of ours")
	var p := ItemsUI.plain
	t.check(p.call("One.\r\n\r\nTwo.\r\n".to_utf8_buffer()) == "One.\n\nTwo." and p.call("a\rb".to_utf8_buffer()) == "a\nb", "line ends from Windows, and from old Macs")
	t.check(p.call(PackedByteArray([0xEF, 0xBB, 0xBF]) + "Hé".to_utf8_buffer()) == "Hé", "a byte order mark")
	t.check(p.call(PackedByteArray([0xFF, 0xFE]) + "Hé\r\n".to_utf16_buffer()) == "Hé", "UTF-16")
	t.check(p.call(PackedByteArray([0x93, 0x48, 0xE9, 0x94, 0x85])) == "“Hé”…", "what Windows called ANSI")
	t.check(p.call("a\tb → c 😀 Ж e\u0301 \u200bd".to_utf8_buffer()) == "a    b -> c ? ? e\u0301 d", "letters that no face has: " + p.call("a\tb → c 😀 Ж e\u0301 \u200bd".to_utf8_buffer()))
	t.check(p.call(PackedByteArray()) == "" and p.call(" \r\n\t\r\n".to_utf8_buffer()) == "", "nothing but blanks is nothing")
	# A folder of our own, for files that are missing or empty
	var dir := OS.get_cache_dir().path_join("detection-items-%d" % OS.get_process_id())
	DirAccess.make_dir_recursive_absolute(dir)
	FileAccess.open(dir.path_join("usb.txt"), FileAccess.WRITE).store_string("\r\n  \r\n")
	FileAccess.open(dir.path_join("pda.txt"), FileAccess.WRITE).store_string("Yes.")
	FileAccess.open(dir.path_join("README.txt"), FileAccess.WRITE).store_string("No.")
	t.check(ItemsUI.text_of("usb", dir) == ItemsUI.UNWRITTEN and ItemsUI.text_of("blood", dir) == ItemsUI.UNWRITTEN and ItemsUI.text_of("pda", dir) == "Yes." and ItemsUI.text_of("README", dir) == ItemsUI.UNWRITTEN, "an empty file or none: to be added")
	for f in DirAccess.get_files_at(dir):
		DirAccess.remove_absolute(dir.path_join(f))
	DirAccess.remove_absolute(dir)

static func _folding(t) -> void:
	var text := "word ".repeat(200) + "\n\n\n\n" + "W".repeat(300) + "\nlast"
	var out := ItemsUI.fold(text, 300.0, 17)
	t.check(out.all(func(l: String) -> bool: return Style.wide_of(l, 17) <= 300.0), "no line is too wide, whatever the word")
	t.check(out.count("") == 1 and out[-1] == "last" and "".join(out).count("W") == 300 and " ".join(out).count("word") == 200, "one gap between paragraphs, and nothing lost")
	t.check(ItemsUI.fold("", 300.0, 17).is_empty(), "nothing folds to nothing")

static func _finding(t) -> void:
	var g := Lying.begin(t, {any = 2}, [1, 2])
	var ids := g.loot.lying.keys()
	t.check(Feats.found.is_empty(), "none found yet")
	g.loot._taken(ids[0], 2)
	t.check(Feats.knows(ids[0]) and g.loot.fresh.has(ids[0]), "a teammate takes one: found, and new")
	g.loot._dropped(2, PackedStringArray([ids[0]]), PackedVector3Array([g.loot.spots[ids[0]].origin]))
	g.loot._taken(ids[0], 1)
	t.check(g.loot.fresh.has(ids[0]), "still new after it was dropped")
	g = Lying.begin(t, {any = 2})
	t.check(g.loot.fresh.is_empty(), "but not in the next run")
	g.loot._taken(ids[0], 1)
	t.check(g.loot.fresh.is_empty() and Feats.found.size() == 1, "nor if it is taken again")
	Feats.found = {}
	for how: Array in [[Game.Mode.PRACTICE, Levels.MEDIUM, "practice"], [Game.Mode.CONTRACTED, Levels.CUSTOM, "a custom building"]]:
		g._begin(9, PackedInt32Array([1]), false, how[1], {mode = how[0], goals = {valuables = {any = 2}, contract = {}, challenge = {}}})
		g.loot._put("usb", Transform3D())
		g.loot._taken("usb", 1)
		t.check(g.loot.held.has("usb") and Feats.found.is_empty() and g.loot.fresh.is_empty(), "%s does not count" % how[2])
	var all: Array[String] = []
	all.assign(ItemsUI.ids())
	var r := LootIcons.sheet(Vector2(1280, 720), all, {"usb": true})
	t.check(r.position.y > 360.0 and r.position.x > 900.0, "all ten at the end keep to their corner (%s)" % r)

static func _page(t) -> void:
	var g: Game = t.g
	var l := g.feats
	var i := l.items
	l.set_anchors_preset(Control.PRESET_TOP_LEFT)
	l.size = Vector2(1280, 720)
	Feats.found = {"blood": 1, "drive": 1}
	l.open()
	await t.frames(2)
	t.check(l.page == FeatsUI.Page.FEATS and not i.visible and i.stage == null, "the achievements first, and nothing of the items is there")
	t.press(KEY_TAB)
	await t.frames(2)
	t.check(l.page == FeatsUI.Page.ITEMS and i.visible and i.stage != null and ItemsUI.found() == 2, "Tab turns to the items")
	var fits := true
	for k in i.back():
		fits = fits and i.area.grow(1.0).encloses(i._cell(k)) and i._cell(k).encloses(i._button(k))
		for line in ItemsUI.fold(Loot.name_of(i.ids()[k]).to_upper(), i._cell(k).size.x - 20, ItemsUI.NAME, Style.HEAD):
			fits = fits and Style.wide_of(line, ItemsUI.NAME, Style.HEAD) < i._cell(k).size.x - 10
		fits = fits and ItemsUI.fold(Loot.ITEMS[i.ids()[k]].hint, i._cell(k).size.x - 20, Style.SMALL).size() <= 2
	t.check(fits and i._cell(9).end.y < l._row(Achievements.ALL.size()).position.y, "all ten fit without scrolling")
	var shapes := 0
	for n: Node3D in i.stage._on:
		shapes += int((n.get_child(0) as MeshInstance3D).material_override != null)
	t.check(i.stage._on.size() == 10 and shapes == 8, "two are lit, eight are only a shape")
	t.press(KEY_ENTER)
	t.check(i.choice == 0 and i.reading == "", "nothing to read about what was not found")
	t.press(KEY_RIGHT)
	t.press(KEY_DOWN)
	t.check(i.choice == 6, "the arrows go about")
	t.press(KEY_DOWN)
	t.check(i.choice == i.back(), "down to Back")
	t.press(KEY_DOWN)
	t.check(i.choice == 0, "and round")
	t.press(KEY_UP)
	t.press(KEY_ENTER)
	await t.frames(2)
	t.check(not l.visible and i.stage == null and i.find_children("*", "SubViewport", true, false).is_empty(), "Back closes it all, and no picture is left running")

static func _reading(t) -> void:
	var l: FeatsUI = t.g.feats
	var i := l.items
	l.open()
	t.press(KEY_TAB)
	await t.frames(2)
	await Looking._mouse(t, i._button(1).get_center(), MOUSE_BUTTON_LEFT)
	t.check(i.reading == "blood" and i.stage._on.size() == 1, "a click on LEARN MORE opens its page")
	t.check(not i.lines.is_empty() and ItemsUI.text_of("blood").begins_with(i.lines[0]), "with the text on it")
	i.lines = ItemsUI.fold("A paragraph of it. ".repeat(40) + "\n\n" + "And more. ".repeat(600), i._page().size.x - 20, ItemsUI.TEXT)
	var last := i.lines.size() - i.fits()
	t.press(KEY_DOWN)
	t.check(i.top == 1 and last > 5, "down reads on")
	t.press(KEY_PAGEDOWN)
	t.check(i.top == i.fits(), "a page at a time as well")
	await Looking._mouse(t, i._page().get_center(), MOUSE_BUTTON_WHEEL_UP)
	t.check(i.top == i.fits() - ItemsUI.WHEEL, "and the wheel")
	for k in 200:
		t.press(KEY_DOWN)
	t.check(i.top == last, "to the end and no further")
	t.press(KEY_TAB)
	t.check(i.reading == "blood", "Tab is for the two pages only")
	t.press(KEY_ESCAPE)
	await t.frames(2)
	t.check(l.visible and i.reading == "" and i.choice == 1 and i.stage._on.size() == 10, "Esc is back at the ten")
	await Looking._mouse(t, i._cell(0).get_center(), MOUSE_BUTTON_LEFT)
	t.check(i.reading == "" and i.choice == 0, "a click on a shape opens nothing")
	await Looking._mouse(t, l._plate(0).get_center(), MOUSE_BUTTON_LEFT)
	t.check(l.page == FeatsUI.Page.FEATS and i.stage == null, "the plates at the top turn the page")
	await Looking._mouse(t, l._plate(1).get_center(), MOUSE_BUTTON_LEFT)
	t.check(l.page == FeatsUI.Page.ITEMS, "both ways")
	t.press(KEY_ESCAPE)
	t.check(not l.visible and t.g.state == Game.State.MENU, "Esc leaves from there")

static func _by_hand(t) -> void:
	var l: FeatsUI = t.g.feats
	l.open()
	Hand.tap(t, JOY_BUTTON_BACK)
	await t.frames(2)
	t.check(l.page == FeatsUI.Page.ITEMS and Pad.active, "View turns the page")
	Hand.tap(t, JOY_BUTTON_DPAD_RIGHT)
	Hand.tap(t, JOY_BUTTON_A)
	await t.frames(2)
	t.check(l.items.reading == "blood", "A reads about it")
	Hand.tap(t, JOY_BUTTON_B)
	t.check(l.visible and l.items.reading == "", "B is back")
	Hand.tap(t, JOY_BUTTON_B)
	t.check(not l.visible, "and B again is out")
	t.press(KEY_F5)
	l.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

## What an achievement opens stands beside its remark, and both fit.
static func _opening(t) -> void:
	var many := 0
	var fits := true
	for a in Achievements.ALL:
		var gift := FeatsUI.opens(a[0])
		many += int(gift != "")
		fits = fits and MenuRows.width(a[3] + "     2027-01-02", 17) + MenuRows.width(gift, 17) + 30 < FeatsUI.CELL.x * 2
	t.check(many == 8 and fits, "%d of them open something, and say so" % many)
