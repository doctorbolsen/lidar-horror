class_name Levels
## The four difficulties: how big the building is, what is in it, and how the entity
## behaves there. Everything else is in Tuning. The host's choice counts for everybody.

enum { EASY, MEDIUM, HARD, COMPLEX }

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
## hatches: ways into the maintenance tunnels (see Crawlways).
## sprinklers: how many panels have to go before they come on everywhere; 0 for never.
const ALL: Array[Dictionary] = [
	{plot = Vector2i(24, 22), halls = Vector3i(16, 36, 44), generator = false, fillers = Vector2i(4, 6), rooms = 11, lair = 13.0,
		panels = 3, lone_path = 20.0, offices = 1, tests = 1, speakers = 2, doors = 4, airlocks = 1, tunnels = 2, hatches = 3, batteries = 8, machines = 2,
		threat = 0.6, steps = [0.0, 0.5, 1.0], hearing = 0.8, echo = 0.85, speed = 0.92, warning = 1.4, mercy = 1.6, grace = 1.6, rounds = false, quiet = 150.0, away = 50.0, bored = 2.0,
		sprinklers = 0},
	{plot = Vector2i(28, 27), halls = Vector3i(22, 58, 70), generator = true, fillers = Vector2i(9, 12), rooms = 13, lair = 19.0,
		panels = 4, lone_path = 28.0, offices = 1, tests = 1, speakers = 2, doors = 4, airlocks = 2, tunnels = 4, hatches = 4, batteries = 10, machines = 3,
		threat = 1.0, steps = [0.0, 1.0 / 3, 2.0 / 3, 1.0], hearing = 1.0, echo = 1.0, speed = 1.0, warning = 1.0, mercy = 1.0, grace = 1.0, rounds = false, quiet = 90.0, away = 35.0, bored = 2.0,
		sprinklers = 3},
	{plot = Vector2i(36, 33), halls = Vector3i(30, 92, 108), generator = true, fillers = Vector2i(16, 20), rooms = 20, lair = 23.0,
		panels = 5, lone_path = 28.0, offices = 2, tests = 1, speakers = 4, doors = 10, airlocks = 3, tunnels = 6, hatches = 4, batteries = 13, machines = 4,
		threat = 1.0, steps = [0.0, 0.35, 0.7, 0.9, 1.0], hearing = 1.05, echo = 1.05, speed = 1.0, warning = 1.0, mercy = 1.0, grace = 1.0, rounds = true, quiet = 70.0, away = 25.0, bored = 1.0,
		sprinklers = 4},
	{plot = Vector2i(46, 42), halls = Vector3i(44, 190, 210), generator = true, fillers = Vector2i(26, 32), rooms = 32, lair = 28.0,
		panels = 8, lone_path = 32.0, offices = 3, tests = 2, speakers = 7, doors = 15, airlocks = 5, tunnels = 10, hatches = 12, batteries = 18, machines = 6,
		threat = 1.0, steps = [0.0, 0.3, 0.55, 0.7, 0.8, 0.9, 0.95, 1.0], hearing = 1.05, echo = 1.05, speed = 1.0, warning = 1.0, mercy = 1.0, grace = 1.0, rounds = true, quiet = 70.0, away = 25.0, bored = 1.0,
		sprinklers = 6},
]

static func clock(secs: float) -> String:
	return "%d:%02d" % [int(secs) / 60, int(secs) % 60]
