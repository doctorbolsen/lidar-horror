class_name Job
extends Node
## The optional objectives of a CONTRACTED run: what can be asked for, what was, and how it
## is going. The host decides; the others are told.
##
## `goals` is plain data, for the network: {valuables = {}, contract = {}, challenge = {}},
## each empty if it is not asked for. Valuables are Loot's business, the other two are ours.
##
## A contract is something to do, by anybody: {id, ...}, one of CONTRACTS. A challenge is
## something that nobody may do until the run is over: {id, ...}, one of CHALLENGES.

enum State { OPEN, DONE, FAILED }

const CONTRACTS: Array[String] = ["scan", "hack", "smash", "entity", "crawl", "collar", "dock", "flash", "offices", "map"]
const CHALLENGES: Array[String] = ["alive", "tunnels", "bypass", "boards", "frozen", "radar", "hacks", "speakers", "batteries", "chamber"]
## What somebody's own computer has to report, and the challenge that it breaks.
const TOLD := {"board": "boards", "ice": "frozen", "radar": "radar"}

## The rooms that can be asked for: what they are called, and the least and the most of them
## to scan, in percent of what can be seen from inside. Only kinds that every building has
## are certain: see sure_rooms().
const ROOMS := {
	Facility.Kind.SECURITY: ["security office", Vector2i(65, 80)],
	Facility.Kind.CONTAINMENT: ["containment chamber", Vector2i(45, 60)],
	Facility.Kind.COOLANT: ["coolant bay", Vector2i(45, 55)],
	Facility.Kind.LOBBY: ["lobby", Vector2i(65, 80)],
	Facility.Kind.OBSERVATION: ["observation deck", Vector2i(70, 85)],
	Facility.Kind.ANECHOIC: ["acoustic room", Vector2i(60, 75)],
	Facility.Kind.RANGING: ["lidar test room", Vector2i(60, 75)],
	Facility.Kind.CLONING: ["cloning room", Vector2i(60, 75)],
}
const BEAMS_ON_IT := 150 ## the entity: some seconds of holding the lidar on it, more than it will stand
const NEAR_IT := 8.0 ## metres, for the bypass board
const WATCH := 12 ## seconds in front of the projector, about once through its plan
const EVERY := 0.2 ## seconds between two looks at how it is going

# What of a room can be scanned is found out with rays from everywhere one can stand in it,
# sorted into patches of its surfaces. What only a ray or two ever met does not count.
const PATCH := 0.5
const SHIFT := Vector3(0, 0.2, 0) ## floors and ceilings would lie right between two patches
const RAYS := 2500 ## from each place to stand
const A_FRAME := 120 ## of them, so that nobody notices
const MET := 3 ## as often as this, and it counts

var game: Game
var goals := {}
var contract := State.OPEN
var challenge := State.OPEN
var now := 0 ## how far the contract is, out of how_many()

# What only the host keeps
var places: Array[Dictionary] = [] ## the rooms to scan, any of which will do: {box, spots, met, all, seen}
var _rng := RandomNumberGenerator.new()
var _rays := 0
var _read := 0 ## dots of the record that have been looked at
var _dots := {} ## cell -> dots in it
var _cells := 0 ## that count as mapped
var _beams := 0
var _watched := 0.0
var _under := {} ## peer id -> the hatch they went down by
var _offices := {} ## room -> somebody was there
var _wait := 0.0
var _said := [] ## what the others know
var _sent := {} ## what we have told the host

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS

# --- What to ask for ---

## Host only, before a run: what to ask for, going by what was switched on (see Game.wants).
## Returns {valuables, challenge, offers}: up to three contracts to choose from, none of
## which clash with the challenge.
func draw(rules: Dictionary, wants: Dictionary, people: int) -> Dictionary:
	var out := {valuables = {}, challenge = {}, offers = []}
	if wants.get("valuables", false):
		out.valuables = Loot.draw(rules, people)
	if wants.get("challenge", false):
		out.challenge = challenges_for(rules, people).pick_random()
	if wants.get("contract", false):
		var pool := contracts_for(rules).filter(func(c: Dictionary) -> bool: return not clash(c, out.challenge))
		pool.shuffle()
		for c: Dictionary in pool:
			if out.offers.size() < 3 and not out.offers.any(func(o: Dictionary) -> bool: return o.id == c.id):
				out.offers.append(c)
	return out

