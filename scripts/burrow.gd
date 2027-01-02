class_name Burrow
extends RefCounted
## The entity in the maintenance tunnels: when it takes them, how it goes through a
## hatch, what it does down there, and what that sounds like. Monster asks this first
## wherever it is about to walk somewhere, and hands over for as long as on() is true.
##
## Its place in the building is either at the hatch or at the foot of the ladder, never
## in the nine metres between. What it looks like in there follows from `stage` and `t`
## alone, so every computer draws it by itself.
##
## Down there global_position is the front of it, and the rest trails behind along the
## way it came: see lie().

enum { ABOVE, ## not here: in the building, like always
	TEARING, ## at a lid, getting it open
	DOWN, ## head first through it
	INSIDE,
	POUNDING, ## up the shaft and at the lid, from below
	UP } ## out of it

const LONG := 1.7 ## metres of it, from its hips to its face
const AXIS := 0.42 ## and how high the middle of that is above what it lies on
const CLIMB := 0.5 ## seconds from the ladder's foot to the lid
const BLOWS: Array[float] = [0.1, 0.55, 1.0] ## when it hits the lid

var m: Monster
var ways: Crawlways ## null on the first tutorial map, and then none of this ever happens
var stage := ABOVE
var t := 0.0 ## seconds into that
# On the host
var rest := 0.0 ## seconds until it may take them on a whim
var since := 0.0 ## seconds since it was last in there
var hunt_rest := 0.0 ## seconds until it will come in after somebody
var touring := false ## it means to go through them for its own sake
var at := -1 ## the hatch it is going through
var out := -1 ## and the one it means to leave by
var speed := 0.0
var way := Vector3.ZERO ## the way it is going along the bore
var _out_for := Vector3.INF
var _for := Vector3.INF ## where the last answer of detour() was about
var _going := false
var _think := 0.0
var _listen := 0.0
# On every computer
var lie_at := Transform3D()
var _nose := PackedVector3Array() ## where its face has been, the latest last
var _from := Vector3.ZERO ## where its face was when this stage began
var _up := Vector3.UP
var _ahead := Vector3.ZERO
var _blown := 0
var _bang := 0.0
var _rush_loop: AudioStreamPlayer3D
var _roar := 0.0

func _init(of: Monster) -> void:
	m = of
	ways = of.fac.crawl
	rest = randf_range(Tuning.CRAWL_FIRST.x, Tuning.CRAWL_FIRST.y) / often()
	if ways:
		ways.beast = self

## How much more often than elsewhere it takes them in this building.
func often() -> float:
	return m.game.rules.burrows

## Its speed along the bore: see `crawl` in Levels. After somebody in there it is no
## faster than anywhere else, or there would be no getting away.
func top_speed(hunting := false) -> float:
	return Tuning.ENTITY_CRAWL * ways.drag() * (1.0 if hunting else m.game.rules.crawl)

var _apart: Array[PackedFloat32Array] = [] ## metres from ladder to ladder; they never move

func _between_ladders(i: int, j: int) -> float:
	if _apart.is_empty():
		for a in ways.ladders:
			var row := PackedFloat32Array()
			for b in ways.ladders:
				row.append(ways.distance(a.global_position, b.global_position))
			_apart.append(row)
	return _apart[i][j]

func on() -> bool:
	return stage != ABOVE

## It is in this hatch, or at it: nobody else gets through there. On every computer.
func fills(h: CrawlHatch) -> bool:
	return stage not in [ABOVE, INSIDE] and h.global_position.distance_to(_lid() + Vector3.UP * h.global_position.y) < 1.0

# --- Distances ---

## Metres of corridor, or INF if there is no way at all.
func _walk(a: Vector3, b: Vector3) -> float:
	var n := m.fac.path_cells(a, b).size()
	return INF if n == 0 else (n - 1) * Facility.CELL

