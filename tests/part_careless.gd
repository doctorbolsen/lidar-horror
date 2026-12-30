extends RefCounted
## How often it catches a careless beginner, at the start, half-way and at the end.
## Measured over 40 tries of 60 seconds each: 20% at threat 0, 20% at a quarter, 45%
## at a half, 72% at 1. That is without the grace period, starting 16 m away.
## For a bigger sample: CARELESS=0.5,40 godot ... smoke.tscn -- careless   (threat, tries)
##
## The beginner walks from place to place without ever crouching, sprints for no
## reason now and then, stands still at length, and takes a moment to run when chased.

const SECONDS := 45.0 ## 60 for a bigger sample
const START := 16.0 ## metres of corridor between them at first

static func run(t: Node) -> void:
	var ask := OS.get_environment("CARELESS")
	if ask != "":
		var n := int(ask.get_slice(",", 1))
		var v := float(ask.get_slice(",", 0))
		print("  threat %.2f: caught %s" % [v, await _tries(t, v, n, 60.0)])
		return
	var early: Array = await _tries(t, 0.0, 8, SECONDS)
	print("  in %d s: caught %d of 8 at the start (%d chases)" % [SECONDS, early[0], early[1]])
	t.check(early[0] <= 5, "a careless beginner mostly survives the start")

## The other half, a part of its own (careless_late) so that they run side by side.
static func late(t: Node) -> void:
	var r: Array = await _tries(t, 1.0, 12, SECONDS)
	print("  in %d s: caught %d of 12 at the end (%d chases)" % [SECONDS, r[0], r[1]])
	t.check(r[0] >= 2, "a careless beginner does not survive the end")

## [times caught, chases]
static func _tries(t: Node, threat: float, n: int, secs: float) -> Array:
	var caught := 0
	var chases := 0
	for i in n:
		var r: Array = await _stroll(t, threat, secs)
		caught += 1 if r[0] else 0
		chases += r[1]
	return [caught, chases]

static func _stroll(t: Node, threat: float, secs: float) -> Array:
	await t.fresh()
	var g: Game = t.g
	var f := g.facility
	var p := g.player
	var m := g.monster
	m.threat_set = threat
	p.global_position = f.cell_pos(f.random_cell())
	m.global_position = t._cell_at(p.global_position, START)
	m.target = m.global_position
	var goal := p.global_position
	var idle := 0.0
	var dash := 0.0
	var scared := 0.0
	var chases := 0
	var was := Monster.S.WANDER
	var dt := 1.0 / 60.0
	for tick in int(secs * 60):
		if not p.alive or g.state != Game.State.PLAY:
			break
		var chased := m.state == Monster.S.CHASE
		if chased and was != Monster.S.CHASE:
			chases += 1
		was = m.state
		scared = scared + dt if chased else 0.0
		if scared > 0.8 and scared < 0.8 + dt * 1.5: # drop everything and run for somewhere further from it
			idle = 0.0
			var best := -INF
			for i in 12:
				var c := f.cell_pos(f.random_cell())
				var gain := f.path_distance(m.global_position, c) - f.path_distance(p.global_position, c)
				var to_c := f.route(p.global_position, c)
				if to_c.size() < 2:
					continue
				var first := (f.cell_pos(Vector2i(to_c[1])) - p.global_position).normalized()
				if to_c.slice(1).has(Vector2(f.cell_of(m.global_position))) or first.dot(p.global_position.direction_to(m.global_position)) > 0.4:
					gain -= 100.0 # careless, but not into its arms
				if gain > best and f.path_distance(p.global_position, c) > 16.0:
					best = gain
					goal = c
		idle -= dt
		dash -= dt
		if idle <= 0.0 and randf() < dt / 9.0:
			dash = 2.0
		var here := f.cell_of(p.global_position)
		var path := f.route(p.global_position, goal)
		if path.size() < 2:
			if not chased:
				idle = randf_range(3.0, 10.0)
			goal = f.cell_pos(f.random_cell_near(here, 6))
		var walking := idle <= 0.0 and path.size() >= 2 and not (scared > 0.0 and scared < 0.8)
		if walking:
			# Along the middle of each cell, as anybody would
			var next := f.cell_pos(Vector2i(path[1]))
			var way := (next - f.cell_pos(here)).normalized()
			var off := (p.global_position - f.cell_pos(here)).slide(way).slide(Vector3.UP)
			var to := (next if off.length() < 0.35 else f.cell_pos(here) + way * 0.3) - p.global_position
			p.rotation.y = lerp_angle(p.rotation.y, atan2(-to.x, -to.z), 0.25)
			var barrier := f.blast_door_at(here, Vector2i(path[1]))
			if barrier:
				g.request_door(barrier.index, false)
		_hold("forward", walking)
		_hold("sprint", walking and (scared > 0.8 or dash > 0.0))
		await t.get_tree().physics_frame
	_hold("forward", false)
	_hold("sprint", false)
	return [not p.alive, chases]

static func _hold(action: String, on: bool) -> void:
	if on:
		Input.action_press(action)
	else:
		Input.action_release(action)
