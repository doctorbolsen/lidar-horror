extends RefCounted
## What the entity does when left alone: how much of the building it gets round, and
## its habits. ROAMS=6 godot ... smoke.tscn -- beast measures the roaming on more maps.

const MINUTES := 10.0

static func run(t: Node) -> void:
	await _roaming(t)
	await _chewing(t)
	await _docile(t)
	await _frenzy(t)
	await _small_habits(t)

static func _roaming(t: Node) -> void:
	var maps := maxi(2, int(OS.get_environment("ROAMS")))
	var share := 0.0
	var all := {}
	for i in maps:
		var r: Dictionary = await roam(t, MINUTES, 0.5)
		share += r.share / maps
		all.merge(r.states)
		print("  %.0f%% of %d cells and within a cell of %.0f%%, in %d rooms, %.0f m; each trodden %.1f times, the worst %d; %s" % [r.share * 100.0, r.cells, r.near * 100.0, r.rooms, r.metres, r.again, r.worst, r.states])
	t.check(share > 0.45, "it gets round most of the building in ten minutes (%.0f%%)" % (share * 100.0))
	t.check(["SNIFF", "DRAG", "HANG", "CHEW", "FRENZY"].all(func(s: String) -> bool: return all.has(s)), "and does a bit of everything")

## A fresh run with nobody for it to find.
static func _alone(t: Node) -> Monster:
	await t.fresh()
	var m: Monster = t.g.monster
	t.g.unseen = true
	m.threat_set = 0.5
	m.leap_wait = 99.0
	return m

static func _chewing(t: Node) -> void:
	var m := await _alone(t)
	var f: Facility = t.g.facility
	m.chew_wait = 0.0
	m._new_wander()
	t.check(m.plan == Monster.S.CHEW and f.kind_at(f.cell_of(m.target)) == Facility.Kind.COOLANT, "it makes for the coolant bay")
	m.global_position = m.target
	m.sniff_wait = 99.0
	await t.until(func() -> bool: return m.chewed > 1.5 and m._bites > 0, 15.0)
	t.check(m.state == Monster.S.CHEW and m._bites > 0, "and chews on a vat, which shows")
	var gap := Vector2(m.global_position.x - m.vat.x, m.global_position.z - m.vat.z).length()
	t.check(gap > 1.0 and gap < 2.3, "right up against it (%.1f m)" % gap)
	m.hear(m.global_position + Vector3(6, 0, 0), 30.0, true)
	t.check(m.state == Monster.S.INVESTIGATE, "a noise calls it away")
	t.check(m.chewed > 1.0, "but what it has chewed stays chewed")
	m.aggression = 0.0
	m.plan = Monster.S.CHEW
	m.state = Monster.S.CHEW
	m.timer = 20.0
	m.global_position = m.vat + Vector3(0, 0, 1.8)
	m.chewed = Tuning.CHEW_LIMIT - 0.3
	await t.until(func() -> bool: return m.chewed < 1.0, 6.0)
	t.check(m.chewed < 1.0 and m.state != Monster.S.CHEW, "in the end the vat gives way")
	t.check(t.g.frozen and t.g.is_cold(m.vat), "the bay fills with freezing gas")
	t.check(m.state == Monster.S.DOCILE and m.docile > Tuning.DOCILE_TIME - 2.0, "and the entity lies down in it for a minute")
	m.state = Monster.S.WANDER
	m.docile = 0.0
	m.chew_wait = 0.0
	m._new_wander()
	t.check(m.plan != Monster.S.CHEW, "and nothing is left to chew on once it has burst")

static func _docile(t: Node) -> void:
	await t.fresh()
	var g: Game = t.g
	var m := g.monster
	m.chill(60.0)
	var from := m.global_position
	m.hear(g.player.global_position, 60.0, true)
	m.feel_scan(g.player.global_position, 500)
	g.facility.speakers[0].turned_on.emit(g.facility.speakers[0])
	m.stun(2.0)
	g.player.global_position = m.global_position + Vector3(0.5, 0, 0)
	await t.frames(240)
	t.check(m.state == Monster.S.DOCILE and g.player.alive and m.aggression == 0.0, "chilled, it cares about nothing, not even being touched")
	await t.until(func() -> bool: return m.body.cold > 0.9, 5.0)
	t.check(m.body.pace < 0.6 and m.global_position.distance_to(from) < 4.0, "it hardly moves, and shivers")
	g.unseen = true
	m.docile = 1.5
	await t.until(func() -> bool: return m.body.wants_up, 2.0)
	t.check(m.body.wants_up, "it rears up as it comes round")
	await t.until(func() -> bool: return m.state != Monster.S.DOCILE, 4.0)
	t.check(m.state == Monster.S.WANDER and m.tired > 0.0 and m.docile == 0.0, "then it is itself again, after a moment")
	m.chill(60.0)
	m.start_escape()
	t.check(m.state == Monster.S.STUN and m.docile == 0.0, "the escape wakes it at once")
	g.unseen = false

