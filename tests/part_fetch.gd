extends RefCounted
## Fetching somebody who was caught in the tunnels, by crawling up to them and pressing E.

static func run(t) -> void:
	await t.fresh()
	var g: Game = t.g
	var bad := {}
	var all := 0
	for go in 8:
		g._begin(900 + go, PackedInt32Array([1, 2, 3]), false, go % Levels.ALL.size())
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		g.events.timer = 1e9
		g.tips.close()
		var f := g.facility
		var w := f.crawl
		var m := g.monster
		var a: Player = g.players[2]
		var p := g.player
		for q: Player in g.players.values():
			q.set_physics_process(false)
			q.safe = 1e9
		m.set_physics_process(false)
		var cells := w.bore.keys()
		cells.shuffle()
		for c: Vector2i in cells.slice(0, 10):
			for side in 2:
				a.global_position = Crawlways.foot(c) + Vector3(randf_range(-0.2, 0.2), 0, randf_range(-0.2, 0.2))
				a.net_pos = a.global_position
				var ways: Array = w.bore[c]
				var d: Vector2i = ways[side % ways.size()]
				if ways.size() == 1 and side == 1:
					continue
				m.global_position = a.global_position + Vector3(d.x, 0, d.y) * 1.3
				p.global_position = f.cell_pos(f.exit_cell)
				g.catch_player(a)
				await t.until(func() -> bool: return g.remains.has(2) and g.remains[2].can_go(), 5.0)
				m.global_position = f.cell_pos(f.lair)
				# Up to them along the bore, until something can be taken
				for e: Vector2i in ways:
					all += 1
					var got := ""
					for far: float in [2.3, 1.8, 1.3, 0.9, 0.5]:
						p.global_position = Crawlways.foot(c) + Vector3(e.x, 0, e.y) * far
						p.look_at(p.global_position - Vector3(e.x, 0, e.y))
						p.cam.position.y = p.eyes()
						await t.frames(1)
						var n := p.find_interactable()
						if n is Remains:
							got = "yes"
							break
						got = "nothing" if n == null else n.get_class() + " " + str(n.get_script().get_global_name())
					if got != "yes":
						bad["%s, can_go %s, mouth %s" % [got, g.remains[2].can_go(), w.mouth(c)]] = bad.get("%s, can_go %s, mouth %s" % [got, g.remains[2].can_go(), w.mouth(c)], 0) + 1
				g._remains_taken(2, 1)
				g._clear_remains(2)
				a.grow_back(f.cell_pos(f.exit_cell), 0.0)
				a.set_physics_process(false)
				m.state = Monster.S.WANDER
	t.check(bad.is_empty(), "whoever was caught in the tunnels can be fetched, from either side (%d tries, %s)" % [all, bad])
	_late(t)
	await t.frames(40)
	var r: Remains = t.g.remains[2]
	var thief: Thief = t.g.players[2].thief
	await t.until(func() -> bool: return r.can_go(), 5.0)
	t.check(r.can_go() and absf(thief.global_position.y - Crawlways.FLOOR) < 0.05 and thief.global_position.distance_to(r.global_position) < 0.6, "and their body lies there too")

## Word from the host that somebody was caught, when over here they are already up the ladder.
static func _late(t) -> void:
	var g: Game = t.g
	var a: Player = g.players[2]
	var w := g.facility.crawl
	var below := Crawlways.foot(w.bore.keys()[0])
	a.global_position = g.facility.cell_pos(g.facility.exit_cell)
	a.net_pos = a.global_position
	g._player_caught(2, below)
	t.check(Crawlways.inside(g.remains[2].global_position) and g.remains[2].global_position.distance_to(below) < 1.0, "they lie where the host says, though we saw them upstairs")
