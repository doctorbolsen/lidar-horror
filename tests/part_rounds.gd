extends RefCounted
## Left alone for some minutes: on hard it goes through the rooms in turn and keeps
## coming back to the panels.
const MAPS := 4 ## on any one of them the panels may happen to lie better on medium

static func run(t: Node) -> void:
	await t.fresh()
	var g: Game = t.g
	var rooms := {}
	var again := 0
	var visits := {}
	for lv: int in [Levels.MEDIUM, Levels.HARD]:
		rooms[lv] = 0.0
		visits[lv] = 0
		for go in MAPS:
			g.level = lv
			g._begin(500 + go, PackedInt32Array([1]), false, lv)
			seed(60 + go) # so that it does the same every time
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
			g.events.timer = 1e9
			g.unseen = true
			g.run_time = Tuning.GRACE_TIME + 1.0
			var f := g.facility
			var m := g.monster
			m.woken = true
			m.chew_wait = 1e9 # the coolant bay takes minutes, on any difficulty
			var been := {}
			var when := {}
			var last := {} # panel -> when it was last there: pacing up and down is one visit
			for i in 60 * 180:
				await t.get_tree().physics_frame
				var c := f.cell_of(m.global_position)
				if f.room_of.get(c, -1) >= 0:
					been[f.room_of[c]] = true
				for r: int in m.searched:
					if when.has(r) and when[r] != m.searched[r]:
						again += 1
					when[r] = m.searched[r]
				var by := -1
				for p in f.panels:
					if not p.dead and f.path_distance(p.global_position, m.global_position) <= Facility.CELL:
						by = p.index
				if by >= 0:
					if i - last.get(by, -9999) > 60 * 15:
						visits[lv] += 1
					last[by] = i
			rooms[lv] += float(been.size()) / MAPS
			if lv == Levels.HARD:
				t.check(when.size() >= 2 and when.size() < f.rooms.size(), "on its rounds it sets out for %d rooms in three minutes" % when.size())
			else:
				t.check(when.is_empty(), "on medium it has none")
			g.unseen = false
	t.check(again == 0, "and for none of them twice while there are others (it was in %.1f rooms, on medium %.1f)" % [rooms[Levels.HARD], rooms[Levels.MEDIUM]])
	t.check(visits[Levels.HARD] > visits[Levels.MEDIUM], "and passes a panel %d times, against %d" % [visits[Levels.HARD], visits[Levels.MEDIUM]])
	g.level = Levels.MEDIUM
