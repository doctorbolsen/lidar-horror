extends RefCounted
## What makes easy easy and hard hard, besides the map (see part_layout and _maps).

static func run(t: Node) -> void:
	await _forgiving(t)

static func _forgiving(t: Node) -> void:
	await t.fresh()
	var g: Game = t.g
	var got := []
	for lv in 4:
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
		var from := m.global_position
		for way: Vector3 in [Vector3.RIGHT, Vector3.LEFT, Vector3.FORWARD, Vector3.BACK]:
			from = m.global_position + way * m._now(Tuning.HEARING) * 18.0 * 0.95
			if not g.facility.dead_air(from): # nothing gets out of the echo test chamber
				break
		m.hear(from, 18.0, true)
		one.heard = m.state == Monster.S.INVESTIGATE
		g.panels_left = g.facility.panels.size()
		g.escaping = true
		one.race = m.chase_speed()
		g.escaping = false
		got.append(one)
	print("  ", got)
	t.check(got[0].quiet and not got[1].quiet and not got[2].quiet, "easy has a longer quiet start")
	t.check(got[0].threat < Tuning.THREAT_DOORS and not got[0].doors and got[1].doors and got[2].threat == 1.0, "and it never learns to break doors down there")
	t.check(got[0].speed < Tuning.SPRINT_SPEED and got[1].speed > Tuning.SPRINT_SPEED and got.all(func(o: Dictionary) -> bool: return o.race > Tuning.SPRINT_SPEED and o.race < Tuning.SPRINT_SPEED * 1.1), "you can outrun it, until the escape: there it is a little faster")
	t.check(got[0].warning > got[1].warning and got[0].tired > got[1].tired and not got[0].heard and got[1].heard, "it warns you longer, rests longer and hears less")
	t.check(got[1] == got[2], "on hard it is no faster, and no less fair, than on medium")
	t.check(got[3].speed == got[2].speed and got[3].race == got[2].race and got[3].warning < got[2].warning and got[3].warning > got[2].warning * 0.8 and got[3].tired < got[2].tired, "in the complex it is no faster either, but warns you a little less and rests less")
	# Its senses go with the size of the building: on the big ones it hardly met anybody
	for sense: Array in [["hearing", 1.2, 1.5], ["echo", 1.1, 1.2]]:
		var by: Array = Levels.ALL.map(func(l: Dictionary) -> float: return l[sense[0]])
		t.check(by[0] < by[1] and by[1] < by[2] and by[2] < by[3] and by[2] <= sense[1] and by[3] <= sense[2], "its %s is sharper in each building than in the last, up to a point" % sense[0])
	for more: String in ["scent", "pace", "crawl", "burrows"]:
		t.check(Levels.ALL[0][more] == 1.0 and Levels.ALL[1][more] == 1.0 and Levels.ALL[2][more] > 1.0 and Levels.ALL[3][more] > Levels.ALL[2][more], "and so is its %s, in the two big ones" % more)