## Metres to go between two places, each of them up in the building or down here.
func between(a: Vector3, b: Vector3) -> float:
	var a_in := Crawlways.inside(a)
	var b_in := Crawlways.inside(b)
	if ways == null or not a_in and not b_in:
		return m.fac.path_distance(a, b)
	if a_in and b_in:
		return ways.distance(a, b)
	var high := b if a_in else a
	var low := a if a_in else b
	var best := INF
	for i in ways.hatches.size():
		best = minf(best, _walk(high, ways.hatches[i].global_position) + ways.distance(ways.ladders[i].global_position, low))
	return best

## Where somebody in the tunnels would come out, or simply where they are.
func ground(p: Vector3) -> Vector3:
	if not Crawlways.inside(p):
		return p
	var l := ways.nearest(p) if ways else null
	return ways.hatches[l.index].global_position if l else p * Vector3(1, 0, 1)

## Metres to a noise, as it seems to it, to compare with how far it hears. The bore
## carries; the floor lets hardly anything through.
func hears_at(p: Vector3) -> float:
	var me := m.global_position
	if not Crawlways.inside(me) and not Crawlways.inside(p):
		return me.distance_to(p)
	if ways == null:
		return INF
	if Crawlways.inside(me) and Crawlways.inside(p):
		return ways.distance(me, p) / (Tuning.CRAWL_CARRY * (Tuning.CRAWL_DULLED if speed > 2.0 else 1.0))
	var high := p if Crawlways.inside(me) else me
	var low := me if Crawlways.inside(me) else p
	var best := Vector2(high.x - low.x, high.z - low.z).length() / Tuning.CRAWL_MUFFLED
	for i in ways.hatches.size():
		best = minf(best, high.distance_to(ways.hatches[i].global_position) + ways.distance(ways.ladders[i].global_position, low) / Tuning.CRAWL_CARRY)
	return best / (Tuning.CRAWL_DULLED if Crawlways.inside(me) else 1.0)

## The same place, in the middle of the bore: not in a recess of it.
func _flat(p: Vector3) -> Vector3:
	var c := Vector2i(floori(p.x / Facility.CELL), floori(p.z / Facility.CELL))
	if not ways.bore.has(c):
		var l := ways.nearest(m.global_position)
		return l.global_position if l else Crawlways.foot(c)
	var mid := Crawlways.foot(c)
	var off := p - mid
	var x: float = off.x if ways.bore[c].has(Vector2i(signi(roundi(signf(off.x))), 0)) else 0.0
	var z: float = off.z if ways.bore[c].has(Vector2i(0, signi(roundi(signf(off.z))))) else 0.0
	return mid + (Vector3(x, 0, 0) if absf(x) >= absf(z) else Vector3(0, 0, z))

# --- Whether to go in ---

## Seconds until they are full.
func _dry_for() -> float:
	if ways.flooded():
		return 0.0
	return (1.0 - ways.level) * Tuning.CRAWL_FILL if m.game.raining else INF

func _allowed(into: bool) -> bool:
	if ways == null or ways.hatches.size() < 2 or ways.flooded() or m.passive or m.grace() or m.game.tutorial or m.hushed or m.docile > 0.0:
		return false
	if m.state in [Monster.S.STALK, Monster.S.DRAG]: # it has to be silent, or is busy
		return false
	if into:
		return true
	if touring and m.state == Monster.S.WANDER:
		return true
	# On its rounds only now and then. With a purpose, more often
	return rest <= 0.0 if m.state in [Monster.S.WANDER, Monster.S.SEARCH] else since > Tuning.CRAWL_AGAIN / often() and m.state != Monster.S.CHASE

## Monster is about to go somewhere. If there is a much quicker way through here, or if
## that is where it has to be, this does the walking and returns true.
func detour(p: Vector3, pace: float, dt: float) -> bool:
	if ways == null or on() or m.leap >= 0.0:
		return false
	_think -= dt
	if p.distance_to(_for) > 3.0 or _think <= 0.0:
		_for = p
		_think = 1.5
		_going = _choose(p, pace)
	if not _going:
		return false
	var lid := ways.hatches[at].global_position
	var off := m.global_position.distance_to(lid)
	if off < 6.0 and m.surface != 0:
		m._to_floor()
	if off < 1.0:
		if m.surface == 0 and absf(wrapf(m.body.climb, -PI, PI)) < 0.05 and m.body.up < 0.05:
			begin(TEARING)
		return true
	if m._walk_to(lid, pace, dt): # a blast door has come down in between
		_going = false
		_think = 8.0
		touring = false
	return _going

