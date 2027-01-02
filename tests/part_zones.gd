extends RefCounted
## Rooms are where somebody might have built them, and still never twice the same.

static func run(t: Node) -> void:
	var K := Facility.Kind
	var ok := true
	var shapes := {}
	var kinds := {}
	var plants := [0, 0]
	for i in 120:
		seed(i * 31 + 5)
		var f := Facility.new()
		f.rules = Levels.ALL[i % Levels.ALL.size()]
		while not f._layout():
			pass
		for r in f.rooms:
			kinds[r.kind] = kinds.get(r.kind, 0) + 1
			match r.kind:
				K.ANECHOIC, K.RANGING:
					ok = ok and f._gap_to(r.rect, Facility.WORKS) >= Facility.QUIET_GAP
				K.COOLANT:
					ok = ok and f._gap_to(r.rect, [K.SECURITY, K.DEVICES]) >= 2
					shapes["%s %s" % [r.rect, f.rooms[-1].rect]] = true
				K.PLANT:
					plants[0 if f._gap_to(r.rect, Facility.WORKS) <= 2 else 1] += 1
					ok = ok and f._gap_to(r.rect, [K.ANECHOIC, K.RANGING]) > 2
		if not ok:
			print("  map %d" % i)
			break
		f.free()
	t.check(ok, "120 maps: nothing loud or cold near the two test rooms, and no coolant by the offices")
	t.check([K.LAB, K.STORAGE, K.SERVERS, K.PLANT].all(func(k: int) -> bool: return kinds.get(k, 0) > 60), "with plenty of every ordinary room")
	t.check(plants[0] > plants[1] and plants[1] > 5, "plant rooms are mostly by the machinery (%d, and %d elsewhere)" % plants)
	t.check(shapes.size() > 110, "and hardly two alike (%d different)" % shapes.size())
