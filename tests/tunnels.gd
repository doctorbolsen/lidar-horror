extends Node
## What becomes of somebody who crawls through the maintenance tunnels from one end to the
## other, over and over, while the entity goes about its business. Not part of run.sh.
##   godot --headless --fixed-fps 60 --path . res://tests/tunnels.tscn -- LEVEL SEED TRIPS HOW
## HOW: normal (on hands and knees, and no notice taken of anything), quiet (easing
## themselves along), careful (as normal, but at the first sound of it into the nearest recess or up
## the nearest ladder, if that is closer than it is; quite still in there until it has gone), wary (both).
## The panels are as good as half gone: threat 0.5. One line of JSON at the end.

class Trial extends Game:
	var caught := 0
	func catch_player(_p: Player) -> void:
		caught += 1

var g := Trial.new()
var p: Player
var m: Monster
var w: Crawlways
var how := ""
var hide := Vector3.INF
var recess := Vector3.INF

func _ready() -> void:
	Settings.persist = false
	Reach.online = false
	var a := OS.get_cmdline_user_args()
	how = a[3]
	g.skip_intro = true
	add_child(g)
	g._begin(9000 + int(a[1]), PackedInt32Array([1]), false, int(a[0]))
	seed(5 + int(a[1]))
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	g.events.timer = 1e9
	p = g.player
	m = g.monster
	w = g.facility.crawl
	m.threat_set = 0.5 * g.rules.threat
	for x in g.facility.airlocks:
		g.facility.set_blast_door(x[2].index, false)
	var out := {level = int(a[0]), seed = int(a[1]), how = how, trips = 0, caught = 0, met = 0, chased = 0, secs = 0.0, closest = []}
	for i in int(a[2]):
		await _trip(out)
	_keys(false, false)
	print("TRIP ", JSON.stringify(out))
	get_tree().quit()

func _keys(go: bool, soft: bool) -> void:
	for k: Array in [["forward", go], ["crouch", soft]]:
		if k[1] != Input.is_action_pressed(k[0]):
			if k[1]:
				Input.action_press(k[0])
			else:
				Input.action_release(k[0])

func _trip(out: Dictionary) -> void:
	# It carries on with what it was doing for a while, and they come along to a hatch
	_keys(false, false)
	p.safe = 1e9
	for i in 60 * randi_range(20, 60):
		await get_tree().physics_frame
	var from := randi() % w.hatches.size()
	var tries := 0
	while m.burrow.between(m.global_position, w.hatches[from].global_position) < 16.0 and tries < 9:
		from = randi() % w.hatches.size()
		tries += 1
	p.global_position = w.hatches[from].global_position
	p.safe = 0.0
	var to := from
	for i in w.ladders.size():
		if w.distance(w.ladders[from].global_position, w.ladders[i].global_position) > w.distance(w.ladders[from].global_position, w.ladders[to].global_position):
			to = i
	out.trips += 1
	var before := g.caught
	var met := false
	var chased := false
	var near := INF
	var clock := 0.0
	hide = Vector3.INF
	p.climb(w.hatches[from])
	while clock < 240.0 and g.caught == before:
		await get_tree().physics_frame
		clock += 1.0 / 60
		if not p.crawling() and p.climbing <= 0.0:
			break
		if p.climbing > 0.0:
			_keys(false, false)
			continue
		var there := m.burrow.on() and m.burrow.stage != Burrow.UP
		met = met or Crawlways.inside(m.global_position)
		chased = chased or m.state == Monster.S.CHASE
		if Crawlways.inside(m.global_position):
			near = minf(near, m.global_position.distance_to(p.global_position))
		if how in ["careful", "wary"] and there:
			if hide == Vector3.INF:
				hide = _hideout()
			if _reach(hide, how == "wary" and not Crawlways.inside(m.global_position)) and not w.in_niche(hide):
				p.climb(w.nearest(p.global_position))
			continue
		if hide != Vector3.INF and not w.in_niche(hide): # on the way up: then that is where they get out
			to = w.nearest(hide).index
		hide = Vector3.INF
		if _reach(w.ladders[to].global_position, how in ["quiet", "wary"]):
			p.climb(w.ladders[to])
	out.secs += clock
	out.met += 1 if met else 0
	out.chased += 1 if chased else 0
	if g.caught > before:
		out.caught += 1
		m.global_position = g.facility.cell_pos(g.facility.lair)
		m.burrow.stage = Burrow.ABOVE
		m.state = Monster.S.WANDER
		m.target = m.global_position
		m.timer = 0.0
	if near < INF:
		out.closest.append(snappedf(near, 0.1))
	p.climbing = 0.0
	p.global_position = w.hatches[to].global_position
	p._fold(false)

## The nearest recess or ladder, by time, of those they get to before it does.
func _hideout() -> Vector3:
	var best := INF
	var at := w.nearest(p.global_position).global_position
	for c: Vector2i in w.niches:
		var side := Vector3(w.niches[c].x, 0, w.niches[c].y)
		var d := w.distance(p.global_position, Crawlways.foot(c)) + 1.0
		var its := w.distance(m.global_position, Crawlways.foot(c)) if Crawlways.inside(m.global_position) else 40.0
		if d < best and d / Tuning.CRAWL_SPEED < its / Tuning.ENTITY_CRAWL + 0.5:
			best = d
			at = Crawlways.foot(c) + side * 1.1
	var l := w.nearest(p.global_position).global_position
	return l if w.distance(p.global_position, l) + Tuning.CRAWL_TIME * Tuning.CRAWL_SPEED < best else at

## Along the bore. True once they are there, and keeping still.
func _reach(to: Vector3, soft: bool) -> bool:
	var flat := to - p.global_position
	if flat.length() < 0.25 or w.in_niche(to) and w.in_niche(p.global_position) and absf(flat.length()) < 0.35:
		_keys(false, false)
		return true
	var way := w.path(p.global_position, to)
	var next := to
	if way.size() > 2 or w.in_niche(to) != w.in_niche(p.global_position):
		var c := way[0]
		var n := way[1]
		var off := p.global_position - c
		if way.size() == 2: # into the recess from the middle of its cell, or out of it
			n = to
			if w.in_niche(to):
				var side := (to - c).normalized()
				next = to if off.slide(side).length() < 0.12 else c
			else:
				next = c if off.length() > 0.12 else to
		else:
			var along := (n - c).normalized()
			next = n if off.slide(along).length() < 0.12 else c
	var step := next - p.global_position
	p.rotation.y = atan2(-step.x, -step.z)
	_keys(true, soft)
	return false
