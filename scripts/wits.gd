class_name Wits
extends RefCounted
## What the entity has learned to do besides hunting: seven tricks, for the harder
## buildings. Which of them it knows, and how well, is `tricks` in Levels. Each of them can
## be noticed, and there is something to do about each:
##   listen   it stops dead, goes silent and raises its head. Then it hears twice as far:
##            crank, sprint and bump into things later.
##   corners  hide from it in rooms, and in time it goes round their corners with its nose
##            to the floor. It is slow then, and its echo poor: slip out behind it.
##   lurk     after a failed hack it leaves with a growl, comes back in silence and hangs
##            over that panel. It rattles, and the radar shows it. Noise lures it off.
##   tracks   wet feet leave prints, and it sniffs its way along them, louder than it walks
##            and slower than you do. Dry floor and a shut blast door end the trail.
##   cut_off  it drops out of a chase and comes round the other way, to where you are going.
##            Its steps fade, and then it clicks, ahead of you. Turn back.
##   doors    with a blow at the frame it brings a blast door down behind it. There is
##            always another way round, and it can be cranked open.
##   feint    it gives up with a growl, but clicks once more as it goes, and comes back
##            in silence. Be somewhere else by then.
## All of this is on the host. Everybody else sees the state it is in, like always. None of
## it lets it find anybody it could not find otherwise, or without being heard first: that
## stays with Monster, see _fair and _tell there.

enum Plan { NONE, LURK_OFF, LURK_BACK, LURK, FEINT_OFF, FEINT_BACK }

var m: Monster
var plan := Plan.NONE
var plan_for := 0.0 ## seconds left for this part of it
var _to := Vector3.INF ## where that leads
var _spot := Vector3.INF ## where it means to come back to
var panel := -1 ## the one it bears a grudge about
var grudge := 0.0 ## seconds it remembers that
var lurks := 0 ## how often it has done that in this run
var hidden := 0 ## how often somebody has got away from it by hiding in a room
var nosing := false ## it is going round the corners of a room
var _nose_room := -1
var listen_wait := randf_range(Tuning.LISTEN_REST.x, Tuning.LISTEN_REST.y)
var track_wait := 0.0
var cut_wait := 0.0
var feint_wait := 0.0
var door_wait := 0.0
var shut: Array[BlastDoor] = [] ## the ones it has brought down
var _cell := Vector2i(-99, -99)
var _passed: BlastDoor ## it has just gone through this one
var _blow := -1.0 ## seconds until that comes down
var _prey_cell := Vector2i(-99, -99)
var _prey_was := Vector2i(-99, -99) ## and the one before that
var _think := 0.0
var _after: Player ## whose prints it is following
var _seen := 0 ## the number of the last of those
var _clicks := -1.0 ## seconds until it gives itself away

func _init(of: Monster) -> void:
	m = of

## How well it knows this one, 0 to 1. Nothing at all in the tutorials, in the quiet start,
## and once the way out is open.
func knows(trick: String) -> float:
	var g := m.game
	if g.tutorial or g.escaping or m.passive or m.hushed or m.docile > 0.0 or m.grace():
		return 0.0
	return g.rules.tricks.get(trick, 0.0)

func _rest(between: Vector2, trick: String) -> float:
	return randf_range(between.x, between.y) / maxf(0.1, knows(trick))

## Waiting for somebody without a sound, like a stalker.
func lurking() -> bool:
	return plan == Plan.LURK and m.state == Monster.S.HANG

func drop() -> void:
	plan = Plan.NONE
	_to = Vector3.INF