## Picks the hatch to go in by. False if it is better off walking.
func _choose(p: Vector3, pace: float) -> bool:
	var into := Crawlways.inside(p)
	if not _allowed(into):
		return false
	var me := m.global_position
	var above := INF if into else _walk(me, p) / pace
	if above < Tuning.CRAWL_WORTH / sqrt(often()):
		return false
	var rush := top_speed(into)
	var best := INF
	var in_there := 0.0
	var on_from := PackedFloat32Array() # from each hatch to where it is going
	if not into:
		for h in ways.hatches:
			on_from.append(_walk(h.global_position, p) / pace)
	for i in ways.hatches.size():
		var to := _walk(me, ways.hatches[i].global_position) / pace
		if into:
			var all := to + ways.distance(ways.ladders[i].global_position, p) / rush
			if all < best:
				best = all
				at = i
				in_there = all
			continue
		for j in ways.hatches.size():
			if i == j:
				continue
			var under := Tuning.ENTITY_KNOCK * 2.0 + Tuning.ENTITY_CRAWL_TIME * 2.0 + CLIMB + _between_ladders(i, j) / rush
			var all := to + under + on_from[j]
			if all < best:
				best = all
				at = i
				in_there = to + under
	if best == INF or in_there + Tuning.CRAWL_MARGIN > _dry_for():
		return false
	if touring: # for the sake of it; where it is at home down there, even at a loss
		return best < above * 1.3 + 4.0 * (often() - 1.0)
	return into or best < above * minf(0.95, Tuning.CRAWL_GAIN + 0.1 * (often() - 1.0))

## On its rounds: now and then it makes for the other side of the building this way.
func tour() -> bool:
	if rest > 0.0 or not _allowed(true) or m.rage > 0.0 or m.tired > 0.0:
		return false
	var far := 0.0
	var to := Vector3.INF
	for h in ways.hatches:
		var d := _walk(m.global_position, h.global_position)
		if d < INF and d * randf_range(0.6, 1.0) > far:
			far = d * randf_range(0.6, 1.0)
			to = h.global_position
	if far < (24.0 if often() <= 1.0 else 16.0):
		return false
	m.target = m.fac.cell_pos(m.fac.random_cell_near(m.fac.cell_of(to), 2))
	if m.game.rules.rounds: # its rounds go on over there, at the nearest panel that is still up
		var best := 60.0
		for p in m.fac.panels:
			var d := _walk(to, p.global_position)
			if not p.dead and d < best:
				best = d
				m.target = m.fac.cell_pos(m.fac.cell_of(p.global_position))
				m._at_panel = true
	touring = true
	_think = 0.0
	return true

## A noise, or somebody it has lost down a hatch: where it should go about that. It may
## come in after them. Or it goes and listens at the hatch nearest to them.
func noted(p: Vector3, sure := false) -> Vector3:
	if not Crawlways.inside(p) or ways == null:
		return p
	if on() and stage != UP or m.state == Monster.S.INVESTIGATE and Crawlways.inside(m.target):
		return _flat(p)
	if hunt_rest <= 0.0 and _allowed(true) and _dry_for() > Tuning.CRAWL_MARGIN * 2.0:
		if sure or randf() < m._now(Tuning.CRAWL_HUNT):
			return _flat(p)
		hunt_rest = 8.0 # it has decided not to, for now
	return ground(p)

# --- Going through, and along ---

