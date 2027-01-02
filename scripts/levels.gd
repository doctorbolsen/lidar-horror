class_name Levels
## The four difficulties: how big the building is, what is in it, and how the entity
## behaves there. Everything else is in Tuning. The host's choice counts for everybody.

enum { EASY, MEDIUM, HARD, COMPLEX, CUSTOM } ## CUSTOM is not in ALL: see CustomRules

const NAMES: Array[String] = ["OUTPOST", "STATION", "FACILITY", "COMPLEX"] ## what players see
const NOTES: Array[String] = ["Easy", "Normal", "Hard", "Unfair"]

## plot: the most cells it can cover, across and up from the way out.
## halls: cells of hallway, first round the way out and then in all (from, to).
## generator: with the big hall in it. fillers: ordinary rooms (from, to). rooms: at least.
## lair: cells from the way out to the entity's chamber, at least, to begin with.
## tests: pairs of an echo test chamber and a lidar test room.
## speakers: besides the ones next to panels. A board has nine keys for its
## share of all speakers and doors.
## threat: the worst it ever gets (see Monster.threat), and steps: the share of that after
## no panel, one, two... It goes by how many are gone, not by how many there are, or two
## down would be a smaller matter in a bigger building. The next few multiply numbers in
## Tuning: hearing, echo (how far it finds you), speed (chasing), warning (its scream),
## mercy (how long it leaves you alone after a chase), grace (the quiet start).
## rounds: instead of roaming it goes through the rooms, the one it has left alone longest
## first, and keeps coming back to the panels that are still up.
## quiet: seconds without it anywhere near after which it drifts towards somebody.
## away: seconds it stays away after it has pressed them hard.
## bored: how much faster it loses interest in a place where somebody holds their breath.
## tricks: what it has learned, and how well, from 0 (left out: not at all) to 1. See Wits
## for what each of them is, how it is noticed and what to do about it.
## body: in co-op, seconds for which it stays away from whoever it has just killed, so that
## the others can fetch them. crowd: by how much less it hears for everybody after the first.
## scent: how often, and how closely, it guesses where somebody is on its rounds; pace: how
## fast it does those. crawl: its speed through the maintenance tunnels on the way somewhere,
## and burrows: how much more often it takes them.
## hatches: ways into the maintenance tunnels (see Crawlways).
## sprinklers: how many panels have to go before they come on everywhere; 0 for never.
const ALL: Array[Dictionary] = [
	{plot = Vector2i(24, 22), halls = Vector3i(16, 36, 44), generator = false, fillers = Vector2i(4, 6), rooms = 11, lair = 13.0,
		panels = 3, lone_path = 20.0, offices = 1, tests = 1, speakers = 2, doors = 4, airlocks = 1, tunnels = 2, hatches = 3, batteries = 8, machines = 2,
		threat = 0.6, steps = [0.0, 0.5, 1.0], hearing = 0.8, echo = 0.85, speed = 0.92, warning = 1.4, mercy = 1.6, grace = 1.6, rounds = false, quiet = 150.0, away = 50.0, bored = 2.0,
		tricks = {}, body = 75.0, crowd = 0.06, scent = 1.0, pace = 1.0, crawl = 1.0, burrows = 1.0,
		sprinklers = 0},
	{plot = Vector2i(28, 27), halls = Vector3i(22, 58, 70), generator = true, fillers = Vector2i(9, 12), rooms = 13, lair = 19.0,
		panels = 4, lone_path = 28.0, offices = 1, tests = 1, speakers = 2, doors = 4, airlocks = 2, tunnels = 4, hatches = 4, batteries = 10, machines = 3,
		threat = 1.0, steps = [0.0, 1.0 / 3, 2.0 / 3, 1.0], hearing = 1.0, echo = 1.0, speed = 1.0, warning = 1.0, mercy = 1.0, grace = 1.0, rounds = false, quiet = 90.0, away = 35.0, bored = 2.0,
		tricks = {listen = 0.5}, body = 45.0, crowd = 0.0, scent = 1.0, pace = 1.0, crawl = 1.0, burrows = 1.0,
		sprinklers = 3},
	{plot = Vector2i(36, 33), halls = Vector3i(30, 92, 108), generator = true, fillers = Vector2i(16, 20), rooms = 20, lair = 23.0,
		panels = 5, lone_path = 28.0, offices = 2, tests = 1, speakers = 4, doors = 10, airlocks = 3, tunnels = 6, hatches = 4, batteries = 13, machines = 4,
		threat = 1.0, steps = [0.0, 0.4, 0.75, 0.92, 1.0], hearing = 1.35, echo = 1.15, speed = 1.0, warning = 1.0, mercy = 1.0, grace = 0.75, rounds = true, quiet = 40.0, away = 16.0, bored = 1.0,
		tricks = {listen = 0.8, corners = 0.6, lurk = 0.6, tracks = 0.7, doors = 0.6}, body = 26.0, crowd = 0.0, scent = 1.6, pace = 1.3, crawl = 1.4, burrows = 3.0,
		sprinklers = 4},
	{plot = Vector2i(46, 42), halls = Vector3i(44, 190, 210), generator = true, fillers = Vector2i(26, 32), rooms = 32, lair = 28.0,
		panels = 8, lone_path = 32.0, offices = 3, tests = 2, speakers = 7, doors = 15, airlocks = 5, tunnels = 10, hatches = 12, batteries = 18, machines = 6,
		threat = 1.0, steps = [0.0, 0.45, 0.7, 0.82, 0.9, 0.95, 0.98, 1.0], hearing = 1.6, echo = 1.3, speed = 1.0, warning = 0.85, mercy = 0.8, grace = 0.6, rounds = true, quiet = 25.0, away = 9.0, bored = 1.0,
		tricks = {listen = 1.0, corners = 1.0, lurk = 1.0, tracks = 1.0, cut_off = 1.0, doors = 1.0, feint = 1.0}, body = 14.0, crowd = 0.0, scent = 2.4, pace = 1.5, crawl = 1.8, burrows = 8.0,
		sprinklers = 6},
]

## What players call it, custom or not.
static func name_of(level: int) -> String:
	return NAMES[level] if level < NAMES.size() else "CUSTOM"

static func note_of(level: int) -> String:
	return NOTES[level] if level < NOTES.size() else "Yours"

## The numbers of a level. `custom` is what the host chose for a building of their own.
static func rules_for(level: int, custom := {}) -> Dictionary:
	return ALL[level] if level < ALL.size() else CustomRules.rules(custom)

## How many rooms of this kind there are to be, for those that are counted. In the four
## buildings there is one coolant bay, and the test rooms come in pairs.
static func many(of: Dictionary, kind: Facility.Kind) -> int:
	match kind:
		Facility.Kind.SECURITY: return of.offices
		Facility.Kind.COOLANT: return of.get("bays", 1)
		Facility.Kind.ANECHOIC: return of.get("silent", of.tests)
		Facility.Kind.RANGING: return of.get("measured", of.tests)
		Facility.Kind.GENERATOR: return 1 if of.generator else 0
	return 1

static func clock(secs: float) -> String:
	return "%d:%02d" % [int(secs) / 60, int(secs) % 60]