## Once a frame, before it decides anything.
func run(dt: float) -> void:
	listen_wait -= dt
	track_wait -= dt
	cut_wait -= dt
	feint_wait -= dt
	door_wait -= dt
	grudge -= dt
	plan_for -= dt
	_follow_plan()
	if m.state not in [Monster.S.WANDER, Monster.S.SNIFF] or nosing and m.fac.room_of.get(m.fac.cell_of(m.target), -1) != _nose_room:
		nosing = false
	if _clicks >= 0.0:
		_clicks -= dt
		if _clicks < 0.0:
			m.game.world_sound("click", m.mouth_pos(), 0.0, 26.0, 0.9)
	_mind_doors(dt)
	if m.state == Monster.S.CHASE and m.prey in m.game.living() and not Crawlways.inside(m.prey.global_position):
		var c := m.fac.cell_of(m.prey.global_position)
		if c != _prey_cell:
			_prey_was = _prey_cell
			_prey_cell = c
	_think -= dt
	if _think <= 0.0:
		_think = 0.25
		_look_for_prints()

# --- Plans in several parts ---

## Whatever else comes up, a noise above all, ends them.
func _follow_plan() -> void:
	if plan == Plan.NONE:
		return
	var fits := false
	match plan:
		Plan.LURK_OFF, Plan.FEINT_OFF:
			fits = m.state == Monster.S.WANDER and m.target.is_equal_approx(_to)
		Plan.LURK_BACK, Plan.FEINT_BACK:
			fits = m.state == Monster.S.STALK
		Plan.LURK:
			fits = m.state == Monster.S.HANG
	if knows("lurk") + knows("feint") <= 0.0 or m.leaving > 0.0:
		fits = false
	if fits and plan in [Plan.LURK_OFF, Plan.LURK_BACK, Plan.LURK] and (m.fac.panels[panel].dead or m.game.panels_left <= 1):
		fits = false
		if plan != Plan.LURK_OFF:
			m.state = Monster.S.WANDER
			m._new_wander()
	if not fits:
		drop()
	elif plan_for <= 0.0 and plan in [Plan.LURK_OFF, Plan.FEINT_OFF]:
		_turn_back()

func _leave_for(what: Plan, spot: Vector3) -> bool:
	var away := _out_of_earshot(spot)
	if away == Vector3.INF:
		return false
	plan = what
	_spot = spot
	_to = away
	m.sweep.clear()
	m.trail.clear()
	m.state = Monster.S.WANDER
	m.plan = Monster.S.WANDER
	m.target = away
	m.trot = true
	plan_for = Tuning.PLAN_OFF
	m.game.world_sound("growl", m.mouth_pos(), 0.0, 32.0, 0.8)
	return true

## Some way off by corridor, and not where anybody is.
func _out_of_earshot(from: Vector3) -> Vector3:
	var f := m.fac
	var best := Vector3.INF
	var worth := 0.0
	for i in 24:
		var p := f.cell_pos(f.random_cell_near(f.cell_of(from), 8))
		var d := f.path_distance(from, p)
		if d < Tuning.PLAN_AWAY.x or d > Tuning.PLAN_AWAY.y or f.path_distance(m.global_position, p) > Tuning.PLAN_AWAY.y + 8.0:
			continue
		var by := m._people_by(p)
		if by > worth:
			worth = by
			best = p
	return best

## It is at the far end of its plan. True if there is one.
func arrived() -> bool:
	match plan:
		Plan.LURK_OFF, Plan.FEINT_OFF:
			_turn_back()
			return true
		Plan.LURK_BACK:
			_hang_there()
			return true
	return false

func _turn_back() -> void:
	plan = Plan.LURK_BACK if plan == Plan.LURK_OFF else Plan.FEINT_BACK
	m._told.clear() # from here on it is silent, and has to give itself away again
	m.state = Monster.S.STALK
	m.target = _spot
	m.timer = Tuning.STALK_TIME
	m.stalk_rest = maxf(m.stalk_rest, m.timer + 20.0)

# --- At a panel ---

## Somebody has just failed to open this one.
func hack_failed(index: int) -> void:
	if knows("lurk") > 0.0 and lurks < (1 if knows("lurk") < 1.0 else Tuning.LURKS) and m.game.panels_left > 1 and m.fac.has_ceiling(m.fac.cell_of(m.fac.panels[index].global_position)):
		panel = index
		grudge = Tuning.LURK_GRUDGE