static func _frenzy(t: Node) -> void:
	var m := await _alone(t)
	m.frenzy_wait = 0.0
	m.chew_wait = 99.0
	m._new_wander()
	t.check(m.plan == Monster.S.FRENZY and m.arena != null, "a room takes its fancy")
	m.global_position = m.target
	m._arrive()
	t.check(m.state == Monster.S.FRENZY, "there it goes berserk")
	var seen := {"out": 0, "hops": 0, "ways": {}, "on": {}, "last": -1.0}
	var f: Facility = t.g.facility
	while m.state == Monster.S.FRENZY and m.timer > Tuning.FRENZY_STILL:
		await t.frames(1)
		if not m.arena.rect.has_point(f.cell_of(m.global_position)):
			seen.out += 1
		if m.leap < seen.last:
			seen.hops += 1
			seen.ways[m.leap_way] = true
			seen.on[m.surface] = true
		seen.last = m.leap
	t.check(seen.hops >= 10 and seen.ways.size() >= 3 and seen.on.size() >= 2, "bouncing about: %d leaps, %d ways, off %d surfaces" % [seen.hops, seen.ways.size(), seen.on.size()])
	t.check(seen.out == 0, "all in that one room")
	await t.until(func() -> bool: return m.leap < 0.0, 3.0)
	var at := m.global_position
	await t.frames(120)
	t.check(m.state == Monster.S.FRENZY and m.surface == 0 and m.global_position.distance_to(at) < 0.01, "then it stops dead")
	m.timer = Tuning.FRENZY_STILL + 9.0
	await t.frames(20)
	var some: Array = f.cells.filter(func(c: Vector2i) -> bool: # somewhere it can walk to, and hear from
		var d := f.cell_pos(c).distance_to(m.global_position)
		return d > 9.0 and d < 20.0 and not f.dead_air(f.cell_pos(c)))
	m.hear(f.cell_pos(some.pick_random()), 40.0, true)
	await t.frames(5)
	t.check(m.state == Monster.S.INVESTIGATE, "a noise puts an end to it")

static func _small_habits(t: Node) -> void:
	var m := await _alone(t)
	for id: Monster.S in [Monster.S.SNIFF, Monster.S.DRAG, Monster.S.HANG]:
		m.state = id
		m.timer = 5.0
		m.aggression = 0.0
		m.hear(m.global_position + Vector3(4, 0, 0), 30.0, true)
		t.check(m.state == Monster.S.INVESTIGATE, "a noise interrupts %s" % Monster.S.keys()[id])
	m.state = Monster.S.WANDER
	m.threat_set = -1.0
	t.g.run_time = 5.0
	m.woken = false
	m.chew_wait = 0.0
	m.frenzy_wait = 0.0
	m._new_wander()
	t.check(m.grace() and m.plan == Monster.S.WANDER, "none of it in the first minute")
	t.g.unseen = false

## Runs the entity by itself, much faster than life.
static func roam(t: Node, minutes: float, threat: float, watch := Callable()) -> Dictionary:
	await t.fresh()
	var g: Game = t.g
	var m := g.monster
	var f := g.facility
	g.unseen = true
	g.player.set_physics_process(false)
	m.set_physics_process(false)
	m.threat_set = threat
	var been := {}
	var last := Vector2i(-99, 0)
	var states := {}
	var was := m.global_position
	var metres := 0.0
	var dt := 1.0 / 30.0
	for i in int(minutes * 60 / dt):
		m._physics_process(dt)
		for d in f.blast_doors: # their clocks have to keep up with its own
			d._process(dt)
		var c := f.cell_of(m.global_position)
		metres += minf(was.distance_to(m.global_position), 1.0)
		was = m.global_position
		if c != last:
			been[c] = been.get(c, 0) + 1
			last = c
		states[Monster.S.keys()[m.state]] = states.get(Monster.S.keys()[m.state], 0.0) + dt
		if watch.is_valid():
			watch.call(m, i * dt)
		if i % 150 == 0:
			await t.get_tree().physics_frame
	g.unseen = false
	for k: String in states:
		states[k] = roundi(states[k])
	var steps: int = been.values().reduce(func(a: int, b: int) -> int: return a + b, 0)
	var near := f.cells.filter(func(c: Vector2i) -> bool: return been.has(c) or f.ways(c).any(func(n: Vector2i) -> bool: return been.has(n)))
	var rooms := f.rooms.filter(func(r: Facility.Room) -> bool: return been.keys().any(func(c: Vector2i) -> bool: return r.rect.has_point(c)))
	return {"near": float(near.size()) / f.cells.size(), "rooms": rooms.size(), "metres": metres, "share": float(been.size()) / f.cells.size(), "cells": f.cells.size(), "again": float(steps) / been.size(), "worst": been.values().max(), "states": states}