## Everybody, as it goes from one thing to the next.
func begin(s: int) -> void:
	var was := stage
	stage = s
	t = 0.0
	_blown = 0
	if was == ABOVE:
		var ahead := -m.global_basis.z * LONG / 2
		_nose = [m.global_position - ahead + Vector3.UP * AXIS, m.global_position + ahead + Vector3.UP * AXIS]
		_up = Vector3.UP
	_from = _nose[-1] if not _nose.is_empty() else m.global_position + Vector3.UP * AXIS

## Something other than this has moved it, or a test has: make sense of where it is.
func settle() -> void:
	var low := Crawlways.inside(m.global_position)
	if low and ways == null:
		return
	if low and stage in [ABOVE, TEARING, UP]:
		begin(INSIDE)
		out = -1
	elif not low and stage in [INSIDE, POUNDING] or stage == DOWN and low != (t >= Tuning.ENTITY_CRAWL_TIME / 2):
		stage = ABOVE
		touring = false

## Host only, once a frame while on(), whatever state it is in.
func run(dt: float) -> void:
	if m.hushed:
		return # limp, wherever it is, and not a sound
	t += dt
	since = 0.0
	var out_cold := m.state == Monster.S.STUN
	match stage:
		TEARING:
			if out_cold or m.docile > 0.0:
				stage = ABOVE # it never got the lid off
				return
			var to := ways.hatches[at].global_position - m.global_position
			if to.length() > 0.3:
				m.rotation.y = lerp_angle(m.rotation.y, atan2(-to.x, -to.z), minf(1.0, dt * 8.0))
			if t >= Tuning.ENTITY_KNOCK:
				begin(DOWN)
		DOWN:
			if t >= Tuning.ENTITY_CRAWL_TIME / 2 and not Crawlways.inside(m.global_position):
				m.global_position = ways.ladders[at].global_position
			if t >= Tuning.ENTITY_CRAWL_TIME:
				begin(INSIDE)
				speed = 2.0
				way = Vector3.ZERO
				out = -1
		INSIDE:
			if not out_cold:
				_along(dt)
			else:
				speed = 0.0
		POUNDING:
			if t >= CLIMB + Tuning.ENTITY_KNOCK:
				var lid := ways.hatches[at].global_position
				m.global_position = lid
				m.rotation.y = _facing(lid)
				begin(UP)
		UP:
			if t >= Tuning.ENTITY_CRAWL_TIME:
				m.global_position -= m.global_basis.z * LONG / 2
				stage = ABOVE
				touring = false
				rest = randf_range(Tuning.CRAWL_REST.x, Tuning.CRAWL_REST.y) / often()
				hunt_rest = maxf(hunt_rest, Tuning.CRAWL_HUNT_REST * randf_range(0.7, 1.3))
				_going = false
				_think = 0.0
				m.chasing = 0.0

## The way it will go on from a hatch: always along the hallway.
func _facing(from: Vector3) -> float:
	var goal := _goal()
	var path := m.fac.route(from, goal) if not Crawlways.inside(goal) else PackedVector2Array()
	var next := Vector2i(path[1]) if path.size() > 1 else Vector2i(-1, -1)
	if next.x < 0:
		var c := m.fac.cell_of(from)
		for n in m.fac.ways(c):
			next = n
			if n.x == c.x or n.y == c.y:
				break
	var to := m.fac.cell_pos(next) - from
	return atan2(-to.x, -to.z)

## Where its business is.
func _goal() -> Vector3:
	if m.state == Monster.S.LURED and m.speaker:
		return m.speaker.global_position
	return m.target

## No time to lose: the water, or the cold.
func _must_leave() -> bool:
	if m.docile > 0.0 or ways.flooded():
		return true
	var l := ways.nearest(m.global_position)
	return m.game.raining and l != null and ways.distance(m.global_position, l.global_position) / top_speed() + 10.0 > _dry_for()