## It has looked about and found nobody. True if it has something in mind.
func search_over() -> bool:
	if grudge <= 0.0 or panel < 0 or plan != Plan.NONE or knows("lurk") <= 0.0 or m.leaving > 0.0:
		return false
	var at := m.fac.cell_pos(m.fac.cell_of(m.fac.panels[panel].global_position))
	if m.fac.panels[panel].dead or m.fac.path_distance(m.global_position, at) > Tuning.LURK_NEAR:
		return false
	grudge = 0.0
	if not _leave_for(Plan.LURK_OFF, at):
		return false
	lurks += 1
	return true

func _hang_there() -> void:
	plan = Plan.LURK
	m.state = Monster.S.HANG
	m.timer = Tuning.LURK_TIME * lerpf(0.6, 1.0, knows("lurk"))
	m.surface = 1
	m.surface_time = 99.0

# --- Giving up, or not ---

## It has lost somebody. True if it only makes them believe so.
func feint() -> bool:
	var sharp := knows("feint")
	if sharp <= 0.0 or feint_wait > 0.0 or plan != Plan.NONE or m.leaving > 0.0 or Crawlways.inside(m.last_seen) or m.threat() < Tuning.THREAT_TRICKS or randf() > lerpf(0.3, 0.7, sharp):
		return false
	var f := m.fac
	if not _leave_for(Plan.FEINT_OFF, f.cell_pos(f.random_cell_near(f.cell_of(m.last_seen), 1))):
		return false
	feint_wait = _rest(Tuning.FEINT_REST, "feint")
	m.aggression = minf(m.aggression, 0.5)
	_clicks = 1.1 # really giving up, it does not
	return true

# --- Corners ---

## It has lost them. Did they hide from it, in a room?
func lost(p: Player) -> void:
	if p and knows("corners") > 0.0 and p in m.game.living() and (p.crouching or p.holding) and _room_near(p.global_position) >= 0:
		hidden += 1

func wise_to_hiding() -> bool:
	return knows("corners") > 0.0 and hidden >= (Tuning.CORNERS_AFTER if knows("corners") < 1.0 else 1)

func _room_near(p: Vector3) -> int:
	if Crawlways.inside(p):
		return -1
	var i: int = m.fac.room_of.get(m.fac.cell_of(p), -1)
	return i if i >= 0 and not m.fac.is_catwalk(m.fac.rooms[i].kind) and not m.fac.dead_air(p) else -1

## Instead of looking about at random: from one corner of that room to the next.
func go_round(near: Vector3) -> bool:
	if not wise_to_hiding() or plan != Plan.NONE or m.game.escaping:
		return false
	var room := _room_near(near)
	if room < 0:
		return false
	var f := m.fac
	var corners: Array = f.cells.filter(func(c: Vector2i) -> bool: return f.room_of[c] == room and f.ways(c).size() <= 2)
	if corners.size() < 2:
		corners = f.cells.filter(func(c: Vector2i) -> bool: return f.room_of[c] == room)
	# The far ones first, or it would stand in the only door. Taken from the back
	corners.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return f.path_distance(m.global_position, f.cell_pos(a)) < f.path_distance(m.global_position, f.cell_pos(b)))
	m.sweep.assign(corners.slice(-Tuning.CORNERS))
	m.trail.clear()
	m.state = Monster.S.WANDER
	m.plan = Monster.S.SEARCH
	m.target = f.cell_pos(m.sweep.pop_back())
	m.trot = false
	m._nosed = false
	nosing = true
	_nose_room = room
	return true

## Is it sniffing right where they are? Holding your breath is no use then.
func noses(p: Player) -> bool:
	return nosing and m.state == Monster.S.SNIFF and m.global_position.distance_to(p.global_position) < Tuning.CORNERS_NOSE

# --- Listening ---

func may_listen() -> bool:
	var c := m.fac.cell_of(m.global_position)
	return listen_wait <= 0.0 and knows("listen") > 0.0 and plan == Plan.NONE and m.fac.room_of.get(c, -1) < 0 and not m.fac.tunnels.has(c) and m.body.up < 0.05

