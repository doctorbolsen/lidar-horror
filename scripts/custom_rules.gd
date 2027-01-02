class_name CustomRules
## The custom difficulty: what somebody can choose, and the rules that come of it, in the
## same form as an entry of Levels.ALL. Choices are plain numbers, so that they can be kept
## in the settings and sent to everybody in a co-op game.
##
## Set to what one of the four buildings has, the rules are that building's to the letter,
## and so are its maps: see like().

## The same as the STATION. `size`, `crawl`, `temper` and `wits` are places in the lists below,
## `rain` is how many panels are left when the sprinklers come on (0 for never), and the rest
## is how many of something there are. `speakers` are those that no panel has beside it.
const DEFAULTS := {
	size = 2, panels = 4, offices = 1, bays = 1, measured = 1, silent = 1, crawl = 3,
	temper = 2, wits = 1, rain = 1, batteries = 10, speakers = 2, doors = 4}

const SIZES: Array[String] = ["TINY", "SMALL", "MEDIUM", "LARGE", "HUGE", "VAST"]
const CRAWLS: Array[String] = ["NONE", "SHORT", "SMALL", "NORMAL", "LONG", "WIDE", "VAST"]
const HATCHES: Array[int] = [0, 2, 3, 4, 8, 12, 16] ## for each of those
const TEMPERS: Array[String] = ["DROWSY", "CALM", "HUNGRY", "FIERCE", "RELENTLESS", "FRENZIED"]
const WITS: Array[String] = ["NAIVE", "WARY", "CUNNING", "BRILLIANT"]

const KEYS := 9 ## that a board has for its share of the speakers and doors
const LETTERS := 16 ## there are for the doors

## What there is room for in a building of each size.
const MOST := {
	panels = [5, 7, 9, 10, 12, 12], offices = [1, 2, 3, 4, 5, 6], bays = [1, 1, 2, 3, 4, 5],
	measured = [1, 1, 2, 2, 3, 4], silent = [1, 1, 2, 2, 3, 4], crawl = [1, 2, 4, 4, 5, 6],
	batteries = [8, 12, 16, 20, 24, 24], speakers = [3, 5, 8, 10, 12, 14], doors = [6, 8, 12, 16, 16, 16]}

## The buildings themselves: the two at the ends are nobody's, and those between are the
## OUTPOST's to the COMPLEX's. `special` is how many offices, bays and test rooms `rooms` counts on.
const TINY := {plot = Vector2i(21, 19), halls = Vector3i(12, 26, 32), generator = false, fillers = Vector2i(1, 3), rooms = 9, lair = 9.0, lone_path = 16.0, airlocks = 0, tunnels = 1, machines = 1, special = 4}
const VAST := {plot = Vector2i(54, 49), halls = Vector3i(52, 250, 275), generator = true, fillers = Vector2i(34, 40), rooms = 41, lair = 32.0, lone_path = 34.0, airlocks = 6, tunnels = 12, machines = 8, special = 8}
const PLACE: Array[String] = ["plot", "halls", "generator", "fillers", "rooms", "lair", "lone_path", "airlocks", "tunnels", "machines"]

## And the entity in them, in the same way: milder than in any, and worse.
const DROWSY := {threat = 0.45, hearing = 0.65, echo = 0.7, speed = 0.86, warning = 1.7, mercy = 2.2, grace = 2.2, rounds = false, quiet = 220.0, away = 70.0, bored = 2.5,
	body = 90.0, crowd = 0.08, scent = 1.0, pace = 1.0, crawl = 0.9, burrows = 0.5}
const FRENZIED := {threat = 1.0, hearing = 1.9, echo = 1.45, speed = 1.04, warning = 0.7, mercy = 0.6, grace = 0.35, rounds = true, quiet = 15.0, away = 5.0, bored = 0.8,
	body = 8.0, crowd = 0.0, scent = 3.0, pace = 1.7, crawl = 2.0, burrows = 12.0}

## The choices that make one of the four buildings.
static func like(level: int) -> Dictionary:
	var l := Levels.ALL[level]
	return {size = level + 1, panels = l.panels, offices = l.offices, bays = 1, measured = l.tests, silent = l.tests, crawl = HATCHES.find(l.hatches),
		temper = level + 1, wits = level, rain = l.panels - l.sprinklers if l.sprinklers > 0 else 0, batteries = l.batteries, speakers = l.speakers, doors = l.doors}