func _along(dt: float) -> void:
	if not ways.bore.has(Vector2i(floori(m.global_position.x / Facility.CELL), floori(m.global_position.z / Facility.CELL))):
		_back_in()
	var leaving := _must_leave()
	var goal := Vector3.INF
	if m.state == Monster.S.CHASE and not leaving:
		goal = _hunt(dt)
		if goal == Vector3.INF:
			return
	elif leaving:
		out = ways.nearest(m.global_position).index
		goal = ways.ladders[out].global_position
		if m.state == Monster.S.CHASE and m.prey and Crawlways.inside(m.prey.global_position):
			_hunt(dt) # it still takes whoever is in its way
			if m.warning > 0.0:
				return
	else:
		if m.warning > 0.0 and m.game.escaping: # letting somebody know
			speed = 0.0
			return
		if Crawlways.inside(_goal()):
			goal = _flat(_goal())
		else:
			if out < 0 or _goal().distance_to(_out_for) > 6.0:
				_choose_out()
			goal = ways.ladders[out].global_position
	# Anybody it has not been heard by for long enough is not run over
	for p: Player in m._quarry():
		if Crawlways.inside(p.global_position) and p.global_position.distance_to(m.global_position) < 1.6 and not ways.in_niche(p.global_position) and not m._fair(p):
			speed = 0.0
			return
	var top := top_speed(Crawlways.inside(goal) and Crawlways.inside(_goal()) or _anybody_below())
	if m.docile > 0.0:
		top = Tuning.DOCILE_SPEED * 2.0
	var left := ways.distance(m.global_position, goal)
	top = minf(top, 2.0 + sqrt(2.0 * 14.0 * left) * (0.6 if m.state != Monster.S.CHASE else 2.0))
	var bend := _to_bend(goal)
	if bend < 1.6:
		top = minf(top, Tuning.ENTITY_CRAWL * 0.6)
	speed = top if speed > top else move_toward(speed, top, dt * Tuning.ENTITY_CRAWL_GAIN * m.game.rules.crawl)
	if not _go(goal, speed * dt):
		return
	if Crawlways.inside(_goal()) and not leaving and m.state != Monster.S.CHASE:
		_run_on() # nobody here, as far as it can tell: on, and out by another way
	elif out >= 0 and (leaving or m.state != Monster.S.CHASE):
		at = out
		begin(POUNDING)
		speed = 0.0

func _anybody_below() -> bool:
	return m._quarry().any(func(p: Player) -> bool: return Crawlways.inside(p.global_position))

## After somebody down here. Where to, or INF if it stays where it is for the moment.
func _hunt(dt: float) -> Vector3:
	m.calm_for = 0.0
	m.unseen += dt
	var there := m.prey in m.game.living()
	if m.warning > 0.0:
		speed = 0.0
		if there and Crawlways.inside(m.prey.global_position):
			m.last_seen = m.prey.global_position
		return Vector3.INF
	m.chasing += dt
	if there and m.unseen < 0.8:
		m.last_seen = m.prey.global_position
	if not Crawlways.inside(m.last_seen): # up a ladder: after them, but the lid takes a while
		m.state = Monster.S.INVESTIGATE
		m.target = m.last_seen
		out = -1
		return Vector3.INF
	if m.unseen > 1.2 or m.unseen > 0.3 and ways.distance(m.global_position, _flat(m.last_seen)) < 0.3:
		m.state = Monster.S.INVESTIGATE
		m.target = m.last_seen
		_run_on()
		return Vector3.INF
	return _flat(m.last_seen)

func _choose_out() -> void:
	_out_for = _goal()
	var best := INF
	out = 0
	for i in ways.ladders.size():
		var d := ways.distance(m.global_position, ways.ladders[i].global_position) / top_speed() + _walk(ways.hatches[i].global_position, _out_for) / 3.0
		if d < best:
			best = d
			out = i

## It does not stop and turn round in there: on the way it was going, to a ladder.
func _run_on() -> void:
	var best := INF
	out = 0
	for i in ways.ladders.size():
		var path := ways.path(m.global_position, ways.ladders[i].global_position)
		var d := ways.distance(m.global_position, ways.ladders[i].global_position) * randf_range(0.7, 1.3)
		if path.size() > 2:
			d += 200.0 if (path[1] - path[0]).normalized().dot(way) < -0.5 else 0.0
		if d < best:
			best = d
			out = i
	m.target = ways.hatches[out].global_position
	_out_for = m.target