func listen() -> void:
	listen_wait = _rest(Tuning.LISTEN_REST, "listen")
	m.state = Monster.S.LISTEN
	m.timer = Tuning.LISTEN_TIME
	m.game.world_sound("poise", m.mouth_pos(), -5.0, 20.0, 1.25)

## How much further it hears. Not at once: there is a moment to stop what you are doing.
func ears() -> float:
	return Tuning.LISTEN_KEEN if m.state == Monster.S.LISTEN and m.timer < Tuning.LISTEN_TIME - Tuning.LISTEN_HUSH else 1.0

# --- Wet feet ---

func _look_for_prints() -> void:
	if track_wait > 0.0 or knows("tracks") <= 0.0 or m.game.tracks == null or m.state not in [Monster.S.WANDER, Monster.S.SEARCH, Monster.S.SNIFF] or nosing or plan != Plan.NONE or m.burrow.on() or m.leap >= 0.0 or m.tired > 0.0 or m.leaving > 0.0:
		return
	var found := m.game.tracks.near(m.global_position, Tuning.TRACK_FIND)
	if found.is_empty() or not m.fac.route(m.global_position, found.at).size() in [1, 2]:
		return
	_after = found.who
	_seen = found.n
	m.state = Monster.S.TRACK
	m.timer = Tuning.TRACK_LONGEST

## From one print to the next, for as long as there are any.
func follow(dt: float) -> void:
	var next: Dictionary = m.game.tracks.after(_after, _seen) if m.game.tracks and is_instance_valid(_after) else {}
	if next.is_empty() or next.at.distance_to(m.global_position) > Facility.CELL * 2 or m.timer <= 0.0:
		_end_trail()
		return
	if m._walk_to(next.at, lerpf(Tuning.TRACK_SPEED.x, Tuning.TRACK_SPEED.y, knows("tracks")), dt):
		if m.global_position.distance_to(next.at) > 0.6: # something has come down across it
			_end_trail()
			return
		_seen = next.n
	elif m.global_position.distance_to(next.at) < 0.5:
		_seen = next.n

func _end_trail() -> void:
	track_wait = _rest(Tuning.TRACK_REST, "tracks")
	_after = null
	m._start_search()

# --- Round the other way ---

var _round: Array[Vector2i] = []

## In a chase, with its prey out of its echo: is there a way round to where they are going?
func cut_off() -> bool:
	if cut_wait > 0.0 or knows("cut_off") <= 0.0 or m.unseen < 0.25 or m.chasing < 2.0 or m.threat() < Tuning.THREAT_TRICKS or m.prey not in m.game.living() or Crawlways.inside(m.prey.global_position):
		return false
	cut_wait = 0.5
	var f := m.fac
	var me := f.cell_of(m.global_position)
	var c := f.cell_of(m.prey.global_position)
	if c == me or c != _prey_cell or not f.is_open(_prey_was, c):
		return false
	var spot := _ahead_of(_prey_was, c)
	if spot == c or spot == me:
		return false
	var way := _avoiding(me, spot, c)
	if way.size() < 4 or (way.size() - 1) * Facility.CELL > Tuning.CUT_LONGEST or way.has(Vector2(_prey_was)) and way.size() < 5:
		return false
	# They must be able to turn round: back to where it was, and on from there
	if _avoiding(c, me, spot).is_empty():
		return false
	_round.clear()
	for at in way.slice(1):
		_round.append(Vector2i(at))
	cut_wait = _rest(Tuning.CUT_REST, "cut_off")
	m._told.erase(m.prey) # its steps fade: they have to hear it anew
	m.state = Monster.S.FLANK
	m.timer = Tuning.CUT_TIME
	return true

