extends RefCounted
## What makes easy easy and hard hard, besides the map (see part_layout and _maps).

static func run(t: Node) -> void:
	await _forgiving(t)

static func _forgiving(t: Node) -> void:
	await t.fresh()
	var g: Game = t.g
	var got := []
	for lv in 3:
		g.level = lv
		await t.fresh()
		var m := g.monster
		m.set_physics_process(false)
		g.player.set_physics_process(false)
		m.threat_set = -1.0
		var one := {}
		g.run_time = Tuning.GRACE_TIME + 1.0
		one.quiet = m.grace()
		g.run_time = 1e6
		g.panels_left = 1
		one.threat = m.threat()
		one.doors = m.threat() >= Tuning.THREAT_DOORS
		m.chasing = 60.0
		one.speed = m.chase_speed()
		m.calm_for = 99.0
		m._warn()
		one.warning = m.warning
		m._give_up()
		one.tired = m.tired
		m.tired = 0.0
		# Just inside what it hears on medium at this threat
		m.state = Monster.S.WANDER
		m.aggression = 0.0
		m.hear(m.global_position + Vector3(m._now(Tuning.HEARING) * 18.0 * 0.95, 0, 0), 18.0, true)
		one.heard = m.state == Monster.S.INVESTIGATE
		g.panels_left = g.facility.panels.size()
		g.escaping = true
		one.race = m.chase_speed()
		g.escaping = false
		got.append(one)
	print("  ", got)
	t.check(got[0].quiet and not got[1].quiet and not got[2].quiet, "easy has a longer quiet start")
	t.check(got[0].threat < Tuning.THREAT_DOORS and not got[0].doors and got[1].doors and got[2].threat == 1.0, "and it never learns to break doors down there")
	t.check(got[0].speed < Tuning.SPRINT_SPEED and got[1].speed > Tuning.SPRINT_SPEED and got[0].race < got[1].race, "you can always outrun it")
	t.check(got[0].warning > got[1].warning and got[0].tired > got[1].tired and not got[0].heard and got[1].heard, "it warns you longer, rests longer and hears less")
	t.check(got[1] == got[2], "on hard its senses are those of medium")