## The least and the most there can be of this, given the choices above it in DEFAULTS, which
## must have been checked.
static func limits(id: String, c: Dictionary) -> Vector2i:
	match id:
		"size": return Vector2i(0, SIZES.size() - 1)
		"temper": return Vector2i(0, TEMPERS.size() - 1)
		"wits": return Vector2i(0, WITS.size() - 1)
		"rain": return Vector2i(0, c.panels - 1) # one has to go first
		"panels": return Vector2i(1, MOST.panels[c.size])
	var most: int = MOST[id][c.size]
	if id == "speakers": # one key at least is left for a door
		most = clampi((KEYS - 1) * c.offices - beside(c.panels), 0, most)
	elif id == "doors" and c.offices > 0:
		most = mini(most, c.offices * (KEYS - ceili(float(beside(c.panels) + c.speakers) / c.offices)))
	return Vector2i(0, most)

## Panels with a speaker of their own beside them. See Facility._populate.
static func beside(panels: int) -> int:
	return panels - (panels + 1) / 3

## The most there can ever be of it.
static func most(id: String) -> int:
	return {size = SIZES.size() - 1, temper = TEMPERS.size() - 1, wits = WITS.size() - 1, rain = MOST.panels.max() - 1}.get(id, MOST[id].max() if MOST.has(id) else 0)

const PRESETS := 12 ## that can be saved
const PRESET_NAME := 16 ## letters in the name of one

## The saved buildings as they may be used, whatever is in the file: [[name, choices], ...]
static func checked_presets(list: Array) -> Array:
	var out := []
	for p: Variant in list:
		if out.size() < PRESETS and p is Array and p.size() == 2 and p[0] is String and p[1] is Dictionary:
			var called := Profiles.clean(p[0]).left(PRESET_NAME)
			if called and not out.any(func(o: Array) -> bool: return o[0] == called):
				out.append([called, checked(p[1])])
	return out

## A name for these choices that nobody has used: how big it is, and how fierce what is in it.
static func propose(c: Dictionary, list: Array) -> String:
	var called := SIZES[c.size].capitalize() + " " + TEMPERS[c.temper].to_lower()
	if called.length() > PRESET_NAME:
		called = TEMPERS[c.temper].capitalize()
	var out := called
	var n := 2
	while list.any(func(p: Array) -> bool: return p[0] == out):
		out = called.left(PRESET_NAME - 3).strip_edges() + " %d" % n
		n += 1
	return out

## Every choice there is, and nothing else, each within its limits. Never trust a file or
## another computer.
static func checked(choices: Dictionary) -> Dictionary:
	var out := {}
	for id: String in DEFAULTS:
		var v: Variant = choices.get(id, DEFAULTS[id])
		var within := limits(id, out)
		out[id] = clampi(v if v is int else DEFAULTS[id], within.x, within.y)
	return out

static func rules(choices: Dictionary) -> Dictionary:
	var c := checked(choices)
	var out := {custom = true}
	var place: Dictionary = {0: TINY, SIZES.size() - 1: VAST}.get(c.size, Levels.ALL[clampi(c.size - 1, 0, 3)])
	for id in PLACE:
		out[id] = place[id]
	# A building without them is not expected to have as many rooms
	var special: int = place.get("special", place.get("offices", 0) + place.get("tests", 0) * 2 + 1)
	out.rooms -= maxi(0, special - c.offices - c.bays - c.measured - c.silent)
	var temper: Dictionary = {0: DROWSY, TEMPERS.size() - 1: FRENZIED}.get(c.temper, Levels.ALL[clampi(c.temper - 1, 0, 3)])
	for id: String in DROWSY:
		out[id] = temper[id]
	out.steps = _steps(Levels.ALL[clampi(c.temper - 1, 0, 3)].steps, c.panels)
	out.tricks = Levels.ALL[c.wits].tricks.duplicate()
	for id: String in ["panels", "offices", "bays", "measured", "silent", "batteries", "speakers", "doors"]:
		out[id] = c[id]
	out.tests = mini(c.measured, c.silent)
	out.hatches = HATCHES[c.crawl]
	out.sprinklers = c.panels - c.rain if c.rain > 0 else 0
	return out

## How it gets worse with every panel, for any number of them. Half by how many are gone and
## half by how many there are: see `steps` in Levels. With only one there is nothing to build
## up to, so it starts half way.
static func _steps(from: Array, panels: int) -> Array:
	if panels == from.size():
		return from.duplicate()
	if panels == 1:
		return [0.5, 1.0]
	var out := []
	for i in panels:
		var at := float(i) / (panels - 1) * (from.size() - 1)
		var j := mini(int(at), from.size() - 2)
		var share := lerpf(from[j], from[j + 1], at - j)
		out.append((share + from[mini(i, from.size() - 1)]) / 2.0 if panels > from.size() else share)
	return out

## What a choice is called, where a number would say nothing.
static func words(id: String, value: int) -> String:
	match id:
		"size": return SIZES[value]
		"crawl": return CRAWLS[value]
		"temper": return TEMPERS[value]
		"wits": return WITS[value]
		"rain": return "NEVER" if value == 0 else "%d LEFT" % value
	return str(value)