## Where somebody going this way gets to next: the next fork, or a few cells on.
func _ahead_of(was: Vector2i, c: Vector2i) -> Vector2i:
	var f := m.fac
	var from := was
	var at := c
	for i in Tuning.CUT_AHEAD:
		var on := f.ways(at).filter(func(n: Vector2i) -> bool: return n != from and f.blast_door_at(at, n) == null)
		if on.is_empty():
			return c # a dead end: leave them their way out
		var straight := at + (at - from)
		var next: Vector2i = straight if straight in on else on[0]
		from = at
		at = next
		if i > 0 and f.ways(at).size() > 2:
			break
	return at

## The way from one cell to another that does not go through a third.
func _avoiding(from: Vector2i, to: Vector2i, not_by: Vector2i) -> PackedVector2Array:
	var f := m.fac
	var id := f.cid(not_by)
	if not f.astar_open.has_point(f.cid(from)) or not f.astar_open.has_point(f.cid(to)) or not f.astar_open.has_point(id) or from == not_by or to == not_by:
		return PackedVector2Array()
	f.astar_open.set_point_disabled(id, true)
	var out := f.astar_open.get_point_path(f.cid(from), f.cid(to))
	f.astar_open.set_point_disabled(id, false)
	return out

func flank(dt: float) -> void:
	if _round.is_empty() or m.timer <= 0.0:
		_from_ahead()
		return
	if m._walk_to(m.fac.cell_pos(_round[0]), m.chase_speed() * Tuning.CUT_SPEED, dt):
		if m.fac.cell_of(m.global_position) != _round[0]: # a door has come down
			_from_ahead()
		else:
			_round.pop_front()

## It is where it wanted to be, and comes back along the way they are on.
func _from_ahead() -> void:
	_round.clear()
	_clicks = 0.0
	m._tell_wait = 0.0
	m.state = Monster.S.INVESTIGATE
	m.target = m.fac.cell_pos(_prey_cell) if m.fac.room_of.has(_prey_cell) else m.global_position

# --- Blast doors ---

func _mind_doors(dt: float) -> void:
	var f := m.fac
	if _blow >= 0.0:
		_blow -= dt
		if _blow < 0.0 and _passed:
			if safe_to_shut(_passed) and m.game.move_door(_passed.index, true):
				shut.append(_passed)
				door_wait = _rest(Tuning.SLAM_REST, "doors")
			_passed = null
	if m.burrow.on():
		_passed = null
		return
	var c := f.cell_of(m.global_position)
	if c != _cell:
		if _blow < 0.0:
			_passed = null
			if f.is_open(_cell, c):
				for d in f.blast_doors:
					if _cell in d.cells and c in d.cells:
						_passed = d
		_cell = c
	if _passed == null or _blow >= 0.0 or door_wait > 0.0 or m.state not in [Monster.S.CHASE, Monster.S.FLANK] or m.warning > 0.0 or m.leap >= 0.0 or knows("doors") <= 0.0 or m.threat() < Tuning.THREAT_TRICKS:
		return
	if Vector2(m.global_position.x - _passed.global_position.x, m.global_position.z - _passed.global_position.z).length() < 1.5:
		return
	if not safe_to_shut(_passed):
		_passed = null
		return
	m.game.world_sound("door_hit", _passed.global_position, 3.0, 45.0, 0.75)
	_blow = Tuning.SLAM_AFTER

## Never the only way: with this one down, both of its sides are still joined, so whatever
## could be reached before can be reached now. And never many of them at a time.
func safe_to_shut(d: BlastDoor) -> bool:
	shut = shut.filter(func(o: BlastDoor) -> bool: return o.closed)
	if d.airlock >= 0 or d.broken or d.closed or d.settle > 0.0 or shut.size() >= (1 if knows("doors") < 1.0 else Tuning.SLAMS):
		return false
	var f := m.fac
	var a := f.cid(d.cells[0])
	var b := f.cid(d.cells[1])
	if not f.astar_open.are_points_connected(a, b):
		return false
	f.astar_open.disconnect_points(a, b)
	var round := f.astar_open.get_point_path(a, b).size()
	f.astar_open.connect_points(a, b)
	return round > 0 and round <= Tuning.SLAM_ROUND