## Every contract that can be fulfilled in a building with these rules, by one person.
## Of the kind that asks for a room there is one for every room.
static func contracts_for(rules: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = [{id = "entity"}, {id = "collar"}, {id = "flash"}, {id = "map", share = _share_of(rules)}]
	var rooms := sure_rooms(rules)
	for kind: int in rooms:
		var span: Vector2i = ROOMS[kind][1]
		out.append({id = "scan", room = kind, share = snappedi(randi_range(span.x, span.y), 5), many = rooms[kind] > 1})
	if rules.panels > 1:
		out.append({id = "hack", count = rules.panels})
	if smashable(rules) > 0 and rules.offices > 0: # or there is no switch for the speakers
		out.append({id = "smash", count = randi_range(1, mini(3, smashable(rules)))})
	if rules.get("hatches", 0) > 1:
		out.append({id = "crawl"})
	if rooms.has(Facility.Kind.RANGING):
		out.append({id = "dock", many = rooms[Facility.Kind.RANGING] > 1})
	if rules.offices > 1:
		out.append({id = "offices", count = rules.offices})
	return out

## Every challenge that means something there.
static func challenges_for(rules: Dictionary, people: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = [{id = "alive", alone = people < 2}, {id = "bypass"}, {id = "radar"}, {id = "hacks"}, {id = "chamber"}]
	if rules.get("hatches", 0) > 0:
		out.append({id = "tunnels"})
	if rules.offices > 0:
		out.append({id = "boards"})
		out.append({id = "speakers"})
	if sure_rooms(rules).has(Facility.Kind.COOLANT):
		out.append({id = "frozen"})
	if rules.batteries > 0:
		out.append({id = "batteries"})
	return out

## Kinds of rooms that will be there for certain -> how many of them, or 2 for more than one.
## A building that turns out otherwise is put right in fit().
static func sure_rooms(rules: Dictionary) -> Dictionary:
	var out := {Facility.Kind.CONTAINMENT: 1, Facility.Kind.OBSERVATION: 1, Facility.Kind.CLONING: 1, Facility.Kind.COOLANT: 1, Facility.Kind.LOBBY: 2}
	if rules.offices > 0:
		out[Facility.Kind.SECURITY] = rules.offices
	if rules.tests > 0:
		out[Facility.Kind.ANECHOIC] = rules.tests
		out[Facility.Kind.RANGING] = rules.tests
	return out

## Panels with a speaker beside them. The others the entity leaves alone: see Facility._populate.
static func smashable(rules: Dictionary) -> int:
	return rules.panels - (rules.panels + 1) / 3

## The bigger the building, the smaller the share of it to map.
static func _share_of(rules: Dictionary) -> int:
	return snappedi(roundi(clampf(remap(rules.halls.z, 44.0, 210.0, 60.0, 25.0), 20.0, 60.0)), 5)

## Would one of them make the other impossible, or all but?
static func clash(job: Dictionary, rule: Dictionary) -> bool:
	match rule.get("id", ""):
		"tunnels": return job.id == "crawl"
		"bypass": return job.id == "flash"
		"boards", "speakers": return job.id == "smash"
		"chamber": return job.id == "collar" or job.id == "scan" and job.room == Facility.Kind.CONTAINMENT # the tracker lies in there
		"frozen": return job.id == "scan" and job.room == Facility.Kind.COOLANT
	return false

## A goal as it must be, whatever somebody sent; {} if it is none at all.
static func checked(kind: String, goal: Variant) -> Dictionary:
	if not goal is Dictionary or not goal.get("id") is String or goal.id not in (CONTRACTS if kind == "contract" else CHALLENGES):
		return {}
	var out := {id = goal.id}
	for key: String in ["count", "share", "room"]:
		if goal.get(key) is int:
			out[key] = clampi(goal[key], 0 if key == "room" else 1, 99)
	for key: String in ["many", "alone"]:
		if goal.get(key) is bool:
			out[key] = goal[key]
	if goal.id in ["hack", "smash", "offices"] and not out.has("count") or goal.id in ["scan", "map"] and not out.has("share") or goal.id == "scan" and not ROOMS.has(out.get("room")):
		return {}
	return out

## A contract that this very building can do. Only for those it cannot is there another one;
## every computer has the same building, and comes to the same answer.
static func fit(job: Dictionary, f: Facility) -> Dictionary:
	var has := func(kind: int) -> int: return f.rooms.filter(func(r: Facility.Room) -> bool: return r.kind == kind).size()
	var all := {id = "hack", count = f.panels.size()}
	match job.get("id", ""):
		"scan":
			if has.call(job.room) == 0:
				return all
			job.many = has.call(job.room) > 1
		"hack":
			return all
		"smash":
			var soft := f.panels.filter(func(p: Panel3D) -> bool: return not p.lone).size()
			if soft == 0 or f.boards.is_empty():
				return all
			job.count = mini(job.count, soft)
		"offices":
			if f.boards.is_empty():
				return all
			job.count = has.call(Facility.Kind.SECURITY)
		"crawl":
			if f.crawl == null or f.crawl.hatches.size() < 2:
				return all
		"dock":
			if f.rangings.is_empty():
				return all
			job.many = f.rangings.size() > 1
	return job

## A goal in words, for the cards before a run and the list during it.
func words(kind: String, goal: Dictionary) -> String:
	if goal.is_empty():
		return ""
	if kind == "valuables":
		return Loot.words(goal)
	goal = checked(kind, goal)
	var count: int = goal.get("count", 1)
	match goal.get("id", ""):
		"scan":
			var room: String = ROOMS[goal.room][0]
			var a := ("an " if room[0] in "aeiou" else "a ") if goal.get("many", false) else "the "
			return "Scan %d%% of %s%s" % [goal.share, a, room]
		"hack": return "Hack all %d panels, none smashed" % count if count > 1 else "Hack the panel yourself"
		"smash": return "Have it smash %d panels" % count if count > 1 else "Have it smash a panel"
		"entity": return "Scan the entity"
		"crawl": return "Crawl from one hatch to another"
		"collar": return "Set off the entity's collar"
		"dock": return "Watch your scan in %s lidar test room" % ("a" if goal.get("many", false) else "the")
		"flash": return "Use the bypass within %d m of it" % int(NEAR_IT)
		"offices": return ["Visit the security office", "Visit both security offices"][count - 1] if count < 3 else "Visit all %d security offices" % count
		"map": return "Map %d%% of the building" % goal.share
		"alive": return "No second life" if goal.get("alone", false) else "Nobody dies"
		"tunnels": return "Stay out of the tunnels"
		"bypass": return "Never use the bypass"
		"boards": return "Never use an office board"
		"frozen": return "Let no tool freeze over"
		"radar": return "Never use the radar"
		"hacks": return "Fail no hack"
		"speakers": return "Switch no speaker on"
		"batteries": return "Take no batteries"
		"chamber": return "Stay out of the containment chamber"
	return ""

# --- The run ---

## A run begins, on every computer; the building and the players are there.
func begin(asked: Dictionary) -> void:
	clear()
	var loot: Variant = asked.get("valuables")
	goals = {valuables = loot if loot is Dictionary else {}, contract = fit(checked("contract", asked.get("contract")), game.facility), challenge = checked("challenge", asked.get("challenge"))}
	if not any():
		goals = {}
	elif multiplayer.is_server() and goals.contract.get("id") == "scan":
		_look_for_rooms(goals.contract.room)

## The run is cleared away.
func clear() -> void:
	goals = {}
	contract = State.OPEN
	challenge = State.OPEN
	now = 0
	places.clear()
	_rays = 0
	_read = 0
	_dots.clear()
	_cells = 0
	_beams = 0
	_watched = 0.0
	_under.clear()
	_offices.clear()
	_wait = 0.0
	_said = []
	_sent.clear()

## Is anything asked for in this run?
func any() -> bool:
	return goals.values().any(func(goal: Dictionary) -> bool: return not goal.is_empty())

## Every goal of this run: {kind, text, progress, state}, in the order of `goals`.
func results() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var over := game.state == Game.State.WON
	for kind: String in goals:
		if goals[kind].is_empty():
			continue
		var how: State = game.loot.state() if kind == "valuables" else contract if kind == "contract" else challenge
		if over and how == State.OPEN: # it was not done, or nobody ever did it
			how = State.DONE if kind == "challenge" else State.FAILED
		out.append({kind = kind, text = words(kind, goals[kind]), progress = game.loot.progress() if kind == "valuables" else progress() if kind == "contract" else "", state = how})
	return out

## How far the contract is, for the list. Empty where there is nothing to count.
func progress() -> String:
	match goals.contract.id:
		"scan", "map", "entity": return "%d%%" % now
		"hack", "smash", "offices": return "%d / %d" % [now, how_many()]
		"dock": return "%d / %d s" % [now, how_many()]
	return ""

func how_many() -> int:
	match goals.contract.id:
		"scan", "map": return goals.contract.share
		"hack", "smash", "offices": return goals.contract.count
		"entity": return 100
		"dock": return WATCH
	return 1

# --- What happened ---

## Host only: one of the things that the host hears of first. `who` did it.
func note(what: String, who: Player = null) -> void:
	if not _judging():
		return
	match what:
		"death": _spoiled("alive")
		"slip": _spoiled("hacks")
		"speaker": _spoiled("speakers")
		"battery": _spoiled("batteries")
		"collar": _did("collar")
		"bypass":
			_spoiled("bypass")
			if who and game.apart(who.global_position) < Game.FAR:
				var to := who.global_position - game.monster.global_position
				if Vector2(to.x, to.z).length() <= NEAR_IT: # it may be on the ceiling
					_did("flash")
	_tell()

## Host only: somebody's lidar is on the entity.
func scanned(beams: int) -> void:
	if _judging() and goals.contract.get("id") == "entity":
		_beams += clampi(beams, 0, 30) # a tenth of a second's worth, and some to spare

## Something that only happens on our own computer: one of TOLD. Called as often as you like.
func tell(what: String) -> void:
	if goals.is_empty() or _sent.has(what) or goals.challenge.get("id") != TOLD[what] or game.state != Game.State.PLAY:
		return
	_sent[what] = true
	_heard.rpc_id(1, what)

@rpc("any_peer", "call_local", "reliable")
func _heard(what: String) -> void:
	if _judging() and TOLD.has(what) and game.players.has(multiplayer.get_remote_sender_id()):
		_spoiled(TOLD[what])
		_tell()

func _judging() -> bool:
	return not goals.is_empty() and game.state == Game.State.PLAY and multiplayer.is_server()

func _did(id: String) -> void:
	if goals.contract.get("id") == id and contract == State.OPEN:
		now = how_many()
		contract = State.DONE

func _cannot(id: String) -> void:
	if goals.contract.get("id") == id and contract == State.OPEN:
		contract = State.FAILED

func _spoiled(id: String) -> void:
	if goals.challenge.get("id") == id and challenge == State.OPEN:
		challenge = State.FAILED

func _process(dt: float) -> void:
	if not _judging() or game.still():
		return
	if contract == State.OPEN and goals.contract.get("id") == "dock" and _somebody_watches():
		_watched += dt
	_wait -= dt
	if _wait <= 0.0:
		_wait = EVERY
		_look()

## Host only: how things stand.
func _look() -> void:
	var f := game.facility
	for p in game.living():
		if Crawlways.inside(p.global_position):
			_spoiled("tunnels")
		elif f.kind_at(f.cell_of(p.global_position)) == Facility.Kind.CONTAINMENT:
			_spoiled("chamber")
	if contract == State.OPEN and not goals.contract.is_empty():
		_judge(f)
	_tell()

func _judge(f: Facility) -> void:
	match goals.contract.id:
		"scan", "map":
			_read_dots(f)
			if goals.contract.id == "map": # as the map at the end counts it
				now = roundi(100.0 * _cells / maxi(1, f.cells.size()))
			elif _rays < 0:
				for place in places:
					now = maxi(now, int(100.0 * place.seen.size() / maxi(1, place.all.size())))
		"hack":
			now = f.panels.filter(func(p: Panel3D) -> bool: return p.dead and not p.smashed).size()
			if f.panels.any(func(p: Panel3D) -> bool: return p.smashed):
				_cannot("hack")
		"smash":
			now = f.panels.filter(func(p: Panel3D) -> bool: return p.smashed).size()
			if now + f.panels.filter(func(p: Panel3D) -> bool: return not p.dead and not p.lone).size() < how_many() or game.lifted() and now < how_many():
				_cannot("smash")
		"entity":
			now = mini(100, 100 * _beams / BEAMS_ON_IT)
		"dock":
			now = mini(WATCH, int(_watched))
		"offices":
			for p in game.living():
				if f.in_office(p.global_position):
					_offices[f.room_of[f.cell_of(p.global_position)]] = true
			now = _offices.size()
		"crawl":
			_follow(f.crawl)
		"collar", "flash": # neither does anything once the lockdown is off
			if game.lifted():
				_cannot(goals.contract.id)
	if contract == State.OPEN and now >= how_many():
		contract = State.DONE

## Who went down where, and who comes up somewhere else.
func _follow(ways: Crawlways) -> void:
	var people := game.living()
	for id: int in _under.keys():
		if not people.any(func(p: Player) -> bool: return p.peer_id == id):
			_under.erase(id) # drowned, caught or gone
	for p in people:
		var at := _hatch_by(ways, p.global_position)
		if p.crawling():
			if not _under.has(p.peer_id):
				_under[p.peer_id] = at
		elif _under.has(p.peer_id):
			if at >= 0 and _under[p.peer_id] >= 0 and at != _under[p.peer_id]:
				_did("crawl")
			_under.erase(p.peer_id)
	if ways.flooded() and _under.is_empty(): # nobody gets down there any more
		_cannot("crawl")

## The hatch that somebody has just come through, or -1.
func _hatch_by(ways: Crawlways, p: Vector3) -> int:
	var best := -1
	var d := 6.0
	for h in ways.hatches:
		var to := Vector2(h.global_position.x - p.x, h.global_position.z - p.z).length()
		if to < d:
			d = to
			best = h.index
	return best

## A lidar is docked, its dots are on the screen, and somebody is in the room.
func _somebody_watches() -> bool:
	var f := game.facility
	return game.living().any(func(p: Player) -> bool:
		return not p.crawling() and f.rangings.any(func(r: Ranging) -> bool:
			return game.docked(r.index) != 0 and r.shown > 0 and f.room_of.get(f.cell_of(p.global_position), -1) == f.room_of.get(f.cell_of(r.to_global(Ranging.STAND)), -2)))

# --- Telling the others ---

func _tell() -> void:
	var say := [contract, challenge, now]
	if say != _said:
		_said = say
		_told.rpc(contract, challenge, now)

@rpc("authority", "call_remote", "reliable")
func _told(job: int, rule: int, far: int) -> void:
	if goals.is_empty():
		return
	contract = clampi(job, 0, State.size() - 1) as State
	challenge = clampi(rule, 0, State.size() - 1) as State
	now = clampi(far, 0, 100)

## Host only, just before the run ends: everybody has to have seen the same.
func settle() -> void:
	if _judging():
		_look()

# --- How much of a room has been scanned ---

func _look_for_rooms(kind: int) -> void:
	var f := game.facility
	_rng.seed = 1
	for room in f.rooms:
		if room.kind != kind:
			continue
		var r := Rect2(room.rect)
		var box := AABB(Vector3(r.position.x, 0, r.position.y) * Facility.CELL, Vector3(r.size.x, 0, r.size.y) * Facility.CELL).grow(-0.14) # the doors stand on its edge
		box.position.y = -1.0
		box.size.y = 12.0
		var spots: Array[Vector3] = []
		for x in room.rect.size.x:
			for y in room.rect.size.y:
				spots.append(f.cell_pos(room.rect.position + Vector2i(x, y)) + Vector3.UP * 1.6)
		places.append({box = box, spots = spots, met = {}, all = {}, seen = {}})

static func patch(p: Vector3) -> Vector3i:
	return Vector3i(((p + SHIFT) / PATCH).floor())

func _physics_process(_dt: float) -> void:
	if places.is_empty() or _rays < 0:
		return
	var space := game.get_world_3d().direct_space_state
	for i in A_FRAME:
		if _rays < 0:
			return
		_cast(space)

## One more ray. Afterwards `all` holds the patches that are easy enough to hit, and _rays is below 0.
func _cast(space: PhysicsDirectSpaceState3D) -> void:
	var n := _rays
	_rays += 1
	for place in places:
		if n < place.spots.size() * RAYS:
			var from: Vector3 = place.spots[n / RAYS]
			if n % RAYS == 0 and not _room_to_stand(space, from):
				_rays += RAYS - 1
				return
			var p := _hit(space, from, _rng)
			if p != Vector3.INF and place.box.has_point(p):
				place.met[patch(p)] = place.met.get(patch(p), 0) + 1
			return
		n -= place.spots.size() * RAYS
	_rays = -1
	for place in places:
		for at: Vector3i in place.met:
			if place.met[at] >= MET:
				place.all[at] = true
		place.met = {}

func _room_to_stand(space: PhysicsDirectSpaceState3D, eyes: Vector3) -> bool:
	var q := PhysicsShapeQueryParameters3D.new()
	var body := CapsuleShape3D.new()
	body.radius = 0.35
	body.height = 1.5
	q.shape = body
	q.transform.origin = eyes * Vector3(1, 0, 1) + Vector3.UP * 0.9
	q.collision_mask = 1
	return space.intersect_shape(q, 1).is_empty()

## Where a beam of a lidar would leave a dot: see Lidar._fire.
func _hit(space: PhysicsDirectSpaceState3D, from: Vector3, rng: RandomNumberGenerator) -> Vector3:
	var up := rng.randf_range(-1.0, 1.0)
	var turn := rng.randf() * TAU
	var way := Vector3(cos(turn) * sqrt(1.0 - up * up), up, sin(turn) * sqrt(1.0 - up * up))
	var q := PhysicsRayQueryParameters3D.create(from, from + way * Tuning.LIDAR_RANGE, 17)
	var hit := space.intersect_ray(q)
	while hit and hit.collider.has_meta("stand_in"):
		q.exclude = q.exclude + [hit.rid]
		hit = space.intersect_ray(q)
	return Vector3.INF if hit.is_empty() or game.facility.swallowed(hit.position) else hit.position

## Everybody's dots since the last time, from the record that the map at the end is made of.
func _read_dots(f: Facility) -> void:
	if _rays >= 0 and not places.is_empty():
		return # not before we know what to look for
	var log := game.record
	for i in range(_read, log.points.size()):
		if log.kinds[i] != RunLog.WALL:
			continue
		var p := log.points[i]
		for place in places:
			if place.box.has_point(p) and place.all.has(patch(p)):
				place.seen[patch(p)] = true
		if places.is_empty():
			var c := f.cell_of(p)
			if f.room_of.has(c):
				_dots[c] = _dots.get(c, 0) + 1
				_cells += 1 if _dots[c] == Recap.ENOUGH else 0
	_read = log.points.size()