## Metres to the next corner it has to take.
func _to_bend(goal: Vector3) -> float:
	var path := ways.path(m.global_position, goal)
	for i in range(1, path.size() - 1):
		if (path[i] - path[i - 1]).normalized().dot((path[i + 1] - path[i]).normalized()) < 0.5 and path[i + 1].distance_to(path[i]) > 0.1:
			return m.global_position.distance_to(path[i])
	return INF

## The next point to make for: along the middle of the bore, and round a corner in the
## middle of its cell.
func _next(goal: Vector3) -> Vector3:
	var here := m.global_position
	var path := ways.path(here, goal)
	if path.size() < 2:
		return goal
	var off := here - path[0]
	if path.size() == 2:
		var on := goal - path[0]
		return path[0] if absf(off.x) > 0.02 and absf(on.z) > 0.02 or absf(off.z) > 0.02 and absf(on.x) > 0.02 else goal
	var along := (path[1] - path[0]).normalized()
	if off.slide(along).length() > 0.02:
		return path[0]
	return goal if path.size() == 3 and (goal - here).slide(along).length() < 0.02 else path[1]

## So far along the way there. True once it has arrived.
func _go(goal: Vector3, step: float) -> bool:
	for i in 8:
		var to := _next(goal)
		var off := to - m.global_position
		var far := off.length()
		if far > 0.01:
			way = off / far
		if far > step:
			m.global_position += way * step
			m.rotation.y = atan2(-way.x, -way.z)
			return false
		m.global_position = to
		step -= far
		if to.is_equal_approx(goal):
			return true
	return false

## Somewhere under the building but not in the bore: put it where there is one.
func _back_in() -> void:
	var best := INF
	var to := m.global_position
	for c: Vector2i in ways.bore:
		var d := Crawlways.foot(c).distance_squared_to(m.global_position)
		if d < best:
			best = d
			to = Crawlways.foot(c)
	m.global_position = to

# --- What it notices down there ---

## Poorly, for all the noise it makes itself. Whoever keeps still in a recess is not
## there as far as it knows; whoever lies in its way it runs into.
func sense(dt: float) -> Player:
	_listen -= dt
	var clicks := _listen <= 0.0
	if clicks:
		_listen = 0.2
	var best: Player = null
	var near := INF
	for p: Player in m._quarry():
		if stage != INSIDE or p == m.game.player and m.game.kill_clock >= 0.0 or not Crawlways.inside(p.global_position):
			continue
		var still: bool = p.holding or m._stood.has(p) and p.global_position.distance_to(m._stood[p]) < 0.1
		if clicks:
			m._stood[p] = p.global_position
		var d := m.global_position.distance_to(p.global_position)
		var onto: bool = m.state == Monster.S.CHASE and p == m.prey and m.unseen < 0.6
		if ways.in_niche(p.global_position) and still and not onto:
			continue
		var reach := Tuning.CRAWL_TOUCH
		if onto:
			reach = Tuning.CRAWL_ECHO_CHASE
		elif clicks and not still:
			reach = Tuning.CRAWL_ECHO * m.game.rules.echo
		if d < minf(reach, near) and _clear_to(p) and m._fair(p):
			near = d
			best = p
	return best

func _clear_to(p: Player) -> bool:
	var q := PhysicsRayQueryParameters3D.create(m.global_position + Vector3.UP * 0.5, p.global_position + Vector3.UP * 0.5, 1)
	return m.get_world_3d().direct_space_state.intersect_ray(q).is_empty()

## Anybody in the tunnels hears a lid go, and what comes after it. Up in the building
## it is only heard once it is at a lid close by.
func heard_by(p: Player) -> bool:
	if ways == null or not on():
		return false
	if Crawlways.inside(p.global_position):
		return true
	return (stage == UP or stage == POUNDING and t >= CLIMB + BLOWS[0]) and _walk(ways.hatches[at].global_position, p.global_position) <= Tuning.TELL_RANGE

# --- What everybody sees and hears ---

## From the host: see Game._monster_moved.
func sync(s: int, secs: float) -> void:
	if ways == null or s < 0 or s > UP:
		return
	if s != stage:
		if s == ABOVE:
			stage = ABOVE
		else:
			if stage == ABOVE: # it starts from where it is by now
				m.global_position = m.net_pos
				m.rotation.y = m.net_yaw
			begin(s)
			if s == UP:
				m.rotation.y = m.net_yaw
	t = secs

## Where its face is.
func nose() -> Vector3:
	var p := m.global_position
	if stage == INSIDE or ways == null:
		return p + Vector3.UP * AXIS
	var c := Vector2i(floori(p.x / Facility.CELL), floori(p.z / Facility.CELL))
	var lid := m.fac.cell_pos(c)
	var foot := Crawlways.foot(c)
	match stage:
		TEARING: # up, and down on the lid with all it has got
			var over := 0.0
			for b in BLOWS:
				over = maxf(over, 1.0 - absf(t - (b - 0.10)) / 0.22)
			return _from.lerp(lid + Vector3.UP * (0.30 + 0.45 * smoothstep(0.0, 1.0, over)), smoothstep(0.0, 0.3, t))
		DOWN:
			var u := t / Tuning.ENTITY_CRAWL_TIME
			if u < 0.5:
				return _from.lerp(lid + Vector3.DOWN * 2.4, smoothstep(-0.15, 0.5, u))
			return (foot + Vector3.UP * 2.8).lerp(foot + Vector3.UP * AXIS, smoothstep(0.5, 1.0, u))
		POUNDING:
			return _from.lerp(foot + Vector3.UP * 3.2, smoothstep(0.0, CLIMB, t))
		UP:
			var u := t / Tuning.ENTITY_CRAWL_TIME
			var ahead := -m.global_basis.z
			var rise := lid + Vector3.UP * lerpf(-1.6, 0.75, smoothstep(0.0, 0.5, u))
			return rise.lerp(lid + ahead * LONG + Vector3.UP * AXIS, smoothstep(0.42, 1.0, u))
	return p + Vector3.UP * AXIS

## Where the whole of it lies: its face in front, its hips where that was a moment ago.
func lie(dt: float) -> void:
	var lies := on()
	m.body.bore = move_toward(m.body.bore, 1.0 if lies else 0.0, dt * 3.5)
	if not lies:
		return
	var now := nose()
	if _nose.is_empty():
		_nose = [now + m.global_basis.z * LONG, now]
	var jump := now - _nose[-1]
	if jump.length() > 1.2: # from the top of the shaft to the bottom, or put somewhere else
		if stage in [DOWN, UP]:
			for i in _nose.size():
				_nose[i] += jump
		else:
			_nose = [now + m.global_basis.z * LONG, now]
	if now.distance_to(_nose[-1]) > 0.02:
		_nose.append(now)
	# Its hips, so much further back along that
	var left := LONG
	var tail := now
	var i := _nose.size() - 1
	while i >= 0 and left > 0.0:
		var far := tail.distance_to(_nose[i])
		tail = _nose[i] if far <= left else tail.move_toward(_nose[i], left)
		left -= far
		i -= 1
	if i > 0:
		_nose = _nose.slice(i)
	if left > 0.0: # not come that far yet
		tail += (tail - now).normalized() * left if tail.distance_to(now) > 0.05 else m.global_basis.z * left
	if now.distance_to(tail) > 0.7:
		_ahead = (now - tail).normalized()
	else: # it has turned round in there, over itself
		var to := -m.global_basis.z
		_ahead = to if _ahead.length() < 0.5 or _ahead.dot(to) < -0.95 else _ahead.lerp(to, minf(1.0, dt * 10.0)).normalized()
		tail = now - _ahead * LONG
	var ahead := _ahead
	var want := Vector3.UP
	if absf(ahead.y) > 0.8: # in the shaft: belly to the side it will come out on
		want = m.global_basis.z if stage in [POUNDING, UP] else -m.global_basis.z
	_up = _up.lerp(want, minf(1.0, dt * 7.0)).slide(ahead)
	if _up.length() < 0.05:
		_up = m.global_basis.y.slide(ahead) if absf(ahead.y) < 0.9 else m.global_basis.z.slide(ahead)
	_up = _up.normalized()
	lie_at = Transform3D(Basis(ahead.cross(_up), _up, -ahead), (now + tail) / 2 - _up * AXIS)
	m.body.bore_at = lie_at
	m.body.shaft = smoothstep(0.35, 0.9, absf(ahead.y))
	m.body.bore_turn = lerp_angle(m.body.bore_turn, clampf((-lie_at.basis.z).signed_angle_to(-m.global_basis.z, Vector3.UP), -1.0, 1.0) if stage == INSIDE else 0.0, minf(1.0, dt * 14.0))

## Everybody plays it for themselves, where it really is: how that carries along the bore,
## and up through the floor, is CrawlSound's business.
func sound(dt: float) -> void:
	if ways == null or not on() and _roar <= 0.0:
		return
	var quick := clampf(m.body.pace * EntityBody.SIZE / Tuning.ENTITY_CRAWL, 0.0, 1.0) if stage == INSIDE and m.state != Monster.S.STUN else 0.0
	_roar = move_toward(_roar, maxf(quick, 0.25 if stage in [DOWN, POUNDING] else 0.0), dt * 2.0)
	if _rush_loop == null:
		_rush_loop = Sfx.loop_at("duct_rush", m, 0.0, 60.0)
		_rush_loop.position = Vector3(0, 0.4, 0)
	if _rush_loop.playing != (_roar > 0.01):
		_rush_loop.playing = _roar > 0.01
	var wet := linear_to_db(ways.splash())
	_rush_loop.volume_db = wet + linear_to_db(maxf(_roar, 0.001))
	_rush_loop.pitch_scale = lerpf(0.8, 1.05, _roar)
	if stage == INSIDE:
		_bang -= dt * (0.25 + quick)
		if _bang <= 0.0 and quick > 0.1:
			_bang = randf_range(0.27, 0.45) # never two within 0.2 s
			_play("duct_bang%d" % randi_range(1, 3), m.global_position, randf_range(-2.0, 2.0) + wet * 0.5, randf_range(0.85, 1.15))
	var into := t - (CLIMB if stage == POUNDING else 0.0)
	if stage in [TEARING, POUNDING]:
		if _blown < BLOWS.size() and into >= BLOWS[_blown]:
			_blown += 1
			var last := _blown == BLOWS.size()
			_play("duct_bang%d" % _blown, m.global_position, 2.0, randf_range(0.75, 0.9))
			_play("hatch_drop", _lid(), 1.0, randf_range(0.8, 0.95))
			if last or stage == POUNDING: # it flies up at every blow, and then it stays open
				_swing(Tuning.ENTITY_KNOCK - into + Tuning.ENTITY_CRAWL_TIME if last else 0.0)
	elif _blown == 0 and (stage == UP or stage == DOWN and t > 0.25):
		_blown = 1
		_play("hatch_lift", _lid(), 2.0, 0.8)

func _lid() -> Vector3:
	return m.fac.cell_pos(Vector2i(floori(m.global_position.x / Facility.CELL), floori(m.global_position.z / Facility.CELL)))

func _swing(secs: float) -> void:
	for h in ways.hatches:
		if h.global_position.distance_to(_lid()) < 1.0 and h.has_method("swing"):
			h.call("swing", true, secs)

func _play(id: String, from: Vector3, db: float, pitch: float) -> void:
	Sfx.play_at(id, m, from, db, 60.0, pitch)
